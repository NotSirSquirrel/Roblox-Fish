--!strict
-- A 3D picture of a rod (the same part-built model the player holds) in a
-- ViewportFrame. Each screen keeps its own cache, because a ViewportFrame can
-- only sit in one place, and building ~12 parts on every refresh is wasteful.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local RodModel = require(Shared.Visual.RodModel)
local Types = require(Shared.Types)

local RodPreview = {}

export type Cache = {
	-- Puts the rod's picture into `parent` (built on first use).
	place: (rod: Types.RodDef, parent: Instance, props: { [string]: any }) -> ViewportFrame,
	-- Takes every picture out of the UI, e.g. before Ui.clear destroys a grid.
	detach: () -> (),
}

-- `diagonal`: tip pointing up-right (square slots) instead of lying flat.
function RodPreview.new(rod: Types.RodDef, diagonal: boolean?): ViewportFrame
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "RodPreview"
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	local model = Instance.new("Model")
	local tilt = if diagonal then 40 else 12
	local built = RodModel.build(
		rod,
		nil,
		CFrame.Angles(0, 0, math.rad(tilt)) * CFrame.Angles(0, math.rad(-90), 0)
	)
	RodModel.anchor(built, model)
	model.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local reach = built.length - 0.8
	local center =
		Vector3.new(math.cos(math.rad(tilt)) * reach / 2, math.sin(math.rad(tilt)) * reach / 2, 0)
	local distance = built.length * (if diagonal then 1.9 else 1.55)
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0, distance), center)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	return viewport
end

function RodPreview.cache(diagonal: boolean?): Cache
	local frames: { [string]: ViewportFrame } = {}
	local function place(rod: Types.RodDef, parent: Instance, props: { [string]: any })
		local viewport = frames[rod.id]
		if not viewport then
			viewport = RodPreview.new(rod, diagonal)
			frames[rod.id] = viewport
		end
		assert(viewport, "preview")
		for k, v in props do
			(viewport :: any)[k] = v
		end
		viewport.Parent = parent
		return viewport
	end
	local function detach()
		for _, viewport in frames do
			viewport.Parent = nil
		end
	end
	return { place = place, detach = detach }
end

return RodPreview
