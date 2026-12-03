--!strict
-- Studio-only self-test. Runs once when Play starts (Config.SELF_TEST_IN_STUDIO)
-- and prints a PASS/FAIL report to the Output window. It checks what the Lune
-- unit tests cannot: the generated world, the character, and the real server
-- fishing path. It never runs in a live server.
--
-- Side effects on the first player (Studio only): the character is moved to
-- the end of the dock and back, one cast is made and reeled in straight away
-- (a "Reeled in." popup appears), and the rod is put away and taken out again.
-- No coins, bait or fish are spent or granted.
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local DataService = require(script.Parent.Parent.Systems.DataService)
local FishingService = require(script.Parent.Parent.Systems.FishingService)
local RemoteService = require(script.Parent.Parent.Systems.RemoteService)
local WorldService = require(script.Parent.Parent.Systems.WorldService)
local WorldBuilder = require(script.Parent.Parent.Util.WorldBuilder)
local Types = require(Shared.Types)

local SelfTest = {}

local GROUND_Y = WorldBuilder.GROUND_Y
local PLAYER_WAIT = 30

local lines: { string } = {}
local passed, failed = 0, 0

local function check(name: string, ok: boolean, detail: string?)
	if ok then
		passed += 1
		table.insert(lines, "PASS  " .. name)
	else
		failed += 1
		table.insert(lines, "FAIL  " .. name .. (if detail then "  -- " .. detail else ""))
	end
end

local function section(name: string, fn: () -> ())
	table.insert(lines, "")
	table.insert(lines, "[" .. name .. "]")
	local ok, err = pcall(fn :: any)
	if not ok then
		check(name .. " (crashed)", false, tostring(err))
	end
end

local function fmt(v: Vector3): string
	return string.format("(%.1f, %.1f, %.1f)", v.X, v.Y, v.Z)
end

-- Material and occupancy of the 4x4x4 terrain voxel containing `pos`.
local function voxelAt(pos: Vector3): (Enum.Material, number)
	local min =
		Vector3.new(math.floor(pos.X / 4) * 4, math.floor(pos.Y / 4) * 4, math.floor(pos.Z / 4) * 4)
	local region = Region3.new(min, min + Vector3.new(4, 4, 4))
	local materials, occupancies = workspace.Terrain:ReadVoxels(region, 4)
	return materials[1][1][1], occupancies[1][1][1]
end

-- First solid thing straight below `pos` (ignores characters and water).
local function groundBelow(pos: Vector3, depth: number, extra: Instance?): RaycastResult?
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.IgnoreWater = true
	local ignore: { Instance } = {}
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(ignore, p.Character)
		end
	end
	if extra then
		table.insert(ignore, extra)
	end
	params.FilterDescendantsInstances = ignore
	return workspace:Raycast(pos, Vector3.new(0, -depth, 0), params)
end

local function hitName(hit: RaycastResult?): string
	if not hit then
		return "nothing"
	end
	return hit.Instance:GetFullName() .. " at y=" .. string.format("%.1f", hit.Position.Y)
end

local function checkZone(zone: Types.ZoneDef)
	local b = WorldService.bounds(zone.id)
	check("zone built", b ~= nil, "WorldBuilder failed; see warnings above")
	if not b then
		return
	end
	local w = zone.world
	local c = b.center

	local below, occBelow = voxelAt(c - Vector3.new(0, 2, 0))
	check(
		"lake has water under the surface",
		below == Enum.Material.Water,
		`found {below.Name} (occupancy {occBelow})`
	)
	local above, occAbove = voxelAt(c + Vector3.new(0, 2, 0))
	check(
		"nothing covering the lake",
		above == Enum.Material.Air or occAbove == 0,
		`found {above.Name} above the water`
	)
	local shoreMat = voxelAt(c + Vector3.new(0, -2, b.halfZ + w.shoreWidth / 4))
	check("shore is " .. w.shoreMaterial, shoreMat.Name == w.shoreMaterial, `found {shoreMat.Name}`)
	local groundMat = voxelAt(c + Vector3.new(b.halfX + w.shoreWidth / 2 + 20, GROUND_Y - 2, 0))
	check(
		"ground is " .. w.groundMaterial,
		groundMat.Name == w.groundMaterial,
		`found {groundMat.Name}`
	)

	check(
		"lake centre counts as this zone's water",
		WorldService.zoneAtWater(c) == zone.id,
		`zoneAtWater returned {WorldService.zoneAtWater(c)}`
	)

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged("FishingWater")
	local waterHit = workspace:Raycast(c + Vector3.new(0, 50, 0), Vector3.new(0, -100, 0), params)
	check(
		"cast ray hits the water",
		waterHit ~= nil and waterHit.Instance:GetAttribute("ZoneId") == zone.id,
		"no FishingWater hitbox found under the lake centre"
	)

	-- Dock: something solid at the far end, above the water.
	local deckHit = groundBelow(b.dockEnd + Vector3.new(0, 20, 2), 40)
	local deckOk = deckHit ~= nil
		and deckHit.Instance ~= workspace.Terrain
		and deckHit.Position.Y > b.surfaceY + 1
	check("dock reaches over the water", deckOk, "hit " .. hitName(deckHit))

	-- Spawn: standing room above the ground, not inside terrain.
	local spawnPos = b.spawn.Position
	local spawnHit = groundBelow(spawnPos + Vector3.new(0, 2, 0), 30)
	local gap = if spawnHit then spawnPos.Y - spawnHit.Position.Y else -1
	check(
		"spawn point is just above the ground",
		gap >= 1.5 and gap <= 6,
		`spawn {fmt(spawnPos)}, ground {hitName(spawnHit)}, gap {string.format("%.1f", gap)}`
	)
	local _, spawnOcc = voxelAt(spawnPos)
	check("spawn point is not inside terrain", spawnOcc < 0.5, `occupancy {spawnOcc}`)

	-- Stalls: a prompt that opens a screen, standing on the ground.
	local folder = workspace:FindFirstChild("World")
	local zoneFolder = folder and folder:FindFirstChild(zone.id)
	local prompts = 0
	if zoneFolder then
		for _, d in zoneFolder:GetDescendants() do
			if d:IsA("ProximityPrompt") then
				prompts += 1
				local anchor = d.Parent
				local label = d.ActionText
				check(
					`stall "{label}" opens a screen`,
					typeof(d:GetAttribute("OpenUI")) == "string",
					"missing OpenUI attribute"
				)
				if anchor and anchor:IsA("BasePart") then
					-- Ignore the stall's own parts so a floating stall fails.
					local stall = anchor:FindFirstAncestorOfClass("Model")
					local h = groundBelow(anchor.Position, 15, stall)
					local g = if h then anchor.Position.Y - h.Position.Y else -1
					check(
						`stall "{label}" stands on the ground`,
						g > 0 and g < 6,
						`gap {string.format("%.1f", g)} to {hitName(h)}`
					)
				end
			end
		end
	end
	check("zone has stalls", prompts >= 2, `found {prompts} prompts`)
end

local function waitForPlayer(): Player?
	local deadline = os.clock() + PLAYER_WAIT
	while os.clock() < deadline do
		for _, p in Players:GetPlayers() do
			if DataService.get(p) and p.Character then
				return p
			end
		end
		task.wait(0.5)
	end
	return nil
end

local function findRod(player: Player): Tool?
	local character = player.Character
	local backpack = player:FindFirstChildOfClass("Backpack")
	for _, container in { character :: Instance?, backpack :: Instance? } do
		local rod = container and container:FindFirstChild(Config.ROD_TOOL_NAME)
		if rod and rod:IsA("Tool") then
			return rod
		end
	end
	return nil
end

local function checkPlayer(player: Player)
	task.wait(3) -- let the character land and the rod arrive
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not humanoid or not root or not root:IsA("BasePart") then
		check("character loaded", false, "no Humanoid / HumanoidRootPart")
		return
	end
	check(
		"character is standing on something",
		humanoid.FloorMaterial ~= Enum.Material.Air,
		`root at {fmt(root.Position)}`
	)

	local rod = findRod(player)
	check("player has the fishing rod", rod ~= nil, "no Tool named " .. Config.ROD_TOOL_NAME)
	if rod then
		local handle = rod:FindFirstChild("Handle")
		check(
			"rod model is built (handle, tip, several parts)",
			handle ~= nil and handle:FindFirstChild("Tip") ~= nil and #rod:GetChildren() >= 8,
			`{#rod:GetChildren()} children`
		)
	end

	local bad = RemoteService.call("Cast", player, "not a position")
	check("server rejects a bad cast", bad.err == "BadRequest", `got {bad.err}`)
	local far = RemoteService.call("Cast", player, root.Position + Vector3.new(5000, 0, 0))
	check(
		"server rejects a cast far away",
		not far.ok and (far.err == "TooFar" or far.err == "NotWater" or far.err == "NoRod"),
		`got ok={far.ok} err={far.err}`
	)

	local profile = DataService.get(player)
	local b = profile and WorldService.bounds(profile.currentZone)
	if not rod or not b or FishingService.isBusy(player) then
		check("live cast test", false, "skipped: no rod, no zone, or already fishing")
		return
	end

	local home = root.CFrame
	-- The live part moves the character and casts; whatever happens, always
	-- reel in, give the rod back and return the character afterwards.
	local liveOk, liveErr = pcall(function()
		if rod.Parent ~= character then
			humanoid:EquipTool(rod)
			task.wait(0.3)
		end
		-- Stand near the end of the dock (deck top is 2 studs above dockEnd).
		character:PivotTo(CFrame.new(b.dockEnd + Vector3.new(0, 5, 4)))
		task.wait(0.5)
		local target = Vector3.new(b.dockEnd.X, b.surfaceY, b.dockEnd.Z - 12)
		local cast = RemoteService.call("Cast", player, target)
		check("cast from the dock is accepted", cast.ok == true, `got err={cast.err}`)
		if cast.ok then
			local bobber = workspace:FindFirstChild("Bobber_" .. player.UserId)
			check("bobber appears", bobber ~= nil)
			check(
				"fishing line connects rod and bobber",
				bobber ~= nil and bobber:FindFirstChildWhichIsA("Beam", true) ~= nil
			)
			FishingService.cancel(player)
			check("reeling in ends the cast", not FishingService.isBusy(player))
		end

		humanoid:UnequipTools()
		task.wait(0.3)
		local noRod = RemoteService.call("Cast", player, target)
		check("casting without the rod is refused", noRod.err == "NoRod", `got err={noRod.err}`)
	end)
	if not liveOk then
		check("live cast test (crashed)", false, tostring(liveErr))
	end
	FishingService.cancel(player)
	local again = findRod(player)
	if again and again.Parent ~= character then
		humanoid:EquipTool(again)
	end
	character:PivotTo(home)
end

-- Studio only: the report on screen too, so a screenshot is enough. It
-- closes itself after two minutes.
local function showOnScreen(player: Player, report: string, failedCount: number)
	local playerGui = player:FindFirstChildOfClass("PlayerGui")
	if not playerGui then
		return
	end
	local gui = Instance.new("ScreenGui")
	gui.Name = "SelfTestReport"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 100
	-- Scrolls (scrolling is handled by the client), summary first.
	local frame = Instance.new("ScrollingFrame")
	frame.AnchorPoint = Vector2.new(1, 0.5)
	frame.Position = UDim2.new(1, -10, 0.5, 0)
	frame.Size = UDim2.new(0, 460, 0.8, 0)
	frame.BackgroundColor3 = Color3.fromRGB(20, 24, 32)
	frame.BackgroundTransparency = 0.1
	frame.ScrollBarThickness = 8
	frame.CanvasSize = UDim2.new()
	frame.AutomaticCanvasSize = Enum.AutomaticSize.Y
	local panel = Instance.new("TextLabel")
	panel.BackgroundTransparency = 1
	panel.Size = UDim2.new(1, -12, 0, 0)
	panel.AutomaticSize = Enum.AutomaticSize.Y
	panel.Font = Enum.Font.Code
	panel.TextSize = 12
	panel.TextWrapped = true
	panel.TextXAlignment = Enum.TextXAlignment.Left
	panel.TextYAlignment = Enum.TextYAlignment.Top
	panel.TextColor3 = if failedCount > 0
		then Color3.fromRGB(255, 200, 120)
		else Color3.fromRGB(160, 255, 170)
	panel.Text = `{passed} passed, {failedCount} failed (scroll for details; closes in 2 minutes)\n\n`
		.. report
	local pad = Instance.new("UIPadding")
	pad.PaddingTop = UDim.new(0, 8)
	pad.PaddingLeft = UDim.new(0, 8)
	pad.PaddingBottom = UDim.new(0, 8)
	pad.Parent = panel
	panel.Parent = frame
	frame.Parent = gui
	gui.Parent = playerGui
	task.delay(120, function()
		gui:Destroy()
	end)
end

function SelfTest.run()
	task.wait(1) -- let systems finish starting
	table.insert(lines, `===== COZY FISHING SELF-TEST (Studio only), build {Config.BUILD} =====`)

	section("Data", function()
		check("data tables loaded", #Data.ZoneList > 0 and #Data.FishList > 0)
	end)
	for _, zone in Data.ZoneList do
		section("World: " .. zone.id, function()
			checkZone(zone)
		end)
	end
	section("Island and gates", function()
		local gates: { [string]: boolean } = {}
		for _, g in CollectionService:GetTagged("ZoneGate") do
			local id = g:GetAttribute("ZoneId")
			if type(id) == "string" then
				gates[id] = true
			end
		end
		for i, zone in Data.ZoneList do
			local b = WorldService.bounds(zone.id)
			if b then
				check(
					`{zone.id}: position lookup finds this zone`,
					WorldService.zoneAtPosition(b.spawn.Position) == zone.id,
					`got {WorldService.zoneAtPosition(b.spawn.Position)}`
				)
			end
			if i > 1 then
				check(`{zone.id}: has an unlock gate`, gates[zone.id] == true)
				local prev = WorldService.bounds(Data.ZoneList[i - 1].id)
				if prev and b then
					local seam = ((prev.center.X + prev.outerHalfX) + (b.center.X - b.outerHalfX))
						/ 2
					local probe = Vector3.new(seam, GROUND_Y - 2, b.center.Z + b.outerHalfZ - 10)
					local mat, occ = voxelAt(probe)
					check(
						`land joins {Data.ZoneList[i - 1].id} and {zone.id}`,
						occ > 0 and mat ~= Enum.Material.Water,
						`found {mat.Name} at {fmt(probe)}`
					)
				end
			end
		end
		check(
			"template Baseplate is gone",
			workspace:FindFirstChild("Baseplate") == nil,
			"a part named Baseplate is still in Workspace"
		)
	end)
	section("Terrain", function()
		local okRead, decoration = pcall(function()
			return (workspace.Terrain :: any).Decoration
		end)
		check(
			"tall grass decoration is off",
			okRead and decoration == false,
			"untick Workspace > Terrain > Decoration in Properties"
		)
	end)

	local player = waitForPlayer()
	section("Player and fishing", function()
		if not player then
			check("a player joined and loaded", false, `none within {PLAYER_WAIT}s`)
			return
		end
		checkPlayer(player)
	end)

	table.insert(lines, "")
	table.insert(lines, `===== {passed} passed, {failed} failed =====`)
	table.insert(lines, "Copy everything between the ===== lines and send it to Claude.")
	local report = table.concat(lines, "\n")
	if failed > 0 then
		warn(report)
	else
		print(report)
	end
	-- On screen only when something failed (all-pass stays in Output).
	if failed > 0 then
		for _, p in Players:GetPlayers() do
			showOnScreen(p, report, failed)
		end
	end
end

return SelfTest
