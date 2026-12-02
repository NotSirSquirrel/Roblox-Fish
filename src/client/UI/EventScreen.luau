--!strict
-- Weekly event panel: countdown, event fish, community goal progress with a
-- claim button, the player's points and the event leaderboard.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Types = require(Shared.Types)
local App = require(script.Parent.App)
local FishIcon = require(script.Parent.FishIcon)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Window = require(script.Parent.Window)

local EventScreen = {}

function EventScreen.create(app: App.App, serverNow: () -> number)
	local window = Window.new(app.gui, "Events")
	local scroller: ScrollingFrame = Ui.create("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 8,
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		CanvasSize = UDim2.new(),
		Parent = window.content,
	})
	Ui.list(Enum.FillDirection.Vertical, 10).Parent = scroller

	local lastState: Types.ClientState? = nil
	local lastWorld: any = nil
	local leaderboards: { [string]: { any } } = {}

	local function render()
		Ui.clear(scroller)
		local world = lastWorld
		local state = lastState
		if not world or not state then
			return
		end
		local now = serverNow()
		for i, info in world.events do
			local card =
				Ui.panel({ LayoutOrder = i, Size = UDim2.new(1, -12, 0, 330), Parent = scroller })
			Ui.stroke(Color3.fromRGB(150, 110, 220), 2).Parent = card
			local status = if info.active
				then `Live! Ends in {Format.duration(info.endsAt - now)}`
				else `Starts in {Format.duration(info.startsAt - now)}`
			Ui.label({
				Position = UDim2.fromOffset(14, 8),
				Size = UDim2.new(1, -28, 0, 28),
				TextSize = 24,
				Text = info.name,
				Parent = card,
			})
			Ui.label({
				Position = UDim2.fromOffset(14, 38),
				Size = UDim2.new(1, -28, 0, 20),
				TextSize = 16,
				TextColor3 = if info.active then Theme.Good else Theme.TextMuted,
				Text = status,
				Parent = card,
			})
			Ui.label({
				Position = UDim2.fromOffset(14, 60),
				Size = UDim2.new(1, -28, 0, 36),
				TextSize = 14,
				Font = Theme.BodyFont,
				Text = info.description,
				Parent = card,
			})

			-- Event fish.
			local fishRow = Ui.create("Frame", {
				Position = UDim2.fromOffset(14, 100),
				Size = UDim2.new(1, -28, 0, 64),
				BackgroundTransparency = 1,
				Parent = card,
			})
			Ui.list(Enum.FillDirection.Horizontal, 8).Parent = fishRow
			for _, fish in Data.FishList do
				if fish.eventId == info.id then
					FishIcon.create({
						fishId = fish.id,
						size = 60,
						silhouette = state.profile.collection[fish.id] == nil,
					}).Parent =
						fishRow
				end
			end

			-- Community goal.
			local entry = state.profile.events[info.key]
			local myPoints = entry and entry.points or 0
			if info.goalTarget then
				local total = info.goalTotal or 0
				local frac = math.clamp(total / info.goalTarget, 0, 1)
				Ui.label({
					Position = UDim2.fromOffset(14, 172),
					Size = UDim2.new(1, -28, 0, 20),
					TextSize = 16,
					Text = `Community goal: {Format.number(total)} / {Format.number(
						info.goalTarget
					)}  (reward {Format.coins(info.rewardCoins or 0)})`,
					Parent = card,
				})
				local back = Ui.create("Frame", {
					Position = UDim2.fromOffset(14, 196),
					Size = UDim2.new(1, -200, 0, 16),
					BackgroundColor3 = Theme.PanelAlt,
					BorderSizePixel = 0,
					Parent = card,
				})
				Ui.corner(UDim.new(0.5, 0)).Parent = back
				local fill = Ui.create("Frame", {
					Size = UDim2.fromScale(frac, 1),
					BackgroundColor3 = Color3.fromRGB(150, 110, 220),
					BorderSizePixel = 0,
					Parent = back,
				})
				Ui.corner(UDim.new(0.5, 0)).Parent = fill
				Ui.button({
					AnchorPoint = Vector2.new(1, 0),
					Position = UDim2.new(1, -14, 0, 186),
					Size = UDim2.fromOffset(160, 36),
					TextSize = 16,
					Text = "Claim reward",
					BackgroundColor3 = Theme.Gold,
					Parent = card,
				}, function()
					local r = app.request("ClaimEventReward", info.id)
					if r.ok then
						app.toast(`Event reward: +{Format.coins(r.coins or 0)}!`, Theme.Gold)
					else
						app.toast(Format.error(r.err), Theme.Bad)
					end
				end)
			end

			-- Points + leaderboard.
			Ui.label({
				Position = UDim2.fromOffset(14, 226),
				Size = UDim2.new(1, -28, 0, 20),
				TextSize = 16,
				Text = `Your points: {Format.number(myPoints)}`,
				Parent = card,
			})
			local rows: { any } = leaderboards[info.id] or {}
			local lines = {}
			for _, row in rows do
				table.insert(lines, `#{row.rank}  {row.name}  -  {Format.number(row.points)}`)
				if #lines >= 5 then
					break
				end
			end
			Ui.label({
				Position = UDim2.fromOffset(14, 250),
				Size = UDim2.new(1, -28, 0, 76),
				TextSize = 14,
				Font = Theme.BodyFont,
				TextYAlignment = Enum.TextYAlignment.Top,
				Text = if #lines > 0
					then "Top anglers:\n" .. table.concat(lines, "\n")
					else "Leaderboard updates every minute.",
				Parent = card,
			})
		end
	end

	local baseOpen = window.open
	window.open = function()
		baseOpen()
		render()
		task.spawn(function()
			for _, info in (lastWorld and lastWorld.events) or {} do
				local r = app.request("GetLeaderboard", info.id)
				if r.ok then
					leaderboards[info.id] = r.rows
				end
			end
			if window.isOpen() then
				render()
			end
		end)
	end

	local function refresh(state: Types.ClientState)
		lastState = state
		if window.isOpen() then
			render()
		end
	end

	local function refreshWorld(world: any)
		lastWorld = world
		if window.isOpen() then
			render()
		end
	end

	return { window = window, refresh = refresh, refreshWorld = refreshWorld }
end

return EventScreen
