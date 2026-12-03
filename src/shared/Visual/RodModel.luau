--!strict
-- Placeholder rod model built from parts, driven by RodDef.look. Used by the
-- server (the hotbar Tool) and the client (3D previews in the Gear screen).
-- Phase 3/4 swaps this for a real mesh.
--
-- Layout, in the Handle's space: the cork grip (the Handle) is at the origin;
-- the blank runs forward along -Z for `look.length` studs; the reel hangs
-- under the grip; guide rings sit under the blank; "Tip" is an Attachment on
-- the Handle at the far end (the fishing line starts there).
local Types = require(script.Parent.Parent.Types)

local RodModel = {}

export type Built = {
	handle: BasePart,
	parts: { BasePart },
	tip: Attachment,
	length: number,
}

local GRIP_LENGTH = 1.6

local function rgb(c: { number }): Color3
	return Color3.fromRGB(c[1], c[2], c[3])
end

local function newPart(
	name: string,
	size: Vector3,
	cf: CFrame,
	color: Color3,
	material: Enum.Material,
	shape: Enum.PartType?
): Part
	local p = Instance.new("Part")
	p.Name = name
	if shape then
		p.Shape = shape -- before Size, or Size gets clamped
	end
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = material
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Massless = true
	p.CastShadow = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	return p
end

-- A cylinder lying along Z between z0 and z1 (Roblox cylinders run along X).
local function rodSegment(
	name: string,
	z0: number,
	z1: number,
	thick: number,
	color: Color3,
	mat: Enum.Material
): Part
	local len = math.abs(z1 - z0)
	return newPart(
		name,
		Vector3.new(len, thick, thick),
		CFrame.new(0, 0, (z0 + z1) / 2) * CFrame.Angles(0, math.rad(90), 0),
		color,
		mat,
		Enum.PartType.Cylinder
	)
end

-- Builds the rod with its Handle at `origin` (default: world origin). The
-- returned parts are unparented and unanchored; parent them and either weld
-- them (`RodModel.weld`) or anchor them.
function RodModel.build(def: Types.RodDef, skin: Color3?, origin: CFrame?): Built
	local look = def.look
	local base = origin or CFrame.identity
	local blankColor = skin or rgb(look.color)
	local accent = rgb(look.accent)
	local length = look.length
	local parts: { BasePart } = {}

	local handle = newPart(
		"Handle",
		Vector3.new(0.34, 0.34, GRIP_LENGTH),
		CFrame.identity,
		Color3.fromRGB(196, 160, 120),
		Enum.Material.Wood
	)

	local function add(p: BasePart)
		table.insert(parts, p)
	end

	-- Butt cap and winding check in the accent colour.
	add(
		newPart(
			"ButtCap",
			Vector3.new(0.4, 0.4, 0.25),
			CFrame.new(0, 0, GRIP_LENGTH / 2 + 0.12),
			accent,
			Enum.Material.SmoothPlastic
		)
	)
	add(
		rodSegment(
			"Collar",
			-GRIP_LENGTH / 2,
			-GRIP_LENGTH / 2 - 0.2,
			0.3,
			accent,
			Enum.Material.Metal
		)
	)

	-- Blank: three tapering segments.
	local start = -GRIP_LENGTH / 2 - 0.2
	local blankLen = length - GRIP_LENGTH
	local marks = { 0, 0.4, 0.75, 1 }
	local thick = { 0.22, 0.16, 0.1 }
	local mat = if look.glow then Enum.Material.Glass else Enum.Material.SmoothPlastic
	for i = 1, 3 do
		add(
			rodSegment(
				"Blank" .. i,
				start - blankLen * marks[i],
				start - blankLen * marks[i + 1],
				thick[i],
				blankColor,
				mat
			)
		)
	end

	-- Guide rings under the blank.
	for i, t in { 0.25, 0.55, 0.85 } do
		local size = 0.3 - i * 0.05
		add(
			newPart(
				"Guide" .. i,
				Vector3.new(0.06, size, size),
				CFrame.new(0, -0.18, start - blankLen * t),
				accent,
				Enum.Material.Metal
			)
		)
	end

	-- Reel under the grip, with a small crank.
	add(
		newPart(
			"Reel",
			Vector3.new(0.35, 0.7, 0.7),
			CFrame.new(0, -0.5, -0.3),
			accent,
			Enum.Material.Metal,
			Enum.PartType.Cylinder
		)
	)
	add(
		newPart(
			"ReelStem",
			Vector3.new(0.1, 0.3, 0.1),
			CFrame.new(0, -0.22, -0.3),
			accent,
			Enum.Material.Metal
		)
	)
	add(
		newPart(
			"Crank",
			Vector3.new(0.08, 0.08, 0.4),
			CFrame.new(0.25, -0.5, -0.3),
			Color3.fromRGB(40, 40, 40),
			Enum.Material.SmoothPlastic
		)
	)

	-- Tip: a glowing bead for "glow" rods.
	local tipZ = start - blankLen
	if look.glow then
		local bead = newPart(
			"TipBead",
			Vector3.new(0.3, 0.3, 0.3),
			CFrame.new(0, 0, tipZ),
			accent,
			Enum.Material.Neon,
			Enum.PartType.Ball
		)
		local light = Instance.new("PointLight")
		light.Range = 8
		light.Brightness = 1.2
		light.Color = accent
		light.Parent = bead
		add(bead)
	end

	local tip = Instance.new("Attachment")
	tip.Name = "Tip"
	tip.Position = Vector3.new(0, 0, tipZ)
	tip.Parent = handle

	-- Move everything from Handle space to `origin`.
	if base ~= CFrame.identity then
		handle.CFrame = base
		for _, p in parts do
			p.CFrame = base * p.CFrame
		end
	end

	return { handle = handle, parts = parts, tip = tip, length = length }
end

-- Tool.Grip for a rod pitched `degrees` up from level (0 = straight ahead).
function RodModel.grip(degrees: number): CFrame
	return CFrame.Angles(-math.rad(degrees), 0, 0)
end

-- Parents the parts and welds each to the Handle (for a Tool).
function RodModel.weld(built: Built, parent: Instance)
	built.handle.Parent = parent
	for _, p in built.parts do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = built.handle
		weld.Part1 = p
		weld.Parent = p
		p.Parent = parent
	end
end

-- Parents the parts anchored in place (for ViewportFrame previews).
function RodModel.anchor(built: Built, parent: Instance)
	built.handle.Anchored = true
	built.handle.Parent = parent
	for _, p in built.parts do
		p.Anchored = true
		p.Parent = parent
	end
end

return RodModel
