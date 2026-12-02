--!strict
-- Zone progression rules. A zone can be unlocked when the player has the
-- level, owns the required boat and can pay the coins.
local Types = require(script.Parent.Parent.Types)

local ZoneUnlock = {}

export type Check = { ok: boolean, reason: string? }

function ZoneUnlock.check(profile: Types.Profile, zone: Types.ZoneDef): Check
	if profile.zones[zone.id] then
		return { ok = false, reason = "AlreadyUnlocked" }
	end
	if profile.level < zone.unlock.level then
		return { ok = false, reason = "LevelTooLow" }
	end
	if zone.unlock.boat and not profile.boats[zone.unlock.boat] then
		return { ok = false, reason = "BoatRequired" }
	end
	if profile.coins < zone.unlock.coins then
		return { ok = false, reason = "NotEnoughCoins" }
	end
	return { ok = true }
end

function ZoneUnlock.canFish(profile: Types.Profile, zoneId: string): boolean
	return profile.zones[zoneId] == true
end

-- The next locked zone in order, for "what's next" hints in the UI.
function ZoneUnlock.nextZone(profile: Types.Profile, zones: { Types.ZoneDef }): Types.ZoneDef?
	for _, zone in zones do
		if not profile.zones[zone.id] then
			return zone
		end
	end
	return nil
end

return ZoneUnlock
