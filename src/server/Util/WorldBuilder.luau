--!strict
-- Builds a zone's placeholder world from its Data/Zones `world` block using
-- only Terrain and built-in parts, so the game is playable with no custom
-- models. Layout (top view), water surface at origin.Y:
--
--   ground ring (groundMaterial) with trees / rocks / lanterns
--     shore ring (shoreMaterial)
--       water (Terrain water + tinted surface plane)
--   dock running from the south shore into the water, shop stall beside it
--
-- Model swap (Phase 4): if ServerStorage.Assets contains a model named
-- "Dock", "Tree", "Rock", "Lantern" or "ShopStall", it is cloned instead of the
-- procedural version. Its PrimaryPart is placed where the placeholder would be.
local ServerStorage = game:GetService("ServerStorage")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Rng = require(Shared.Logic.Rng)
local Types = require(Shared.Types)

local WorldBuilder = {}

-- Heights are multiples of 4 (the terrain voxel size) so edges come out clean.
local GROUND_Y = 4 -- ground height above the water surface
WorldBuilder.GROUND_Y = GROUND_Y
WorldBuilder.RING = Config.ZONE_RING -- ground beyond the shore on every side

export type ZoneBounds = {
	id: string,
	center: Vector3,
	halfX: number,
	halfZ: number,
	surfaceY: number,
	spawn: CFrame,
	dockEnd: Vector3,
	-- Half extents of the whole zone: water, then a band of shoreWidth (the
	-- inner half is beach, the outer half is ground), then the ground ring.
	outerHalfX: number,
	outerHalfZ: number,
}

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function material(name: string, fallback: Enum.Material): Enum.Material
	local ok, value = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	return if ok and value then value else fallback
end

local function part(props: { [string]: any }, parent: Instance): BasePart
	local className = props.ClassName or "Part"
	local p = Instance.new(className) :: BasePart
	if props.Shape then
		(p :: any).Shape = props.Shape -- before Size, or Size gets clamped
	end
	p.Anchored = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	for k, v in props do
		if k ~= "ClassName" and k ~= "Shape" then
			(p :: any)[k] = v
		end
	end
	p.Parent = parent
	return p
end

-- Clones ServerStorage.Assets[name] if it exists (Phase 4 art), else nil.
local function assetModel(name: string): Model?
	local assets = ServerStorage:FindFirstChild("Assets")
	local template = assets and assets:FindFirstChild(name)
	if template and template:IsA("Model") and template.PrimaryPart then
		return template:Clone()
	end
	return nil
end

local function placeAsset(name: string, cf: CFrame, parent: Instance): boolean
	local model = assetModel(name)
	if not model then
		return false
	end
	model:PivotTo(cf)
	model.Parent = parent
	return true
end

local function buildTree(cf: CFrame, rng: Rng.Rng, parent: Instance, leaf: { number }?)
	if placeAsset("Tree", cf, parent) then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Tree"
	local height = rng.range(10, 18)
	part({
		Name = "Trunk",
		Shape = Enum.PartType.Cylinder,
		Size = Vector3.new(height, 1.6, 1.6),
		CFrame = cf * CFrame.new(0, height / 2, 0) * CFrame.Angles(0, 0, math.rad(90)),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(110, 80, 55),
	}, model)
	for i = 1, 3 do
		local size = rng.range(6, 9)
		part({
			Name = "Leaves",
			Shape = Enum.PartType.Ball,
			Size = Vector3.new(size, size, size),
			CFrame = cf * CFrame.new(
				rng.range(-2, 2),
				height + rng.range(-1, 2) + i * 0.5,
				rng.range(-2, 2)
			),
			Material = Enum.Material.Grass,
			Color = if leaf
				then Color3.fromRGB(
					math.clamp(leaf[1] + rng.int(-15, 15), 0, 255),
					math.clamp(leaf[2] + rng.int(-15, 15), 0, 255),
					math.clamp(leaf[3] + rng.int(-15, 15), 0, 255)
				)
				else Color3.fromRGB(70 + rng.int(0, 30), 140 + rng.int(0, 40), 70),
			CanCollide = false,
		}, model)
	end
	model.Parent = parent
end

local function buildRock(cf: CFrame, rng: Rng.Rng, parent: Instance)
	if placeAsset("Rock", cf, parent) then
		return
	end
	local s = rng.range(2, 5)
	part({
		Name = "Rock",
		Size = Vector3.new(s * rng.range(1, 1.6), s, s * rng.range(1, 1.4)),
		CFrame = cf
			* CFrame.new(0, s * 0.3, 0)
			* CFrame.Angles(rng.range(-0.3, 0.3), rng.range(0, 6.28), rng.range(-0.3, 0.3)),
		Material = Enum.Material.Slate,
		Color = Color3.fromRGB(120, 120, 125),
	}, parent)
end

local function buildLantern(cf: CFrame, parent: Instance)
	if placeAsset("Lantern", cf, parent) then
		return
	end
	local model = Instance.new("Model")
	model.Name = "Lantern"
	part({
		Name = "Post",
		Size = Vector3.new(0.5, 6, 0.5),
		CFrame = cf * CFrame.new(0, 3, 0),
		Material = Enum.Material.Wood,
		Color = Color3.fromRGB(80, 60, 45),
	}, model)
	local lamp = part({
		Name = "Lamp",
		Size = Vector3.new(1.2, 1.2, 1.2),
		CFrame = cf * CFrame.new(0, 6.4, 0),
		Material = Enum.Material.Neon,
		Color = Color3.fromRGB(255, 200, 120),
		CanCollide = false,
	}, model)
	local light = Instance.new("PointLight")
	light.Range = 16
	light.Brightness = 1.5
	light.Color = Color3.fromRGB(255, 200, 140)
	light.Parent = lamp
	model.Parent = parent
end

local function buildDock(start: Vector3, length: number, parent: Instance): Vector3
	local endPoint = start + Vector3.new(0, 0, -length)
	local cf = CFrame.new(start:Lerp(endPoint, 0.5) + Vector3.new(0, 1.5, 0))
	if placeAsset("Dock", cf, parent) then
		return endPoint
	end
	local model = Instance.new("Model")
	model.Name = "Dock"
	part({
		Name = "Deck",
		Size = Vector3.new(8, 1, length),
		CFrame = cf,
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(150, 110, 75),
	}, model)
	for z = 0, length, 6 do
		for _, x in { -3.5, 3.5 } do
			part({
				Name = "Post",
				Shape = Enum.PartType.Cylinder,
				Size = Vector3.new(8, 0.9, 0.9),
				CFrame = CFrame.new(start + Vector3.new(x, -2, -z))
					* CFrame.Angles(0, 0, math.rad(90)),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(100, 75, 50),
			}, model)
		end
	end
	model.Parent = parent
	return endPoint
end

local function buildStall(cf: CFrame, label: string, uiName: string, parent: Instance)
	local model = assetModel("ShopStall")
	if model then
		model:PivotTo(cf)
	else
		model = Instance.new("Model")
		assert(model, "stall model")
		model.Name = "Stall"
		part({
			Name = "Counter",
			Size = Vector3.new(8, 3, 3),
			CFrame = cf * CFrame.new(0, 1.5, 0),
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(170, 120, 80),
		}, model)
		part({
			Name = "Roof",
			Size = Vector3.new(10, 0.5, 5),
			CFrame = cf * CFrame.new(0, 7, 0.5),
			Material = Enum.Material.Fabric,
			Color = Color3.fromRGB(220, 90, 80),
		}, model)
		for _, x in { -4.5, 4.5 } do
			part({
				Name = "Pole",
				Size = Vector3.new(0.5, 7, 0.5),
				CFrame = cf * CFrame.new(x, 3.5, 2),
				Material = Enum.Material.Wood,
				Color = Color3.fromRGB(100, 75, 50),
			}, model)
		end
	end
	assert(model, "stall model")
	-- Sign + prompt. The client opens the matching screen (attribute OpenUI).
	local anchor = part({
		Name = "PromptAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = cf * CFrame.new(0, 3.5, -1.8),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, model)
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = label
	prompt.ObjectText = "Stall"
	prompt.MaxActivationDistance = 12
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("OpenUI", uiName)
	prompt.Parent = anchor

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(160, 40)
	billboard.StudsOffset = Vector3.new(0, 5, 0)
	billboard.AlwaysOnTop = false
	billboard.MaxDistance = 80
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = label
	text.Parent = billboard
	billboard.Parent = anchor
	model.Parent = parent
end

function WorldBuilder.build(zone: Types.ZoneDef, parent: Instance, isFirst: boolean): ZoneBounds
	local w = zone.world
	local rng = Rng.new(Rng.hash(zone.id))
	local origin = Vector3.new(w.origin[1], w.origin[2], w.origin[3])
	local waterX, waterZ = w.waterSize[1], w.waterSize[2]
	local shore = w.shoreWidth
	local terrain = workspace.Terrain

	local folder = Instance.new("Folder")
	folder.Name = zone.id
	folder.Parent = parent

	-- Ground slab (top at GROUND_Y), shore ring (top at SHORE_Y), water (top at
	-- origin.Y). FillBlock only overwrites the cells inside its block, so the
	-- space above the shore and the water is carved back to Air; otherwise the
	-- ground slab would cover the lake.
	local SHORE_Y = 0 -- sandy beach level with the water
	local DEPTH = 22
	local CLEAR = 40
	local ring = WorldBuilder.RING
	local groundSize =
		Vector3.new(waterX + shore * 2 + ring * 2, DEPTH + 2, waterZ + shore * 2 + ring * 2)
	terrain:FillBlock(
		CFrame.new(origin + Vector3.new(0, GROUND_Y - groundSize.Y / 2, 0)),
		groundSize,
		material(w.groundMaterial, Enum.Material.Grass)
	)
	local shoreSize = Vector3.new(waterX + shore, CLEAR, waterZ + shore)
	terrain:FillBlock(
		CFrame.new(origin + Vector3.new(0, SHORE_Y + CLEAR / 2, 0)),
		shoreSize,
		Enum.Material.Air
	)
	terrain:FillBlock(
		CFrame.new(origin + Vector3.new(0, SHORE_Y - DEPTH / 2, 0)),
		Vector3.new(shoreSize.X, DEPTH, shoreSize.Z),
		material(w.shoreMaterial, Enum.Material.Sand)
	)
	-- Empty the whole lake (bed to sky) before adding water: terrain water
	-- only fills empty space and leaves solid voxels (the sand) as they are.
	local LAKE_DEPTH = 16
	terrain:FillBlock(
		CFrame.new(origin + Vector3.new(0, (CLEAR - LAKE_DEPTH) / 2, 0)),
		Vector3.new(waterX, CLEAR + LAKE_DEPTH, waterZ),
		Enum.Material.Air
	)
	terrain:FillBlock(
		CFrame.new(origin - Vector3.new(0, LAKE_DEPTH / 2, 0)),
		Vector3.new(waterX, LAKE_DEPTH, waterZ),
		Enum.Material.Water
	)
	if isFirst then
		terrain.WaterColor = rgb(w.waterColor)
		terrain.WaterTransparency = 0.6
		terrain.WaterWaveSize = 0.08
		terrain.WaterWaveSpeed = 6
		-- Studio's animated tall grass hides the dock, stalls and feet.
		local ok = pcall(function()
			(terrain :: any).Decoration = false
		end)
		if not ok then
			warn("[WorldBuilder] Turn off Workspace > Terrain > Decoration to hide tall grass.")
		end
	end

	-- Tinted surface plane gives each zone its own water colour (Terrain water
	-- colour is global). Not collidable and not hit by raycasts.
	local tint = part({
		Name = "WaterTint",
		-- Just above the terrain water's waves (no flicker). A light tint over
		-- the terrain water; it becomes a solid-looking surface only if the
		-- terrain water is missing (see the check below).
		Size = Vector3.new(waterX - 2, 0.2, waterZ - 2),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.35, 0)),
		Color = rgb(w.waterColor),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.8,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, folder)

	-- If terrain water did not appear (something else in the place is in the
	-- way), make the tint plane look like water so the lake is still visible.
	local probe = origin - Vector3.new(0, 2, 0)
	local cell = Vector3.new(
		math.floor(probe.X / 4) * 4,
		math.floor(probe.Y / 4) * 4,
		math.floor(probe.Z / 4) * 4
	)
	local materials = terrain:ReadVoxels(Region3.new(cell, cell + Vector3.new(4, 4, 4)), 4)
	if materials[1][1][1] ~= Enum.Material.Water then
		warn(`[WorldBuilder] {zone.id}: terrain water missing; showing a plain water surface`)
		tint.Transparency = 0.3
		tint.Reflectance = 0.15
	end

	-- Invisible water hitbox so clients can aim casts at the water surface.
	local hitbox = part({
		Name = "WaterSurface",
		Size = Vector3.new(waterX, 1, waterZ),
		CFrame = CFrame.new(origin - Vector3.new(0, 0.5, 0)),
		Transparency = 1,
		CanCollide = false,
		CanTouch = false,
		CastShadow = false,
	}, folder)
	hitbox:SetAttribute("ZoneId", zone.id)
	hitbox:AddTag("FishingWater")

	-- Dock from the south shore into the water.
	local dockStart = origin + Vector3.new(0, GROUND_Y - 1.5, waterZ / 2 + shore / 2)
	local dockLength = shore / 2 + math.min(30, waterZ / 3)
	local dockEnd = buildDock(dockStart, dockLength, folder)

	-- Stalls beside the dock, on the shore.
	local onGround = Vector3.new(0, 1.5, 0)
	local stallBase = dockStart + onGround + Vector3.new(14, 0, 4)
	buildStall(CFrame.new(stallBase, stallBase + Vector3.new(0, 0, -1)), "Shop", "Shop", folder)
	local sellBase = dockStart + onGround + Vector3.new(-14, 0, 4)
	buildStall(CFrame.new(sellBase, sellBase + Vector3.new(0, 0, -1)), "Sell Fish", "Bag", folder)

	-- Spawn point at the foot of the dock.
	-- Root height: spawn pad top (GROUND_Y + 1) plus a standing character (3).
	local standY = origin.Y + GROUND_Y + 4
	local spawnCf = CFrame.new(
		Vector3.new(dockStart.X, standY, dockStart.Z + 10),
		Vector3.new(dockStart.X, standY, dockStart.Z)
	)
	if isFirst then
		local spawn = Instance.new("SpawnLocation")
		spawn.Name = "Spawn"
		spawn.Anchored = true
		spawn.Size = Vector3.new(6, 1, 6)
		spawn.CFrame = CFrame.new(dockStart + onGround + Vector3.new(0, 0.5, 10))
		spawn.Material = Enum.Material.WoodPlanks
		spawn.Color = Color3.fromRGB(150, 110, 75)
		spawn.Duration = 0
		spawn.Parent = folder
	end

	-- Props scattered on the ground ring (outside the shore).
	local props = Instance.new("Folder")
	props.Name = "Props"
	props.Parent = folder
	local innerX, innerZ = waterX / 2 + shore / 2 + 4, waterZ / 2 + shore / 2 + 4
	-- Stay well inside the zone's ring (the island's rock ridge is up to 20
	-- studs wide at the edges).
	local spread = shore / 2 + ring - 30
	local outerX, outerZ = innerX + spread, innerZ + spread
	local count = math.floor(60 * math.clamp(w.propDensity, 0, 1))
	local placed = 0
	local attempts = 0
	while placed < count and attempts < count * 10 do
		attempts += 1
		local x = rng.range(-outerX, outerX)
		local z = rng.range(-outerZ, outerZ)
		local nearDock = math.abs(x) < 24 and z > waterZ / 2 - 5
		if (math.abs(x) > innerX or math.abs(z) > innerZ) and not nearDock then
			local cf = CFrame.new(origin + Vector3.new(x, GROUND_Y, z))
			local roll = rng.float()
			if w.trees and roll < 0.55 then
				buildTree(cf, rng, props, w.leafColor)
			elseif roll < 0.85 then
				buildRock(cf, rng, props)
			else
				buildLantern(cf, props)
			end
			placed += 1
		end
	end

	-- Reeds along the water's edge.
	for _ = 1, math.floor(30 * w.propDensity) do
		local side = rng.int(1, 4)
		local x = if side <= 2
			then rng.range(-waterX / 2, waterX / 2)
			else (if side == 3 then -1 else 1) * waterX / 2
		local z = if side > 2
			then rng.range(-waterZ / 2, waterZ / 2)
			else (if side == 1 then -1 else 1) * waterZ / 2
		if not (math.abs(x) < 10 and z > 0) then
			part({
				Name = "Reed",
				Size = Vector3.new(0.3, rng.range(2, 4), 0.3),
				CFrame = CFrame.new(origin + Vector3.new(x, 1, z))
					* CFrame.Angles(rng.range(-0.2, 0.2), 0, rng.range(-0.2, 0.2)),
				Material = Enum.Material.Grass,
				Color = Color3.fromRGB(90, 140, 60),
				CanCollide = false,
			}, props)
		end
	end

	return {
		id = zone.id,
		center = origin,
		halfX = waterX / 2,
		halfZ = waterZ / 2,
		surfaceY = origin.Y,
		spawn = spawnCf,
		dockEnd = dockEnd,
		outerHalfX = waterX / 2 + shore + ring,
		outerHalfZ = waterZ / 2 + shore + ring,
	}
end

-- One continuous slab under every zone so neighbouring zones are joined by
-- land. Built BEFORE the zones, which then carve their own shores and lakes.
-- Invisible walls around the edge stop players walking off the island.
function WorldBuilder.buildLand(
	minX: number,
	maxX: number,
	halfZ: number,
	groundMaterial: string,
	parent: Instance
)
	local terrain = workspace.Terrain
	local depth = 24
	local centerX = (minX + maxX) / 2
	local sizeX = maxX - minX
	terrain:FillBlock(
		CFrame.new(centerX, GROUND_Y - depth / 2, 0),
		Vector3.new(sizeX, depth, halfZ * 2),
		material(groundMaterial, Enum.Material.LeafyGrass)
	)
	-- A stepped rock ridge just inside the edge, so the island reads as an
	-- enclosed valley (the invisible walls behind it do the real blocking).
	local rock = Enum.Material.Rock
	for _, step in { { 20, 8 }, { 13, 18 }, { 7, 30 } } do
		local width, height = step[1], step[2]
		local y = GROUND_Y - 2 + height / 2
		for _, side in { -1, 1 } do
			terrain:FillBlock(
				CFrame.new(centerX, y, side * (halfZ - width / 2)),
				Vector3.new(sizeX, height + 4, width),
				rock
			)
		end
		terrain:FillBlock(
			CFrame.new(minX + width / 2, y, 0),
			Vector3.new(width, height + 4, halfZ * 2),
			rock
		)
		terrain:FillBlock(
			CFrame.new(maxX - width / 2, y, 0),
			Vector3.new(width, height + 4, halfZ * 2),
			rock
		)
	end

	local border = Instance.new("Folder")
	border.Name = "Border"
	border.Parent = parent
	local h = 80
	local walls = {
		{ Vector3.new(centerX, GROUND_Y + h / 2, -halfZ - 1), Vector3.new(sizeX + 4, h, 2) },
		{ Vector3.new(centerX, GROUND_Y + h / 2, halfZ + 1), Vector3.new(sizeX + 4, h, 2) },
		{ Vector3.new(minX - 1, GROUND_Y + h / 2, 0), Vector3.new(2, h, halfZ * 2 + 4) },
		{ Vector3.new(maxX + 1, GROUND_Y + h / 2, 0), Vector3.new(2, h, halfZ * 2 + 4) },
	}
	for _, wall in walls do
		part({
			Name = "Wall",
			Size = wall[2],
			CFrame = CFrame.new(wall[1]),
			Transparency = 1,
			CanQuery = false,
			CastShadow = false,
		}, border)
	end
end

-- A glowing wall across the whole island at `x`, blocking the way into
-- `zone` until the player unlocks it. The server keeps it solid; each client
-- turns it off locally for zones that player owns (see client ZoneGates), and
-- the server also moves anyone found inside a locked zone back out.
function WorldBuilder.buildGate(x: number, halfZ: number, zone: Types.ZoneDef, parent: Instance)
	local model = Instance.new("Model")
	model.Name = "Gate_" .. zone.id
	local h = 40
	local wall = part({
		Name = "Barrier",
		Size = Vector3.new(1, h, halfZ * 2),
		CFrame = CFrame.new(x, GROUND_Y + h / 2, 0),
		Material = Enum.Material.ForceField,
		Color = Color3.fromRGB(255, 210, 120),
		CanQuery = false,
		CastShadow = false,
	}, model)
	wall:SetAttribute("ZoneId", zone.id)
	wall:AddTag("ZoneGate")

	-- Arch and sign on the approach side (the lower zone, -X).
	for _, z in { -7, 7 } do
		part({
			Name = "Pillar",
			Size = Vector3.new(2, 14, 2),
			CFrame = CFrame.new(x - 1.5, GROUND_Y + 7, z),
			Material = Enum.Material.WoodPlanks,
			Color = Color3.fromRGB(120, 85, 55),
		}, model)
	end
	part({
		Name = "Lintel",
		Size = Vector3.new(2.5, 2, 16),
		CFrame = CFrame.new(x - 1.5, GROUND_Y + 15, 0),
		Material = Enum.Material.WoodPlanks,
		Color = Color3.fromRGB(150, 105, 70),
	}, model)

	local anchor = part({
		Name = "PromptAnchor",
		Size = Vector3.new(1, 1, 1),
		CFrame = CFrame.new(x - 4, GROUND_Y + 3.5, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
	}, model)
	local needs = { `Level {zone.unlock.level}` }
	if zone.unlock.boat then
		table.insert(needs, "a boat")
	end
	if zone.unlock.coins > 0 then
		table.insert(needs, `{zone.unlock.coins} coins`)
	end
	local prompt = Instance.new("ProximityPrompt")
	prompt.ActionText = "Unlock"
	prompt.ObjectText = zone.name
	prompt.HoldDuration = 0.4
	prompt.MaxActivationDistance = 14
	prompt.RequiresLineOfSight = false
	prompt:SetAttribute("UnlockZone", zone.id)
	prompt.Parent = anchor

	local billboard = Instance.new("BillboardGui")
	billboard.Size = UDim2.fromOffset(260, 70)
	billboard.StudsOffset = Vector3.new(0, 13, 0)
	billboard.MaxDistance = 120
	local text = Instance.new("TextLabel")
	text.Size = UDim2.fromScale(1, 1)
	text.BackgroundTransparency = 1
	text.Font = Enum.Font.FredokaOne
	text.TextScaled = true
	text.TextColor3 = Color3.new(1, 1, 1)
	text.TextStrokeTransparency = 0.4
	text.Text = `{zone.name}\nNeeds {table.concat(needs, ", ")}`
	text.Parent = billboard
	billboard.Parent = anchor
	model.Parent = parent
end

return WorldBuilder
