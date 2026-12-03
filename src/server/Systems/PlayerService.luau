--!strict
-- Per-player glue: pushes state snapshots to the owning client, leaderstats,
-- spawning at the current zone, travel and zone unlocks, and the rod/bobber
-- visuals on the character.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Economy = require(Shared.Logic.Economy)
local ProfileOps = require(Shared.Logic.ProfileOps)
local Types = require(Shared.Types)
local Validate = require(Shared.Net.Validate)
local RodModel = require(Shared.Visual.RodModel)
local DataService = require(script.Parent.DataService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local EventService = require(script.Parent.EventService)
local FishingService = require(script.Parent.FishingService)
local MonetizationService = require(script.Parent.MonetizationService)
local RemoteService = require(script.Parent.RemoteService)
local WorldService = require(script.Parent.WorldService)

local PlayerService = {}

local pushQueued: { [Player]: boolean } = {}

function PlayerService.snapshot(player: Player): Types.ClientState?
	local profile = DataService.get(player)
	if not profile then
		return nil
	end
	local passes = MonetizationService.passes(player)
	return {
		profile = profile,
		bagCapacity = ProfileOps.bagCapacity(passes),
		passes = passes,
		xpToNext = Economy.xpToNext(profile.xp),
	}
end

local function push(player: Player)
	pushQueued[player] = nil
	local state = PlayerService.snapshot(player)
	if state and player.Parent then
		RemoteService.fire("StateChanged", player, state)
		local stats = player:FindFirstChild("leaderstats")
		if stats then
			(stats :: any).Coins.Value = state.profile.coins;
			(stats :: any).Level.Value = state.profile.level
		end
	end
end

-- Coalesces many changes in one frame into one snapshot.
local function queuePush(player: Player)
	if pushQueued[player] then
		return
	end
	pushQueued[player] = true
	task.defer(push, player)
end

local function makeLeaderstats(player: Player)
	local stats = Instance.new("Folder")
	stats.Name = "leaderstats"
	local coins = Instance.new("IntValue")
	coins.Name = "Coins"
	coins.Parent = stats
	local level = Instance.new("IntValue")
	level.Name = "Level"
	level.Parent = stats
	stats.Parent = player
end

local function cosmeticColor(profile: Types.Profile, kind: string, fallback: Color3): Color3
	local id = profile.equippedCosmetics[kind]
	local def = id and Data.Cosmetics[id]
	if def then
		return Color3.fromRGB(def.color[1], def.color[2], def.color[3])
	end
	return fallback
end

-- The rod is a backpack Tool (slot 1) so players can put it away. Casting
-- needs it equipped. Rebuilt when the rod or rod skin changes; keeps whether
-- it was equipped. The model is built from parts (Shared/Visual/RodModel).
function PlayerService.refreshRod(player: Player, equip: boolean?)
	local character = player.Character
	local profile = DataService.get(player)
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local backpack = player:FindFirstChildOfClass("Backpack")
	if not character or not profile or not humanoid or not backpack then
		return
	end
	local wasEquipped = equip == true
	local containers: { Instance } = { character, backpack }
	for _, container in containers do
		local old = container:FindFirstChild(Config.ROD_TOOL_NAME)
		if old and old:IsA("Tool") then
			if container == character then
				wasEquipped = true
			end
			old:SetAttribute("Replaced", true)
			old:Destroy()
		end
	end

	local rodDef = Data.Rods[profile.equippedRod] or Data.RodList[1]
	local tool = Instance.new("Tool")
	tool.Name = Config.ROD_TOOL_NAME
	tool.CanBeDropped = false
	tool.RequiresHandle = true
	tool.ToolTip = rodDef.name
	tool.Grip = RodModel.grip(Config.ROD_REST_PITCH)
	local skinId = profile.equippedCosmetics.RodSkin
	local skin = if skinId and Data.Cosmetics[skinId]
		then cosmeticColor(profile, "RodSkin", Color3.new())
		else nil
	local built = RodModel.build(rodDef, skin)
	RodModel.weld(built, tool)
	local unequipped = tool.Unequipped:Connect(function()
		if not tool:GetAttribute("Replaced") and tool:IsDescendantOf(game) then
			FishingService.cancel(player) -- putting the rod away reels in
		end
	end)
	-- Old characters may be unparented rather than destroyed; don't keep
	-- `player` alive through this closure.
	tool.AncestryChanged:Connect(function()
		if not tool:IsDescendantOf(game) then
			unequipped:Disconnect()
		end
	end)
	tool.Parent = backpack
	if wasEquipped then
		humanoid:EquipTool(tool)
	end
end

local function onCharacterAdded(player: Player, character: Model)
	local profile = DataService.get(player)
	if profile then
		local spawnCf = WorldService.spawnFor(profile.currentZone)
		if spawnCf then
			local root = character:WaitForChild("HumanoidRootPart", 5) :: BasePart?
			if root then
				task.defer(function()
					character:PivotTo(spawnCf)
				end)
			end
		end
	end
	character:WaitForChild("Humanoid", 5)
	task.defer(PlayerService.refreshRod, player, true) -- start holding the rod
end

local function worldInfo()
	local c = EnvironmentService.current()
	return {
		timeOfDay = c.timeOfDay,
		weather = c.weather.id,
		hours = c.hours,
		events = EventService.info(),
		serverTime = os.time(),
	}
end

function PlayerService.init() end

function PlayerService.start()
	DataService.ProfileChanged:Connect(queuePush)

	local function setupPlayer(player: Player)
		makeLeaderstats(player)
		player.CharacterAdded:Connect(function(character)
			onCharacterAdded(player, character)
		end)
	end
	Players.PlayerAdded:Connect(setupPlayer)
	for _, player in Players:GetPlayers() do
		setupPlayer(player)
	end
	print(`[CozyFishing] build {Config.BUILD}`)
	DataService.ProfileLoaded:Connect(function(player)
		-- The character can spawn before the profile loads; give the rod now
		-- unless onCharacterAdded already did.
		task.defer(function()
			local character = player.Character
			local backpack = player:FindFirstChildOfClass("Backpack")
			local has = (character and character:FindFirstChild(Config.ROD_TOOL_NAME))
				or (backpack and backpack:FindFirstChild(Config.ROD_TOOL_NAME))
			if not has then
				PlayerService.refreshRod(player, true)
			end
		end)
		RemoteService.fire("WorldInfo", player, worldInfo())
		local character = player.Character
		if character then
			task.spawn(onCharacterAdded, player, character)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		pushQueued[player] = nil
	end)

	RemoteService.bind("Travel", function(player, zoneId)
		local profile = DataService.get(player)
		if not profile or not Validate.id(zoneId) then
			return { ok = false, err = "BadRequest" }
		end
		local result = ProfileOps.travel(profile, Data, zoneId :: string)
		if result.ok then
			FishingService.cancel(player) -- don't leave a bobber in the old zone
			local spawnCf = WorldService.spawnFor(zoneId :: string)
			if spawnCf and player.Character then
				player.Character:PivotTo(spawnCf)
			end
			DataService.changed(player)
		end
		return result
	end)

	RemoteService.bind("UnlockZone", function(player, zoneId)
		local profile = DataService.get(player)
		if not profile or not Validate.id(zoneId) then
			return { ok = false, err = "BadRequest" }
		end
		local result = ProfileOps.unlockZone(profile, Data, zoneId :: string)
		if result.ok then
			DataService.changed(player)
		end
		return result
	end)

	-- Locked zones: the gate is solid on the server, but character physics run
	-- on the client, so also move anyone found inside a zone they have not
	-- unlocked back to a zone they own.
	task.spawn(function()
		while true do
			task.wait(1)
			for _, player in Players:GetPlayers() do
				local profile = DataService.get(player)
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart")
				local humanoid = character and character:FindFirstChildOfClass("Humanoid")
				local alive = humanoid ~= nil and humanoid.Health > 0
				if profile and character and alive and root and root:IsA("BasePart") then
					local zoneId = WorldService.zoneAtPosition(root.Position)
					if zoneId and not profile.zones[zoneId] then
						local home = if profile.zones[profile.currentZone]
							then profile.currentZone
							else Config.STARTING_ZONE
						local spawnCf = WorldService.spawnFor(home)
							or WorldService.spawnFor(Config.STARTING_ZONE)
						if spawnCf then
							FishingService.cancel(player)
							character:PivotTo(spawnCf)
							local zone = Data.Zones[zoneId]
							RemoteService.fire(
								"Notify",
								player,
								`{if zone then zone.name else "That area"} is locked. Unlock it at the gate.`
							)
						end
					end
				end
			end
		end
	end)

	-- Broadcast time/weather/events every few seconds.
	while true do
		task.wait(5)
		RemoteService.fireAll("WorldInfo", worldInfo())
	end
end

return PlayerService
