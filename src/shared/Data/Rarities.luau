--!strict
-- Rarity tiers. `weight` is the base roll chance; luck multiplies each tier's
-- weight by (1 + luck * luckScaling), so rare tiers gain the most from luck.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.RarityDef } = {
	{
		id = "Common",
		name = "Common",
		order = 1,
		weight = 600,
		luckScaling = 0,
		priceMultiplier = 1,
		xp = 10,
		color = { 200, 200, 200 },
		difficulty = 1,
	},
	{
		id = "Uncommon",
		name = "Uncommon",
		order = 2,
		weight = 250,
		luckScaling = 0.4,
		priceMultiplier = 1.6,
		xp = 18,
		color = { 110, 210, 110 },
		difficulty = 2,
	},
	{
		id = "Rare",
		name = "Rare",
		order = 3,
		weight = 100,
		luckScaling = 0.9,
		priceMultiplier = 3,
		xp = 32,
		color = { 80, 160, 255 },
		difficulty = 3,
	},
	{
		id = "Epic",
		name = "Epic",
		order = 4,
		weight = 35,
		luckScaling = 1.3,
		priceMultiplier = 6,
		xp = 65,
		color = { 180, 100, 255 },
		difficulty = 3,
	},
	{
		id = "Legendary",
		name = "Legendary",
		order = 5,
		weight = 10,
		luckScaling = 1.7,
		priceMultiplier = 14,
		xp = 140,
		color = { 255, 185, 50 },
		difficulty = 4,
	},
	{
		id = "Mythic",
		name = "Mythic",
		order = 6,
		weight = 2,
		luckScaling = 2.1,
		priceMultiplier = 35,
		xp = 350,
		color = { 255, 80, 140 },
		difficulty = 5,
	},
}

return rows
