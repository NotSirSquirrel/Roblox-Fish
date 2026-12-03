--!strict
local Data = require(Shared.Data)
local MonetizationConfig = require(Shared.MonetizationConfig)
local ProfileOps = require(Shared.Logic.ProfileOps)
local ProfileSchema = require(Shared.Logic.ProfileSchema)

local profile: any
beforeEach(function()
	profile = ProfileSchema.default()
end)

describe("ProfileOps catches and selling", function()
	it("adds catches to bag and collection, grants XP", function()
		local res, info = ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 10, 0)
		expect(res.ok).toBe(true)
		expect(#profile.bag).toBe(1)
		expect(profile.collection.ReedPerch.caught).toBe(1)
		expect(info and info.record.newSpecies).toBe(true)
		expect(profile.xp).toBeGreaterThan(0)
		expect(profile.stats.totalCatches).toBe(1)
	end)

	it("refuses when the bag is full", function()
		for _ = 1, 2 do
			ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 2, 0)
		end
		local res = ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 2, 0)
		expect(res.err).toBe("BagFull")
	end)

	it("refuses unknown fish", function()
		expect(ProfileOps.addCatch(profile, Data, "Shark", "Normal", 1, 10, 0).ok).toBe(false)
	end)

	it("sells a fish for its price and removes it", function()
		ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 10, 0)
		local uid = profile.bag[1].uid
		local expected = ProfileOps.priceOf(Data, profile.bag[1])
		local coins = profile.coins
		local res, price = ProfileOps.sellFish(profile, Data, uid)
		expect(res.ok).toBe(true)
		expect(price).toBe(expected)
		expect(profile.coins).toBe(coins + expected)
		expect(#profile.bag).toBe(0)
		expect(ProfileOps.sellFish(profile, Data, uid).err).toBe("NotInBag")
	end)

	it("locked fish are kept by sellFish and sellAll", function()
		for _ = 1, 3 do
			ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 10, 0)
		end
		local keep = profile.bag[2].uid
		ProfileOps.setLocked(profile, keep, true)
		expect(ProfileOps.sellFish(profile, Data, keep).err).toBe("Locked")
		local _, sold = ProfileOps.sellAll(profile, Data)
		expect(sold).toBe(2)
		expect(#profile.bag).toBe(1)
		expect(profile.bag[1].uid).toBe(keep)
	end)

	it("uids are unique", function()
		local seen = {}
		for _ = 1, 20 do
			ProfileOps.addCatch(profile, Data, "ReedPerch", "Normal", 1, 50, 0)
		end
		for _, f in profile.bag do
			expect(seen[f.uid]).toBe(nil)
			seen[f.uid] = true
		end
	end)
end)

describe("ProfileOps levels", function()
	it("level-ups grant coin rewards", function()
		local coins = profile.coins
		local gained = ProfileOps.addXp(profile, 100000)
		expect(gained).toBeGreaterThan(0)
		expect(profile.level).toBe(1 + gained)
		expect(profile.coins).toBeGreaterThan(coins)
	end)
end)

describe("ProfileOps gear", function()
	it("rods need level and coins, and equip on purchase", function()
		expect(ProfileOps.buyRod(profile, Data, "FiberglassRod").err).toBe("LevelTooLow")
		profile.level = 5
		expect(ProfileOps.buyRod(profile, Data, "FiberglassRod").err).toBe("NotEnoughCoins")
		profile.coins = 10000
		expect(ProfileOps.buyRod(profile, Data, "FiberglassRod").ok).toBe(true)
		expect(profile.equippedRod).toBe("FiberglassRod")
		expect(profile.coins).toBe(10000 - Data.Rods.FiberglassRod.price)
		expect(ProfileOps.buyRod(profile, Data, "FiberglassRod").err).toBe("AlreadyOwned")
		expect(ProfileOps.equipRod(profile, Data, "WillowRod").ok).toBe(true)
		expect(ProfileOps.equipRod(profile, Data, "CarbonProRod").ok).toBe(false)
	end)

	it("coins alone never skip level requirements (balance)", function()
		profile.coins = 1e9
		expect(ProfileOps.buyRod(profile, Data, "CarbonProRod").err).toBe("LevelTooLow")
		expect(ProfileOps.buyBoat(profile, Data, "Rowboat").err).toBe("LevelTooLow")
		expect(ProfileOps.unlockZone(profile, Data, "MistyLake").err).toBe("LevelTooLow")
	end)

	it("bait packs add counts and are consumed one at a time", function()
		profile.coins = 1000
		local before = profile.baits.Worm
		expect(ProfileOps.buyBait(profile, Data, "Worm", 2).ok).toBe(true)
		expect(profile.baits.Worm).toBe(before + 20)
		expect(ProfileOps.buyBait(profile, Data, "Worm", 0).err).toBe("BadAmount")
		expect(ProfileOps.buyBait(profile, Data, "Worm", 1.5).err).toBe("BadAmount")
		expect(ProfileOps.consumeBait(profile, Data)).toBe(Data.Baits.Worm)
		expect(profile.baits.Worm).toBe(before + 19)
	end)

	it("no bait left means fishing baitless", function()
		profile.baits.Worm = 0
		expect(ProfileOps.consumeBait(profile, Data)).toBe(nil)
		expect(ProfileOps.equippedBaitDef(profile, Data)).toBe(nil)
		expect(ProfileOps.equipBait(profile, Data, "Worm").err).toBe("NotOwned")
		expect(ProfileOps.equipBait(profile, Data, nil).ok).toBe(true)
	end)

	it("zone unlock needs level, boat and coins; travel needs unlock", function()
		profile.level = 14
		profile.coins = 100000
		expect(ProfileOps.unlockZone(profile, Data, "CoralLagoon").err).toBe("BoatRequired")
		expect(ProfileOps.travel(profile, Data, "CoralLagoon").err).toBe("ZoneLocked")
		expect(ProfileOps.buyBoat(profile, Data, "Rowboat").ok).toBe(true)
		expect(ProfileOps.unlockZone(profile, Data, "CoralLagoon").ok).toBe(true)
		expect(ProfileOps.unlockZone(profile, Data, "CoralLagoon").err).toBe("AlreadyUnlocked")
		expect(ProfileOps.travel(profile, Data, "CoralLagoon").ok).toBe(true)
		expect(profile.currentZone).toBe("CoralLagoon")
	end)

	it("a coins-only zone unlocks without a boat", function()
		profile.level = 3
		profile.coins = 400
		expect(ProfileOps.unlockZone(profile, Data, "MossyMarsh").ok).toBe(true)
		expect(profile.coins).toBe(0)
	end)
end)

describe("ProfileOps cosmetics", function()
	it(
		"coin cosmetics can be bought and equipped; robux ones cannot be bought with coins",
		function()
			profile.coins = 5000
			expect(ProfileOps.buyCosmeticWithCoins(profile, Data, "BobberDuck").ok).toBe(true)
			expect(ProfileOps.equipCosmetic(profile, Data, "BobberDuck").ok).toBe(true)
			expect(profile.equippedCosmetics.Bobber).toBe("BobberDuck")
			expect(ProfileOps.buyCosmeticWithCoins(profile, Data, "RodAurora").err).toBe(
				"NotForSale"
			)
			expect(ProfileOps.equipCosmetic(profile, Data, "RodAurora").err).toBe("NotOwned")
		end
	)
end)

describe("ProfileOps purchases", function()
	it("starter pack grants coins, cosmetic and boost once per receipt", function()
		local coins = profile.coins
		expect(ProfileOps.grantProduct(profile, "StarterPack", "r1", 100).ok).toBe(true)
		local grant = MonetizationConfig.Products.StarterPack.grant
		expect(profile.coins).toBe(coins + (grant.coins :: number))
		expect(profile.cosmetics.BobberSunny).toBe(true)
		expect(profile.boosts.LuckyCharm).toBe(100 + 30 * 60)
		expect(profile.starterPackClaimed).toBe(true)
		-- Same receipt again (Roblox retry): no double grant.
		expect(ProfileOps.grantProduct(profile, "StarterPack", "r1", 100).ok).toBe(true)
		expect(profile.coins).toBe(coins + (grant.coins :: number))
	end)

	it("boosts extend duration instead of stacking strength", function()
		ProfileOps.grantProduct(profile, "LuckyCharm", "a", 0)
		ProfileOps.grantProduct(profile, "LuckyCharm", "b", 10)
		expect(profile.boosts.LuckyCharm).toBe(3600)
	end)

	it("receipt history is bounded", function()
		for i = 1, 80 do
			ProfileOps.grantProduct(profile, "CoinsSmall", "id" .. i, 0)
		end
		expect(#profile.receipts).toBeAtMost(50)
		expect(ProfileOps.hasReceipt(profile, "id80")).toBe(true)
	end)

	it("unknown products fail", function()
		expect(ProfileOps.grantProduct(profile, "Nope", "x", 0).ok).toBe(false)
	end)

	it("pruneBoosts removes expired boosts", function()
		profile.boosts = { LuckyCharm = 5 }
		ProfileOps.pruneBoosts(profile, 10)
		expect(profile.boosts.LuckyCharm).toBe(nil)
	end)
end)

return nil
