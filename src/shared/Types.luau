--!strict
-- Shared type definitions. Everything that crosses the client/server boundary
-- (remote payloads, profile schema, data rows) is typed here so both sides agree.

-- ===== Data rows (see src/shared/Data) =====

export type RarityId = string
export type TimeOfDay = string -- "Dawn" | "Day" | "Dusk" | "Night"
export type WeatherId = string -- "Clear" | "Rain" | "Fog" | "Storm"

export type RarityDef = {
	id: RarityId,
	name: string,
	order: number, -- 1 = most common; higher = rarer
	weight: number, -- base roll weight before luck
	luckScaling: number, -- how strongly luck boosts this tier (0 = unaffected)
	priceMultiplier: number,
	xp: number,
	color: { number }, -- {r, g, b} 0-255
	difficulty: number, -- mini-game difficulty 1..5
}

export type VariantDef = {
	id: string,
	name: string,
	chance: number, -- 0..1 per catch (before luck)
	priceMultiplier: number,
	weightMultiplier: number,
	eventOnly: boolean, -- only rolls while an event that lists it is active
	order: number,
}

export type FishDef = {
	id: string,
	name: string,
	rarity: RarityId,
	zones: { string },
	times: { TimeOfDay }?, -- nil = any time
	weather: { WeatherId }?, -- nil = any weather
	eventId: string?, -- set = only catchable while this event is active
	basePrice: number,
	minWeight: number, -- kg
	maxWeight: number, -- kg
	icon: string, -- key into AssetIds.FishIcons (falls back to generated icon)
	description: string,
}

export type ZoneDef = {
	id: string,
	name: string,
	order: number,
	description: string,
	unlock: {
		level: number,
		coins: number,
		boat: string?, -- boat id required to reach the zone
	},
	luck: number, -- additive zone luck
	world: {
		origin: { number }, -- {x, y, z} centre of the zone's water
		waterSize: { number }, -- {x, z}
		shoreWidth: number,
		groundMaterial: string, -- Enum.Material name, e.g. "Grass"
		shoreMaterial: string,
		waterColor: { number },
		propDensity: number, -- 0..1
		trees: boolean,
		leafColor: { number }?, -- tree leaves; nil = default green
	},
}

export type RodDef = {
	id: string,
	name: string,
	order: number,
	price: number,
	levelRequired: number,
	luck: number,
	control: number, -- widens the mini-game catch zone (0..1)
	biteSpeed: number, -- multiplier on bite delay (lower = faster)
	maxWeight: number, -- kg; heavier fish snap the line
	-- Placeholder model built from parts (Shared/Visual/RodModel).
	look: {
		color: { number }, -- rod blank
		accent: { number }, -- grip, reel and guides
		length: number, -- studs
		glow: boolean, -- neon tip with a light
	},
}

export type BaitDef = {
	id: string,
	name: string,
	order: number,
	price: number, -- per pack
	packSize: number,
	levelRequired: number,
	luck: number,
	biteSpeed: number,
	rarityBoost: { [RarityId]: number }?, -- extra weight multiplier per rarity
}

export type BoatDef = {
	id: string,
	name: string,
	order: number,
	price: number,
	levelRequired: number,
	speed: number,
}

export type WeatherDef = {
	id: WeatherId,
	name: string,
	weight: number,
	luck: number,
	fogEnd: number,
}

export type EventDef = {
	id: string,
	name: string,
	description: string,
	-- Schedule: first start (unix seconds, UTC), repeating every `periodHours`.
	anchorUnix: number,
	periodHours: number,
	durationHours: number,
	luck: number,
	variants: { string }, -- event-only variants enabled while active
	communityGoal: {
		metric: string, -- "catches" | "eventFishCatches"
		target: number,
		rewardCoins: number,
	}?,
	leaderboard: boolean,
	pointsPerCatch: { [RarityId]: number },
}

export type CosmeticDef = {
	id: string,
	name: string,
	kind: string, -- "RodSkin" | "BoatSkin" | "Bobber" | "CatchEffect"
	coinPrice: number?, -- nil = not buyable with coins
	productKey: string?, -- key into MonetizationConfig.Products (Robux)
	color: { number },
	description: string,
}

-- ===== Runtime state =====

export type CaughtFish = {
	uid: string,
	fishId: string,
	variant: string,
	weight: number,
	caughtAt: number,
	locked: boolean,
}

export type CollectionEntry = {
	caught: number,
	bestWeight: number,
	variants: { [string]: boolean },
	firstCaughtAt: number,
}

export type Profile = {
	version: number,
	coins: number,
	xp: number,
	level: number,
	rods: { [string]: boolean },
	equippedRod: string,
	baits: { [string]: number }, -- bait id -> count
	equippedBait: string?,
	boats: { [string]: boolean },
	equippedBoat: string?,
	zones: { [string]: boolean },
	currentZone: string,
	bag: { CaughtFish },
	collection: { [string]: CollectionEntry },
	cosmetics: { [string]: boolean },
	equippedCosmetics: { [string]: string }, -- kind -> cosmetic id
	boosts: { [string]: number }, -- boost id -> expiry unix
	events: { [string]: { points: number, contributed: number, claimed: boolean } },
	receipts: { string }, -- recent processed purchase ids (idempotency)
	starterPackClaimed: boolean,
	stats: { totalCatches: number, totalEarned: number },
	uidCounter: number,
}

-- Snapshot pushed to the owning client. Mirrors Profile plus derived values.
export type ClientState = {
	profile: Profile,
	bagCapacity: number,
	passes: { [string]: boolean },
	xpToNext: number,
}

export type MiniGameParams = {
	seed: number,
	duration: number, -- seconds the bar runs
	minDuration: number, -- earliest the server accepts a result
	zoneWidth: number, -- 0..1 fraction of the bar
	zonePhase: number, -- catch-zone motion, derived from seed in MiniGame.params
	zoneDrift: number,
	speed: number, -- needle sweeps per second
	requiredHits: number,
	maxPresses: number,
}

export type MiniGameResult = {
	hits: number,
	misses: number,
	score: number, -- 0..1
	success: boolean,
}

export type ActionResult = {
	ok: boolean,
	err: string?,
}

return nil
