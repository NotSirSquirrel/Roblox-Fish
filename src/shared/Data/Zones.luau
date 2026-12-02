--!strict
-- Zones are built procedurally from `world` (see server WorldBuilder), so a
-- new zone needs only a row here plus fish that list its id.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.ZoneDef } = {
	{
		id = "WillowCove",
		name = "Willow Cove",
		order = 1,
		description = "A sleepy cove where every angler starts.",
		unlock = { level = 1, coins = 0 },
		luck = 0,
		world = {
			origin = { 0, 0, 0 },
			waterSize = { 160, 120 },
			shoreWidth = 40,
			groundMaterial = "Grass",
			shoreMaterial = "Sand",
			waterColor = { 60, 140, 170 },
			propDensity = 0.6,
			trees = true,
		},
	},
	{
		id = "MistyLake",
		name = "Misty Lake",
		order = 2,
		description = "A cold mountain lake. Only reachable by boat.",
		unlock = { level = 8, coins = 2500, boat = "Rowboat" },
		luck = 0.1,
		world = {
			origin = { 420, 0, 0 },
			waterSize = { 200, 160 },
			shoreWidth = 40,
			groundMaterial = "Snow",
			shoreMaterial = "Slate",
			waterColor = { 70, 110, 140 },
			propDensity = 0.4,
			trees = true,
		},
	},
}

return rows
