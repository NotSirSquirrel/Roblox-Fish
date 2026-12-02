--!strict
local RateLimiter = require(Shared.Logic.RateLimiter)

describe("RateLimiter", function()
	it("allows a burst then throttles, then refills over time", function()
		local now = 0
		local rl = RateLimiter.new({ Default = { rate = 2, burst = 3 } }, function()
			return now
		end)
		expect(rl.allow("p", "X")).toBe(true)
		expect(rl.allow("p", "X")).toBe(true)
		expect(rl.allow("p", "X")).toBe(true)
		expect(rl.allow("p", "X")).toBe(false)
		now = 0.5 -- +1 token
		expect(rl.allow("p", "X")).toBe(true)
		expect(rl.allow("p", "X")).toBe(false)
	end)

	it("keeps players and buckets separate", function()
		local rl = RateLimiter.new(
			{ Default = { rate = 0, burst = 1 }, Cast = { rate = 0, burst = 1 } },
			function()
				return 0
			end
		)
		expect(rl.allow("a", "Default")).toBe(true)
		expect(rl.allow("a", "Default")).toBe(false)
		expect(rl.allow("a", "Cast")).toBe(true)
		expect(rl.allow("b", "Default")).toBe(true)
		rl.clear("a")
		expect(rl.allow("a", "Default")).toBe(true)
	end)
end)

return nil
