--!strict
-- 2D fish icon. Uses the uploaded image from AssetIds.FishIcons when set;
-- otherwise draws a simple fish (body, tail, eye) tinted by rarity, so the
-- game has distinct icons with zero art. `silhouette` hides uncaught fish.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds)
local Data = require(Shared.Data)
local Rng = require(Shared.Logic.Rng)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)

local FishIcon = {}

export type Options = {
	fishId: string,
	variant: string?,
	silhouette: boolean?,
	size: number?,
}

function FishIcon.create(opts: Options): Frame
	local fish = Data.Fish[opts.fishId]
	local size = opts.size or 80
	local rarityColor = if fish then Theme.rarityColor(fish.rarity) else Theme.TextMuted
	local frame: Frame = Ui.create("Frame", {
		Name = "FishIcon",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = if opts.silhouette then Color3.fromRGB(80, 80, 90) else rarityColor,
		BackgroundTransparency = 0.55,
		BorderSizePixel = 0,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = frame

	local image = fish and AssetIds.fishIcon(fish.icon)
	if image and not opts.silhouette then
		Ui.create("ImageLabel", {
			Size = UDim2.fromScale(0.9, 0.9),
			Position = UDim2.fromScale(0.05, 0.05),
			BackgroundTransparency = 1,
			Image = image,
			ScaleType = Enum.ScaleType.Fit,
			Parent = frame,
		})
		return frame
	end

	-- Per-species variation from the id so every generated icon differs.
	local rng = Rng.new(Rng.hash(opts.fishId))
	local hue = rng.float()
	local bodyColor = if opts.silhouette
		then Color3.fromRGB(30, 30, 35)
		else Color3.fromHSV(hue, 0.45 + rng.float() * 0.3, 0.85)
	local bodyW, bodyH = 0.55 + rng.float() * 0.15, 0.28 + rng.float() * 0.12

	local body = Ui.create("Frame", {
		Name = "Body",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.45, 0.5),
		Size = UDim2.fromScale(bodyW, bodyH),
		BackgroundColor3 = bodyColor,
		BorderSizePixel = 0,
		Parent = frame,
	})
	Ui.corner(UDim.new(0.5, 0)).Parent = body
	local tail = Ui.create("Frame", {
		Name = "Tail",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.45 + bodyW / 2 + 0.06, 0.5),
		Size = UDim2.fromScale(0.2, 0.2),
		Rotation = 45,
		BackgroundColor3 = bodyColor,
		BorderSizePixel = 0,
		Parent = frame,
	})
	Ui.corner(UDim.new(0.2, 0)).Parent = tail
	if not opts.silhouette then
		local eye = Ui.create("Frame", {
			Name = "Eye",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.45 - bodyW / 2 + 0.1, 0.46),
			Size = UDim2.fromScale(0.07, 0.07),
			BackgroundColor3 = Color3.new(1, 1, 1),
			BorderSizePixel = 0,
			Parent = frame,
		})
		Ui.corner(UDim.new(0.5, 0)).Parent = eye
	else
		Ui.label({
			Size = UDim2.fromScale(1, 1),
			Text = "?",
			TextSize = math.floor(size * 0.45),
			TextColor3 = Color3.new(1, 1, 1),
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = frame,
		})
	end

	-- Variant decoration.
	if opts.variant == "Shiny" and not opts.silhouette then
		Ui.create("UIGradient", {
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 255, 255)),
				ColorSequenceKeypoint.new(0.5, Color3.fromRGB(255, 240, 150)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(180, 240, 255)),
			}),
			Rotation = 30,
			Parent = body,
		})
	end
	if opts.variant and opts.variant ~= "Normal" and not opts.silhouette then
		Ui.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 1),
			Size = UDim2.fromScale(1, 0.25),
			Text = opts.variant,
			TextSize = math.max(10, math.floor(size * 0.15)),
			TextColor3 = Color3.new(1, 1, 1),
			TextStrokeTransparency = 0.3,
			TextXAlignment = Enum.TextXAlignment.Center,
			Parent = frame,
		})
	end
	return frame
end

return FishIcon
