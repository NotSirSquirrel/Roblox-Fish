--!strict
-- Single entry point for game data: ordered lists plus id -> row lookups.
-- Rows are frozen so nothing can mutate shared data at runtime.
local Types = require(script.Parent.Types)

local function index<T>(rows: { T }): { [string]: T }
	local map: { [string]: T } = {}
	for _, row in rows do
		local id = (row :: any).id :: string
		map[id] = row
		table.freeze(row :: any)
	end
	return table.freeze(map)
end

local function sortByOrder<T>(rows: { T }): { T }
	table.sort(rows, function(a, b)
		return (a :: any).order < (b :: any).order
	end)
	return rows
end

local fish = require(script.Fish) :: { Types.FishDef }
local zones = sortByOrder(require(script.Zones) :: { Types.ZoneDef })
local rods = sortByOrder(require(script.Rods) :: { Types.RodDef })
local baits = sortByOrder(require(script.Baits) :: { Types.BaitDef })
local boats = sortByOrder(require(script.Boats) :: { Types.BoatDef })
local rarities = sortByOrder(require(script.Rarities) :: { Types.RarityDef })
local variants = sortByOrder(require(script.Variants) :: { Types.VariantDef })
local weather = require(script.Weather) :: { Types.WeatherDef }
local events = require(script.Events) :: { Types.EventDef }
local cosmetics = require(script.Cosmetics) :: { Types.CosmeticDef }

local Data = {
	FishList = fish,
	ZoneList = zones,
	RodList = rods,
	BaitList = baits,
	BoatList = boats,
	RarityList = rarities,
	VariantList = variants,
	WeatherList = weather,
	EventList = events,
	CosmeticList = cosmetics,

	Fish = index(fish),
	Zones = index(zones),
	Rods = index(rods),
	Baits = index(baits),
	Boats = index(boats),
	Rarities = index(rarities),
	Variants = index(variants),
	Weather = index(weather),
	Events = index(events),
	Cosmetics = index(cosmetics),
}

return table.freeze(Data)
