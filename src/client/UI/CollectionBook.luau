--!strict
-- Collection book: every fish by rarity tab, silhouettes for uncaught fish,
-- variants found, best weight, and where/when to find each fish.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Collection = require(Shared.Logic.Collection)
local Data = require(Shared.Data)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local FishIcon = require(script.Parent.FishIcon)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Window = require(script.Parent.Window)

local CollectionBook = {}

local function hint(fish: Types.FishDef): string
	local parts = {}
	local zoneNames = {}
	for _, zid in fish.zones do
		local z = Data.Zones[zid]
		table.insert(zoneNames, if z then z.name else zid)
	end
	table.insert(parts, table.concat(zoneNames, ", "))
	if fish.times then
		table.insert(parts, table.concat(fish.times, "/"))
	end
	if fish.weather then
		table.insert(parts, table.concat(fish.weather, "/"))
	end
	if fish.eventId then
		local e = Data.Events[fish.eventId]
		table.insert(parts, "Event: " .. (if e then e.name else fish.eventId))
	end
	return table.concat(parts, "  |  ")
end

function CollectionBook.create(app: App.App)
	local window = Window.new(app.gui, "Collection Book")
	local progress = Ui.label({
		Size = UDim2.new(1, 0, 0, 26),
		TextSize = 18,
		TextColor3 = Theme.TextMuted,
		Text = "",
		Parent = window.content,
	})
	local holder = Ui.create("Frame", {
		Position = UDim2.fromOffset(0, 32),
		Size = UDim2.new(1, 0, 1, -32),
		BackgroundTransparency = 1,
		Parent = window.content,
	})
	local grid = Window.scrollGrid(holder, Vector2.new(240, 150))

	local tabs = { "All" }
	for _, r in Data.RarityList do
		table.insert(tabs, r.id)
	end
	table.insert(tabs, "Event")
	local currentTab = "All"
	local lastState: Types.ClientState? = nil

	local function render()
		local state = lastState
		if not state then
			return
		end
		Ui.clear(grid)
		local collection = state.profile.collection
		local comp = Collection.completion(collection, Data.FishList)
		progress.Text = `Discovered {comp.caught}/{comp.total} fish`
		for i, fish in Data.FishList do
			local show = currentTab == "All"
				or (currentTab == "Event" and fish.eventId ~= nil)
				or (currentTab == fish.rarity)
			if show then
				local entry = collection[fish.id]
				local card = Ui.panel({
					LayoutOrder = (Data.Rarities[fish.rarity].order * 1000) + i,
					Parent = grid,
				})
				Ui.stroke(if entry then Theme.rarityColor(fish.rarity) else Theme.PanelAlt, 2).Parent =
					card
				local icon =
					FishIcon.create({ fishId = fish.id, silhouette = entry == nil, size = 64 })
				icon.Position = UDim2.fromOffset(8, 8)
				icon.Parent = card
				Ui.label({
					Position = UDim2.fromOffset(80, 8),
					Size = UDim2.new(1, -88, 0, 22),
					TextSize = 17,
					Text = if entry then fish.name else "???",
					Parent = card,
				})
				Ui.label({
					Position = UDim2.fromOffset(80, 30),
					Size = UDim2.new(1, -88, 0, 18),
					TextSize = 14,
					TextColor3 = Theme.rarityColor(fish.rarity),
					Text = fish.rarity,
					Parent = card,
				})
				if entry then
					local variants = {}
					for _, v in Data.VariantList do
						if entry.variants[v.id] then
							table.insert(variants, v.name)
						end
					end
					Ui.label({
						Position = UDim2.fromOffset(80, 50),
						Size = UDim2.new(1, -88, 0, 18),
						TextSize = 13,
						TextColor3 = Theme.TextMuted,
						Text = `x{entry.caught}  best {Format.kg(entry.bestWeight)}`,
						Parent = card,
					})
					Ui.label({
						Position = UDim2.fromOffset(8, 78),
						Size = UDim2.new(1, -16, 0, 18),
						TextSize = 13,
						Text = "Variants: " .. table.concat(variants, ", "),
						Parent = card,
					})
				end
				Ui.label({
					Position = UDim2.fromOffset(8, 100),
					Size = UDim2.new(1, -16, 0, 40),
					TextSize = 12,
					TextColor3 = Theme.TextMuted,
					Font = Theme.BodyFont,
					Text = if entry then fish.description .. "\n" .. hint(fish) else hint(fish),
					Parent = card,
				})
			end
		end
	end

	window.setTabs(tabs, function(name)
		currentTab = name
		render()
	end)

	local function refresh(state: Types.ClientState)
		lastState = state
		if window.isOpen() then
			render()
		end
	end

	local baseOpen = window.open
	window.open = function()
		baseOpen()
		window.selectTab(currentTab)
	end

	return { window = window, refresh = refresh }
end

return CollectionBook
