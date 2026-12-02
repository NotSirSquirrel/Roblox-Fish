--!strict
-- The only place game pass and developer product ids live. All ids are
-- placeholders (0) until the products are created on the Roblox website in
-- Phase 4. An id of 0 disables that purchase cleanly (prompt is not shown).
--
-- Balance rules (enforced in code, see Logic/Luck and Logic/ProfileOps):
--   * Purchases never unlock rods, boats or zones ahead of level requirements.
--   * Paid luck is capped by Config.MAX_PAID_LUCK and expires.
--   * Everything else is cosmetic or convenience.

export type PassDef = { id: number, name: string, description: string }
export type ProductDef = {
	id: number,
	name: string,
	description: string,
	grant: {
		coins: number?,
		cosmetics: { string }?,
		boost: { id: string, seconds: number }?,
	},
	oneTime: boolean, -- e.g. the starter pack can be bought once per player
}

local MonetizationConfig = {
	Passes = {
		AutoReel = {
			id = 0,
			name = "Auto Reel",
			description = "Reel fish automatically with a steady, average score.",
		},
		ExtraBag = {
			id = 0,
			name = "Bigger Bag",
			description = "+25 bag slots.",
		},
	} :: { [string]: PassDef },

	Products = {
		StarterPack = {
			id = 0,
			name = "Starter Pack",
			description = "500 coins, the Sunny bobber and 30 minutes of Lucky Charm.",
			grant = {
				coins = 500,
				cosmetics = { "BobberSunny" },
				boost = { id = "LuckyCharm", seconds = 30 * 60 },
			},
			oneTime = true,
		},
		LuckyCharm = {
			id = 0,
			name = "Lucky Charm (30 min)",
			description = "+15% luck for 30 minutes. Paid luck is capped.",
			grant = { boost = { id = "LuckyCharm", seconds = 30 * 60 } },
			oneTime = false,
		},
		CoinsSmall = {
			id = 0,
			name = "Pouch of Coins",
			description = "250 coins.",
			grant = { coins = 250 },
			oneTime = false,
		},
		RodSkinAurora = {
			id = 0,
			name = "Aurora Rod Skin",
			description = "A shimmering rod skin.",
			grant = { cosmetics = { "RodAurora" } },
			oneTime = true,
		},
		CatchEffectSparkle = {
			id = 0,
			name = "Sparkle Catch Effect",
			description = "Sparkles burst when you land a fish.",
			grant = { cosmetics = { "EffectSparkle" } },
			oneTime = true,
		},
	} :: { [string]: ProductDef },

	-- Timed boosts that purchases can grant. `paid = true` boosts count toward
	-- Config.MAX_PAID_LUCK.
	Boosts = {
		LuckyCharm = { luck = 0.15, paid = true },
	} :: { [string]: { luck: number, paid: boolean } },
}

function MonetizationConfig.productKeyById(productId: number): string?
	if productId == 0 then
		return nil
	end
	for key, def in MonetizationConfig.Products do
		if def.id == productId then
			return key
		end
	end
	return nil
end

function MonetizationConfig.passKeyById(passId: number): string?
	if passId == 0 then
		return nil
	end
	for key, def in MonetizationConfig.Passes do
		if def.id == passId then
			return key
		end
	end
	return nil
end

return MonetizationConfig
