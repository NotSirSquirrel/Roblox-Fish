--!strict
-- Modal window shell: title bar, close button, optional tabs, content area.
-- Opens with a pop tween; one window is open at a time (UIController).
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

export type Window = {
	frame: Frame,
	content: Frame,
	setTabs: (tabs: { string }, onSelect: (string) -> ()) -> (),
	selectTab: (name: string) -> (),
	open: () -> (),
	close: () -> (),
	isOpen: () -> boolean,
}

local Window = {}

function Window.new(parent: Instance, title: string, onClosed: (() -> ())?): Window
	local frame: Frame = Ui.panel({
		Name = title .. "Window",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(820, 520),
		BackgroundColor3 = Theme.Background,
		Visible = false,
		ZIndex = 10,
		Parent = parent,
	})
	Ui.stroke(Theme.Stroke, 3).Parent = frame
	local scale = Ui.create("UIScale", { Parent = frame })

	Ui.label({
		Name = "Title",
		Position = UDim2.fromOffset(24, 12),
		Size = UDim2.new(1, -100, 0, 40),
		Text = title,
		TextSize = 30,
		ZIndex = 11,
		Parent = frame,
	})

	local tabsBar: Frame = Ui.create("Frame", {
		Name = "Tabs",
		Position = UDim2.fromOffset(24, 56),
		Size = UDim2.new(1, -48, 0, 36),
		BackgroundTransparency = 1,
		ZIndex = 11,
		Parent = frame,
	})
	Ui.list(Enum.FillDirection.Horizontal, 8).Parent = tabsBar

	local content: Frame = Ui.create("Frame", {
		Name = "Content",
		Position = UDim2.fromOffset(24, 100),
		Size = UDim2.new(1, -48, 1, -120),
		BackgroundTransparency = 1,
		ZIndex = 11,
		Parent = frame,
	})

	local opened = false
	local tabButtons: { [string]: TextButton } = {}
	local currentSelect: ((string) -> ())? = nil

	local self: Window

	local function close()
		if not opened then
			return
		end
		opened = false
		local tween =
			Ui.tween(scale, 0.15, { Scale = 0.8 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
		tween.Completed:Once(function()
			if not opened then
				frame.Visible = false
			end
		end)
		if onClosed then
			onClosed()
		end
	end

	local closeButton = Ui.button({
		Name = "Close",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(44, 44),
		Text = "X",
		BackgroundColor3 = Theme.Bad,
		ZIndex = 12,
		Parent = frame,
	}, close)
	closeButton.Name = "Close"

	local function selectTab(name: string)
		for tabName, button in tabButtons do
			button.BackgroundColor3 = if tabName == name then Theme.Accent else Theme.PanelAlt
			button.TextColor3 = if tabName == name then Color3.new(1, 1, 1) else Theme.Text
		end
		if currentSelect then
			currentSelect(name)
		end
	end

	local function setTabs(tabs: { string }, onSelect: (string) -> ())
		Ui.clear(tabsBar)
		table.clear(tabButtons)
		currentSelect = onSelect
		-- Tabs share the bar's width (at most 140px each), so any number of
		-- tabs fits inside the window; long names shrink to fit.
		local n = math.max(#tabs, 1)
		local gap = 8
		for i, name in tabs do
			local button = Ui.button({
				Text = name,
				LayoutOrder = i,
				Size = UDim2.new(1 / n, -gap + gap / n, 0, 34),
				TextSize = 18,
				TextScaled = true,
				ZIndex = 12,
				Parent = tabsBar,
			}, function()
				selectTab(name)
			end)
			Ui.create("UISizeConstraint", { MaxSize = Vector2.new(140, 34), Parent = button })
			Ui.create("UITextSizeConstraint", { MaxTextSize = 18, Parent = button })
			Ui.padding(4).Parent = button
			tabButtons[name] = button
		end
	end

	local function open()
		opened = true
		frame.Visible = true
		scale.Scale = 0.8
		Ui.tween(scale, 0.25, { Scale = 1 }, Enum.EasingStyle.Back)
	end

	self = {
		frame = frame,
		content = content,
		setTabs = setTabs,
		selectTab = selectTab,
		open = open,
		close = close,
		isOpen = function()
			return opened
		end,
	}
	return self
end

-- Scrolling grid container for cards inside a window's content.
function Window.scrollGrid(parent: Instance, cellSize: Vector2, gap: number?): ScrollingFrame
	local scroller: ScrollingFrame = Ui.create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		ScrollBarImageColor3 = Theme.Stroke,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		ZIndex = 11,
		Parent = parent,
	})
	Ui.create("UIGridLayout", {
		CellSize = UDim2.fromOffset(cellSize.X, cellSize.Y),
		CellPadding = UDim2.fromOffset(gap or 10, gap or 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = scroller,
	})
	Ui.create(
		"UIPadding",
		{ PaddingRight = UDim.new(0, 10), PaddingBottom = UDim.new(0, 10), Parent = scroller }
	)
	return scroller
end

return Window
