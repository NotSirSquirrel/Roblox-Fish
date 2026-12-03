--!strict
-- Validates every data table: required fields and types, unique ids, cross
-- references (fish -> zone/rarity/event, cosmetic -> product, ...) and game
-- invariants. Returns a list of human-readable errors (empty = valid).
-- Runs in CI (`lune run tests/run.luau Schema`) and when the server starts.

local Config = require(script.Parent.Parent.Config)
local MonetizationConfig = require(script.Parent.Parent.MonetizationConfig)

local Schema = {}

local TIMES = { Dawn = true, Day = true, Dusk = true, Night = true }
local COSMETIC_KINDS = { RodSkin = true, BoatSkin = true, Bobber = true, CatchEffect = true }
local GOAL_METRICS = { catches = true, eventFishCatches = true }

type FieldSpec = { [string]: string } -- field -> "string" | "number" | "boolean" | "table" | "?string" ...

local function checkFields(errors: { string }, where: string, row: any, spec: FieldSpec)
	if type(row) ~= "table" then
		table.insert(errors, `{where}: row is not a table`)
		return
	end
	for field, kind in spec do
		local optional = string.sub(kind, 1, 1) == "?"
		local expected = if optional then string.sub(kind, 2) else kind
		local value = row[field]
		if value == nil then
			if not optional then
				table.insert(errors, `{where}: missing field '{field}'`)
			end
		elseif type(value) ~= expected then
			table.insert(errors, `{where}: field '{field}' should be {expected}, got {type(value)}`)
		elseif
			expected == "number" and (value ~= value or value == math.huge or value == -math.huge)
		then
			table.insert(errors, `{where}: field '{field}' must be finite`)
		end
	end
	for field in row do
		if spec[field] == nil then
			table.insert(errors, `{where}: unknown field '{field}'`)
		end
	end
end

local function uniqueIds(errors: { string }, tableName: string, rows: { any }): { [string]: any }
	local seen: { [string]: any } = {}
	for i, row in rows do
		local id = type(row) == "table" and row.id
		if type(id) ~= "string" or id == "" then
			table.insert(errors, `{tableName}[{i}]: id must be a non-empty string`)
		elseif seen[id] then
			table.insert(errors, `{tableName}: duplicate id '{id}'`)
		elseif not string.match(id, "^[%a][%w]*$") then
			table.insert(errors, `{tableName}: id '{id}' must be alphanumeric`)
		else
			seen[id] = row
		end
	end
	return seen
end

local function nonNegative(errors: { string }, where: string, row: any, fields: { string })
	for _, field in fields do
		local v = row[field]
		if type(v) == "number" and v < 0 then
			table.insert(errors, `{where}: '{field}' must be >= 0`)
		end
	end
end

local function color(errors: { string }, where: string, value: any)
	if type(value) ~= "table" or #value ~= 3 then
		table.insert(errors, `{where}: color must be {"{r, g, b}"}`)
		return
	end
	for _, c in value do
		if type(c) ~= "number" or c < 0 or c > 255 then
			table.insert(errors, `{where}: color components must be 0-255`)
			return
		end
	end
end

export type DataSet = {
	FishList: { any },
	ZoneList: { any },
	RodList: { any },
	BaitList: { any },
	BoatList: { any },
	RarityList: { any },
	VariantList: { any },
	WeatherList: { any },
	EventList: { any },
	CosmeticList: { any },
}

function Schema.validate(data: DataSet): { string }
	local errors: { string } = {}

	-- Rarities
	local rarities = uniqueIds(errors, "Rarities", data.RarityList)
	for _, r in data.RarityList do
		local w = `Rarity '{r.id}'`
		checkFields(errors, w, r, {
			id = "string",
			name = "string",
			order = "number",
			weight = "number",
			luckScaling = "number",
			priceMultiplier = "number",
			xp = "number",
			color = "table",
			difficulty = "number",
		})
		nonNegative(errors, w, r, { "weight", "luckScaling", "priceMultiplier", "xp" })
		color(errors, w, r.color)
		if type(r.difficulty) == "number" and (r.difficulty < 1 or r.difficulty > 5) then
			table.insert(errors, `{w}: difficulty must be 1-5`)
		end
	end

	-- Variants
	local variants = uniqueIds(errors, "Variants", data.VariantList)
	if not variants.Normal then
		table.insert(errors, "Variants: a 'Normal' variant is required")
	end
	for _, v in data.VariantList do
		local w = `Variant '{v.id}'`
		checkFields(errors, w, v, {
			id = "string",
			name = "string",
			chance = "number",
			priceMultiplier = "number",
			weightMultiplier = "number",
			eventOnly = "boolean",
			order = "number",
		})
		if type(v.chance) == "number" and (v.chance < 0 or v.chance > 1) then
			table.insert(errors, `{w}: chance must be 0-1`)
		end
		nonNegative(errors, w, v, { "priceMultiplier", "weightMultiplier" })
	end

	-- Weather
	local weather = uniqueIds(errors, "Weather", data.WeatherList)
	for _, wx in data.WeatherList do
		local w = `Weather '{wx.id}'`
		checkFields(errors, w, wx, {
			id = "string",
			name = "string",
			weight = "number",
			luck = "number",
			fogEnd = "number",
		})
		nonNegative(errors, w, wx, { "weight", "luck", "fogEnd" })
	end

	-- Boats
	local boats = uniqueIds(errors, "Boats", data.BoatList)
	for _, b in data.BoatList do
		local w = `Boat '{b.id}'`
		checkFields(errors, w, b, {
			id = "string",
			name = "string",
			order = "number",
			price = "number",
			levelRequired = "number",
			speed = "number",
		})
		nonNegative(errors, w, b, { "price", "levelRequired", "speed" })
	end

	-- Zones
	local zones = uniqueIds(errors, "Zones", data.ZoneList)
	for _, z in data.ZoneList do
		local w = `Zone '{z.id}'`
		checkFields(errors, w, z, {
			id = "string",
			name = "string",
			order = "number",
			description = "string",
			unlock = "table",
			luck = "number",
			world = "table",
		})
		if type(z.unlock) == "table" then
			checkFields(
				errors,
				w .. ".unlock",
				z.unlock,
				{ level = "number", coins = "number", boat = "?string" }
			)
			if z.unlock.boat and not boats[z.unlock.boat] then
				table.insert(errors, `{w}: unknown boat '{z.unlock.boat}'`)
			end
		end
		if type(z.world) == "table" then
			checkFields(errors, w .. ".world", z.world, {
				origin = "table",
				waterSize = "table",
				shoreWidth = "number",
				groundMaterial = "string",
				shoreMaterial = "string",
				waterColor = "table",
				propDensity = "number",
				trees = "boolean",
				leafColor = "?table",
			})
			color(errors, w .. ".world.waterColor", z.world.waterColor)
			local o, ws = z.world.origin, z.world.waterSize
			if
				type(o) == "table"
				and type(ws) == "table"
				and type(z.world.shoreWidth) == "number"
			then
				if o[1] % 4 ~= 0 or o[2] ~= 0 or o[3] ~= 0 then
					table.insert(
						errors,
						`{w}: world.origin must be (multiple of 4, 0, 0); zones sit along X`
					)
				end
				if ws[1] % 8 ~= 0 or ws[2] % 8 ~= 0 or z.world.shoreWidth % 8 ~= 0 then
					table.insert(
						errors,
						`{w}: waterSize and shoreWidth must be multiples of 8 (voxel grid)`
					)
				end
			end
			if z.world.leafColor ~= nil then
				color(errors, w .. ".world.leafColor", z.world.leafColor)
			end
		end
	end
	-- Neighbouring zones' ground rings must not overlap (a ring would cover
	-- the next zone's lake).
	for i = 2, #data.ZoneList do
		local a, b = data.ZoneList[i - 1], data.ZoneList[i]
		local ok = type(a.world) == "table"
			and type(b.world) == "table"
			and type(a.world.origin) == "table"
			and type(b.world.origin) == "table"
		if ok then
			local function half(z: any): number
				return z.world.waterSize[1] / 2 + z.world.shoreWidth + Config.ZONE_RING
			end
			if a.world.origin[1] + half(a) > b.world.origin[1] - half(b) then
				table.insert(
					errors,
					`Zones: '{a.id}' and '{b.id}' overlap; move '{b.id}' further along X`
				)
			end
		end
	end
	local firstZone = data.ZoneList[1]
	if
		firstZone
		and (firstZone.unlock.level > 1 or firstZone.unlock.coins > 0 or firstZone.unlock.boat)
	then
		table.insert(
			errors,
			`Zones: the first zone '{firstZone.id}' must be free and unlocked at level 1`
		)
	end

	-- Events
	local events = uniqueIds(errors, "Events", data.EventList)
	for _, e in data.EventList do
		local w = `Event '{e.id}'`
		checkFields(errors, w, e, {
			id = "string",
			name = "string",
			description = "string",
			anchorUnix = "number",
			periodHours = "number",
			durationHours = "number",
			luck = "number",
			variants = "table",
			communityGoal = "?table",
			leaderboard = "boolean",
			pointsPerCatch = "table",
		})
		if type(e.durationHours) == "number" and type(e.periodHours) == "number" then
			if e.durationHours <= 0 or e.durationHours > e.periodHours then
				table.insert(errors, `{w}: durationHours must be > 0 and <= periodHours`)
			end
		end
		if type(e.variants) == "table" then
			for _, vid in e.variants do
				local v = variants[vid]
				if not v then
					table.insert(errors, `{w}: unknown variant '{vid}'`)
				elseif not v.eventOnly then
					table.insert(errors, `{w}: variant '{vid}' is not eventOnly`)
				end
			end
		end
		if type(e.communityGoal) == "table" then
			checkFields(errors, w .. ".communityGoal", e.communityGoal, {
				metric = "string",
				target = "number",
				rewardCoins = "number",
			})
			if not GOAL_METRICS[e.communityGoal.metric] then
				table.insert(
					errors,
					`{w}: unknown community goal metric '{e.communityGoal.metric}'`
				)
			end
		end
		if type(e.pointsPerCatch) == "table" then
			for rid in e.pointsPerCatch do
				if not rarities[rid] then
					table.insert(errors, `{w}: pointsPerCatch has unknown rarity '{rid}'`)
				end
			end
		end
	end

	-- Fish
	uniqueIds(errors, "Fish", data.FishList)
	for _, f in data.FishList do
		local w = `Fish '{f.id}'`
		checkFields(errors, w, f, {
			id = "string",
			name = "string",
			rarity = "string",
			zones = "table",
			times = "?table",
			weather = "?table",
			eventId = "?string",
			basePrice = "number",
			minWeight = "number",
			maxWeight = "number",
			icon = "string",
			description = "string",
		})
		if not rarities[f.rarity] then
			table.insert(errors, `{w}: unknown rarity '{f.rarity}'`)
		end
		if type(f.zones) == "table" then
			if #f.zones == 0 then
				table.insert(errors, `{w}: must list at least one zone`)
			end
			for _, zid in f.zones do
				if not zones[zid] then
					table.insert(errors, `{w}: unknown zone '{zid}'`)
				end
			end
		end
		if type(f.times) == "table" then
			for _, t in f.times do
				if not TIMES[t] then
					table.insert(errors, `{w}: unknown time '{t}'`)
				end
			end
		end
		if type(f.weather) == "table" then
			for _, wid in f.weather do
				if not weather[wid] then
					table.insert(errors, `{w}: unknown weather '{wid}'`)
				end
			end
		end
		if f.eventId and not events[f.eventId] then
			table.insert(errors, `{w}: unknown event '{f.eventId}'`)
		end
		if type(f.minWeight) == "number" and type(f.maxWeight) == "number" then
			if f.minWeight <= 0 or f.maxWeight < f.minWeight then
				table.insert(errors, `{w}: need 0 < minWeight <= maxWeight`)
			end
		end
		if type(f.basePrice) == "number" and f.basePrice <= 0 then
			table.insert(errors, `{w}: basePrice must be > 0`)
		end
	end

	-- Every zone must always have something to catch.
	for zid in zones do
		local ok = false
		for _, f in data.FishList do
			if
				f.rarity == "Common"
				and f.times == nil
				and f.weather == nil
				and f.eventId == nil
				and type(f.zones) == "table"
				and table.find(f.zones, zid)
			then
				ok = true
				break
			end
		end
		if not ok then
			table.insert(
				errors,
				`Zone '{zid}': needs a Common fish with no time, weather or event limits`
			)
		end
	end

	-- Rods / baits
	uniqueIds(errors, "Rods", data.RodList)
	uniqueIds(errors, "Baits", data.BaitList)
	for _, r in data.RodList do
		local w = `Rod '{r.id}'`
		checkFields(errors, w, r, {
			id = "string",
			name = "string",
			order = "number",
			price = "number",
			levelRequired = "number",
			luck = "number",
			control = "number",
			biteSpeed = "number",
			maxWeight = "number",
			look = "table",
		})
		nonNegative(errors, w, r, { "price", "levelRequired", "luck", "control" })
		if type(r.look) == "table" then
			checkFields(
				errors,
				w .. ".look",
				r.look,
				{ color = "table", accent = "table", length = "number", glow = "boolean" }
			)
			color(errors, w .. ".look.color", r.look.color)
			color(errors, w .. ".look.accent", r.look.accent)
			if type(r.look.length) == "number" and (r.look.length < 4 or r.look.length > 14) then
				table.insert(errors, `{w}: look.length must be 4..14 studs`)
			end
		end
		if type(r.biteSpeed) == "number" and r.biteSpeed <= 0 then
			table.insert(errors, `{w}: biteSpeed must be > 0`)
		end
	end
	if data.RodList[1] and data.RodList[1].price ~= 0 then
		table.insert(errors, "Rods: the first rod must be free (it is the starting rod)")
	end
	for _, b in data.BaitList do
		local w = `Bait '{b.id}'`
		checkFields(errors, w, b, {
			id = "string",
			name = "string",
			order = "number",
			price = "number",
			packSize = "number",
			levelRequired = "number",
			luck = "number",
			biteSpeed = "number",
			rarityBoost = "?table",
		})
		nonNegative(errors, w, b, { "price", "levelRequired", "luck" })
		if type(b.packSize) == "number" and (b.packSize < 1 or b.packSize % 1 ~= 0) then
			table.insert(errors, `{w}: packSize must be a positive integer`)
		end
		if type(b.rarityBoost) == "table" then
			for rid in b.rarityBoost do
				if not rarities[rid] then
					table.insert(errors, `{w}: rarityBoost has unknown rarity '{rid}'`)
				end
			end
		end
	end

	-- Cosmetics
	uniqueIds(errors, "Cosmetics", data.CosmeticList)
	for _, c in data.CosmeticList do
		local w = `Cosmetic '{c.id}'`
		checkFields(errors, w, c, {
			id = "string",
			name = "string",
			kind = "string",
			coinPrice = "?number",
			productKey = "?string",
			color = "table",
			description = "string",
		})
		if not COSMETIC_KINDS[c.kind] then
			table.insert(errors, `{w}: unknown kind '{c.kind}'`)
		end
		if c.productKey and not MonetizationConfig.Products[c.productKey] then
			table.insert(errors, `{w}: unknown product '{c.productKey}'`)
		end
		color(errors, w, c.color)
	end

	-- Monetization grants must reference real cosmetics.
	local cosmeticIds: { [string]: boolean } = {}
	for _, c in data.CosmeticList do
		cosmeticIds[c.id] = true
	end
	for key, product in MonetizationConfig.Products do
		for _, cid in (product.grant.cosmetics or {}) :: { string } do
			if not cosmeticIds[cid] then
				table.insert(errors, `Product '{key}': grants unknown cosmetic '{cid}'`)
			end
		end
		local boost = product.grant.boost
		if boost and not MonetizationConfig.Boosts[boost.id] then
			table.insert(errors, `Product '{key}': grants unknown boost '{boost.id}'`)
		end
	end

	return errors
end

return Schema
