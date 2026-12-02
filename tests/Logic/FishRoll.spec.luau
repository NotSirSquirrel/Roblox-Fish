--!strict
local Data = require(Shared.Data)
local FishRoll = require(Shared.Logic.FishRoll)
local Rng = require(Shared.Logic.Rng)

local function ctx(overrides: { [string]: any }?)
	local c: any = {
		zoneId = "WillowCove",
		timeOfDay = "Day",
		weather = "Clear",
		activeEvents = {},
		eventVariants = {},
		luck = 0,
		bait = nil,
		fish = Data.FishList,
		rarities = Data.Rarities,
		variants = Data.VariantList,
	}
	for k, v in overrides or {} do
		c[k] = v
	end
	return c
end

describe("FishRoll.available", function()
	it("filters by zone", function()
		for _, f in FishRoll.available(ctx({ zoneId = "MistyLake" })) do
			expect(table.find(f.zones, "MistyLake") ~= nil).toBe(true)
		end
	end)

	it("filters by time of day", function()
		local night = FishRoll.available(ctx({ timeOfDay = "Night" }))
		local ids = {}
		for _, f in night do
			ids[f.id] = true
		end
		expect(ids.PondSmelt).toBe(true)
		expect(ids.SunnyBluegill).toBe(nil)
	end)

	it("filters by weather", function()
		local ids = {}
		for _, f in FishRoll.available(ctx({ weather = "Storm" })) do
			ids[f.id] = true
		end
		expect(ids.ThunderGar).toBe(true)
		expect(ids.SilverShiner).toBe(nil)
	end)

	it("only includes event fish while the event is active", function()
		local function hasLunar(c)
			for _, f in FishRoll.available(c) do
				if f.id == "LunarKoi" then
					return true
				end
			end
			return false
		end
		expect(hasLunar(ctx())).toBe(false)
		expect(hasLunar(ctx({ activeEvents = { MoonlitFestival = true } }))).toBe(true)
	end)
end)

describe("FishRoll.rarityOdds", function()
	it("sums to 1", function()
		local total = 0
		for _, p in FishRoll.rarityOdds(ctx()) do
			total += p
		end
		expect(total).toBeNear(1, 1e-9)
	end)

	it("luck shifts odds toward rarer tiers and never touches Common weight", function()
		local base = FishRoll.rarityOdds(ctx({ timeOfDay = "Night" }))
		local lucky = FishRoll.rarityOdds(ctx({ timeOfDay = "Night", luck = 1 }))
		expect(lucky.Common).toBeLessThan(base.Common)
		expect(lucky.Mythic).toBeGreaterThan(base.Mythic)
		expect(lucky.Epic).toBeGreaterThan(base.Epic)
	end)

	it("bait rarity boosts apply", function()
		local base = FishRoll.rarityOdds(ctx())
		local boosted = FishRoll.rarityOdds(ctx({ bait = Data.Baits.Glowgrub, luck = 0 }))
		expect(boosted.Epic).toBeGreaterThan(base.Epic)
	end)
end)

describe("FishRoll.roll", function()
	it("is deterministic for a seed", function()
		local a = FishRoll.roll(ctx(), Rng.new(10))
		local b = FishRoll.roll(ctx(), Rng.new(10))
		expect(a and b and a.fish.id == b.fish.id and a.weight == b.weight).toBe(true)
	end)

	it("empirical rarity distribution matches rarityOdds", function()
		local c = ctx({ timeOfDay = "Night" })
		local odds = FishRoll.rarityOdds(c)
		local counts: { [string]: number } = {}
		local rng = Rng.new(2024)
		local n = 40000
		for _ = 1, n do
			local r = FishRoll.roll(c, rng)
			assert(r, "expected a roll")
			counts[r.rarity.id] = (counts[r.rarity.id] or 0) + 1
		end
		for id, p in odds do
			expect((counts[id] or 0) / n).toBeNear(p, 0.01)
		end
	end)

	it("weights stay in range and respect variant multipliers", function()
		local rng = Rng.new(3)
		for _ = 1, 3000 do
			local r = FishRoll.roll(ctx({ luck = 2 }), rng)
			assert(r, "expected a roll")
			local lo = r.fish.minWeight * r.variant.weightMultiplier - 0.01
			local hi = r.fish.maxWeight * r.variant.weightMultiplier + 0.01
			expect(r.weight).toBeAtLeast(lo)
			expect(r.weight).toBeAtMost(hi)
		end
	end)

	it("never rolls event-only variants without an event", function()
		local rng = Rng.new(4)
		for _ = 1, 5000 do
			local r = FishRoll.roll(ctx({ luck = 3 }), rng)
			assert(r, "expected a roll")
			expect(r.variant.eventOnly).toBe(false)
		end
	end)

	it("rolls event variants while enabled", function()
		local rng = Rng.new(5)
		local festive = 0
		for _ = 1, 3000 do
			local r = FishRoll.roll(ctx({ eventVariants = { Festive = true } }), rng)
			assert(r, "expected a roll")
			if r.variant.id == "Festive" then
				festive += 1
			end
		end
		expect(festive).toBeGreaterThan(150)
	end)

	it("shiny rate is about its chance at zero luck", function()
		local rng = Rng.new(6)
		local shiny, n = 0, 60000
		for _ = 1, n do
			if FishRoll.rollVariant(ctx(), rng).id == "Shiny" then
				shiny += 1
			end
		end
		expect(shiny / n).toBeNear(Data.Variants.Shiny.chance, 0.003)
	end)

	it("returns nil when no fish are available", function()
		expect(FishRoll.roll(ctx({ zoneId = "Nowhere" }), Rng.new(1))).toBe(nil)
	end)
end)

return nil
