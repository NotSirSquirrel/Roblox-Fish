--!strict
-- Zones are built procedurally from `world` (see server WorldBuilder), so a
-- new zone needs only a row here plus fish that list its id.
-- Zones sit side by side along +X on one continuous island; a gate between
-- neighbours blocks the way until the zone is unlocked (coins + level, and a
-- boat for the far islands). Keep each origin far enough from its neighbour
-- that the ground rings (waterSize/2 + shoreWidth + Config.ZONE_RING) do not
-- overlap; origins must be multiples of 4 (the terrain voxel size) with y and
-- z at 0, and waterSize and shoreWidth multiples of 8. Schema checks all this.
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
			groundMaterial = "LeafyGrass",
			shoreMaterial = "Sand",
			waterColor = { 60, 140, 170 },
			propDensity = 0.6,
			trees = true,
		},
	},
	{
		id = "MossyMarsh",
		name = "Mossy Marsh",
		order = 2,
		description = "A warm, croaky bog full of odd little fish.",
		unlock = { level = 3, coins = 400 },
		luck = 0.05,
		world = {
			origin = { 352, 0, 0 },
			waterSize = { 144, 120 },
			shoreWidth = 40,
			groundMaterial = "LeafyGrass",
			shoreMaterial = "Mud",
			waterColor = { 70, 110, 70 },
			propDensity = 0.8,
			trees = true,
			leafColor = { 60, 100, 50 },
		},
	},
	{
		id = "MistyLake",
		name = "Misty Lake",
		order = 3,
		description = "A cold mountain lake wrapped in fog.",
		unlock = { level = 8, coins = 2500 },
		luck = 0.1,
		world = {
			origin = { 724, 0, 0 },
			waterSize = { 200, 160 },
			shoreWidth = 40,
			groundMaterial = "Snow",
			shoreMaterial = "Slate",
			waterColor = { 70, 110, 140 },
			propDensity = 0.4,
			trees = true,
			leafColor = { 60, 110, 90 },
		},
	},
	{
		id = "CoralLagoon",
		name = "Coral Lagoon",
		order = 4,
		description = "Bright water and brighter fish. Reached by rowboat.",
		unlock = { level = 14, coins = 8000, boat = "Rowboat" },
		luck = 0.2,
		world = {
			origin = { 1124, 0, 0 },
			waterSize = { 200, 160 },
			shoreWidth = 40,
			groundMaterial = "Sand",
			shoreMaterial = "Sand",
			waterColor = { 40, 190, 200 },
			propDensity = 0.5,
			trees = true,
			leafColor = { 90, 180, 70 },
		},
	},
	{
		id = "StarfallBay",
		name = "Starfall Bay",
		order = 5,
		description = "Where shooting stars land. Only a skiff gets you here.",
		unlock = { level = 20, coins = 20000, boat = "Skiff" },
		luck = 0.35,
		world = {
			origin = { 1516, 0, 0 },
			waterSize = { 184, 160 },
			shoreWidth = 40,
			groundMaterial = "LeafyGrass",
			shoreMaterial = "Pebble",
			waterColor = { 45, 55, 120 },
			propDensity = 0.7,
			trees = true,
			leafColor = { 150, 110, 200 },
		},
	},
}

return rows
