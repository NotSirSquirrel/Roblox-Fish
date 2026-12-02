--!strict
-- Every change to a profile goes through here. Pure functions over a profile
-- table: validate, then mutate, then return { ok, err }. The server calls these
-- after it has validated remote arguments; tests call them directly.
--
-- Balance guard: nothing here lets coins or purchases skip level requirements.
local Collection = require(script.Parent.Collection)
local Config = require(script.Parent.Parent.Config)
local Economy = require(script.Parent.Economy)
local MonetizationConfig = require(script.Parent.Parent.MonetizationConfig)
local Types = require(script.Parent.Parent.Types)
local ZoneUnlock = require(script.Parent.ZoneUnlock)

type Profile = Types.Profile
export type Result = { ok: boolean, err: string? }

-- The data tables ProfileOps needs (Data module, or a fixture in tests).
export type DataSet = {
	Fish: { [string]: Types.FishDef },
	FishList: { Types.FishDef },
	Rarities: { [string]: Types.RarityDef },
	Variants: { [string]: Types.VariantDef },
	Rods: { [string]: Types.RodDef },
	Baits: { [string]: Types.BaitDef },
	Boats: { [string]: Types.BoatDef },
	Zones: { [string]: Types.ZoneDef },
	Cosmetics: { [string]: Types.CosmeticDef },
	Events: { [string]: Types.EventDef },
}

local ProfileOps = {}

local OK: Result = table.freeze({ ok = true })

local function fail(err: string): Result
	return { ok = false, err = err }
end

local function isWhole(n: number): boolean
	return n == n and n % 1 == 0 and n > -math.huge and n < math.huge
end

-- ===== Coins / XP =====

function ProfileOps.addCoins(profile: Profile, amount: number)
	assert(isWhole(amount) and amount >= 0, "addCoins expects a non-negative integer")
	profile.coins += amount
	profile.stats.totalEarned += amount
end

function ProfileOps.spendCoins(profile: Profile, amount: number): boolean
	assert(isWhole(amount) and amount >= 0, "spendCoins expects a non-negative integer")
	if profile.coins < amount then
		return false
	end
	profile.coins -= amount
	return true
end

-- Adds XP, applies level-ups and their coin rewards. Returns levels gained.
function ProfileOps.addXp(profile: Profile, amount: number): number
	profile.xp += math.max(0, math.floor(amount))
	local newLevel = Economy.levelFromXp(profile.xp)
	local gained = newLevel - profile.level
	for lvl = profile.level + 1, newLevel do
		ProfileOps.addCoins(profile, Economy.levelUpReward(lvl))
	end
	profile.level = math.max(profile.level, newLevel)
	return math.max(0, gained)
end

-- ===== Bag & catches =====

function ProfileOps.bagCapacity(passes: { [string]: boolean }): number
	local cap = Config.BASE_BAG_CAPACITY
	if passes.ExtraBag then
		cap += Config.EXTRA_BAG_CAPACITY
	end
	return cap
end

function ProfileOps.nextUid(profile: Profile): string
	profile.uidCounter += 1
	return tostring(profile.uidCounter)
end

export type CatchInfo = {
	fish: CaughtFishLike,
	record: Collection.RecordResult,
	xp: number,
	levelsGained: number,
}
type CaughtFishLike = Types.CaughtFish

-- Records a successful catch: bag, collection, XP, stats.
function ProfileOps.addCatch(
	profile: Profile,
	data: DataSet,
	fishId: string,
	variantId: string,
	weight: number,
	capacity: number,
	now: number
): (Result, CatchInfo?)
	local fish = data.Fish[fishId]
	local variant = data.Variants[variantId]
	if not fish or not variant then
		return fail("UnknownFish"), nil
	end
	if #profile.bag >= capacity then
		return fail("BagFull"), nil
	end
	local entry: Types.CaughtFish = {
		uid = ProfileOps.nextUid(profile),
		fishId = fishId,
		variant = variantId,
		weight = weight,
		caughtAt = now,
		locked = false,
	}
	table.insert(profile.bag, entry)
	local record = Collection.record(profile.collection, fishId, variantId, weight, now)
	local rarity = data.Rarities[fish.rarity]
	local xp = Economy.catchXp(rarity, variant, record.newSpecies)
	local levels = ProfileOps.addXp(profile, xp)
	profile.stats.totalCatches += 1
	return OK, { fish = entry, record = record, xp = xp, levelsGained = levels }
end

local function findBagIndex(profile: Profile, uid: string): number?
	for i, fish in profile.bag do
		if fish.uid == uid then
			return i
		end
	end
	return nil
end

function ProfileOps.priceOf(data: DataSet, fish: Types.CaughtFish): number
	local def = data.Fish[fish.fishId]
	local variant = data.Variants[fish.variant]
	if not def or not variant then
		return 0
	end
	return Economy.sellPrice(def, data.Rarities[def.rarity], variant, fish.weight)
end

function ProfileOps.sellFish(profile: Profile, data: DataSet, uid: string): (Result, number)
	local i = findBagIndex(profile, uid)
	if not i then
		return fail("NotInBag"), 0
	end
	local fish = profile.bag[i]
	if fish.locked then
		return fail("Locked"), 0
	end
	local price = ProfileOps.priceOf(data, fish)
	table.remove(profile.bag, i)
	ProfileOps.addCoins(profile, price)
	return OK, price
end

-- Sells every unlocked fish. Returns coins earned and count sold.
function ProfileOps.sellAll(profile: Profile, data: DataSet): (number, number)
	local kept: { Types.CaughtFish } = {}
	local earned, sold = 0, 0
	for _, fish in profile.bag do
		if fish.locked then
			table.insert(kept, fish)
		else
			earned += ProfileOps.priceOf(data, fish)
			sold += 1
		end
	end
	profile.bag = kept
	ProfileOps.addCoins(profile, earned)
	return earned, sold
end

function ProfileOps.setLocked(profile: Profile, uid: string, locked: boolean): Result
	local i = findBagIndex(profile, uid)
	if not i then
		return fail("NotInBag")
	end
	profile.bag[i].locked = locked
	return OK
end

-- ===== Gear =====

function ProfileOps.buyRod(profile: Profile, data: DataSet, rodId: string): Result
	local rod = data.Rods[rodId]
	if not rod then
		return fail("UnknownItem")
	end
	if profile.rods[rodId] then
		return fail("AlreadyOwned")
	end
	if profile.level < rod.levelRequired then
		return fail("LevelTooLow")
	end
	if not ProfileOps.spendCoins(profile, rod.price) then
		return fail("NotEnoughCoins")
	end
	profile.rods[rodId] = true
	profile.equippedRod = rodId
	return OK
end

function ProfileOps.equipRod(profile: Profile, data: DataSet, rodId: string): Result
	if not data.Rods[rodId] or not profile.rods[rodId] then
		return fail("NotOwned")
	end
	profile.equippedRod = rodId
	return OK
end

function ProfileOps.buyBait(profile: Profile, data: DataSet, baitId: string, packs: number): Result
	local bait = data.Baits[baitId]
	if not bait then
		return fail("UnknownItem")
	end
	if not isWhole(packs) or packs < 1 or packs > 10 then
		return fail("BadAmount")
	end
	if profile.level < bait.levelRequired then
		return fail("LevelTooLow")
	end
	if not ProfileOps.spendCoins(profile, bait.price * packs) then
		return fail("NotEnoughCoins")
	end
	profile.baits[baitId] = (profile.baits[baitId] or 0) + bait.packSize * packs
	if profile.equippedBait == nil then
		profile.equippedBait = baitId
	end
	return OK
end

-- baitId nil = fish without bait.
function ProfileOps.equipBait(profile: Profile, data: DataSet, baitId: string?): Result
	if baitId ~= nil and (not data.Baits[baitId] or (profile.baits[baitId] or 0) <= 0) then
		return fail("NotOwned")
	end
	profile.equippedBait = baitId
	return OK
end

-- Consumes one of the equipped bait. Returns the bait used (nil = none).
function ProfileOps.consumeBait(profile: Profile, data: DataSet): Types.BaitDef?
	local baitId = profile.equippedBait
	if not baitId then
		return nil
	end
	local count = profile.baits[baitId] or 0
	if count <= 0 then
		return nil
	end
	profile.baits[baitId] = count - 1
	return data.Baits[baitId]
end

function ProfileOps.equippedBaitDef(profile: Profile, data: DataSet): Types.BaitDef?
	local baitId = profile.equippedBait
	if baitId and (profile.baits[baitId] or 0) > 0 then
		return data.Baits[baitId]
	end
	return nil
end

function ProfileOps.buyBoat(profile: Profile, data: DataSet, boatId: string): Result
	local boat = data.Boats[boatId]
	if not boat then
		return fail("UnknownItem")
	end
	if profile.boats[boatId] then
		return fail("AlreadyOwned")
	end
	if profile.level < boat.levelRequired then
		return fail("LevelTooLow")
	end
	if not ProfileOps.spendCoins(profile, boat.price) then
		return fail("NotEnoughCoins")
	end
	profile.boats[boatId] = true
	profile.equippedBoat = boatId
	return OK
end

function ProfileOps.unlockZone(profile: Profile, data: DataSet, zoneId: string): Result
	local zone = data.Zones[zoneId]
	if not zone then
		return fail("UnknownZone")
	end
	local check = ZoneUnlock.check(profile, zone)
	if not check.ok then
		return fail(check.reason or "Locked")
	end
	assert(ProfileOps.spendCoins(profile, zone.unlock.coins), "coins checked by ZoneUnlock.check")
	profile.zones[zoneId] = true
	return OK
end

function ProfileOps.travel(profile: Profile, data: DataSet, zoneId: string): Result
	if not data.Zones[zoneId] or not profile.zones[zoneId] then
		return fail("ZoneLocked")
	end
	profile.currentZone = zoneId
	return OK
end

-- ===== Cosmetics =====

function ProfileOps.buyCosmeticWithCoins(
	profile: Profile,
	data: DataSet,
	cosmeticId: string
): Result
	local cosmetic = data.Cosmetics[cosmeticId]
	if not cosmetic or cosmetic.coinPrice == nil then
		return fail("NotForSale")
	end
	if profile.cosmetics[cosmeticId] then
		return fail("AlreadyOwned")
	end
	if not ProfileOps.spendCoins(profile, cosmetic.coinPrice) then
		return fail("NotEnoughCoins")
	end
	profile.cosmetics[cosmeticId] = true
	return OK
end

function ProfileOps.equipCosmetic(profile: Profile, data: DataSet, cosmeticId: string): Result
	local cosmetic = data.Cosmetics[cosmeticId]
	if not cosmetic or not profile.cosmetics[cosmeticId] then
		return fail("NotOwned")
	end
	profile.equippedCosmetics[cosmetic.kind] = cosmeticId
	return OK
end

-- ===== Purchases =====

function ProfileOps.hasReceipt(profile: Profile, purchaseId: string): boolean
	return table.find(profile.receipts, purchaseId) ~= nil
end

-- Grants a developer product. Idempotent per purchaseId: a receipt that was
-- already granted returns ok without granting again.
function ProfileOps.grantProduct(
	profile: Profile,
	productKey: string,
	purchaseId: string,
	now: number
): Result
	local product = MonetizationConfig.Products[productKey]
	if not product then
		return fail("UnknownProduct")
	end
	if ProfileOps.hasReceipt(profile, purchaseId) then
		return OK
	end
	-- One-time products are hidden client-side once owned. If one is bought
	-- twice anyway (double prompt), grant it again: the buyer paid for it.
	local grant = product.grant
	if grant.coins then
		ProfileOps.addCoins(profile, grant.coins)
	end
	for _, cosmeticId in (grant.cosmetics or {}) :: { string } do
		profile.cosmetics[cosmeticId] = true
	end
	if grant.boost then
		local current = profile.boosts[grant.boost.id] or 0
		-- Extending an active boost adds time; it never stacks strength.
		profile.boosts[grant.boost.id] = math.max(current, now) + grant.boost.seconds
	end
	if productKey == "StarterPack" then
		profile.starterPackClaimed = true
	end
	table.insert(profile.receipts, purchaseId)
	while #profile.receipts > Config.MAX_RECEIPT_HISTORY do
		table.remove(profile.receipts, 1)
	end
	return OK
end

function ProfileOps.pruneBoosts(profile: Profile, now: number)
	for id, expiresAt in profile.boosts do
		if expiresAt <= now then
			profile.boosts[id] = nil
		end
	end
end

-- ===== Events =====

function ProfileOps.eventEntry(profile: Profile, instanceKey: string)
	local entry = profile.events[instanceKey]
	if not entry then
		entry = { points = 0, contributed = 0, claimed = false }
		profile.events[instanceKey] = entry
	end
	return entry
end

-- Keeps only the given instance keys (old event progress is dropped).
function ProfileOps.pruneEvents(profile: Profile, keep: { [string]: boolean })
	for key in profile.events do
		if not keep[key] then
			profile.events[key] = nil
		end
	end
end

return ProfileOps
