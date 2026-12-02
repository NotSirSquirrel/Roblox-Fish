--!strict
-- Rods: luck and control (wider mini-game zone) scale up; maxWeight gates
-- how heavy a fish can be before the line snaps.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.RodDef } = {
	{
		id = "WillowRod",
		name = "Willow Rod",
		order = 1,
		price = 0,
		levelRequired = 1,
		luck = 0,
		control = 0,
		biteSpeed = 1,
		maxWeight = 15,
	},
	{
		id = "FiberglassRod",
		name = "Fiberglass Rod",
		order = 2,
		price = 750,
		levelRequired = 5,
		luck = 0.15,
		control = 0.15,
		biteSpeed = 0.9,
		maxWeight = 45,
	},
	{
		id = "CarbonProRod",
		name = "Carbon Pro Rod",
		order = 3,
		price = 4000,
		levelRequired = 12,
		luck = 0.35,
		control = 0.3,
		biteSpeed = 0.8,
		maxWeight = 160,
	},
}

return rows
