--!strict
-- Prices, XP and level curve. All economy numbers flow through here.
local Types = require(script.Parent.Parent.Types)

local Economy = {}

Economy.MAX_LEVEL = 100

-- Sell value: base * rarity * variant * size factor (0.75 at min weight,
-- 1.25 at max weight; giants go beyond). Always at least 1 coin.
function Economy.sellPrice(
	fish: Types.FishDef,
	rarity: Types.RarityDef,
	variant: Types.VariantDef,
	weight: number
): number
	local span = fish.maxWeight - fish.minWeight
	local baseWeight = weight / math.max(variant.weightMultiplier, 1e-6)
	local t = if span > 0 then (baseWeight - fish.minWeight) / span else 0.5
	local sizeFactor = 0.75 + 0.5 * math.clamp(t, 0, 1)
	sizeFactor *= math.max(1, variant.weightMultiplier) ^ 0.5
	local price = fish.basePrice * rarity.priceMultiplier * variant.priceMultiplier * sizeFactor
	return math.max(1, math.floor(price + 0.5))
end

function Economy.catchXp(
	rarity: Types.RarityDef,
	variant: Types.VariantDef,
	isNewSpecies: boolean
): number
	local xp = rarity.xp
	if variant.id ~= "Normal" then
		xp *= 1.5
	end
	if isNewSpecies then
		xp *= 2
	end
	return math.floor(xp)
end

-- Total XP needed to reach `level` from level 1.
function Economy.xpForLevel(level: number): number
	if level <= 1 then
		return 0
	end
	local n = level - 1
	return math.floor(60 * n ^ 1.55 + 40 * n)
end

function Economy.levelFromXp(xp: number): number
	local level = 1
	while level < Economy.MAX_LEVEL and xp >= Economy.xpForLevel(level + 1) do
		level += 1
	end
	return level
end

-- XP still needed to reach the next level (0 at max level).
function Economy.xpToNext(xp: number): number
	local level = Economy.levelFromXp(xp)
	if level >= Economy.MAX_LEVEL then
		return 0
	end
	return Economy.xpForLevel(level + 1) - xp
end

-- Coins for levelling up: a small reward so early upgrades feel reachable.
function Economy.levelUpReward(level: number): number
	return 25 * level
end

return Economy
