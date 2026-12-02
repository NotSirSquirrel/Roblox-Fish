--!strict
-- The bag: every unsold fish with sell and keep (lock) toggles, plus Sell All.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Economy = require(Shared.Logic.Economy)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local FishIcon = require(script.Parent.FishIcon)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Window = require(script.Parent.Window)

local BagScreen = {}

local function priceOf(fish: Types.CaughtFish): number
	local def = Data.Fish[fish.fishId]
	local variant = Data.Variants[fish.variant]
	if not def or not variant then
		return 0
	end
	return Economy.sellPrice(def, Data.Rarities[def.rarity], variant, fish.weight)
end

function BagScreen.create(app: App.App)
	local window = Window.new(app.gui, "Bag")
	local header = Ui.create("Frame", {
		Size = UDim2.new(1, 0, 0, 44),
		BackgroundTransparency = 1,
		Parent = window.content,
	})
	local summary =
		Ui.label({ Size = UDim2.new(1, -200, 1, 0), TextSize = 20, Text = "", Parent = header })
	Ui.button({
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.fromOffset(180, 40),
		Text = "Sell All",
		BackgroundColor3 = Theme.Gold,
		Parent = header,
	}, function()
		local result = app.request("SellAll")
		if result.ok then
			app.toast(`Sold {result.sold} fish for {Format.coins(result.coins or 0)}!`, Theme.Gold)
		else
			app.toast(Format.error(result.err), Theme.Bad)
		end
	end)
	local listHolder = Ui.create("Frame", {
		Position = UDim2.fromOffset(0, 52),
		Size = UDim2.new(1, 0, 1, -52),
		BackgroundTransparency = 1,
		Parent = window.content,
	})
	local grid = Window.scrollGrid(listHolder, Vector2.new(170, 200))

	local function refresh(state: Types.ClientState)
		if not window.isOpen() then
			return -- rebuilt when opened (UIController.openWindow refreshes)
		end
		Ui.clear(grid)
		local bag = state.profile.bag
		local total = 0
		for i, fish in bag do
			local def = Data.Fish[fish.fishId]
			if def then
				local price = priceOf(fish)
				if not fish.locked then
					total += price
				end
				local card = Ui.panel({ LayoutOrder = -i, Parent = grid })
				Ui.stroke(Theme.rarityColor(def.rarity), 2).Parent = card
				local icon = FishIcon.create({ fishId = def.id, variant = fish.variant, size = 72 })
				icon.AnchorPoint = Vector2.new(0.5, 0)
				icon.Position = UDim2.new(0.5, 0, 0, 8)
				icon.Parent = card
				Ui.label({
					Position = UDim2.fromOffset(8, 84),
					Size = UDim2.new(1, -16, 0, 22),
					TextSize = 16,
					TextXAlignment = Enum.TextXAlignment.Center,
					Text = def.name,
					Parent = card,
				})
				Ui.label({
					Position = UDim2.fromOffset(8, 106),
					Size = UDim2.new(1, -16, 0, 18),
					TextSize = 14,
					TextColor3 = Theme.TextMuted,
					TextXAlignment = Enum.TextXAlignment.Center,
					Text = `{Format.kg(fish.weight)}  -  {Format.coins(price)}`,
					Parent = card,
				})
				Ui.button({
					Position = UDim2.fromOffset(8, 132),
					Size = UDim2.new(0.5, -12, 0, 34),
					TextSize = 16,
					Text = "Sell",
					BackgroundColor3 = if fish.locked then Theme.TextMuted else Theme.Gold,
					Parent = card,
				}, function()
					if fish.locked then
						app.toast(Format.error("Locked"), Theme.Bad)
						return
					end
					local result = app.request("SellFish", fish.uid)
					if result.ok then
						app.toast(`+{Format.coins(result.coins or 0)}`, Theme.Gold)
					else
						app.toast(Format.error(result.err), Theme.Bad)
					end
				end)
				Ui.button({
					Position = UDim2.new(0.5, 4, 0, 132),
					Size = UDim2.new(0.5, -12, 0, 34),
					TextSize = 16,
					Text = if fish.locked then "Kept" else "Keep",
					BackgroundColor3 = if fish.locked then Theme.Good else Theme.PanelAlt,
					TextColor3 = if fish.locked then Color3.new(1, 1, 1) else Theme.Text,
					Parent = card,
				}, function()
					app.request("SetLocked", fish.uid, not fish.locked)
				end)
			end
		end
		summary.Text = `{#bag}/{state.bagCapacity} fish  -  sell value {Format.coins(total)}`
	end

	return { window = window, refresh = refresh }
end

return BagScreen
