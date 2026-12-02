--!strict
-- Baits are consumed one per bite. Fishing with no bait is allowed but slower.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.BaitDef } = {
	{
		id = "Worm",
		name = "Worm",
		order = 1,
		price = 20,
		packSize = 10,
		levelRequired = 1,
		luck = 0.05,
		biteSpeed = 1,
	},
	{
		id = "Cricket",
		name = "Cricket",
		order = 2,
		price = 60,
		packSize = 10,
		levelRequired = 4,
		luck = 0.15,
		biteSpeed = 0.85,
		rarityBoost = { Uncommon = 1.2, Rare = 1.1 },
	},
	{
		id = "Glowgrub",
		name = "Glowgrub",
		order = 3,
		price = 200,
		packSize = 10,
		levelRequired = 10,
		luck = 0.3,
		biteSpeed = 0.75,
		rarityBoost = { Rare = 1.3, Epic = 1.3, Legendary = 1.2 },
	},
}

return rows
