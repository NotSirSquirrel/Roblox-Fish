--!strict
-- Always-on HUD: coins, level + XP bar, bag count, zone/time/weather, event
-- banner, menu buttons and the mobile Cast button.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local Economy = require(Shared.Logic.Economy)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local Hud = {}

export type Hud = {
	update: (state: Types.ClientState) -> (),
	updateWorld: (info: any, serverNow: number) -> (),
	castButton: TextButton,
}

function Hud.create(app: App.App, onCast: () -> ()): Hud
	local root: Frame = Ui.create("Frame", {
		Name = "Hud",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = app.gui,
	})

	-- Top-left: coins and level.
	local stats = Ui.panel({
		Name = "Stats",
		Position = UDim2.fromOffset(16, 16),
		Size = UDim2.fromOffset(260, 92),
		BackgroundTransparency = 0.1,
		Parent = root,
	})
	Ui.stroke().Parent = stats
	local coinsLabel = Ui.label({
		Position = UDim2.fromOffset(14, 8),
		Size = UDim2.new(1, -28, 0, 30),
		TextSize = 26,
		TextColor3 = Theme.Gold,
		Text = "0 c",
		Parent = stats,
	})
	local levelLabel = Ui.label({
		Position = UDim2.fromOffset(14, 40),
		Size = UDim2.new(1, -28, 0, 20),
		TextSize = 18,
		Text = "Level 1",
		Parent = stats,
	})
	local xpBack = Ui.create("Frame", {
		Position = UDim2.fromOffset(14, 66),
		Size = UDim2.new(1, -28, 0, 12),
		BackgroundColor3 = Theme.PanelAlt,
		BorderSizePixel = 0,
		Parent = stats,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = xpBack
	local xpFill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Good,
		BorderSizePixel = 0,
		Parent = xpBack,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = xpFill

	-- Bottom-left: build number, so playtest reports say which code ran.
	Ui.label({
		Name = "Build",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 8, 1, -6),
		Size = UDim2.fromOffset(200, 16),
		TextSize = 12,
		Font = Theme.BodyFont,
		TextColor3 = Color3.new(1, 1, 1),
		TextTransparency = 0.4,
		TextStrokeTransparency = 0.7,
		Text = "build " .. Config.BUILD,
		Parent = root,
	})

	-- Top-centre: zone, time and weather; event banner under it.
	local worldLabel = Ui.label({
		Name = "World",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 16),
		Size = UDim2.fromOffset(420, 32),
		TextSize = 22,
		TextColor3 = Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.4,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "",
		Parent = root,
	})
	local eventBanner = Ui.button({
		Name = "EventBanner",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 52),
		Size = UDim2.fromOffset(380, 36),
		BackgroundColor3 = Color3.fromRGB(150, 110, 220),
		TextSize = 18,
		Text = "",
		Visible = false,
		Parent = root,
	}, function()
		app.openWindow("Event")
	end)

	-- Right side: menu buttons.
	local menu: Frame = Ui.create("Frame", {
		Name = "Menu",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(150, 330),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.list(Enum.FillDirection.Vertical, 10, Enum.HorizontalAlignment.Right).Parent = menu
	local bagButton: TextButton
	local buttons: { { label: string, window: string, color: Color3 } } = {
		{ label = "Bag", window = "Bag", color = Theme.Accent },
		{ label = "Collection", window = "Book", color = Color3.fromRGB(110, 170, 120) },
		{ label = "Gear", window = "Upgrades", color = Color3.fromRGB(230, 150, 70) },
		{ label = "Shop", window = "Shop", color = Theme.Robux },
		{ label = "Event", window = "Event", color = Color3.fromRGB(150, 110, 220) },
	}
	for i, def in buttons do
		local b = Ui.button({
			Text = def.label,
			LayoutOrder = i,
			Size = UDim2.fromOffset(150, 52),
			BackgroundColor3 = def.color,
			TextSize = 22,
			Parent = menu,
		}, function()
			app.openWindow(def.window)
		end)
		if def.window == "Bag" then
			bagButton = b
		end
	end

	-- Bottom-centre: cast button (tap-friendly; mouse users can click water).
	local castButton = Ui.button({
		Name = "Cast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -24),
		Size = UDim2.fromOffset(200, 64),
		BackgroundColor3 = Theme.Good,
		TextSize = 28,
		Text = "Cast",
		Parent = root,
	}, onCast)

	local function update(state: Types.ClientState)
		local p = state.profile
		coinsLabel.Text = Format.coins(p.coins)
		levelLabel.Text = `Level {p.level}`
		local current = Economy.xpForLevel(p.level)
		local nextXp = Economy.xpForLevel(p.level + 1)
		local frac = if nextXp > current then (p.xp - current) / (nextXp - current) else 1
		Ui.tween(xpFill, 0.3, { Size = UDim2.fromScale(math.clamp(frac, 0, 1), 1) })
		bagButton.Text = `Bag {#p.bag}/{state.bagCapacity}`
		bagButton.BackgroundColor3 = if #p.bag >= state.bagCapacity then Theme.Bad else Theme.Accent
	end

	local function updateWorld(info: any, serverNow: number)
		local state = app.state()
		local zone = state and Data.Zones[state.profile.currentZone]
		local hours = math.floor(info.hours)
		local minutes = math.floor((info.hours - hours) * 60)
		worldLabel.Text = string.format(
			"%s  |  %s %02d:%02d  |  %s",
			if zone then zone.name else "",
			info.timeOfDay,
			hours,
			minutes,
			info.weather
		)
		local shown = false
		for _, event in info.events or {} do
			if event.active then
				eventBanner.Text =
					`{event.name} - ends in {Format.duration(event.endsAt - serverNow)}`
				shown = true
				break
			end
		end
		eventBanner.Visible = shown
	end

	return { update = update, updateWorld = updateWorld, castButton = castButton }
end

return Hud
