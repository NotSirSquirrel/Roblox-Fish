--!strict
local Data = require(Shared.Data)
local FishingSession = require(Shared.Logic.FishingSession)
local MiniGame = require(Shared.Logic.MiniGame)
local MiniGameSolver = require(Tests.Helpers.MiniGameSolver)
local Rng = require(Shared.Logic.Rng)

local function fakeRoll(weight: number?, rarity: string?): any
	local fish = Data.Fish.ReedPerch
	return {
		fish = fish,
		rarity = Data.Rarities[rarity or fish.rarity],
		variant = Data.Variants.Normal,
		weight = weight or 1,
	}
end

describe("FishingSession", function()
	it("walks the happy path: cast, bite, submit", function()
		local s = FishingSession.new()
		expect(FishingSession.cast(s, 0, 5, "WillowCove").ok).toBe(true)
		expect(FishingSession.cast(s, 0, 5, "WillowCove").err).toBe("AlreadyFishing")
		local params = MiniGame.params(1, 0, 42)
		expect(FishingSession.bite(s, 5, fakeRoll(), params).ok).toBe(true)
		local presses = MiniGameSolver.solve(params) :: { number }
		local out = FishingSession.submit(
			s,
			5 + math.max(presses[#presses], params.minDuration) + 0.1,
			presses,
			100
		)
		expect(out.caught).toBe(true)
		expect(out.reason).toBe("Caught")
		expect(s.state).toBe("Idle")
	end)

	it("cannot bite early or submit before a bite", function()
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 5, "WillowCove")
		expect(FishingSession.submit(s, 1, {}, 100).err).toBe("NotReeling")
		expect(FishingSession.bite(s, 2, fakeRoll(), MiniGame.params(1, 0, 1)).err).toBe("TooEarly")
	end)

	it("rejects a perfect result submitted faster than a human could", function()
		-- Find a seed where a bot's perfect presses finish before minDuration.
		local params, presses
		for seed = 1, 500 do
			local p = MiniGame.params(1, 0.3, seed)
			local solved = MiniGameSolver.solve(p)
			if solved and solved[#solved] + 0.05 < p.minDuration then
				params, presses = p, solved
				break
			end
		end
		assert(params and presses, "expected a fast-solvable seed")
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 1, "WillowCove")
		FishingSession.bite(s, 1, fakeRoll(), params)
		local out = FishingSession.submit(s, 1 + presses[#presses] + 0.05, presses, 100)
		expect(out.result and out.result.success).toBe(true) -- the presses were valid...
		expect(out.caught).toBe(false) -- ...but far too fast to be human
	end)

	it("cannot submit twice for one fish", function()
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 1, "WillowCove")
		local params = MiniGame.params(1, 0, 7)
		FishingSession.bite(s, 1, fakeRoll(), params)
		local presses = MiniGameSolver.solve(params) :: { number }
		FishingSession.submit(s, 1 + params.duration, presses, 100)
		expect(FishingSession.submit(s, 1 + params.duration, presses, 100).err).toBe("NotReeling")
	end)

	it("times out if the player never reels", function()
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 1, "WillowCove")
		local params = MiniGame.params(1, 0, 7)
		FishingSession.bite(s, 1, fakeRoll(), params)
		expect(FishingSession.isExpired(s, 1 + params.duration + 10)).toBe(true)
		local out = FishingSession.submit(s, 1 + params.duration + 10, {}, 100)
		expect(out.reason).toBe("TimedOut")
		expect(out.caught).toBe(false)
	end)

	it("too-heavy fish snap the line", function()
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 1, "WillowCove")
		local params = MiniGame.params(1, 0, 3)
		FishingSession.bite(s, 1, fakeRoll(50), params)
		local presses = MiniGameSolver.solve(params) :: { number }
		local out = FishingSession.submit(s, 1 + params.duration, presses, 15)
		expect(out.caught).toBe(false)
		expect(out.reason).toBe("LineSnapped")
	end)

	it("malformed presses mean the fish escapes", function()
		local s = FishingSession.new()
		FishingSession.cast(s, 0, 1, "WillowCove")
		FishingSession.bite(s, 1, fakeRoll(), MiniGame.params(1, 0, 3))
		local out = FishingSession.submit(s, 2, { 5, 1 }, 100)
		expect(out.caught).toBe(false)
	end)

	it("auto-reel must wait and succeeds at roughly the expected rate", function()
		local rng = Rng.new(1)
		local caught, n = 0, 2000
		for _ = 1, n do
			local s = FishingSession.new()
			FishingSession.cast(s, 0, 1, "WillowCove")
			local params = MiniGame.params(1, 0, 3)
			FishingSession.bite(s, 1, fakeRoll(), params)
			expect(FishingSession.auto(s, 1.1, rng, 100).err).toBe("TooEarly")
			local out = FishingSession.auto(s, 1 + params.duration, rng, 100)
			if out.caught then
				caught += 1
			end
		end
		expect(caught / n).toBeNear(MiniGame.autoSuccessChance(1), 0.04)
	end)

	it("bite delay respects floor and gear speed", function()
		local rng = Rng.new(9)
		for _ = 1, 200 do
			local d = FishingSession.biteDelay(Data.Rods.CarbonProRod, Data.Baits.Glowgrub, rng)
			expect(d).toBeAtLeast(1.5)
		end
	end)

	it("cancel returns to idle", function()
		local s = FishingSession.new()
		expect(FishingSession.cancel(s).ok).toBe(false)
		FishingSession.cast(s, 0, 1, "WillowCove")
		expect(FishingSession.cancel(s).ok).toBe(true)
		expect(s.state).toBe("Idle")
	end)
end)

return nil
