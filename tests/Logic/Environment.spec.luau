--!strict
local Data = require(Shared.Data)
local Environment = require(Shared.Logic.Environment)

describe("Environment", function()
	it("maps hours to times of day", function()
		expect(Environment.timeOfDay(6)).toBe("Dawn")
		expect(Environment.timeOfDay(12)).toBe("Day")
		expect(Environment.timeOfDay(18)).toBe("Dusk")
		expect(Environment.timeOfDay(23)).toBe("Night")
		expect(Environment.timeOfDay(2)).toBe("Night")
	end)

	it("cycles through every time of day in one day length", function()
		local seen = {}
		for i = 0, 99 do
			seen[Environment.timeOfDayAt(i * 12, 1200)] = true
		end
		expect(seen.Dawn and seen.Day and seen.Dusk and seen.Night).toBe(true)
	end)

	it("weather is the same for the same slot and changes across slots", function()
		local a = Environment.weatherAt(1000, Data.WeatherList, 360)
		local b = Environment.weatherAt(1001, Data.WeatherList, 360)
		expect(a.id).toBe(b.id)
		local seen = {}
		for slot = 0, 400 do
			seen[Environment.weatherAt(slot * 360, Data.WeatherList, 360).id] = true
		end
		for _, w in Data.WeatherList do
			expect(seen[w.id]).toBe(true)
		end
	end)

	it("weather frequency roughly follows weights", function()
		local counts: { [string]: number } = {}
		local n = 20000
		for slot = 0, n - 1 do
			local id = Environment.weatherAt(slot * 360, Data.WeatherList, 360).id
			counts[id] = (counts[id] or 0) + 1
		end
		local total = 0
		for _, w in Data.WeatherList do
			total += w.weight
		end
		for _, w in Data.WeatherList do
			expect((counts[w.id] or 0) / n).toBeNear(w.weight / total, 0.02)
		end
	end)
end)

return nil
