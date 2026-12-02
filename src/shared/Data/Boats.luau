--!strict
-- Boats gate access to zones (ZoneDef.unlock.boat).
local Types = require(script.Parent.Parent.Types)

local rows: { Types.BoatDef } = {
	{ id = "Rowboat", name = "Rowboat", order = 1, price = 1500, levelRequired = 6, speed = 16 },
	{ id = "Skiff", name = "Skiff", order = 2, price = 6000, levelRequired = 14, speed = 24 },
}

return rows
