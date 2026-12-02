--!strict
-- Cosmetics are purely visual. Buy with coins (coinPrice) or Robux (productKey
-- -> MonetizationConfig.Products). Items with neither come from packs/events.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.CosmeticDef } = {
	{
		id = "RodClassic",
		name = "Classic Rod",
		kind = "RodSkin",
		coinPrice = 0,
		color = { 140, 95, 60 },
		description = "The trusty default.",
	},
	{
		id = "RodMaple",
		name = "Maple Rod",
		kind = "RodSkin",
		coinPrice = 1200,
		color = { 200, 90, 50 },
		description = "Warm autumn wood.",
	},
	{
		id = "RodAurora",
		name = "Aurora Rod",
		kind = "RodSkin",
		productKey = "RodSkinAurora",
		color = { 120, 255, 220 },
		description = "Shimmers like northern lights.",
	},
	{
		id = "BobberClassic",
		name = "Classic Bobber",
		kind = "Bobber",
		coinPrice = 0,
		color = { 230, 50, 50 },
		description = "Red and white.",
	},
	{
		id = "BobberDuck",
		name = "Duck Bobber",
		kind = "Bobber",
		coinPrice = 400,
		color = { 255, 220, 60 },
		description = "Quack.",
	},
	{
		id = "BobberSunny",
		name = "Sunny Bobber",
		kind = "Bobber",
		color = { 255, 170, 40 },
		description = "From the Starter Pack.",
	},
	{
		id = "BoatMint",
		name = "Mint Boat Paint",
		kind = "BoatSkin",
		coinPrice = 2000,
		color = { 150, 230, 190 },
		description = "Fresh mint paint.",
	},
	{
		id = "EffectSplash",
		name = "Big Splash",
		kind = "CatchEffect",
		coinPrice = 800,
		color = { 120, 200, 255 },
		description = "A bigger splash on every catch.",
	},
	{
		id = "EffectSparkle",
		name = "Sparkle Burst",
		kind = "CatchEffect",
		productKey = "CatchEffectSparkle",
		color = { 255, 240, 150 },
		description = "Sparkles on every catch.",
	},
}

return rows
