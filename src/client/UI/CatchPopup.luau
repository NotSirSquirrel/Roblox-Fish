--!strict
-- Result card after a reel: fish icon, name, rarity, variant, weight, price
-- and NEW / RECORD badges. Escapes and snapped lines get a short message.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local App = require(script.Parent.App)
local FishIcon = require(script.Parent.FishIcon)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local CatchPopup = {}

local REASONS: { [string]: string } = {
	Escaped = "It got away...",
	TimedOut = "Too slow! It got away.",
	LineSnapped = "Snap! Too heavy for your rod.",
	BagFull = "Your bag is full!",
	NoBite = "Nothing's biting here right now.",
	Error = "The line got tangled. Try again!",
	Cancelled = "Reeled in.",
}

export type CatchPopup = { show: (payload: { [string]: any }) -> () }

function CatchPopup.create(app: App.App): CatchPopup
	local card = Ui.panel({
		Name = "CatchPopup",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromOffset(360, 300),
		BackgroundColor3 = Theme.Background,
		Visible = false,
		Parent = app.gui,
	})
	local stroke = Ui.stroke(Theme.Stroke, 4)
	stroke.Parent = card
	local scale = Ui.create("UIScale", { Parent = card })
	local body = Ui.create("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = card,
	})
	Ui.list(Enum.FillDirection.Vertical, 6, Enum.HorizontalAlignment.Center).Parent = body
	Ui.padding(16).Parent = body

	local hideToken = 0

	local function line(text: string, size: number, color: Color3?, order: number)
		return Ui.label({
			Size = UDim2.new(1, 0, 0, size + 6),
			TextSize = size,
			TextColor3 = color or Theme.Text,
			TextXAlignment = Enum.TextXAlignment.Center,
			Text = text,
			LayoutOrder = order,
			Parent = body,
		})
	end

	local function show(payload: { [string]: any })
		Ui.clear(body)
		hideToken += 1
		local token = hideToken
		local fish = payload.fishId and Data.Fish[payload.fishId]
		if payload.caught and fish then
			local icon =
				FishIcon.create({ fishId = fish.id, variant = payload.variant, size = 110 })
			icon.LayoutOrder = 1
			icon.Parent = body
			local rarityColor = Theme.rarityColor(fish.rarity)
			stroke.Color = rarityColor
			local title = fish.name
			if payload.variant and payload.variant ~= "Normal" then
				title = `{payload.variant} {title}`
			end
			line(title, 26, nil, 2)
			line(`{fish.rarity}  -  {Format.kg(payload.weight or 0)}`, 18, rarityColor, 3)
			line(
				`Worth {Format.coins(payload.price or 0)}  +{payload.xp or 0} XP`,
				18,
				Theme.Gold,
				4
			)
			local badges = {}
			if payload.newSpecies then
				table.insert(badges, "NEW!")
			elseif payload.newVariant then
				table.insert(badges, "NEW VARIANT!")
			end
			if payload.newRecord and not payload.newSpecies then
				table.insert(badges, "RECORD!")
			end
			if (payload.levelsGained or 0) > 0 then
				table.insert(badges, "LEVEL UP!")
			end
			if #badges > 0 then
				line(table.concat(badges, "  "), 20, Theme.Good, 5)
			end
		else
			stroke.Color = Theme.Stroke
			line(REASONS[payload.reason or ""] or "It got away...", 24, nil, 1)
			if fish and payload.reason ~= "NoBite" then
				line(`It looked like a {fish.rarity} fish.`, 16, Theme.TextMuted, 2)
			end
		end
		card.Visible = true
		scale.Scale = 0.5
		Ui.tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		task.delay(if payload.caught then 3.5 else 2, function()
			if hideToken ~= token then
				return
			end
			local tween =
				Ui.tween(scale, 0.2, { Scale = 0 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			tween.Completed:Once(function()
				if hideToken == token then
					card.Visible = false
				end
			end)
		end)
	end

	return { show = show }
end

return CatchPopup
