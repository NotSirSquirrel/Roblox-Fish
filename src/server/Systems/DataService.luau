--!strict
-- Loads, autosaves and releases player profiles (Util/ProfileStore does the
-- session locking). Players whose data cannot be loaded are kicked rather than
-- given a blank profile that would overwrite their real save.
local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local ProfileOps = require(Shared.Logic.ProfileOps)
local ProfileSchema = require(Shared.Logic.ProfileSchema)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)
local MemoryDataStore = require(script.Parent.Parent.Util.MemoryDataStore)
local ProfileStore = require(script.Parent.Parent.Util.ProfileStore)

local DataService = {}

DataService.ProfileLoaded = Signal.new() :: Signal.Signal<Player, Types.Profile>
DataService.ProfileChanged = Signal.new() :: Signal.Signal<Player>
DataService.ProfileReleasing = Signal.new() :: Signal.Signal<Player, Types.Profile>

local profiles: { [Player]: Types.Profile } = {}
local sessions: { [Player]: string } = {} -- ProfileStore session id per loaded player
local saving: { [Player]: boolean } = {}
local releasing: { [Player]: boolean } = {} -- release save in flight (PlayerRemoving)
local store: ProfileStore.ProfileStore
local shuttingDown = false

local function keyFor(player: Player): string
	return "Player_" .. player.UserId
end

local function jobId(): string
	-- game.JobId is "" in Studio; give each Studio session its own id.
	if game.JobId ~= "" then
		return game.JobId
	end
	return "studio-" .. HttpService:GenerateGUID(false)
end

-- Returns the real DataStore, or (Studio only) an in-memory fallback when
-- "Studio Access to API Services" is off.
local function openStore(name: string): any
	local ok, result = pcall(function()
		local ds = DataStoreService:GetDataStore(name)
		ds:GetAsync("__probe")
		return ds
	end)
	if ok then
		return result
	end
	if RunService:IsStudio() then
		warn(
			`[DataService] DataStore unavailable in Studio ({result}); using memory. Nothing will save.`
		)
		return MemoryDataStore.new()
	end
	-- Live server: keep the real store; ProfileStore retries and kicks on failure.
	warn(`[DataService] DataStore probe failed: {result}`)
	return DataStoreService:GetDataStore(name)
end
DataService.openStore = openStore

function DataService.init()
	store = ProfileStore.new(openStore(Config.DATASTORE_NAME), {
		jobId = jobId(),
		now = os.time,
		wait = function(s)
			task.wait(s)
		end,
		lockExpire = Config.SESSION_LOCK_EXPIRE,
		retries = Config.LOAD_RETRY_ATTEMPTS,
		log = warn,
	})
end

function DataService.get(player: Player): Types.Profile?
	return profiles[player]
end

-- Call after mutating a profile so the client gets a fresh snapshot.
function DataService.changed(player: Player)
	if profiles[player] then
		DataService.ProfileChanged:Fire(player)
	end
end

local function save(player: Player, release: boolean)
	local profile = profiles[player]
	if not profile then
		return
	end
	if saving[player] and not release then
		return -- an autosave is already in flight
	end
	local session = sessions[player]
	if not session then
		return
	end
	saving[player] = true
	local ok, err = store.save(keyFor(player), session, profile, release)
	saving[player] = nil
	if not ok then
		warn(`[DataService] save failed for {player.UserId}: {err}`)
		if err == "LockLost" and player.Parent then
			-- Another server owns this profile now; continuing would desync.
			profiles[player] = nil
			sessions[player] = nil
			player:Kick("Your data was opened on another server. Please rejoin.")
		end
	end
end

local function onPlayerAdded(player: Player)
	local result = store.load(keyFor(player))
	if not player.Parent then
		-- Left while loading: release the lock we just took.
		if result.ok and result.session then
			store.save(keyFor(player), result.session, result.data, true)
		end
		return
	end
	if not result.ok or not result.session then
		warn(`[DataService] load failed for {player.UserId}: {result.err}`)
		player:Kick("Could not load your data. Please rejoin in a minute.")
		return
	end
	local migrated = ProfileSchema.migrate(result.data)
	if not migrated.profile then
		warn(`[DataService] migrate failed for {player.UserId}: {migrated.err}`)
		-- Release without writing over the data we could not read.
		store.save(keyFor(player), result.session, result.data, true)
		player:Kick("Your data needs a newer server. Please rejoin.")
		return
	end
	ProfileOps.pruneBoosts(migrated.profile, os.time())
	sessions[player] = result.session
	profiles[player] = migrated.profile
	DataService.ProfileLoaded:Fire(player, migrated.profile)
	DataService.ProfileChanged:Fire(player)
end

local function onPlayerRemoving(player: Player)
	local profile = profiles[player]
	if not profile then
		return
	end
	DataService.ProfileReleasing:Fire(player, profile)
	releasing[player] = true
	save(player, true)
	profiles[player] = nil
	sessions[player] = nil
	releasing[player] = nil
end

-- Saves a profile right now (used after Robux purchases before confirming).
function DataService.saveNow(player: Player): boolean
	local profile = profiles[player]
	if not profile then
		return false
	end
	local session = sessions[player]
	if not session then
		return false
	end
	local ok = store.save(keyFor(player), session, profile, false)
	return ok
end

function DataService.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	task.spawn(function()
		while not shuttingDown do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for player in profiles do
				task.spawn(save, player, false)
			end
		end
	end)

	game:BindToClose(function()
		shuttingDown = true
		if RunService:IsStudio() then
			task.wait(1) -- let PlayerRemoving saves start in Studio
		end
		local pending = 0
		for player in profiles do
			if releasing[player] then
				continue -- PlayerRemoving is already saving this one
			end
			pending += 1
			task.spawn(function()
				save(player, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25 -- BindToClose has ~30s total
		while (pending > 0 or next(releasing) ~= nil) and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return DataService
