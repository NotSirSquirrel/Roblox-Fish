--!strict
-- Server-authoritative fishing. The client only says "cast here" and later
-- "these are my press times". The server:
--   * checks the cast target is water in an unlocked zone, near the player
--   * picks the bite delay and schedules the bite itself
--   * rolls the fish (zone, time, weather, events, capped luck) on bite
--   * sends only the mini-game parameters (never the fish) to the client
--   * replays the press times against the seed to decide the catch
--   * applies rewards through Shared.Logic.ProfileOps
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local FishRoll = require(Shared.Logic.FishRoll)
local FishingSession = require(Shared.Logic.FishingSession)
local Luck = require(Shared.Logic.Luck)
local MiniGame = require(Shared.Logic.MiniGame)
local ProfileOps = require(Shared.Logic.ProfileOps)
local Rng = require(Shared.Logic.Rng)
local Validate = require(Shared.Net.Validate)
local DataService = require(script.Parent.DataService)
local EnvironmentService = require(script.Parent.EnvironmentService)
local EventService = require(script.Parent.EventService)
local MonetizationService = require(script.Parent.MonetizationService)
local RemoteService = require(script.Parent.RemoteService)
local WorldService = require(script.Parent.WorldService)

local FishingService = {}

local CAST_RANGE = 70 -- studs from the character to the bobber
local MAX_PRESSES = 64

local sessions: { [Player]: FishingSession.Session } = {}
local tokens: { [Player]: number } = {} -- invalidates stale bite/timeout timers
local bobbers: { [Player]: Instance } = {}
-- Unseeded Random (entropy-seeded by Roblox) feeds every roll. Each roll gets
-- a fresh Rng, and the mini-game seed the client sees comes from a separate
-- generator, so client-visible values reveal nothing about upcoming rolls.
local rollRandom = Random.new()
local seedRandom = Random.new()

local function freshRng(): Rng.Rng
	return Rng.new(rollRandom:NextInteger(0, 2 ^ 32 - 1))
end

local function now(): number
	return os.clock()
end

local function sessionFor(player: Player): FishingSession.Session
	local s = sessions[player]
	if not s then
		s = FishingSession.new()
		sessions[player] = s
	end
	return s
end

local function clearBobber(player: Player)
	local b = bobbers[player]
	if b then
		b:Destroy()
		bobbers[player] = nil
	end
end

-- A ring that grows and fades where the bobber lands.
local function splash(at: Vector3, parent: Instance)
	local ring = Instance.new("Part")
	ring.Name = "Splash"
	ring.Shape = Enum.PartType.Cylinder
	ring.Size = Vector3.new(0.1, 1, 1)
	ring.CFrame = CFrame.new(at) * CFrame.Angles(0, 0, math.rad(90))
	ring.Anchored = true
	ring.CanCollide = false
	ring.CanQuery = false
	ring.CanTouch = false
	ring.CastShadow = false
	ring.Material = Enum.Material.Neon
	ring.Color = Color3.fromRGB(230, 245, 255)
	ring.Transparency = 0.3
	ring.Parent = parent
	local tween = TweenService:Create(
		ring,
		TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.new(0.1, 5, 5), Transparency = 1 }
	)
	tween.Completed:Once(function()
		ring:Destroy()
	end)
	tween:Play()
end

local function spawnBobber(player: Player, target: Vector3, zoneId: string)
	clearBobber(player)
	local profile = DataService.get(player)
	local character = player.Character
	local model = Instance.new("Model")
	model.Name = "Bobber_" .. player.UserId
	local bobber = Instance.new("Part")
	bobber.Name = "Bobber"
	bobber.Shape = Enum.PartType.Ball
	bobber.Size = Vector3.new(0.8, 0.8, 0.8)
	bobber.Anchored = true
	bobber.CanCollide = false
	bobber.CanQuery = false
	local zoneBounds = WorldService.bounds(zoneId)
	local surfaceY = if zoneBounds then zoneBounds.surfaceY else target.Y
	local landAt = Vector3.new(target.X, surfaceY + 0.2, target.Z)
	bobber.Position = landAt
	local cosmeticId = profile and profile.equippedCosmetics.Bobber
	local def = cosmeticId and Data.Cosmetics[cosmeticId]
	bobber.Color = if def
		then Color3.fromRGB(def.color[1], def.color[2], def.color[3])
		else Color3.fromRGB(230, 50, 50)
	bobber.Parent = model
	-- Fishing line from the rod tip to the bobber.
	local rod = character and character:FindFirstChild(Config.ROD_TOOL_NAME)
	local handle = rod and rod:FindFirstChild("Handle")
	local tipInst = handle and handle:FindFirstChild("Tip")
	local tip: Attachment? = if tipInst and tipInst:IsA("Attachment") then tipInst else nil
	if tip then
		local a1 = Instance.new("Attachment")
		a1.Parent = bobber
		local beam = Instance.new("Beam")
		beam.Attachment0 = tip
		beam.Attachment1 = a1
		beam.Width0 = 0.04
		beam.Width1 = 0.04
		beam.Color = ColorSequence.new(Color3.fromRGB(240, 240, 240))
		beam.FaceCamera = true
		beam.Parent = bobber
	end
	-- Fly from the rod tip to the water in an arc, then splash.
	local from = if tip
		then tip.WorldPosition
		else (if character then character:GetPivot().Position else landAt)
	bobber.Position = from
	bobber:SetAttribute("Rest", landAt)
	model.Parent = workspace
	bobbers[player] = model
	local distance = (landAt - from).Magnitude
	local flight = math.clamp(distance / 60, 0.25, 0.7)
	local arc = math.clamp(distance * 0.25, 2, 12)
	task.spawn(function()
		local t0 = os.clock()
		while bobber.Parent do
			local a = math.min((os.clock() - t0) / flight, 1)
			bobber.Position = from:Lerp(landAt, a) + Vector3.new(0, math.sin(a * math.pi) * arc, 0)
			if a >= 1 then
				break
			end
			RunService.Heartbeat:Wait()
		end
		if bobber.Parent then
			splash(landAt, model)
		end
	end)
end

-- Quick dips when a fish takes the bait.
local function dipBobber(player: Player)
	local model = bobbers[player]
	local bobber = model and model:FindFirstChild("Bobber")
	if not bobber or not bobber:IsA("BasePart") then
		return
	end
	local restAttr = bobber:GetAttribute("Rest")
	local rest = if typeof(restAttr) == "Vector3" then restAttr else bobber.Position
	task.spawn(function()
		for _ = 1, 3 do
			if not bobber.Parent then
				return
			end
			bobber.Position = rest - Vector3.new(0, 0.6, 0)
			task.wait(0.12)
			if not bobber.Parent then
				return
			end
			bobber.Position = rest
			task.wait(0.12)
		end
	end)
end

local function characterRoot(player: Player): BasePart?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if humanoid and humanoid.Health > 0 and root and root:IsA("BasePart") then
		return root
	end
	return nil
end

local function endFishing(player: Player)
	tokens[player] = (tokens[player] or 0) + 1
	clearBobber(player)
end

-- Turns a session outcome into rewards and the client payload.
local function resolve(player: Player, outcome: FishingSession.Outcome): { [string]: any }
	endFishing(player)
	local payload: { [string]: any } = {
		ok = true,
		caught = false,
		reason = outcome.reason,
	}
	local roll = outcome.roll
	local profile = DataService.get(player)
	if roll then
		payload.fishId = roll.fish.id
		payload.rarity = roll.rarity.id
		payload.variant = roll.variant.id
		payload.weight = roll.weight
	end
	if outcome.caught and roll and profile then
		local capacity = ProfileOps.bagCapacity(MonetizationService.passes(player))
		local res, info = ProfileOps.addCatch(
			profile,
			Data,
			roll.fish.id,
			roll.variant.id,
			roll.weight,
			capacity,
			os.time()
		)
		if res.ok and info then
			EventService.onCatch(player, profile, roll.fish)
			payload.caught = true
			payload.uid = info.fish.uid
			payload.price = ProfileOps.priceOf(Data, info.fish)
			payload.xp = info.xp
			payload.newSpecies = info.record.newSpecies
			payload.newVariant = info.record.newVariant
			payload.newRecord = info.record.newRecord
			payload.levelsGained = info.levelsGained
		else
			payload.reason = res.err or "BagFull"
		end
	end
	if profile then
		DataService.changed(player)
	end
	RemoteService.fire("FishingEnded", player, payload)
	return payload
end

local function rodFor(player: Player)
	local profile = DataService.get(player)
	return profile and Data.Rods[profile.equippedRod] or Data.RodList[1]
end

local function doBiteUnsafe(player: Player, token: number)
	if tokens[player] ~= token or not player.Parent then
		return
	end
	local s = sessions[player]
	local profile = DataService.get(player)
	if not s or s.state ~= "Waiting" or not profile or not s.zoneId then
		return
	end
	local zone = Data.Zones[s.zoneId]
	local conditions = EnvironmentService.current()
	local activeEvents = EventService.activeEvents()
	local activeIds, eventVariants = {}, {}
	for _, event in activeEvents do
		activeIds[event.id] = true
		for _, v in event.variants do
			eventVariants[v] = true
		end
	end
	-- Roll with the equipped bait; it is only consumed once the bite succeeds.
	local bait = ProfileOps.equippedBaitDef(profile, Data)
	local rod = rodFor(player)
	local rng = freshRng()
	local luck = Luck.compute({
		rod = rod,
		bait = bait,
		zone = zone,
		weather = conditions.weather,
		events = activeEvents,
		boosts = profile.boosts,
		now = os.time(),
	})
	local roll = FishRoll.roll({
		zoneId = s.zoneId,
		timeOfDay = conditions.timeOfDay,
		weather = conditions.weather.id,
		activeEvents = activeIds,
		eventVariants = eventVariants,
		luck = luck.total,
		bait = bait,
		fish = Data.FishList,
		rarities = Data.Rarities,
		variants = Data.VariantList,
	}, rng)
	if not roll then
		FishingSession.cancel(s)
		endFishing(player)
		RemoteService.fire("FishingEnded", player, { ok = true, caught = false, reason = "NoBite" })
		return
	end
	local params =
		MiniGame.params(roll.rarity.difficulty, rod.control, seedRandom:NextInteger(1, 2 ^ 31 - 1))
	local result = FishingSession.bite(s, now(), roll, params)
	if not result.ok then
		error(`bite rejected: {result.err}`)
	end
	if bait then
		ProfileOps.consumeBait(profile, Data)
		DataService.changed(player) -- bait count changed
	end
	RemoteService.fire("Bite", player, params)
	dipBobber(player)

	-- Server-side timeout: if the client never answers, the fish escapes.
	task.delay(params.duration + Config.REEL_TIMEOUT_GRACE + 0.5, function()
		if
			tokens[player] == token
			and (s.state :: string) == "Reeling"
			and FishingSession.isExpired(s, now())
		then
			resolve(player, FishingSession.submit(s, now(), {}, rod.maxWeight))
		end
	end)
end

-- Runs the bite; on any error the session is cancelled and the client told,
-- so a player can never be stuck "waiting" forever.
local function doBite(player: Player, token: number)
	local ok, err = pcall(doBiteUnsafe :: any, player, token)
	if not ok then
		warn(`[FishingService] bite failed for {player.UserId}: {err}`)
		local s = sessions[player]
		if s then
			FishingSession.reset(s)
		end
		endFishing(player)
		if player.Parent then
			RemoteService.fire(
				"FishingEnded",
				player,
				{ ok = true, caught = false, reason = "Error" }
			)
		end
	end
end

local function onCast(player: Player, target: unknown): { [string]: any }
	local profile = DataService.get(player)
	if not profile then
		return { ok = false, err = "NotLoaded" }
	end
	if typeof(target) ~= "Vector3" then
		return { ok = false, err = "BadRequest" }
	end
	local point = target :: Vector3
	if not (Validate.number(point.X) and Validate.number(point.Y) and Validate.number(point.Z)) then
		return { ok = false, err = "BadRequest" }
	end
	local root = characterRoot(player)
	if not root then
		return { ok = false, err = "NoCharacter" }
	end
	local rodTool = (root.Parent :: Instance):FindFirstChild(Config.ROD_TOOL_NAME)
	if not (rodTool and rodTool:IsA("Tool")) then
		return { ok = false, err = "NoRod" }
	end
	local flat = Vector3.new(point.X - root.Position.X, 0, point.Z - root.Position.Z)
	if flat.Magnitude > CAST_RANGE then
		return { ok = false, err = "TooFar" }
	end
	local zoneId = WorldService.zoneAtWater(point)
	if not zoneId then
		return { ok = false, err = "NotWater" }
	end
	if not profile.zones[zoneId] then
		return { ok = false, err = "ZoneLocked" }
	end
	local capacity = ProfileOps.bagCapacity(MonetizationService.passes(player))
	if #profile.bag >= capacity then
		return { ok = false, err = "BagFull" }
	end
	local s = sessionFor(player)
	local rod = rodFor(player)
	local delay =
		FishingSession.biteDelay(rod, ProfileOps.equippedBaitDef(profile, Data), freshRng())
	local result = FishingSession.cast(s, now(), delay, zoneId)
	if not result.ok then
		return result
	end
	if profile.currentZone ~= zoneId then
		profile.currentZone = zoneId -- respawn here next time
	end
	local token = (tokens[player] or 0) + 1
	tokens[player] = token
	task.delay(delay, doBite, player, token)
	-- Cosmetic only: a failure here must not leave the session stuck.
	local okBobber, bobberErr = pcall(spawnBobber :: any, player, point, zoneId)
	if not okBobber then
		warn(`[FishingService] bobber for {player.UserId} failed: {bobberErr}`)
	end
	return { ok = true }
end

local function isPressTime(v: unknown): boolean
	return Validate.number(v, 0, 120)
end

local function onSubmit(player: Player, presses: unknown): { [string]: any }
	local s = sessions[player]
	if not s or s.state ~= "Reeling" then
		return { ok = false, err = "NotReeling" }
	end
	if not Validate.array(presses, MAX_PRESSES, isPressTime) then
		return resolve(player, FishingSession.submit(s, now(), { -1 }, rodFor(player).maxWeight))
	end
	return resolve(
		player,
		FishingSession.submit(s, now(), presses :: { number }, rodFor(player).maxWeight)
	)
end

local function onAuto(player: Player): { [string]: any }
	if not MonetizationService.ownsPass(player, "AutoReel") then
		return { ok = false, err = "NoPass" }
	end
	local s = sessions[player]
	if not s then
		return { ok = false, err = "NotReeling" }
	end
	local outcome = FishingSession.auto(s, now(), freshRng(), rodFor(player).maxWeight)
	if not outcome.ok then
		return { ok = false, err = outcome.err }
	end
	return resolve(player, outcome)
end

-- True while a cast is out or a fish is on the line. Gear changes wait until
-- the player is idle so the rod and bait stay fixed for the whole catch.
function FishingService.isBusy(player: Player): boolean
	local s = sessions[player]
	return s ~= nil and s.state ~= "Idle"
end

-- Ends any fishing in progress (used by travel). Safe to call when idle.
function FishingService.cancel(player: Player)
	local s = sessions[player]
	if s and s.state ~= "Idle" then
		FishingSession.cancel(s)
		endFishing(player)
		RemoteService.fire(
			"FishingEnded",
			player,
			{ ok = true, caught = false, reason = "Cancelled" }
		)
	end
end

local function onCancel(player: Player): { [string]: any }
	local s = sessions[player]
	if not s then
		return { ok = false, err = "NotFishing" }
	end
	local result = FishingSession.cancel(s)
	endFishing(player)
	return result
end

function FishingService.init() end

function FishingService.start()
	RemoteService.bind("Cast", onCast)
	RemoteService.bind("SubmitReel", onSubmit)
	RemoteService.bind("AutoReel", onAuto)
	RemoteService.bind("CancelFishing", onCancel)

	Players.PlayerRemoving:Connect(function(player)
		endFishing(player)
		sessions[player] = nil
		tokens[player] = nil
	end)
end

return FishingService
