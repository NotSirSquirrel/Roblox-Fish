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
local Rng = require(Shared.Logic.Rng)
local Types = require(Shared.Types)

local WorldBuilder = {}

-- Heights are multiples of 4 (the terrain voxel size) so edges come out clean.
local GROUND_Y = 4 -- ground height above the water surface

export type ZoneBounds = {
	id: string,
	center: Vector3,
	halfX: number,
	halfZ: number,
	surfaceY: number,
	spawn: CFrame,
	dockEnd: Vector3,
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

local function buildTree(cf: CFrame, rng: Rng.Rng, parent: Instance)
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
			Color = Color3.fromRGB(70 + rng.int(0, 30), 140 + rng.int(0, 40), 70),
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
	local groundSize = Vector3.new(waterX + shore * 2 + 120, DEPTH + 2, waterZ + shore * 2 + 120)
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
	terrain:FillBlock(
		CFrame.new(origin + Vector3.new(0, CLEAR / 2, 0)),
		Vector3.new(waterX, CLEAR, waterZ),
		Enum.Material.Air
	)
	terrain:FillBlock(
		CFrame.new(origin - Vector3.new(0, 8, 0)),
		Vector3.new(waterX, 16, waterZ),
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
	part({
		Name = "WaterTint",
		Size = Vector3.new(waterX, 0.2, waterZ),
		CFrame = CFrame.new(origin + Vector3.new(0, 0.05, 0)),
		Color = rgb(w.waterColor),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.75,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
	}, folder)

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
	local outerX, outerZ = innerX + 50, innerZ + 50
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
				buildTree(cf, rng, props)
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
	}
end

return WorldBuilder
