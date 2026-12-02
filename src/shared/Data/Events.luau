--!strict
-- Weekly events. Times are UTC unix seconds; an event repeats every
-- `periodHours` after `anchorUnix` and lasts `durationHours`.
-- Fish rows with `eventId` set are only catchable while their event is active.
local Types = require(script.Parent.Parent.Types)

local rows: { Types.EventDef } = {
	{
		id = "MoonlitFestival",
		name = "Moonlit Koi Festival",
		description = "Lanterns on the water bring festival koi. Festive variants appear!",
		anchorUnix = 1767376800, -- Friday 2026-01-02 18:00 UTC
		periodHours = 168, -- weekly
		durationHours = 48,
		luck = 0.1,
		variants = { "Festive" },
		communityGoal = { metric = "eventFishCatches", target = 5000, rewardCoins = 750 },
		leaderboard = true,
		pointsPerCatch = {
			Common = 1,
			Uncommon = 2,
			Rare = 5,
			Epic = 10,
			Legendary = 25,
			Mythic = 60,
		},
	},
}

return rows
