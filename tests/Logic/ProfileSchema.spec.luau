--!strict
local ProfileSchema = require(Shared.Logic.ProfileSchema)

describe("ProfileSchema", function()
	it("nil data gives a fresh default profile", function()
		local r = ProfileSchema.migrate(nil)
		expect(r.profile and r.profile.version).toBe(ProfileSchema.VERSION)
		expect(r.profile and r.profile.coins).toBeGreaterThan(0)
	end)

	it("migrates v1 bag entries to have a locked flag", function()
		local v1 = {
			version = 1,
			coins = 5,
			bag = {
				{ uid = "1", fishId = "ReedPerch", variant = "Normal", weight = 1, caughtAt = 0 },
			},
		}
		local r = ProfileSchema.migrate(v1)
		local p = r.profile :: any
		expect(p.version).toBe(ProfileSchema.VERSION)
		expect(p.bag[1].locked).toBe(false)
		expect(p.coins).toBe(5) -- existing values kept
		expect(p.stats.totalCatches).toBe(0) -- missing fields filled
	end)

	it("refuses data from a newer version", function()
		expect(ProfileSchema.migrate({ version = ProfileSchema.VERSION + 1 }).err).toBe(
			"FutureVersion"
		)
	end)

	it("refuses non-table data", function()
		expect(ProfileSchema.migrate("garbage").err).toBe("CorruptData")
	end)

	it("does not re-add starting bait that was used up", function()
		local p = ProfileSchema.default() :: any
		p.baits = { Worm = 0 }
		local r = ProfileSchema.migrate(p)
		expect((r.profile :: any).baits.Worm).toBe(0)
	end)

	it("merges new default entries into dictionaries", function()
		local p = ProfileSchema.default() :: any
		p.stats = { totalCatches = 3 }
		local r = ProfileSchema.migrate(p)
		expect((r.profile :: any).stats.totalCatches).toBe(3)
		expect((r.profile :: any).stats.totalEarned).toBe(0)
	end)
end)

return nil
