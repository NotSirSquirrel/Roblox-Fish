--!strict
-- Variants roll after the fish is chosen. "Normal" is the fallback and must
-- exist. Event-only variants roll only while an active event lists them.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.VariantDef } = {
	{
		id = "Normal",
		name = "Normal",
		chance = 0,
		priceMultiplier = 1,
		weightMultiplier = 1,
		eventOnly = false,
		order = 1,
	},
	{
		id = "Giant",
		name = "Giant",
		chance = 0.03,
		priceMultiplier = 1.5,
		weightMultiplier = 1.8,
		eventOnly = false,
		order = 2,
	},
	{
		id = "Shiny",
		name = "Shiny",
		chance = 0.01,
		priceMultiplier = 5,
		weightMultiplier = 1,
		eventOnly = false,
		order = 3,
	},
	{
		id = "Festive",
		name = "Festive",
		chance = 0.08,
		priceMultiplier = 2,
		weightMultiplier = 1,
		eventOnly = true,
		order = 4,
	},
}

return rows
