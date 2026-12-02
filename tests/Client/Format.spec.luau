--!strict
local Format = require(Client.UI.Format)

describe("Format", function()
	it("formats numbers with separators", function()
		expect(Format.number(0)).toBe("0")
		expect(Format.number(999)).toBe("999")
		expect(Format.number(1000)).toBe("1,000")
		expect(Format.number(1234567)).toBe("1,234,567")
	end)

	it("formats weights", function()
		expect(Format.kg(0.25)).toBe("250 g")
		expect(Format.kg(2.5)).toBe("2.50 kg")
	end)

	it("formats durations", function()
		expect(Format.duration(65)).toBe("1m 5s")
		expect(Format.duration(3 * 3600 + 120)).toBe("3h 2m")
		expect(Format.duration(2 * 86400 + 3600)).toBe("2d 1h")
		expect(Format.duration(-5)).toBe("0m 0s")
	end)

	it("maps error codes to friendly text", function()
		expect(Format.error("BagFull")).toBe("Your bag is full. Sell some fish!")
		expect(Format.error("Whatever")).toBe("Something went wrong.")
		expect(Format.error(nil)).toBe("Something went wrong.")
	end)
end)

return nil
