--!strict
-- Combines every luck source into one number, with balance caps:
--   * paid boosts can add at most Config.MAX_PAID_LUCK in total
--   * everything together is capped at Config.MAX_TOTAL_LUCK
local Config = require(script.Parent.Parent.Config)
local MonetizationConfig = require(script.Parent.Parent.MonetizationConfig)
local Types = require(script.Parent.Parent.Types)

export type Sources = {
	rod: Types.RodDef?,
	bait: Types.BaitDef?,
	zone: Types.ZoneDef?,
	weather: Types.WeatherDef?,
	events: { Types.EventDef }?,
	boosts: { [string]: number }?, -- boost id -> expiry (unix)
	now: number,
}

export type Breakdown = { total: number, earned: number, paid: number }

local Luck = {}

function Luck.compute(s: Sources): Breakdown
	local earned = 0
	if s.rod then
		earned += s.rod.luck
	end
	if s.bait then
		earned += s.bait.luck
	end
	if s.zone then
		earned += s.zone.luck
	end
	if s.weather then
		earned += s.weather.luck
	end
	for _, event in (s.events or {}) :: { Types.EventDef } do
		earned += event.luck
	end

	local paid, free = 0, 0
	for boostId, expiresAt in (s.boosts or {}) :: { [string]: number } do
		local def = MonetizationConfig.Boosts[boostId]
		if def and expiresAt > s.now then
			if def.paid then
				paid += def.luck
			else
				free += def.luck
			end
		end
	end
	paid = math.min(paid, Config.MAX_PAID_LUCK)
	earned += free

	local total = math.clamp(earned + paid, 0, Config.MAX_TOTAL_LUCK)
	return { total = total, earned = earned, paid = paid }
end

return Luck
