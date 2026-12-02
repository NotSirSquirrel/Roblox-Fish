--!strict
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Luck = require(Shared.Logic.Luck)

describe("Luck", function()
	it("adds rod, bait, zone, weather and event luck", function()
		local b = Luck.compute({
			rod = Data.Rods.FiberglassRod,
			bait = Data.Baits.Cricket,
			zone = Data.Zones.MistyLake,
			weather = Data.Weather.Fog,
			events = { Data.Events.MoonlitFestival },
			now = 0,
		})
		local expected = 0.15 + 0.15 + 0.1 + 0.15 + 0.1
		expect(b.total).toBeNear(expected, 1e-9)
		expect(b.paid).toBe(0)
	end)

	it("ignores expired boosts", function()
		local b = Luck.compute({ boosts = { LuckyCharm = 100 }, now = 200 })
		expect(b.total).toBe(0)
	end)

	it("caps paid luck at MAX_PAID_LUCK", function()
		local b = Luck.compute({ boosts = { LuckyCharm = 1e9 }, now = 0 })
		expect(b.paid).toBeAtMost(Config.MAX_PAID_LUCK)
		expect(b.paid).toBeGreaterThan(0)
	end)

	it("caps total luck", function()
		local events = {}
		for i = 1, 100 do
			events[i] = Data.Events.MoonlitFestival
		end
		local b = Luck.compute({ events = events, now = 0 })
		expect(b.total).toBe(Config.MAX_TOTAL_LUCK)
	end)

	it("paid luck is a small share of a geared player's luck (balance)", function()
		local geared = Luck.compute({
			rod = Data.Rods.CarbonProRod,
			bait = Data.Baits.Glowgrub,
			weather = Data.Weather.Storm,
			now = 0,
		})
		expect(Config.MAX_PAID_LUCK).toBeLessThan(geared.total * 0.5)
	end)
end)

return nil
