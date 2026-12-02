--!strict
-- The bite roll: which fish, which variant, how heavy.
--   1. Filter fish by zone, time of day, weather and active events.
--   2. Pick a rarity tier: weight * (1 + luck * luckScaling) * bait boost,
--      considering only tiers that have an available fish.
--   3. Pick a fish uniformly within the tier.
--   4. Roll variants rarest-first (event-only ones need an active event).
--   5. Roll weight, skewed toward the light end; luck nudges it up.
local Rng = require(script.Parent.Rng)
local Types = require(script.Parent.Parent.Types)

export type Context = {
	zoneId: string,
	timeOfDay: Types.TimeOfDay,
	weather: Types.WeatherId,
	activeEvents: { [string]: boolean }, -- event id -> active
	eventVariants: { [string]: boolean }, -- variant ids enabled by active events
	luck: number,
	bait: Types.BaitDef?,
	fish: { Types.FishDef },
	rarities: { [string]: Types.RarityDef },
	variants: { Types.VariantDef },
}

export type Result = {
	fish: Types.FishDef,
	rarity: Types.RarityDef,
	variant: Types.VariantDef,
	weight: number,
}

local FishRoll = {}

local function listAllows(list: { string }?, value: string): boolean
	return list == nil or table.find(list, value) ~= nil
end

function FishRoll.available(ctx: Context): { Types.FishDef }
	local out = {}
	for _, fish in ctx.fish do
		if
			table.find(fish.zones, ctx.zoneId)
			and listAllows(fish.times, ctx.timeOfDay)
			and listAllows(fish.weather, ctx.weather)
			and (fish.eventId == nil or ctx.activeEvents[fish.eventId] == true)
		then
			table.insert(out, fish)
		end
	end
	return out
end

local function tierWeight(ctx: Context, rarity: Types.RarityDef): number
	local w = rarity.weight * (1 + math.max(0, ctx.luck) * rarity.luckScaling)
	local boost = ctx.bait and ctx.bait.rarityBoost
	if boost and boost[rarity.id] then
		w *= boost[rarity.id]
	end
	return w
end

-- Probability of each rarity tier given the context (sums to 1). Used by the
-- UI ("odds") and by tests.
function FishRoll.rarityOdds(ctx: Context): { [string]: number }
	local present: { [string]: boolean } = {}
	for _, fish in FishRoll.available(ctx) do
		present[fish.rarity] = true
	end
	local total = 0
	local weights: { [string]: number } = {}
	for id in present do
		local rarity = ctx.rarities[id]
		if rarity then
			weights[id] = tierWeight(ctx, rarity)
			total += weights[id]
		end
	end
	local odds = {}
	for id, w in weights do
		odds[id] = if total > 0 then w / total else 0
	end
	return odds
end

function FishRoll.rollVariant(ctx: Context, rng: Rng.Rng): Types.VariantDef
	local normal: Types.VariantDef? = nil
	local candidates = {}
	for _, v in ctx.variants do
		if v.id == "Normal" then
			normal = v
		elseif not v.eventOnly or ctx.eventVariants[v.id] then
			table.insert(candidates, v)
		end
	end
	-- Rarest first so a rare variant is never shadowed by a common one.
	table.sort(candidates, function(a, b)
		return a.chance < b.chance
	end)
	local luckFactor = 1 + math.max(0, ctx.luck) * 0.5
	for _, v in candidates do
		if rng.chance(v.chance * luckFactor) then
			return v
		end
	end
	assert(normal, "Variants data must include 'Normal'")
	return normal
end

function FishRoll.rollWeight(
	fish: Types.FishDef,
	variant: Types.VariantDef,
	luck: number,
	rng: Rng.Rng
): number
	-- r^1.6 skews toward light fish; luck shrinks the exponent toward 1.
	local exponent = math.max(1, 1.6 - math.max(0, luck) * 0.2)
	local t = rng.float() ^ exponent
	local kg = fish.minWeight + (fish.maxWeight - fish.minWeight) * t
	kg *= variant.weightMultiplier
	return math.floor(kg * 100 + 0.5) / 100
end

function FishRoll.roll(ctx: Context, rng: Rng.Rng): Result?
	local available = FishRoll.available(ctx)
	if #available == 0 then
		return nil
	end
	local byRarity: { [string]: { Types.FishDef } } = {}
	local tiers: { Types.RarityDef } = {}
	for _, fish in available do
		local rarity = ctx.rarities[fish.rarity]
		if rarity then
			if not byRarity[rarity.id] then
				byRarity[rarity.id] = {}
				table.insert(tiers, rarity)
			end
			table.insert(byRarity[rarity.id], fish)
		end
	end
	table.sort(tiers, function(a, b)
		return a.order < b.order
	end)
	local rarity = rng.pickWeighted(tiers, function(r: Types.RarityDef)
		return tierWeight(ctx, r)
	end)
	if not rarity then
		return nil
	end
	local pool = byRarity[rarity.id]
	local fish = pool[rng.int(1, #pool)]
	local variant = FishRoll.rollVariant(ctx, rng)
	local weight = FishRoll.rollWeight(fish, variant, ctx.luck, rng)
	return { fish = fish, rarity = rarity, variant = variant, weight = weight }
end

return FishRoll
