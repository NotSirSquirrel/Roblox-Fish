--!strict
local Data = require(Shared.Data)
local Schema = require(Shared.Logic.Schema)

local function clone(list)
	local out = {}
	for i, row in list do
		out[i] = table.clone(row)
	end
	return out
end

local function dataWith(overrides)
	local set = {
		FishList = Data.FishList,
		ZoneList = Data.ZoneList,
		RodList = Data.RodList,
		BaitList = Data.BaitList,
		BoatList = Data.BoatList,
		RarityList = Data.RarityList,
		VariantList = Data.VariantList,
		WeatherList = Data.WeatherList,
		EventList = Data.EventList,
		CosmeticList = Data.CosmeticList,
	}
	for k, v in overrides do
		set[k] = v
	end
	return set
end

local function hasError(errors, needle)
	for _, e in errors do
		if string.find(e, needle, 1, true) then
			return true
		end
	end
	return false
end

describe("Schema", function()
	it("seed data is valid", function()
		local errors = Schema.validate(dataWith({}))
		for _, e in errors do
			print("  schema: " .. e)
		end
		expect(#errors).toBe(0)
	end)

	it("seed data has the required content", function()
		expect(#Data.ZoneList).toBeAtLeast(1)
		expect(#Data.ZoneList).toBeAtLeast(5)
		expect(#Data.FishList).toBeAtLeast(70)
		expect(#Data.RodList).toBe(8)
		expect(#Data.BaitList).toBe(3)
		expect(#Data.EventList).toBeAtLeast(1)
	end)

	it("catches overlapping and off-grid zones", function()
		local zones = clone(Data.ZoneList)
		local world = table.clone(zones[2].world)
		world.origin = { 300, 0, 0 } -- ring overlaps Willow Cove's
		zones[2].world = world
		local errors = Schema.validate(dataWith({ ZoneList = zones }))
		expect(hasError(errors, "overlap")).toBe(true)

		local zones2 = clone(Data.ZoneList)
		local world2 = table.clone(zones2[2].world)
		world2.waterSize = { 142, 120 }
		zones2[2].world = world2
		expect(hasError(Schema.validate(dataWith({ ZoneList = zones2 })), "multiples of 8")).toBe(
			true
		)
	end)

	it("catches duplicate ids", function()
		local fish = clone(Data.FishList)
		fish[2].id = fish[1].id
		expect(hasError(Schema.validate(dataWith({ FishList = fish })), "duplicate id")).toBe(true)
	end)

	it("catches unknown zone and rarity references", function()
		local fish = clone(Data.FishList)
		fish[1].zones = { "Atlantis" }
		fish[2].rarity = "Ultra"
		local errors = Schema.validate(dataWith({ FishList = fish }))
		expect(hasError(errors, "unknown zone 'Atlantis'")).toBe(true)
		expect(hasError(errors, "unknown rarity 'Ultra'")).toBe(true)
	end)

	it("catches unknown and mistyped fields", function()
		local fish = clone(Data.FishList)
		fish[1].basePrice = "ten" :: any
		fish[2].colour = "red"
		local errors = Schema.validate(dataWith({ FishList = fish }))
		expect(hasError(errors, "'basePrice' should be number")).toBe(true)
		expect(hasError(errors, "unknown field 'colour'")).toBe(true)
	end)

	it("requires every zone to have an always-available Common fish", function()
		local fish = {}
		for _, f in Data.FishList do
			if not table.find(f.zones, "MistyLake") then
				table.insert(fish, f)
			end
		end
		expect(hasError(Schema.validate(dataWith({ FishList = fish })), "Zone 'MistyLake'")).toBe(
			true
		)
	end)

	it("rejects bad weights and event references", function()
		local fish = clone(Data.FishList)
		fish[1].minWeight = 5
		fish[1].maxWeight = 1
		fish[2].eventId = "NoSuchEvent"
		local errors = Schema.validate(dataWith({ FishList = fish }))
		expect(hasError(errors, "minWeight")).toBe(true)
		expect(hasError(errors, "unknown event 'NoSuchEvent'")).toBe(true)
	end)

	it("rejects an event whose duration exceeds its period", function()
		local events = clone(Data.EventList)
		events[1].durationHours = events[1].periodHours + 1
		expect(hasError(Schema.validate(dataWith({ EventList = events })), "durationHours")).toBe(
			true
		)
	end)

	it("rejects cosmetics pointing at unknown products", function()
		local cosmetics = clone(Data.CosmeticList)
		cosmetics[1].productKey = "Nope"
		expect(
			hasError(
				Schema.validate(dataWith({ CosmeticList = cosmetics })),
				"unknown product 'Nope'"
			)
		).toBe(true)
	end)
end)

return nil
