--!strict
-- Builds the whole interface in code and keeps it in sync with server state.
-- Responsive scaling: everything is laid out for 1280x720 inside a root frame
-- that is sized 1/s of the screen and scaled by UIScale s, so it always fills
-- the screen while text and buttons scale with the viewport.
local Players = game:GetService("Players")
local ProximityPromptService = game:GetService("ProximityPromptService")
local UserInputService = game:GetService("UserInputService")

local StateController = require(script.Parent.StateController)
local UI = script.Parent.Parent:WaitForChild("UI")
local App = require(UI.App)
local BagScreen = require(UI.BagScreen)
local CatchPopup = require(UI.CatchPopup)
local CollectionBook = require(UI.CollectionBook)
local EventScreen = require(UI.EventScreen)
local Format = require(UI.Format)
local Hud = require(UI.Hud)
local MiniGameUI = require(UI.MiniGameUI)
local ShopScreen = require(UI.ShopScreen)
local Theme = require(UI.Theme)
local Ui = require(UI.Ui)
local UpgradeScreen = require(UI.UpgradeScreen)
local Window = require(UI.Window)

local UIController = {}

local DESIGN = Vector2.new(1280, 720)

UIController.app = nil :: App.App?
UIController.hud = nil :: Hud.Hud?
UIController.miniGame = nil :: MiniGameUI.MiniGameUI?
UIController.catchPopup = nil :: CatchPopup.CatchPopup?
UIController.onCastPressed = nil :: (() -> ())?

local windows: { [string]: Window.Window } = {}
local refreshers: { (any) -> () } = {}

function UIController.anyWindowOpen(): boolean
	for _, w in windows do
		if w.isOpen() then
			return true
		end
	end
	return false
end

local function buildRoot(): Frame
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local gui = Instance.new("ScreenGui")
	gui.Name = "CozyFishingUI"
	gui.ResetOnSpawn = false
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.Parent = playerGui

	local root = Instance.new("Frame")
	root.Name = "Root"
	root.BackgroundTransparency = 1
	root.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local function resize()
		local camera = workspace.CurrentCamera
		local size = if camera then camera.ViewportSize else DESIGN
		local s = math.clamp(math.min(size.X / DESIGN.X, size.Y / DESIGN.Y), 0.5, 1.5)
		scale.Scale = s
		root.Size = UDim2.fromScale(1 / s, 1 / s)
	end
	resize()
	local function watchCamera()
		local camera = workspace.CurrentCamera
		if camera then
			camera:GetPropertyChangedSignal("ViewportSize"):Connect(resize)
		end
		resize()
	end
	workspace:GetPropertyChangedSignal("CurrentCamera"):Connect(watchCamera)
	watchCamera()
	return root
end

local function buildToasts(root: Frame): (string, Color3?) -> ()
	local holder = Ui.create("Frame", {
		Name = "Toasts",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 100),
		Size = UDim2.fromOffset(420, 200),
		BackgroundTransparency = 1,
		Parent = root,
	})
	Ui.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center).Parent = holder
	local count = 0
	return function(message: string, color: Color3?)
		count += 1
		local toast = Ui.label({
			LayoutOrder = count,
			Size = UDim2.fromOffset(420, 36),
			BackgroundTransparency = 0.15,
			BackgroundColor3 = color or Theme.Accent,
			TextColor3 = Color3.new(1, 1, 1),
			TextSize = 18,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = message,
			Parent = holder,
		})
		Ui.corner(Theme.SmallCorner).Parent = toast
		toast.TextTransparency = 1
		Ui.tween(toast, 0.2, { TextTransparency = 0 })
		task.delay(2.5, function()
			local t = Ui.tween(toast, 0.3, { TextTransparency = 1, BackgroundTransparency = 1 })
			t.Completed:Once(function()
				toast:Destroy()
			end)
		end)
		-- Keep at most 4 toasts.
		local labels = {}
		for _, child in holder:GetChildren() do
			if child:IsA("TextLabel") then
				table.insert(labels, child)
			end
		end
		if #labels > 4 then
			table.sort(labels, function(a, b)
				return a.LayoutOrder < b.LayoutOrder
			end)
			labels[1]:Destroy()
		end
	end
end

function UIController.init()
	local root = buildRoot()
	local toast = buildToasts(root)

	local app: App.App
	app = {
		gui = root,
		openWindow = function(name: string)
			for windowName, w in windows do
				if windowName ~= name then
					w.close()
				end
			end
			local w = windows[name]
			if w then
				if w.isOpen() then
					w.close()
				else
					w.open()
					local state = StateController.state
					if state then
						for _, refresh in refreshers do
							refresh(state)
						end
					end
				end
			end
		end,
		closeWindows = function()
			for _, w in windows do
				w.close()
			end
		end,
		toast = toast,
		request = StateController.request,
		state = function()
			return StateController.state
		end,
	}
	UIController.app = app

	UIController.hud = Hud.create(app, function()
		if UIController.onCastPressed then
			UIController.onCastPressed()
		end
	end)
	UIController.miniGame = MiniGameUI.create(app)
	UIController.catchPopup = CatchPopup.create(app)

	local bag = BagScreen.create(app)
	local book = CollectionBook.create(app)
	local upgrades = UpgradeScreen.create(app)
	local shop = ShopScreen.create(app)
	local event = EventScreen.create(app, StateController.serverNow)
	windows.Bag = bag.window
	windows.Book = book.window
	windows.Upgrades = upgrades.window
	windows.Shop = shop.window
	windows.Event = event.window
	refreshers = { bag.refresh, book.refresh, upgrades.refresh, shop.refresh, event.refresh }

	StateController.Changed:Connect(function(state)
		local hud = UIController.hud
		if hud then
			hud.update(state)
		end
		for _, refresh in refreshers do
			refresh(state)
		end
	end)
	StateController.WorldChanged:Connect(function(info)
		local hud = UIController.hud
		if hud then
			hud.updateWorld(info, StateController.serverNow())
		end
		event.refreshWorld(info)
	end)
	StateController.Notify:Connect(function(message)
		toast(message, nil)
	end)
end

function UIController.start()
	local app = UIController.app
	assert(app, "UIController.init must run first")

	-- World stalls carry an OpenUI attribute naming the window to open.
	-- Zone gates carry an UnlockZone attribute naming the zone to unlock.
	ProximityPromptService.PromptTriggered:Connect(function(prompt)
		local target = prompt:GetAttribute("OpenUI")
		if type(target) == "string" then
			app.openWindow(target)
		end
		local zoneId = prompt:GetAttribute("UnlockZone")
		if type(zoneId) == "string" then
			local state = StateController.state
			if state and state.profile.zones[zoneId] then
				app.toast("Already unlocked. Walk on through!", Theme.Good)
				return
			end
			local result = StateController.request("UnlockZone", zoneId)
			if result.ok then
				app.toast(`{prompt.ObjectText} unlocked!`, Theme.Good)
			else
				app.toast(Format.error(result.err), Theme.Bad)
			end
		end
	end)

	local keys: { [Enum.KeyCode]: string } = {
		[Enum.KeyCode.B] = "Bag",
		[Enum.KeyCode.C] = "Book",
		[Enum.KeyCode.G] = "Upgrades",
	}
	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.KeyCode == Enum.KeyCode.Escape then
			app.closeWindows()
			return
		end
		local name = keys[input.KeyCode]
		if name then
			app.openWindow(name)
		end
	end)

	-- Show whatever state arrived before the UI was ready.
	if StateController.state then
		StateController.Changed:Fire(StateController.state)
	end
	if StateController.world then
		StateController.WorldChanged:Fire(StateController.world)
	end
end

return UIController
