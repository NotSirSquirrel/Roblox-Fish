--!strict
-- Tunable gameplay values. Replicated to clients: nothing secret lives here,
-- and the server never trusts a client-reported value from this file.

local Config = {
	-- Shown on the HUD and printed at server start, so a playtest report says
	-- which code was running. Bump when pushing a playtest build.
	BUILD = "0.5.0",

	-- Saving
	DATASTORE_NAME = "PlayerData_v1",
	AUTOSAVE_INTERVAL = 60, -- seconds
	SESSION_LOCK_EXPIRE = 5 * 60, -- a lock not refreshed (autosave) for this long is stale
	-- Load attempts; backoff 1,2,4,8,16s waits out a rejoin or a stale lock.
	LOAD_RETRY_ATTEMPTS = 6,
	MAX_RECEIPT_HISTORY = 50,

	-- Studio only: run the self-test (server/Dev/SelfTest) when Play starts.
	-- Never runs in a live server.
	SELF_TEST_IN_STUDIO = true,

	-- World: ground around each zone's shore, in studs (multiple of 4).
	ZONE_RING = 60,

	-- Starting state
	STARTING_COINS = 50,
	STARTING_ROD = "WillowRod",
	STARTING_ZONE = "WillowCove",
	STARTING_BAIT = "Worm",
	STARTING_BAIT_COUNT = 10,

	-- Bag
	BASE_BAG_CAPACITY = 25,
	EXTRA_BAG_CAPACITY = 25, -- granted by the ExtraBag game pass

	-- Fishing
	ROD_TOOL_NAME = "Fishing Rod", -- backpack Tool; must be equipped to cast
	ROD_REST_PITCH = 20, -- degrees the held rod points up (client animates from here)
	CAST_MIN_DISTANCE = 8, -- studs ahead of the character at zero charge
	CAST_MAX_DISTANCE = 55, -- at full charge (server allows up to 70)
	CAST_CHARGE_TIME = 1.2, -- seconds of holding for full power
	BITE_DELAY_MIN = 3, -- seconds, before rod/bait modifiers
	BITE_DELAY_MAX = 9,
	BITE_DELAY_FLOOR = 1.5,
	CAST_MAX_DISTANCE_FROM_ZONE = 40, -- studs outside a zone's water edge
	REEL_TIMEOUT_GRACE = 2, -- seconds past mini-game end before the fish escapes
	NO_BAIT_LUCK = 0,

	-- Luck
	MAX_TOTAL_LUCK = 3.0, -- hard cap on combined luck from all sources
	MAX_PAID_LUCK = 0.25, -- cap on luck that can come from purchases (balance guard)

	-- Mini-game
	MINIGAME_BASE_DURATION = 6,
	MINIGAME_SUCCESS_SCORE = 0.6,
	MINIGAME_AUTO_SCORE = 0.7, -- score used by the AutoReel pass
	MINIGAME_MIN_DURATION_FRACTION = 0.5,

	-- Day / weather cycle (shared clock: all servers agree)
	DAY_LENGTH = 20 * 60, -- seconds per full in-game day
	WEATHER_SLOT = 6 * 60, -- seconds each weather roll lasts

	-- Events
	EVENT_FLUSH_INTERVAL = 60,
	LEADERBOARD_SIZE = 10,

	-- Remote rate limits: tokens per second, burst capacity
	RATE_LIMITS = {
		Default = { rate = 4, burst = 8 },
		Cast = { rate = 1, burst = 2 },
		SubmitReel = { rate = 1, burst = 2 },
		Sell = { rate = 4, burst = 10 },
		Purchase = { rate = 2, burst = 4 },
	},
}

return table.freeze(Config)
