--!strict
-- The reel mini-game. Renders the same deterministic needle/zone as
-- Shared.Logic.MiniGame and records press times (seconds since start). The
-- local meter is only a preview; the server replays the presses to decide.
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MiniGame = require(Shared.Logic.MiniGame)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local MiniGameUI = {}

export type Callbacks = {
	onFinished: (presses: { number }) -> (),
	onAuto: (() -> ())?,
}

export type MiniGameUI = {
	start: (params: Types.MiniGameParams, autoAvailable: boolean, callbacks: Callbacks) -> (),
	press: () -> (),
	stop: () -> (),
	isActive: () -> boolean,
}

function MiniGameUI.create(app: App.App): MiniGameUI
	local root = Ui.panel({
		Name = "MiniGame",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -110),
		Size = UDim2.fromOffset(560, 150),
		BackgroundColor3 = Theme.Background,
		Visible = false,
		Parent = app.gui,
	})
	Ui.stroke(Theme.Stroke, 3).Parent = root
	local scale = Ui.create("UIScale", { Parent = root })

	local title = Ui.label({
		Position = UDim2.fromOffset(20, 8),
		Size = UDim2.new(1, -40, 0, 28),
		TextSize = 24,
		TextXAlignment = Enum.TextXAlignment.Center,
		Text = "Fish on! Tap when the line is in the green!",
		Parent = root,
	})

	local bar = Ui.create("Frame", {
		Name = "Bar",
		Position = UDim2.fromOffset(20, 44),
		Size = UDim2.new(1, -40, 0, 36),
		BackgroundColor3 = Color3.fromRGB(70, 120, 160),
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = root,
	})
	Ui.corner(Theme.SmallCorner).Parent = bar
	local zone = Ui.create("Frame", {
		Name = "Zone",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.fromScale(0.2, 1),
		BackgroundColor3 = Theme.Good,
		BorderSizePixel = 0,
		Parent = bar,
	})
	Ui.corner(Theme.SmallCorner).Parent = zone
	local needle = Ui.create("Frame", {
		Name = "Needle",
		AnchorPoint = Vector2.new(0.5, 0),
		Size = UDim2.new(0, 6, 1, 0),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BorderSizePixel = 0,
		Parent = bar,
	})

	local meterBack = Ui.create("Frame", {
		Position = UDim2.fromOffset(20, 90),
		Size = UDim2.new(1, -40, 0, 14),
		BackgroundColor3 = Theme.PanelAlt,
		BorderSizePixel = 0,
		Parent = root,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = meterBack
	local meterFill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Gold,
		BorderSizePixel = 0,
		Parent = meterBack,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = meterFill
	-- Time left: a fill inside a fixed track, sized by scale only, so it
	-- shrinks to nothing instead of going negative and off the panel.
	local timeTrack = Ui.create("Frame", {
		Position = UDim2.fromOffset(20, 110),
		Size = UDim2.new(1, -40, 0, 4),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ClipsDescendants = true,
		Parent = root,
	})
	local timeFill = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Theme.TextMuted,
		BorderSizePixel = 0,
		Parent = timeTrack,
	})

	local autoButton: TextButton? = nil
	local active = false
	local params: Types.MiniGameParams? = nil
	local presses: { number } = {}
	local startedAt = 0
	local callbacks: Callbacks? = nil
	local renderConn: RBXScriptConnection? = nil

	local function stop()
		active = false
		if renderConn then
			renderConn:Disconnect()
			renderConn = nil
		end
		if autoButton then
			autoButton:Destroy()
			autoButton = nil
		end
		local tween = Ui.tween(scale, 0.15, { Scale = 0.7 })
		tween.Completed:Once(function()
			if not active then
				root.Visible = false
			end
		end)
	end

	local function finish()
		if not active then
			return
		end
		local cb = callbacks
		local list = table.clone(presses)
		stop()
		if cb then
			cb.onFinished(list)
		end
	end

	local function press()
		local p = params
		if not active or not p then
			return
		end
		local t = os.clock() - startedAt
		if #presses >= p.maxPresses then
			return
		end
		table.insert(presses, t)
		local preview = MiniGame.score(p, presses, t)
		local hit = MiniGame.isHit(p, t)
		zone.BackgroundColor3 = if hit then Color3.fromRGB(170, 255, 170) else Theme.Bad
		Ui.tween(zone, 0.25, { BackgroundColor3 = Theme.Good })
		if preview then
			Ui.tween(meterFill, 0.15, { Size = UDim2.fromScale(preview.score, 1) })
			if preview.success then
				title.Text = "Got it!"
				task.delay(0.2, finish)
			end
		end
	end

	local function start(p: Types.MiniGameParams, autoAvailable: boolean, cb: Callbacks)
		params = p
		callbacks = cb
		presses = {}
		active = true
		startedAt = os.clock()
		title.Text = "Fish on! Tap when the line is in the green!"
		zone.Size = UDim2.fromScale(p.zoneWidth, 1)
		meterFill.Size = UDim2.fromScale(0, 1)
		timeFill.Size = UDim2.fromScale(1, 1)
		root.Visible = true
		scale.Scale = 0.7
		Ui.tween(scale, 0.2, { Scale = 1 }, Enum.EasingStyle.Back)

		if autoAvailable and cb.onAuto then
			local onAuto = cb.onAuto
			local button = Ui.button({
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -20, 1, -8),
				Size = UDim2.fromOffset(130, 28),
				TextSize = 16,
				Text = "Auto Reel",
				BackgroundColor3 = Theme.Robux,
				Parent = root,
			}, function()
				if not active then
					return
				end
				title.Text = "Auto reeling..."
				local remaining = MiniGame.autoDuration(p) - (os.clock() - startedAt) + 0.15
				if remaining > 0 then
					task.wait(remaining)
				end
				if active then
					stop()
					onAuto()
				end
			end)
			autoButton = button
		end

		renderConn = RunService.RenderStepped:Connect(function()
			local t = os.clock() - startedAt
			needle.Position = UDim2.fromScale(MiniGame.needleAt(p, t), 0)
			zone.Position = UDim2.fromScale(MiniGame.zoneCenterAt(p, t), 0)
			timeFill.Size = UDim2.fromScale(math.clamp(1 - t / p.duration, 0, 1), 1)
			if t >= p.duration then
				finish()
			end
		end)
	end

	return {
		start = start,
		press = press,
		stop = stop,
		isActive = function()
			return active
		end,
	}
end

return MiniGameUI
