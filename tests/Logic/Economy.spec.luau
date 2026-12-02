--!strict
local Data = require(Shared.Data)
local Economy = require(Shared.Logic.Economy)

describe("Economy.sellPrice", function()
	local fish = Data.Fish.StripedBass
	local rarity = Data.Rarities[fish.rarity]

	it("is at least 1 and scales with weight", function()
		local light = Economy.sellPrice(fish, rarity, Data.Variants.Normal, fish.minWeight)
		local heavy = Economy.sellPrice(fish, rarity, Data.Variants.Normal, fish.maxWeight)
		expect(light).toBeAtLeast(1)
		expect(heavy).toBeGreaterThan(light)
	end)

	it("variants multiply value", function()
		local w = (fish.minWeight + fish.maxWeight) / 2
		local normal = Economy.sellPrice(fish, rarity, Data.Variants.Normal, w)
		local shiny = Economy.sellPrice(fish, rarity, Data.Variants.Shiny, w)
		local giant = Economy.sellPrice(
			fish,
			rarity,
			Data.Variants.Giant,
			w * Data.Variants.Giant.weightMultiplier
		)
		expect(shiny).toBeGreaterThan(normal * 4)
		expect(giant).toBeGreaterThan(normal)
	end)

	it("rarer tiers are worth more on average", function()
		local avg: { [string]: { sum: number, n: number } } = {}
		for _, f in Data.FishList do
			local mid = (f.minWeight + f.maxWeight) / 2
			local p = Economy.sellPrice(f, Data.Rarities[f.rarity], Data.Variants.Normal, mid)
			local a = avg[f.rarity] or { sum = 0, n = 0 }
			a.sum += p
			a.n += 1
			avg[f.rarity] = a
		end
		local prev = 0
		for _, r in Data.RarityList do
			local a = avg[r.id]
			if a then
				local mean = a.sum / a.n
				expect(mean).toBeGreaterThan(prev)
				prev = mean
			end
		end
	end)
end)

describe("Economy levels", function()
	it("xpForLevel is strictly increasing", function()
		for lvl = 2, Economy.MAX_LEVEL do
			expect(Economy.xpForLevel(lvl)).toBeGreaterThan(Economy.xpForLevel(lvl - 1))
		end
	end)

	it("levelFromXp inverts xpForLevel", function()
		for lvl = 1, 50 do
			expect(Economy.levelFromXp(Economy.xpForLevel(lvl))).toBe(lvl)
			if lvl > 1 then
				expect(Economy.levelFromXp(Economy.xpForLevel(lvl) - 1)).toBe(lvl - 1)
			end
		end
	end)

	it("caps at MAX_LEVEL", function()
		expect(Economy.levelFromXp(1e12)).toBe(Economy.MAX_LEVEL)
		expect(Economy.xpToNext(1e12)).toBe(0)
	end)

	it("progression pacing: gear unlock levels are reachable", function()
		-- Rough pacing check: a level-5 rod should need fewer than ~60 average catches.
		local avgXp = Data.Rarities.Common.xp * 0.7 + Data.Rarities.Uncommon.xp * 0.3
		local catchesTo5 = Economy.xpForLevel(5) / avgXp
		expect(catchesTo5).toBeLessThan(60)
		expect(catchesTo5).toBeGreaterThan(10)
	end)

	it("new species and variants give bonus XP", function()
		local r = Data.Rarities.Rare
		local base = Economy.catchXp(r, Data.Variants.Normal, false)
		expect(Economy.catchXp(r, Data.Variants.Normal, true)).toBe(base * 2)
		expect(Economy.catchXp(r, Data.Variants.Shiny, false)).toBeGreaterThan(base)
	end)
end)

return nil
