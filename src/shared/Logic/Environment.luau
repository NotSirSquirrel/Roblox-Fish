--!strict
-- Time of day and weather from a shared clock. Every server computes the same
-- answer for the same unix time, so fish availability is consistent and
-- testable. The server passes workspace:GetServerTimeNow().
local Config = require(script.Parent.Parent.Config)
local Rng = require(script.Parent.Rng)
local Types = require(script.Parent.Parent.Types)

local Environment = {}

-- In-game clock hour (0-24) for a unix time.
function Environment.clockHours(now: number, dayLength: number?): number
	local length = dayLength or Config.DAY_LENGTH
	local phase = (now % length) / length
	return phase * 24
end

function Environment.timeOfDay(hours: number): Types.TimeOfDay
	if hours >= 5 and hours < 8 then
		return "Dawn"
	elseif hours >= 8 and hours < 17 then
		return "Day"
	elseif hours >= 17 and hours < 20 then
		return "Dusk"
	end
	return "Night"
end

function Environment.timeOfDayAt(now: number, dayLength: number?): Types.TimeOfDay
	return Environment.timeOfDay(Environment.clockHours(now, dayLength))
end

function Environment.weatherSlot(now: number, slotLength: number?): number
	return math.floor(now / (slotLength or Config.WEATHER_SLOT))
end

function Environment.weatherAt(
	now: number,
	weatherList: { Types.WeatherDef },
	slotLength: number?
): Types.WeatherDef
	local slot = Environment.weatherSlot(now, slotLength)
	local rng = Rng.new(Rng.hash("weather:" .. slot))
	local picked = rng.pickWeighted(weatherList, function(w: Types.WeatherDef)
		return w.weight
	end)
	return picked or weatherList[1]
end

-- Seconds until the weather can next change.
function Environment.secondsToNextWeather(now: number, slotLength: number?): number
	local length = slotLength or Config.WEATHER_SLOT
	return length - (now % length)
end

return Environment
