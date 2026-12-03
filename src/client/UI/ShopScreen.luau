--!strict
-- Rods (coins), cosmetics (coins or Robux), developer products and game passes. Robux
-- prompts go through MarketplaceService with ids from MonetizationConfig;
-- an id of 0 shows "Coming soon" instead of prompting.
local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local MonetizationConfig = require(Shared.MonetizationConfig)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local Format = require(script.Parent.Format)
local RodPreview = require(script.Parent.RodPreview)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Window = require(script.Parent.Window)

local ShopScreen = {}

local function promptProduct(app: App.App, key: string)
	local def = MonetizationConfig.Products[key]
	if not def or def.id == 0 then
		app.toast("Coming soon!", Theme.Accent)
		return
	end
	MarketplaceService:PromptProductPurchase(Players.LocalPlayer, def.id)
end

local function promptPass(app: App.App, key: string)
	local def = MonetizationConfig.Passes[key]
	if not def or def.id == 0 then
		app.toast("Coming soon!", Theme.Accent)
		return
	end
	MarketplaceService:PromptGamePassPurchase(Players.LocalPlayer, def.id)
end

function ShopScreen.create(app: App.App)
	local window = Window.new(app.gui, "Shop")
	local grid = Window.scrollGrid(window.content, Vector2.new(240, 170))
	local currentTab = "Rods"
	local lastState: Types.ClientState? = nil
	local previews = RodPreview.cache()

	-- Rod card: picture on top, name, stats, Buy / Equip button.
	local function rodCard(order: number, rod: Types.RodDef, p: Types.Profile)
		local owned = p.rods[rod.id] == true
		local equipped = p.equippedRod == rod.id
		local canBuy = p.level >= rod.levelRequired and p.coins >= rod.price
		local c = Ui.panel({ LayoutOrder = order, Parent = grid })
		Ui.stroke(if equipped then Theme.Gold else Theme.PanelAlt, 2).Parent = c
		previews.place(rod, c, {
			Position = UDim2.fromOffset(8, 4),
			Size = UDim2.new(1, -16, 0, 58),
		})
		Ui.label({
			Position = UDim2.fromOffset(12, 62),
			Size = UDim2.new(1, -24, 0, 22),
			TextSize = 18,
			Text = rod.name,
			Parent = c,
		})
		Ui.label({
			Position = UDim2.fromOffset(12, 86),
			Size = UDim2.new(1, -24, 0, 34),
			TextSize = 12,
			Font = Theme.BodyFont,
			TextColor3 = Theme.TextMuted,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = `Luck +{math.floor(rod.luck * 100)}%  Control +{math.floor(rod.control * 100)}%\n`
				.. `Max {rod.maxWeight} kg`
				.. (if owned then "" else `  -  Level {rod.levelRequired}`),
			Parent = c,
		})
		local label = if equipped
			then "Equipped"
			elseif owned then "Equip"
			else Format.coins(rod.price)
		Ui.button({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -8),
			Size = UDim2.new(1, -24, 0, 34),
			TextSize = 16,
			Text = label,
			BackgroundColor3 = if equipped
				then Theme.TextMuted
				elseif owned then Theme.Accent
				elseif canBuy then Theme.Gold
				else Theme.TextMuted,
			Parent = c,
		}, function()
			if equipped or (not owned and not canBuy) then
				if not owned and not canBuy then
					app.toast(
						if p.level < rod.levelRequired
							then Format.error("LevelTooLow")
							else Format.error("NotEnoughCoins"),
						Theme.Bad
					)
				end
				return
			end
			local r = app.request(if owned then "EquipRod" else "BuyRod", rod.id)
			if not r.ok then
				app.toast(Format.error(r.err), Theme.Bad)
			elseif not owned then
				app.toast(`{rod.name} bought!`, Theme.Good)
			end
		end)
	end

	local function card(
		order: number,
		title: string,
		desc: string,
		swatch: Color3?,
		button: string,
		color: Color3,
		enabled: boolean,
		onClick: () -> ()
	)
		local c = Ui.panel({ LayoutOrder = order, Parent = grid })
		Ui.stroke(Theme.PanelAlt, 2).Parent = c
		if swatch then
			local s = Ui.create("Frame", {
				Position = UDim2.fromOffset(12, 12),
				Size = UDim2.fromOffset(36, 36),
				BackgroundColor3 = swatch,
				BorderSizePixel = 0,
				Parent = c,
			})
			Ui.corner(UDim.new(0.5, 0)).Parent = s
		end
		Ui.label({
			Position = UDim2.fromOffset(56, 12),
			Size = UDim2.new(1, -64, 0, 36),
			TextSize = 18,
			Text = title,
			Parent = c,
		})
		Ui.label({
			Position = UDim2.fromOffset(12, 54),
			Size = UDim2.new(1, -24, 0, 58),
			TextSize = 13,
			Font = Theme.BodyFont,
			TextColor3 = Theme.TextMuted,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = desc,
			Parent = c,
		})
		Ui.button({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.new(0.5, 0, 1, -10),
			Size = UDim2.new(1, -24, 0, 38),
			TextSize = 16,
			Text = button,
			BackgroundColor3 = if enabled then color else Theme.TextMuted,
			Parent = c,
		}, function()
			if enabled then
				onClick()
			end
		end)
	end

	local function render()
		local state = lastState
		if not state then
			return
		end
		local p = state.profile
		previews.detach()
		Ui.clear(grid)
		if currentTab == "Rods" then
			for i, rod in Data.RodList do
				rodCard(i, rod, p)
			end
		elseif currentTab == "Cosmetics" then
			for i, cos in Data.CosmeticList do
				local owned = p.cosmetics[cos.id] == true
				local equipped = p.equippedCosmetics[cos.kind] == cos.id
				local swatch = Color3.fromRGB(cos.color[1], cos.color[2], cos.color[3])
				local desc = `{cos.kind}\n{cos.description}`
				if owned then
					card(
						i,
						cos.name,
						desc,
						swatch,
						if equipped then "Equipped" else "Equip",
						Theme.Accent,
						not equipped,
						function()
							local r = app.request("EquipCosmetic", cos.id)
							if not r.ok then
								app.toast(Format.error(r.err), Theme.Bad)
							end
						end
					)
				elseif cos.coinPrice then
					local price = cos.coinPrice
					card(
						i,
						cos.name,
						desc,
						swatch,
						Format.coins(price),
						Theme.Gold,
						p.coins >= price,
						function()
							local r = app.request("BuyCosmetic", cos.id)
							if not r.ok then
								app.toast(Format.error(r.err), Theme.Bad)
							end
						end
					)
				elseif cos.productKey then
					local key = cos.productKey
					card(i, cos.name, desc, swatch, "Robux", Theme.Robux, true, function()
						promptProduct(app, key)
					end)
				else
					card(
						i,
						cos.name,
						desc .. "\n(From packs and events)",
						swatch,
						"Locked",
						Theme.TextMuted,
						false,
						function() end
					)
				end
			end
		elseif currentTab == "Packs" then
			local order = 0
			for key, def in MonetizationConfig.Products do
				local isCosmeticOnly = def.grant.cosmetics ~= nil
					and def.grant.coins == nil
					and def.grant.boost == nil
				local hide = isCosmeticOnly or (key == "StarterPack" and p.starterPackClaimed)
				if not hide then
					order += 1
					local boostActive = def.grant.boost
						and (p.boosts[def.grant.boost.id] or 0) > os.time()
					local suffix = if boostActive then "\n(Active: buying adds time)" else ""
					card(
						order,
						def.name,
						def.description .. suffix,
						nil,
						"Robux",
						Theme.Robux,
						true,
						function()
							promptProduct(app, key)
						end
					)
				end
			end
		elseif currentTab == "Passes" then
			local order = 0
			for key, def in MonetizationConfig.Passes do
				order += 1
				local owned = state.passes[key] == true
				card(
					order,
					def.name,
					def.description,
					nil,
					if owned then "Owned" else "Robux",
					Theme.Robux,
					not owned,
					function()
						promptPass(app, key)
					end
				)
			end
		end
	end

	window.setTabs({ "Rods", "Cosmetics", "Packs", "Passes" }, function(name)
		currentTab = name
		render()
	end)
	local baseOpen = window.open
	window.open = function()
		baseOpen()
		window.selectTab(currentTab)
	end

	local function refresh(state: Types.ClientState)
		lastState = state
		if window.isOpen() then
			render()
		end
	end

	return { window = window, refresh = refresh }
end

return ShopScreen
