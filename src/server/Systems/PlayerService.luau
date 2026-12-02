--!strict
-- Per-player glue: pushes state snapshots to the owning client, leaderstats,
-- spawning at the current zone, travel and zone unlocks, and the rod/bobber
-- visuals on the character.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Economy = require(Shared.Logic.Economy)
local ProfileOps = require(Shared.Logic.ProfileOps)
local Types = require(Shared.Types)
local Validate = require(Shared.Net.Validate)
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

-- Simple rod welded to the right hand (replaced by a mesh in Phase 4).
function PlayerService.refreshRod(player: Player)
	local character = player.Character
	local profile = DataService.get(player)
	local hand = character
		and (character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm"))
	if not character or not profile or not hand or not hand:IsA("BasePart") then
		return
	end
	local old = character:FindFirstChild("FishingRod")
	if old then
		old:Destroy()
	end
	local rod = Instance.new("Part")
	rod.Name = "FishingRod"
	rod.Size = Vector3.new(0.25, 0.25, 7)
	rod.Material = Enum.Material.Wood
	rod.Color = cosmeticColor(profile, "RodSkin", Color3.fromRGB(140, 95, 60))
	rod.CanCollide = false
	rod.CanQuery = false
	rod.Massless = true
	rod.CFrame = hand.CFrame * CFrame.new(0, -0.6, -3) * CFrame.Angles(math.rad(-35), 0, 0)
	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, 0, -3.5)
	tip.Parent = rod
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = hand
	weld.Part1 = rod
	weld.Parent = rod
	rod.Parent = character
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
	task.defer(PlayerService.refreshRod, player)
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
	DataService.ProfileLoaded:Connect(function(player)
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

	-- Broadcast time/weather/events every few seconds.
	while true do
		task.wait(5)
		RemoteService.fireAll("WorldInfo", worldInfo())
	end
end

return PlayerService
