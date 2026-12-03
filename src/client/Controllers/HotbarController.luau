--!strict
-- Our own one-slot hotbar for the fishing rod, with a 3D picture of the
-- equipped rod, replacing Roblox's default backpack bar (which can only show
-- uploaded images). Press 1 (gamepad Y), click or tap the slot to take the
-- rod out or put it away.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local StateController = require(script.Parent.StateController)
local UIController = require(script.Parent.UIController)
local UI = script.Parent.Parent:WaitForChild("UI")
local RodPreview = require(UI.RodPreview)
local Theme = require(UI.Theme)
local Ui = require(UI.Ui)

local HotbarController = {}

local player = Players.LocalPlayer

local function findRod(): (Tool?, boolean)
	local character = player.Character
	local held = character and character:FindFirstChild(Config.ROD_TOOL_NAME)
	if held and held:IsA("Tool") then
		return held, true
	end
	local backpack = player:FindFirstChildOfClass("Backpack")
	local stored = backpack and backpack:FindFirstChild(Config.ROD_TOOL_NAME)
	if stored and stored:IsA("Tool") then
		return stored, false
	end
	return nil, false
end

local function toggle()
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local rod, held = findRod()
	if not humanoid or not rod then
		return
	end
	if held then
		humanoid:UnequipTools()
	else
		humanoid:EquipTool(rod)
	end
end

-- The default bar can refuse to hide while the core GUI is still loading.
local function hideDefaultBackpack()
	for _ = 1, 10 do
		local ok = pcall(function()
			StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		end)
		if ok then
			return
		end
		task.wait(1)
	end
end

function HotbarController.init() end

function HotbarController.start()
	task.spawn(hideDefaultBackpack)
	local app = UIController.app
	assert(app, "UIController must start first")

	-- Left of the Cast button (bottom centre).
	local slot = Ui.button({
		Name = "RodSlot",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(0.5, -112, 1, -24),
		Size = UDim2.fromOffset(64, 64),
		Text = "",
		BackgroundColor3 = Theme.Panel,
		Parent = app.gui,
	}, toggle)
	local stroke = Ui.stroke(Theme.PanelAlt, 3)
	stroke.Parent = slot
	Ui.label({
		Position = UDim2.fromOffset(5, 2),
		Size = UDim2.fromOffset(16, 16),
		TextSize = 14,
		Text = "1",
		ZIndex = 3,
		Parent = slot,
	})
	local previews = RodPreview.cache(true)
	local shownRod = ""

	local function update()
		local state = StateController.state
		local rodId = if state then state.profile.equippedRod else Config.STARTING_ROD
		local def = Data.Rods[rodId] or Data.RodList[1]
		if def.id ~= shownRod then
			previews.detach()
			previews.place(def, slot, {
				Position = UDim2.fromOffset(2, 2),
				Size = UDim2.new(1, -4, 1, -4),
			})
			shownRod = def.id
		end
		local rod, held = findRod()
		slot.Visible = rod ~= nil
		stroke.Color = if held then Theme.Gold else Theme.PanelAlt
		slot.BackgroundColor3 = if held then Theme.PanelAlt else Theme.Panel
	end

	local characterConns: { RBXScriptConnection } = {}
	local function watchCharacter(character: Model)
		for _, c in characterConns do
			c:Disconnect()
		end
		characterConns = {
			character.ChildAdded:Connect(update),
			character.ChildRemoved:Connect(update),
		}
		update()
	end
	player.CharacterAdded:Connect(watchCharacter)
	if player.Character then
		watchCharacter(player.Character)
	end
	player.ChildAdded:Connect(function(child)
		if child:IsA("Backpack") then
			child.ChildAdded:Connect(update)
			child.ChildRemoved:Connect(update)
			update()
		end
	end)
	local backpack = player:FindFirstChildOfClass("Backpack")
	if backpack then
		backpack.ChildAdded:Connect(update)
		backpack.ChildRemoved:Connect(update)
	end
	StateController.Changed:Connect(update)

	UserInputService.InputBegan:Connect(function(input, processed)
		local key = input.KeyCode
		-- 1 / numpad 1 on keyboard, Y on a gamepad (the default bar is hidden).
		if
			not processed
			and (
				key == Enum.KeyCode.One
				or key == Enum.KeyCode.KeypadOne
				or key == Enum.KeyCode.ButtonY
			)
		then
			toggle()
		end
	end)
	update()
end

return HotbarController
