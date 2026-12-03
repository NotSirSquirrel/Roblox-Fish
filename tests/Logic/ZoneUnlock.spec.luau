--!strict
local Data = require(Shared.Data)
local ProfileSchema = require(Shared.Logic.ProfileSchema)
local ZoneUnlock = require(Shared.Logic.ZoneUnlock)

describe("ZoneUnlock", function()
	it("reports the first missing requirement in order: level, boat, coins", function()
		local p = ProfileSchema.default() :: any
		local zone = Data.Zones.CoralLagoon
		expect(ZoneUnlock.check(p, zone).reason).toBe("LevelTooLow")
		p.level = zone.unlock.level
		expect(ZoneUnlock.check(p, zone).reason).toBe("BoatRequired")
		p.boats.Rowboat = true
		p.coins = 0
		expect(ZoneUnlock.check(p, zone).reason).toBe("NotEnoughCoins")
		p.coins = zone.unlock.coins
		expect(ZoneUnlock.check(p, zone).ok).toBe(true)
	end)

	it("starting zone is unlocked by default", function()
		local p = ProfileSchema.default()
		expect(ZoneUnlock.canFish(p, Data.ZoneList[1].id)).toBe(true)
		expect(ZoneUnlock.check(p, Data.ZoneList[1]).reason).toBe("AlreadyUnlocked")
	end)

	it("nextZone returns the first locked zone", function()
		local p = ProfileSchema.default()
		local nextZone = ZoneUnlock.nextZone(p, Data.ZoneList)
		expect(nextZone and nextZone.id).toBe("MossyMarsh")
	end)
end)

return nil
