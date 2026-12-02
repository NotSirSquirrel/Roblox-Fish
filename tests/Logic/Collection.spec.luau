--!strict
local Collection = require(Shared.Logic.Collection)
local Data = require(Shared.Data)

describe("Collection", function()
	it("records new species, variants and records", function()
		local c = {}
		local r1 = Collection.record(c, "ReedPerch", "Normal", 1.0, 10)
		expect(r1.newSpecies).toBe(true)
		local r2 = Collection.record(c, "ReedPerch", "Normal", 0.5, 11)
		expect(r2.newSpecies).toBe(false)
		expect(r2.newVariant).toBe(false)
		expect(r2.newRecord).toBe(false)
		local r3 = Collection.record(c, "ReedPerch", "Shiny", 1.1, 12)
		expect(r3.newVariant).toBe(true)
		expect(r3.newRecord).toBe(true)
		expect(c.ReedPerch.caught).toBe(3)
		expect(c.ReedPerch.bestWeight).toBe(1.1)
		expect(c.ReedPerch.firstCaughtAt).toBe(10)
		expect(Collection.hasVariant(c, "ReedPerch", "Shiny")).toBe(true)
		expect(Collection.hasVariant(c, "ReedPerch", "Giant")).toBe(false)
	end)

	it("computes completion by rarity", function()
		local c = {}
		Collection.record(c, "ReedPerch", "Normal", 1, 0)
		Collection.record(c, "LanternEel", "Normal", 3, 0)
		local comp = Collection.completion(c, Data.FishList)
		expect(comp.total).toBe(#Data.FishList)
		expect(comp.caught).toBe(2)
		expect(comp.byRarity.Common.caught).toBe(1)
		expect(comp.byRarity.Rare.caught).toBe(1)
	end)
end)

return nil
