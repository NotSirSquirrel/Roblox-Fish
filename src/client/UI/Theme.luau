--!strict
-- Colours, fonts and sizes for every screen. Designed at 1280x720; UIScale
-- (see Controllers/UIController) scales everything to the real viewport.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Data = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("Data"))

local Theme = {
	Font = Enum.Font.FredokaOne,
	BodyFont = Enum.Font.Gotham,

	Background = Color3.fromRGB(255, 248, 235),
	Panel = Color3.fromRGB(255, 255, 255),
	PanelAlt = Color3.fromRGB(245, 236, 220),
	Text = Color3.fromRGB(70, 55, 45),
	TextMuted = Color3.fromRGB(140, 125, 110),
	Accent = Color3.fromRGB(90, 170, 220),
	Good = Color3.fromRGB(110, 200, 120),
	Bad = Color3.fromRGB(230, 100, 90),
	Gold = Color3.fromRGB(255, 196, 60),
	Robux = Color3.fromRGB(0, 176, 111),
	Stroke = Color3.fromRGB(120, 95, 70),
	Shadow = Color3.fromRGB(0, 0, 0),

	Corner = UDim.new(0, 14),
	SmallCorner = UDim.new(0, 8),
}

function Theme.rarityColor(rarityId: string): Color3
	local def = Data.Rarities[rarityId]
	if def then
		return Color3.fromRGB(def.color[1], def.color[2], def.color[3])
	end
	return Theme.TextMuted
end

return Theme
