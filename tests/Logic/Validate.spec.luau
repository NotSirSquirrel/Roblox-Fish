--!strict
local Validate = require(Shared.Net.Validate)

describe("Validate", function()
	it("ids", function()
		expect(Validate.id("WillowRod")).toBe(true)
		expect(Validate.id("12")).toBe(true)
		expect(Validate.id("")).toBe(false)
		expect(Validate.id("a b")).toBe(false)
		expect(Validate.id(string.rep("a", 100))).toBe(false)
		expect(Validate.id(5)).toBe(false)
	end)

	it("numbers reject NaN and infinity", function()
		expect(Validate.number(1)).toBe(true)
		expect(Validate.number(0 / 0)).toBe(false)
		expect(Validate.number(math.huge)).toBe(false)
		expect(Validate.number(5, 0, 4)).toBe(false)
		expect(Validate.integer(2.5)).toBe(false)
		expect(Validate.integer(3, 1, 10)).toBe(true)
	end)

	it("arrays must be plain, bounded and typed", function()
		local isNum = function(v)
			return Validate.number(v)
		end
		expect(Validate.array({ 1, 2, 3 }, 5, isNum)).toBe(true)
		expect(Validate.array({ 1, 2, 3 }, 2, isNum)).toBe(false)
		expect(Validate.array({ 1, "x" }, 5, isNum)).toBe(false)
		-- selene: allow(mixed_table)
		expect(Validate.array({ 1, 2, foo = 3 }, 5, isNum)).toBe(false)
		expect(Validate.array({ [1] = 1, [3] = 3 }, 5, isNum)).toBe(false)
		expect(Validate.array(setmetatable({}, {}), 5, isNum)).toBe(false)
		expect(Validate.array("nope", 5, isNum)).toBe(false)
	end)
end)

return nil
