--!strict
-- Text formatting helpers for the UI.

local Format = {}

function Format.number(n: number): string
	local s = tostring(math.floor(n))
	local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
	if out:sub(1, 1) == "," then
		out = out:sub(2)
	end
	return out
end

function Format.coins(n: number): string
	return Format.number(n) .. " c"
end

function Format.kg(kg: number): string
	if kg < 1 then
		return string.format("%d g", math.floor(kg * 1000 + 0.5))
	end
	return string.format("%.2f kg", kg)
end

function Format.duration(seconds: number): string
	seconds = math.max(0, math.floor(seconds))
	local d = math.floor(seconds / 86400)
	local h = math.floor(seconds % 86400 / 3600)
	local m = math.floor(seconds % 3600 / 60)
	if d > 0 then
		return string.format("%dd %dh", d, h)
	elseif h > 0 then
		return string.format("%dh %dm", h, m)
	end
	return string.format("%dm %ds", m, seconds % 60)
end

-- Friendly text for server error codes.
local ERRORS: { [string]: string } = {
	NotEnoughCoins = "Not enough coins.",
	LevelTooLow = "Your level is too low.",
	AlreadyOwned = "You already own that.",
	BagFull = "Your bag is full. Sell some fish!",
	ZoneLocked = "That zone is locked.",
	AlreadyUnlocked = "Already unlocked.",
	BoatRequired = "You need a boat to reach this zone.",
	NotWater = "Cast into the water.",
	Busy = "Finish fishing first.",
	NoRod = "Equip your fishing rod first (press 1).",
	TooFar = "That's too far to cast.",
	AlreadyFishing = "You're already fishing.",
	RateLimited = "Slow down a little!",
	NotForSale = "That can't be bought with coins.",
	NothingToClaim = "No reward to claim yet.",
	Locked = "That fish is locked.",
	NoPass = "You need the Auto Reel pass.",
	NotLoaded = "Still loading your data...",
}

function Format.error(code: string?): string
	return code and ERRORS[code] or "Something went wrong."
end

return Format
