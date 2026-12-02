--!strict
-- Game passes and developer products behind one interface. Ids come only from
-- Shared.MonetizationConfig; an id of 0 means "not configured" and every call
-- degrades gracefully (owns = false, no prompt).
--
-- ProcessReceipt follows Roblox's rules: grant, SAVE, then return
-- PurchaseGranted. If the profile is not loaded or the save fails, return
-- NotProcessedYet so Roblox retries later. Grants are idempotent per
-- PurchaseId (stored in the profile), so retries never double-grant.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MonetizationConfig = require(Shared.MonetizationConfig)
local ProfileOps = require(Shared.Logic.ProfileOps)
local DataService = require(script.Parent.DataService)

local MonetizationService = {}

local passCache: { [Player]: { [string]: boolean } } = {}

local function checkPass(player: Player, key: string): boolean
	local def = MonetizationConfig.Passes[key]
	if not def or def.id == 0 then
		return false
	end
	local ok, owns = pcall(function()
		return MarketplaceService:UserOwnsGamePassAsync(player.UserId, def.id)
	end)
	return ok and owns == true
end

local function refreshPasses(player: Player)
	local owned: { [string]: boolean } = {}
	for key in MonetizationConfig.Passes do
		owned[key] = checkPass(player, key)
	end
	if player.Parent then
		-- Keep passes granted by PromptGamePassPurchaseFinished this session.
		for key, value in (passCache[player] or {}) :: { [string]: boolean } do
			owned[key] = owned[key] or value
		end
		passCache[player] = owned
		DataService.changed(player)
	end
end

function MonetizationService.ownsPass(player: Player, key: string): boolean
	local cache = passCache[player]
	return cache ~= nil and cache[key] == true
end

function MonetizationService.passes(player: Player): { [string]: boolean }
	return table.clone(passCache[player] or {})
end

local function processReceipt(receipt: any): Enum.ProductPurchaseDecision
	local player = Players:GetPlayerByUserId(receipt.PlayerId)
	local profile = player and DataService.get(player)
	if not player or not profile then
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local key = MonetizationConfig.productKeyById(receipt.ProductId)
	if not key then
		warn(`[Monetization] unknown product id {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	local purchaseId = tostring(receipt.PurchaseId)
	local result = ProfileOps.grantProduct(profile, key, purchaseId, os.time())
	if not result.ok then
		warn(`[Monetization] grant {key} failed: {result.err}`)
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	if not DataService.saveNow(player) then
		-- Granted in memory but not persisted: Roblox will retry; the receipt id
		-- in the profile prevents a double grant if this session saves later.
		return Enum.ProductPurchaseDecision.NotProcessedYet
	end
	DataService.changed(player)
	return Enum.ProductPurchaseDecision.PurchaseGranted
end

function MonetizationService.init() end

function MonetizationService.start()
	MarketplaceService.ProcessReceipt = processReceipt

	MarketplaceService.PromptGamePassPurchaseFinished:Connect(function(player, passId, purchased)
		if not purchased then
			return
		end
		-- UserOwnsGamePassAsync caches and can still say false right after a
		-- purchase, so trust this server-side event for the current session.
		local key = MonetizationConfig.passKeyById(passId)
		if key then
			local cache = passCache[player] or {}
			cache[key] = true
			passCache[player] = cache
			DataService.changed(player)
		end
	end)

	DataService.ProfileLoaded:Connect(function(player)
		task.spawn(refreshPasses, player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		passCache[player] = nil
	end)
end

return MonetizationService
