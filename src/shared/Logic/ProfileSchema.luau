--!strict
-- Saved profile shape, defaults and versioned migrations.
-- To change the schema: bump VERSION and add MIGRATIONS[oldVersion] that turns
-- a version-N profile into version N+1. Never edit an existing migration.
local Config = require(script.Parent.Parent.Config)
local Types = require(script.Parent.Parent.Types)

local ProfileSchema = {}

ProfileSchema.VERSION = 2

function ProfileSchema.default(): Types.Profile
	return {
		version = ProfileSchema.VERSION,
		coins = Config.STARTING_COINS,
		xp = 0,
		level = 1,
		rods = { [Config.STARTING_ROD] = true },
		equippedRod = Config.STARTING_ROD,
		baits = { [Config.STARTING_BAIT] = Config.STARTING_BAIT_COUNT },
		equippedBait = Config.STARTING_BAIT,
		boats = {},
		equippedBoat = nil,
		zones = { [Config.STARTING_ZONE] = true },
		currentZone = Config.STARTING_ZONE,
		bag = {},
		collection = {},
		cosmetics = { RodClassic = true, BobberClassic = true },
		equippedCosmetics = { RodSkin = "RodClassic", Bobber = "BobberClassic" },
		boosts = {},
		events = {},
		receipts = {},
		starterPackClaimed = false,
		stats = { totalCatches = 0, totalEarned = 0 },
		uidCounter = 0,
	}
end

-- MIGRATIONS[n] upgrades a version-n profile to version n+1 in place.
local MIGRATIONS: { [number]: (any) -> () } = {
	-- v1 -> v2: bag entries gained a `locked` flag (keep-from-selling).
	[1] = function(data)
		for _, fish in data.bag or {} do
			if fish.locked == nil then
				fish.locked = false
			end
		end
	end,
}

-- Top-level dictionaries whose default keys should be merged into old saves.
-- (Not `baits`: re-adding the starting worms on every load would be a dupe.)
local MERGE_KEYS =
	{ stats = true, equippedCosmetics = true, rods = true, zones = true, cosmetics = true }

-- Fills in any top-level keys missing from `data` with defaults, and merges
-- default entries into the MERGE_KEYS dictionaries.
local function reconcile(data: { [any]: any }, template: { [any]: any })
	for key, value in template do
		if data[key] == nil then
			data[key] = if type(value) == "table" then table.clone(value) else value
		elseif MERGE_KEYS[key] and type(value) == "table" and type(data[key]) == "table" then
			for k, v in value do
				if data[key][k] == nil then
					data[key][k] = v
				end
			end
		end
	end
end

export type LoadResult = { profile: Types.Profile?, err: string? }

-- Upgrades old saves, fills missing fields. Refuses data from a NEWER version
-- (e.g. a server running old code) so it is never overwritten with less data.
function ProfileSchema.migrate(raw: any): LoadResult
	if raw == nil then
		return { profile = ProfileSchema.default() }
	end
	if type(raw) ~= "table" then
		return { err = "CorruptData" }
	end
	local version = if type(raw.version) == "number" then raw.version else 1
	if version > ProfileSchema.VERSION then
		return { err = "FutureVersion" }
	end
	while version < ProfileSchema.VERSION do
		local step = MIGRATIONS[version]
		if not step then
			return { err = `MissingMigration{version}` }
		end
		step(raw)
		version += 1
	end
	raw.version = ProfileSchema.VERSION
	reconcile(raw, ProfileSchema.default() :: any)
	return { profile = raw :: Types.Profile }
end

return ProfileSchema
