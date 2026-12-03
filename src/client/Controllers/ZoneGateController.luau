--!strict
-- Zone gates (WorldBuilder.buildGate) are solid walls on the server. For the
-- zones this player has unlocked, turn them off locally: the player's own
-- character physics run on this client, so they can walk through, while the
-- server still moves anyone it finds inside a locked zone back out.
local CollectionService = game:GetService("CollectionService")

local StateController = require(script.Parent.StateController)

local ZoneGateController = {}

local TAG = "ZoneGate"

local function apply(gate: Instance)
	if not gate:IsA("BasePart") then
		return
	end
	local zoneId = gate:GetAttribute("ZoneId")
	local state = StateController.state
	local open = state ~= nil and type(zoneId) == "string" and state.profile.zones[zoneId] == true
	gate.CanCollide = not open
	gate.Transparency = if open then 1 else 0
	local model = gate.Parent
	local prompt = model and model:FindFirstChildWhichIsA("ProximityPrompt", true)
	if prompt then
		prompt.Enabled = not open
	end
end

local function applyAll()
	for _, gate in CollectionService:GetTagged(TAG) do
		apply(gate)
	end
end

function ZoneGateController.init() end

function ZoneGateController.start()
	CollectionService:GetInstanceAddedSignal(TAG):Connect(function(gate)
		apply(gate)
		-- With streaming, the gate's prompt can arrive after the wall.
		local model = gate.Parent
		if model then
			model.DescendantAdded:Connect(function(d)
				if d:IsA("ProximityPrompt") then
					apply(gate)
				end
			end)
		end
	end)
	StateController.Changed:Connect(applyAll)
	applyAll()
end

return ZoneGateController
