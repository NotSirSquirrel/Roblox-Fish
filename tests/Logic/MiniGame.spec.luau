--!strict
local MiniGame = require(Shared.Logic.MiniGame)
local MiniGameSolver = require(Tests.Helpers.MiniGameSolver)

describe("MiniGame.params", function()
	it("gets harder with difficulty and easier with rod control", function()
		local easy = MiniGame.params(1, 0, 1)
		local hard = MiniGame.params(5, 0, 1)
		local hardGoodRod = MiniGame.params(5, 0.3, 1)
		expect(hard.zoneWidth).toBeLessThan(easy.zoneWidth)
		expect(hard.requiredHits).toBeGreaterThan(easy.requiredHits)
		expect(hard.speed).toBeGreaterThan(easy.speed)
		expect(hardGoodRod.zoneWidth).toBeGreaterThan(hard.zoneWidth)
	end)

	it("needle and zone stay on the bar", function()
		local p = MiniGame.params(3, 0.1, 77)
		for i = 0, 1000 do
			local t = i * 0.013
			local n = MiniGame.needleAt(p, t)
			local z = MiniGame.zoneCenterAt(p, t)
			expect(n).toBeAtLeast(0)
			expect(n).toBeAtMost(1)
			expect(z - p.zoneWidth / 2).toBeAtLeast(-1e-9)
			expect(z + p.zoneWidth / 2).toBeAtMost(1 + 1e-9)
		end
	end)
end)

describe("MiniGame.score", function()
	it("every difficulty is winnable", function()
		for d = 1, 5 do
			for seed = 1, 25 do
				local p = MiniGame.params(d, 0, seed)
				local presses = MiniGameSolver.solve(p)
				expect(presses ~= nil).toBe(true)
				local r = MiniGame.score(p, presses :: { number }, p.duration)
				expect(r and r.success).toBe(true)
			end
		end
	end)

	it("pressing only outside the zone fails", function()
		local p = MiniGame.params(2, 0, 5)
		local presses = {}
		local t = 0
		while #presses < 6 and t < p.duration do
			if not MiniGame.isHit(p, t) then
				table.insert(presses, t)
				t += MiniGame.HIT_COOLDOWN
			end
			t += 0.01
		end
		local r = MiniGame.score(p, presses, p.duration)
		expect(r and r.success).toBe(false)
		expect(r and r.misses).toBe(#presses)
	end)

	it("spamming inside the cooldown counts as misses", function()
		local p = MiniGame.params(1, 0, 9)
		local solved = MiniGameSolver.solve(p) :: { number }
		local spam = { solved[1], solved[1] + 0.01, solved[1] + 0.02 }
		local r = MiniGame.score(p, spam, p.duration)
		expect(r and r.misses).toBe(2)
		expect(r and r.success).toBe(false)
	end)

	it("rejects presses from the future (faster than real time)", function()
		local p = MiniGame.params(1, 0, 11)
		local solved = MiniGameSolver.solve(p) :: { number }
		local last = solved[#solved]
		expect(MiniGame.score(p, solved, last - 2)).toBe(nil)
		expect(MiniGame.score(p, solved, last) ~= nil).toBe(true)
	end)

	it("rejects malformed press lists", function()
		local p = MiniGame.params(1, 0, 1)
		expect(MiniGame.score(p, { 1, 0.5 }, 10)).toBe(nil) -- not sorted
		expect(MiniGame.score(p, { -1 }, 10)).toBe(nil)
		expect(MiniGame.score(p, { 0 / 0 }, 10)).toBe(nil)
		expect(MiniGame.score(p, { p.duration + 1 }, 100)).toBe(nil)
		local many = {}
		for i = 1, p.maxPresses + 1 do
			many[i] = i * 0.001
		end
		expect(MiniGame.score(p, many, 10)).toBe(nil)
	end)

	it("auto-reel is weaker on harder fish and bounded", function()
		expect(MiniGame.autoSuccessChance(5)).toBeLessThan(MiniGame.autoSuccessChance(1))
		for d = 1, 5 do
			expect(MiniGame.autoSuccessChance(d)).toBeAtLeast(0.3)
			expect(MiniGame.autoSuccessChance(d)).toBeAtMost(0.9)
		end
	end)
end)

return nil
