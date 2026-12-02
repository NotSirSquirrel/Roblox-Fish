--!strict
local Rng = require(Shared.Logic.Rng)

describe("Rng", function()
	it("is deterministic for a seed", function()
		local a, b = Rng.new(42), Rng.new(42)
		for _ = 1, 20 do
			expect(a.float()).toBe(b.float())
		end
	end)

	it("returns floats in [0, 1)", function()
		local r = Rng.new(7)
		for _ = 1, 5000 do
			local v = r.float()
			expect(v).toBeAtLeast(0)
			expect(v).toBeLessThan(1)
		end
	end)

	it("is roughly uniform", function()
		local r = Rng.new(123)
		local buckets = table.create(10, 0)
		for _ = 1, 20000 do
			local i = math.floor(r.float() * 10) + 1
			buckets[i] += 1
		end
		for _, count in buckets do
			expect(count).toBeGreaterThan(1800)
			expect(count).toBeLessThan(2200)
		end
	end)

	it("int is inclusive", function()
		local r = Rng.new(5)
		local seen = {}
		for _ = 1, 500 do
			seen[r.int(1, 3)] = true
		end
		expect(seen[1] and seen[2] and seen[3]).toBe(true)
		expect(seen[0] or seen[4]).toBe(nil)
	end)

	it("pickWeighted follows weights", function()
		local r = Rng.new(99)
		local items = { { id = "a", w = 9 }, { id = "b", w = 1 }, { id = "c", w = 0 } }
		local counts = { a = 0, b = 0, c = 0 }
		for _ = 1, 10000 do
			local item = r.pickWeighted(items, function(i)
				return i.w
			end)
			counts[(item :: any).id] += 1
		end
		expect(counts.c).toBe(0)
		expect(counts.a / 10000).toBeNear(0.9, 0.02)
	end)

	it("pickWeighted returns nil when all weights are zero", function()
		expect(Rng.new(1).pickWeighted({ 1, 2 }, function()
			return 0
		end)).toBe(nil)
	end)

	it("hash is stable", function()
		expect(Rng.hash("abc")).toBe(Rng.hash("abc"))
		expect(Rng.hash("abc") ~= Rng.hash("abd")).toBe(true)
	end)
end)

return nil
