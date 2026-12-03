--!strict
-- Client entry point. Same two-phase bootstrap as the server.

local Controllers = script:WaitForChild("Controllers")

local ORDER = {
	"StateController",
	"UIController",
	"FishingController",
	"ZoneGateController",
	"HotbarController",
	"RodAnimator",
}

type Controller = { init: (() -> ())?, start: (() -> ())? }

local loaded: { Controller } = {}
for _, name in ORDER do
	local module = Controllers:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		table.insert(loaded, (require :: any)(module) :: Controller)
	else
		warn(`[Client] missing controller {name}`)
	end
end

for _, controller in loaded do
	if controller.init then
		controller.init()
	end
end

for _, controller in loaded do
	if controller.start then
		task.spawn(controller.start)
	end
end
