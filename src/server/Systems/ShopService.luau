--!strict
-- Selling, gear, cosmetics and event rewards. Every handler validates its
-- arguments, then delegates the rule to Shared.Logic.ProfileOps.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local ProfileOps = require(Shared.Logic.ProfileOps)
local Types = require(Shared.Types)
local Validate = require(Shared.Net.Validate)
local DataService = require(script.Parent.DataService)
local EventService = require(script.Parent.EventService)
local FishingService = require(script.Parent.FishingService)
local PlayerService = require(script.Parent.PlayerService)
local RemoteService = require(script.Parent.RemoteService)

local ShopService = {}

local BUSY = { ok = false, err = "Busy" }
local BAD_REQUEST = table.freeze({ ok = false, err = "BadRequest" })

-- Binds a remote whose handler needs a loaded profile; marks the profile
-- changed when the handler reports success.
local function bindProfile(
	name: string,
	handler: (Player, Types.Profile, ...unknown) -> { [string]: any }
)
	RemoteService.bind(name, function(player, ...)
		local profile = DataService.get(player)
		if not profile then
			return { ok = false, err = "NotLoaded" }
		end
		local result = handler(player, profile, ...)
		if result.ok then
			DataService.changed(player)
		end
		return result
	end)
end

function ShopService.init() end

function ShopService.start()
	bindProfile("SellFish", function(_, profile, uid)
		if not Validate.id(uid) then
			return BAD_REQUEST
		end
		local result, price = ProfileOps.sellFish(profile, Data, uid :: string)
		return { ok = result.ok, err = result.err, coins = price }
	end)

	bindProfile("SellAll", function(_, profile)
		local earned, sold = ProfileOps.sellAll(profile, Data)
		return { ok = true, coins = earned, sold = sold }
	end)

	bindProfile("SetLocked", function(_, profile, uid, locked)
		if not Validate.id(uid) or not Validate.boolean(locked) then
			return BAD_REQUEST
		end
		return ProfileOps.setLocked(profile, uid :: string, locked :: boolean)
	end)

	bindProfile("BuyRod", function(player, profile, rodId)
		if FishingService.isBusy(player) then
			return BUSY
		end
		if not Validate.id(rodId) then
			return BAD_REQUEST
		end
		local result = ProfileOps.buyRod(profile, Data, rodId :: string)
		if result.ok then
			task.defer(PlayerService.refreshRod, player)
		end
		return result
	end)

	bindProfile("EquipRod", function(player, profile, rodId)
		if FishingService.isBusy(player) then
			return BUSY
		end
		if not Validate.id(rodId) then
			return BAD_REQUEST
		end
		local result = ProfileOps.equipRod(profile, Data, rodId :: string)
		if result.ok then
			task.defer(PlayerService.refreshRod, player)
		end
		return result
	end)

	bindProfile("BuyBait", function(_, profile, baitId, packs)
		if not Validate.id(baitId) or not Validate.integer(packs, 1, 10) then
			return BAD_REQUEST
		end
		return ProfileOps.buyBait(profile, Data, baitId :: string, packs :: number)
	end)

	bindProfile("EquipBait", function(player, profile, baitId)
		if FishingService.isBusy(player) then
			return BUSY
		end
		if baitId ~= nil and not Validate.id(baitId) then
			return BAD_REQUEST
		end
		return ProfileOps.equipBait(profile, Data, baitId :: string?)
	end)

	bindProfile("BuyBoat", function(_, profile, boatId)
		if not Validate.id(boatId) then
			return BAD_REQUEST
		end
		return ProfileOps.buyBoat(profile, Data, boatId :: string)
	end)

	bindProfile("BuyCosmetic", function(_, profile, cosmeticId)
		if not Validate.id(cosmeticId) then
			return BAD_REQUEST
		end
		return ProfileOps.buyCosmeticWithCoins(profile, Data, cosmeticId :: string)
	end)

	bindProfile("EquipCosmetic", function(player, profile, cosmeticId)
		if FishingService.isBusy(player) then
			return BUSY
		end
		if not Validate.id(cosmeticId) then
			return BAD_REQUEST
		end
		local result = ProfileOps.equipCosmetic(profile, Data, cosmeticId :: string)
		if result.ok then
			task.defer(PlayerService.refreshRod, player)
		end
		return result
	end)

	bindProfile("ClaimEventReward", function(_, profile, eventId)
		if not Validate.id(eventId) then
			return BAD_REQUEST
		end
		return EventService.claim(profile, eventId :: string)
	end)

	RemoteService.bind("GetLeaderboard", function(_, eventId)
		if not Validate.id(eventId) then
			return BAD_REQUEST
		end
		return { ok = true, rows = EventService.leaderboard(eventId :: string) }
	end)
end

return ShopService
