--!strict
-- Drives the day/night cycle and weather from the shared clock and exposes the
-- current conditions to other systems. Lighting replicates to clients; the
-- client reads workspace attributes "TimeOfDay" and "Weather" for the HUD.
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Environment = require(Shared.Logic.Environment)
local Types = require(Shared.Types)

local EnvironmentService = {}

export type Conditions = {
	hours: number,
	timeOfDay: Types.TimeOfDay,
	weather: Types.WeatherDef,
}

local function now(): number
	return workspace:GetServerTimeNow()
end

function EnvironmentService.current(): Conditions
	local t = now()
	local hours = Environment.clockHours(t)
	return {
		hours = hours,
		timeOfDay = Environment.timeOfDay(hours),
		weather = Environment.weatherAt(t, Data.WeatherList),
	}
end

local function apply(c: Conditions)
	Lighting.ClockTime = c.hours
	Lighting.FogEnd = c.weather.fogEnd
	Lighting.FogStart = math.min(c.weather.fogEnd * 0.3, 100)
	local stormy = c.weather.id == "Storm" or c.weather.id == "Rain"
	Lighting.Brightness = if stormy then 1 else 2
	workspace:SetAttribute("TimeOfDay", c.timeOfDay)
	workspace:SetAttribute("Weather", c.weather.id)
	workspace:SetAttribute("ClockHours", math.floor(c.hours * 10) / 10)
end

function EnvironmentService.init()
	Lighting.FogColor = Color3.fromRGB(200, 210, 220)
	apply(EnvironmentService.current())
end

function EnvironmentService.start()
	-- One update per second is plenty for a 20-minute day.
	while true do
		apply(EnvironmentService.current())
		task.wait(1)
	end
end

return EnvironmentService
