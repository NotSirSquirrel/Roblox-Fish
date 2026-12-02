--!strict
-- Per-player fishing state machine, server-side and pure (clock and RNG are
-- passed in). Idle -> cast -> Waiting -> bite -> Reeling -> submit -> Idle.
-- Every transition checks the current state and timing, so a client cannot
-- skip the wait, reel twice, or submit a result for a fish it never hooked.
local Config = require(script.Parent.Parent.Config)
local FishRoll = require(script.Parent.FishRoll)
local MiniGame = require(script.Parent.MiniGame)
local Rng = require(script.Parent.Rng)
local Types = require(script.Parent.Parent.Types)

export type State = "Idle" | "Waiting" | "Reeling"

export type Session = {
	state: State,
	zoneId: string?,
	castAt: number,
	biteAt: number,
	reelStartedAt: number,
	roll: FishRoll.Result?,
	params: Types.MiniGameParams?,
}

export type Outcome = {
	ok: boolean,
	err: string?,
	caught: boolean,
	reason: string?, -- "Caught" | "Escaped" | "LineSnapped" | "TimedOut"
	roll: FishRoll.Result?,
	result: Types.MiniGameResult?,
}

local FishingSession = {}

function FishingSession.new(): Session
	return { state = "Idle", castAt = 0, biteAt = 0, reelStartedAt = 0 }
end

function FishingSession.reset(s: Session)
	s.state = "Idle"
	s.zoneId = nil
	s.roll = nil
	s.params = nil
end

-- Seconds until a bite, from rod and bait speed multipliers.
function FishingSession.biteDelay(rod: Types.RodDef, bait: Types.BaitDef?, rng: Rng.Rng): number
	local base = rng.range(Config.BITE_DELAY_MIN, Config.BITE_DELAY_MAX)
	local mult = rod.biteSpeed * (if bait then bait.biteSpeed else 1.25)
	return math.max(Config.BITE_DELAY_FLOOR, base * mult)
end

function FishingSession.cast(
	s: Session,
	now: number,
	delay: number,
	zoneId: string
): Types.ActionResult
	if s.state ~= "Idle" then
		return { ok = false, err = "AlreadyFishing" }
	end
	s.state = "Waiting"
	s.zoneId = zoneId
	s.castAt = now
	s.biteAt = now + delay
	return { ok = true }
end

-- Called by the server's own timer at biteAt. Small tolerance for scheduler jitter.
function FishingSession.bite(
	s: Session,
	now: number,
	roll: FishRoll.Result,
	params: Types.MiniGameParams
): Types.ActionResult
	if s.state ~= "Waiting" then
		return { ok = false, err = "NotWaiting" }
	end
	if now < s.biteAt - 0.1 then
		return { ok = false, err = "TooEarly" }
	end
	s.state = "Reeling"
	s.roll = roll
	s.params = params
	s.reelStartedAt = now
	return { ok = true }
end

function FishingSession.isExpired(s: Session, now: number): boolean
	if s.state ~= "Reeling" or not s.params then
		return false
	end
	return now > s.reelStartedAt + s.params.duration + Config.REEL_TIMEOUT_GRACE
end

local function finish(
	s: Session,
	caught: boolean,
	reason: string,
	rodMaxWeight: number,
	result: Types.MiniGameResult?
): Outcome
	local roll = s.roll
	FishingSession.reset(s)
	if caught and roll and roll.weight > rodMaxWeight then
		return { ok = true, caught = false, reason = "LineSnapped", roll = roll, result = result }
	end
	return { ok = true, caught = caught, reason = reason, roll = roll, result = result }
end

-- Player-played result: replay their press times against the seed.
function FishingSession.submit(
	s: Session,
	now: number,
	presses: { number },
	rodMaxWeight: number
): Outcome
	if s.state ~= "Reeling" or not s.params then
		return { ok = false, err = "NotReeling", caught = false }
	end
	if FishingSession.isExpired(s, now) then
		return finish(s, false, "TimedOut", rodMaxWeight, nil)
	end
	local elapsed = now - s.reelStartedAt
	local result = MiniGame.score(s.params, presses, elapsed)
	if not result then
		-- Malformed or impossible input: the fish gets away. (Not an error to
		-- the client beyond that, but the server logs it.)
		return finish(s, false, "Escaped", rodMaxWeight, nil)
	end
	if result.success and elapsed < s.params.minDuration then
		-- Faster than a person can react and land the hits: scripted input.
		return finish(s, false, "Escaped", rodMaxWeight, result)
	end
	if result.success then
		return finish(s, true, "Caught", rodMaxWeight, result)
	end
	return finish(s, false, "Escaped", rodMaxWeight, result)
end

-- AutoReel game pass: fixed success chance by difficulty, and the player must
-- still wait out most of the mini-game.
function FishingSession.auto(s: Session, now: number, rng: Rng.Rng, rodMaxWeight: number): Outcome
	if s.state ~= "Reeling" or not s.params or not s.roll then
		return { ok = false, err = "NotReeling", caught = false }
	end
	if now - s.reelStartedAt < MiniGame.autoDuration(s.params) - 0.1 then
		return { ok = false, err = "TooEarly", caught = false }
	end
	local chance = MiniGame.autoSuccessChance(s.roll.rarity.difficulty)
	local caught = rng.chance(chance)
	local result = { hits = 0, misses = 0, score = if caught then 1 else 0, success = caught }
	return finish(s, caught, if caught then "Caught" else "Escaped", rodMaxWeight, result)
end

function FishingSession.cancel(s: Session): Types.ActionResult
	if s.state == "Idle" then
		return { ok = false, err = "NotFishing" }
	end
	FishingSession.reset(s)
	return { ok = true }
end

return FishingSession
