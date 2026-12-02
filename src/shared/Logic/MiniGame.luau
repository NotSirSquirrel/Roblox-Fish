--!strict
-- Timing mini-game, deterministic from a seed so the server can re-score it.
--
-- A needle sweeps back and forth across a bar; a catch zone drifts along the
-- bar. Pressing while the needle is in the zone is a hit (+1/requiredHits to
-- the catch meter); pressing outside is a miss (-MISS_PENALTY). Presses closer
-- together than HIT_COOLDOWN count as misses (anti-spam). The fish is caught
-- when the meter reaches 1 before `duration` runs out.
--
-- The client sends only press times (seconds since the mini-game started).
-- The server replays them with the same seed, so a client cannot claim hits
-- it did not make, and cannot finish faster than real time allows.
local Config = require(script.Parent.Parent.Config)
local Rng = require(script.Parent.Rng)
local Types = require(script.Parent.Parent.Types)

local MiniGame = {}

MiniGame.MISS_PENALTY = 0.15
MiniGame.HIT_COOLDOWN = 0.25
MiniGame.LATENCY_TOLERANCE = 0.75 -- seconds a client clock may run ahead of the server

function MiniGame.params(difficulty: number, rodControl: number, seed: number): Types.MiniGameParams
	local d = math.clamp(difficulty, 1, 5)
	local zoneWidth = math.clamp(0.3 - d * 0.035 + rodControl * 0.12, 0.08, 0.5)
	local requiredHits = 2 + math.floor(d / 2) -- 2, 3, 3, 4, 4
	local duration = Config.MINIGAME_BASE_DURATION + d * 0.75
	return {
		seed = seed,
		duration = duration,
		minDuration = MiniGame.HIT_COOLDOWN * (requiredHits - 1),
		zoneWidth = zoneWidth,
		speed = 0.45 + d * 0.15,
		requiredHits = requiredHits,
		maxPresses = requiredHits * 4 + 6,
	}
end

-- Needle position in [0, 1] at time t (triangle wave).
function MiniGame.needleAt(p: Types.MiniGameParams, t: number): number
	local phase = (t * p.speed) % 2
	return if phase > 1 then 2 - phase else phase
end

local function zonePhase(p: Types.MiniGameParams): (number, number)
	local rng = Rng.new(p.seed)
	return rng.range(0, math.pi * 2), rng.range(0.35, 0.8)
end

-- Catch-zone centre in [w/2, 1 - w/2] at time t.
function MiniGame.zoneCenterAt(p: Types.MiniGameParams, t: number): number
	local phase, drift = zonePhase(p)
	local half = p.zoneWidth / 2
	local amplitude = 0.5 - half
	return 0.5 + amplitude * math.sin(t * drift + phase)
end

function MiniGame.isHit(p: Types.MiniGameParams, t: number): boolean
	return math.abs(MiniGame.needleAt(p, t) - MiniGame.zoneCenterAt(p, t)) <= p.zoneWidth / 2
end

-- Validates and scores a press list. `elapsed` is the server-measured time
-- since the mini-game began. Returns nil (rejected) if the input is malformed
-- or physically impossible.
function MiniGame.score(
	p: Types.MiniGameParams,
	presses: { number },
	elapsed: number
): Types.MiniGameResult?
	if #presses > p.maxPresses then
		return nil
	end
	local last = -math.huge
	for _, t in presses do
		if type(t) ~= "number" or t ~= t or t < 0 or t < last then
			return nil
		end
		if t > p.duration or t > elapsed + MiniGame.LATENCY_TOLERANCE then
			return nil
		end
		last = t
	end

	local meter, hits, misses = 0, 0, 0
	local lastCounted = -math.huge
	local success = false
	for _, t in presses do
		if t - lastCounted < MiniGame.HIT_COOLDOWN then
			misses += 1
			meter -= MiniGame.MISS_PENALTY
		elseif MiniGame.isHit(p, t) then
			hits += 1
			meter += 1 / p.requiredHits
			lastCounted = t
		else
			misses += 1
			meter -= MiniGame.MISS_PENALTY
			lastCounted = t
		end
		meter = math.clamp(meter, 0, 1)
		if meter >= 1 - 1e-9 then
			success = true
			break
		end
	end

	return {
		hits = hits,
		misses = misses,
		score = meter,
		success = success,
	}
end

-- AutoReel game pass: a steady, average result instead of player skill.
-- Harder fish are less reliable, so the pass is convenience, not power.
function MiniGame.autoSuccessChance(difficulty: number): number
	return math.clamp(Config.MINIGAME_AUTO_SCORE + 0.25 - difficulty * 0.1, 0.3, 0.9)
end

-- Earliest time (seconds after start) the server accepts an auto result.
function MiniGame.autoDuration(p: Types.MiniGameParams): number
	return p.duration * Config.MINIGAME_MIN_DURATION_FRACTION
end

-- Finds press times that would succeed (used by tests to prove the game is
-- winnable for every difficulty; NOT used by the client).
function MiniGame.solve(p: Types.MiniGameParams, step: number?): { number }?
	local dt = step or 0.01
	local presses = {}
	local t = 0
	local lastCounted = -math.huge
	while t <= p.duration and #presses < p.requiredHits do
		if t - lastCounted >= MiniGame.HIT_COOLDOWN and MiniGame.isHit(p, t) then
			table.insert(presses, t)
			lastCounted = t
		end
		t += dt
	end
	if #presses < p.requiredHits then
		return nil
	end
	return presses
end

return MiniGame
