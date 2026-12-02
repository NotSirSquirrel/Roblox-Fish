--!strict
-- Weather rolls on a shared clock (see Logic/Environment) so every server agrees.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.WeatherDef } = {
	{ id = "Clear", name = "Clear", weight = 50, luck = 0, fogEnd = 2000 },
	{ id = "Rain", name = "Rain", weight = 25, luck = 0.1, fogEnd = 600 },
	{ id = "Fog", name = "Fog", weight = 15, luck = 0.15, fogEnd = 150 },
	{ id = "Storm", name = "Storm", weight = 10, luck = 0.25, fogEnd = 350 },
}

return rows
