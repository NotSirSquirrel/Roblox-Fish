--!strict
-- Gear and progression: rods, bait, boats and zones. Shows requirements and
-- disables what the player cannot afford or has not reached yet.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Types = require(Shared.Types)
local ZoneUnlock = require(Shared.Logic.ZoneUnlock)
local RodModel = require(Shared.Visual.RodModel)
local App = require(script.Parent.App)
local Format = require(script.Parent.Format)
local Theme = require(script.Parent.Theme)
local Ui = require(script.Parent.Ui)
local Window = require(script.Parent.Window)

local UpgradeScreen = {}

type Row = {
	title: string,
	lines: { string },
	action: string?,
	enabled: boolean,
	color: Color3?,
	onAction: (() -> ())?,
	rod: Types.RodDef?, -- show a 3D preview of this rod
}

-- Built once per rod and re-parented on every render (about a dozen parts
-- each, so rebuilding them on every coin change would be wasteful).
local previews: { [string]: ViewportFrame } = {}

-- Takes the cached previews out of the grid so Ui.clear does not destroy them.
local function detachPreviews()
	for _, viewport in previews do
		viewport.Parent = nil
	end
end

-- A small 3D picture of the rod (the same model the player holds).
local function rodPreview(rod: Types.RodDef, parent: Instance)
	local cached = previews[rod.id]
	if cached then
		cached.Parent = parent
		return
	end
	local viewport = Instance.new("ViewportFrame")
	viewport.Name = "Preview"
	viewport.AnchorPoint = Vector2.new(1, 0)
	viewport.Position = UDim2.new(1, -10, 0, 6)
	viewport.Size = UDim2.fromOffset(150, 66)
	viewport.BackgroundTransparency = 1
	viewport.Ambient = Color3.fromRGB(200, 200, 200)
	viewport.LightColor = Color3.new(1, 1, 1)
	viewport.LightDirection = Vector3.new(-1, -1, -1)
	local model = Instance.new("Model")
	-- Lay the rod across the frame: tip to the right, tilted up a little.
	local built = RodModel.build(
		rod,
		nil,
		CFrame.Angles(0, 0, math.rad(12)) * CFrame.Angles(0, math.rad(-90), 0)
	)
	RodModel.anchor(built, model)
	model.Parent = viewport
	local camera = Instance.new("Camera")
	camera.FieldOfView = 30
	local center = Vector3.new(built.length / 2 - 0.8, 0, 0)
	camera.CFrame = CFrame.lookAt(center + Vector3.new(0, 0, built.length * 1.55), center)
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	viewport.Parent = parent
	previews[rod.id] = viewport
end

function UpgradeScreen.create(app: App.App)
	local window = Window.new(app.gui, "Gear & Zones")
	local grid = Window.scrollGrid(window.content, Vector2.new(370, 130))
	local currentTab = "Rods"
	local lastState: Types.ClientState? = nil

	local function act(name: string, ...: any)
		local result = app.request(name, ...)
		if not result.ok then
			app.toast(Format.error(result.err), Theme.Bad)
		end
		return result
	end

	local function card(row: Row, order: number)
		local c = Ui.panel({ LayoutOrder = order, Parent = grid })
		Ui.stroke(Theme.PanelAlt, 2).Parent = c
		Ui.label({
			Position = UDim2.fromOffset(14, 8),
			Size = UDim2.new(1, -28, 0, 26),
			TextSize = 22,
			Text = row.title,
			Parent = c,
		})
		Ui.label({
			Position = UDim2.fromOffset(14, 36),
			Size = UDim2.new(1, -170, 0, 80),
			TextSize = 14,
			Font = Theme.BodyFont,
			TextColor3 = Theme.TextMuted,
			TextYAlignment = Enum.TextYAlignment.Top,
			Text = table.concat(row.lines, "\n"),
			Parent = c,
		})
		if row.rod then
			rodPreview(row.rod, c)
		end
		if row.action then
			Ui.button({
				AnchorPoint = Vector2.new(1, 1),
				Position = UDim2.new(1, -12, 1, -12),
				Size = UDim2.fromOffset(140, 40),
				TextSize = 16,
				Text = row.action,
				BackgroundColor3 = if row.enabled
					then (row.color or Theme.Accent)
					else Theme.TextMuted,
				Parent = c,
			}, function()
				if row.enabled and row.onAction then
					row.onAction()
				end
			end)
		end
	end

	local function render()
		local state = lastState
		if not state then
			return
		end
		local p = state.profile
		detachPreviews()
		Ui.clear(grid)
		if currentTab == "Rods" then
			for i, rod in Data.RodList do
				local owned = p.rods[rod.id] == true
				local equipped = p.equippedRod == rod.id
				local lines = {
					`Luck +{math.floor(rod.luck * 100)}%   Control +{math.floor(rod.control * 100)}%`,
					`Bite speed x{rod.biteSpeed}   Max weight {rod.maxWeight} kg`,
					if owned
						then "Owned"
						else `Level {rod.levelRequired}  -  {Format.coins(rod.price)}`,
				}
				card({
					title = rod.name,
					lines = lines,
					rod = rod,
					action = if equipped then "Equipped" elseif owned then "Equip" else "Buy",
					enabled = not equipped
						and (owned or (p.level >= rod.levelRequired and p.coins >= rod.price)),
					onAction = function()
						act(if owned then "EquipRod" else "BuyRod", rod.id)
					end,
				}, i)
			end
		elseif currentTab == "Bait" then
			card({
				title = "No bait",
				lines = { "Slower bites and no luck bonus." },
				action = if p.equippedBait == nil then "Equipped" else "Use",
				enabled = p.equippedBait ~= nil,
				onAction = function()
					act("EquipBait", nil)
				end,
			}, 0)
			for i, bait in Data.BaitList do
				local count = p.baits[bait.id] or 0
				local equipped = p.equippedBait == bait.id
				local unlocked = p.level >= bait.levelRequired
				card({
					title = `{bait.name} (x{count})`,
					lines = {
						`Luck +{math.floor(bait.luck * 100)}%   Bite speed x{bait.biteSpeed}`,
						`{bait.packSize} for {Format.coins(bait.price)}`
							.. (if unlocked then "" else `  -  Level {bait.levelRequired}`),
					},
					action = `Buy {bait.packSize}`,
					enabled = unlocked and p.coins >= bait.price,
					onAction = function()
						local r = act("BuyBait", bait.id, 1)
						if r.ok and not equipped then
							act("EquipBait", bait.id)
						end
					end,
				}, i * 2)
				if count > 0 and not equipped then
					card({
						title = `Use {bait.name}`,
						lines = { "Equip this bait." },
						action = "Equip",
						enabled = true,
						onAction = function()
							act("EquipBait", bait.id)
						end,
					}, i * 2 + 1)
				end
			end
		elseif currentTab == "Boats" then
			for i, boat in Data.BoatList do
				local owned = p.boats[boat.id] == true
				card({
					title = boat.name,
					lines = {
						"Needed to reach the far islands.",
						if owned
							then "Owned"
							else `Level {boat.levelRequired}  -  {Format.coins(boat.price)}`,
					},
					action = if owned then "Owned" else "Buy",
					enabled = not owned and p.level >= boat.levelRequired and p.coins >= boat.price,
					onAction = function()
						act("BuyBoat", boat.id)
					end,
				}, i)
			end
		elseif currentTab == "Zones" then
			for i, zone in Data.ZoneList do
				local unlocked = p.zones[zone.id] == true
				local here = p.currentZone == zone.id
				local check = ZoneUnlock.check(p, zone)
				local req = { `Level {zone.unlock.level}` }
				if zone.unlock.boat then
					local boat = Data.Boats[zone.unlock.boat]
					table.insert(req, "Boat: " .. (if boat then boat.name else zone.unlock.boat))
				end
				if zone.unlock.coins > 0 then
					table.insert(req, Format.coins(zone.unlock.coins))
				end
				card({
					title = zone.name,
					lines = {
						zone.description,
						if unlocked then "Unlocked" else "Needs " .. table.concat(req, ", "),
					},
					action = if here then "You're here" elseif unlocked then "Travel" else "Unlock",
					enabled = (unlocked and not here) or (not unlocked and check.ok),
					color = if unlocked then Theme.Accent else Theme.Gold,
					onAction = function()
						if unlocked then
							local r = act("Travel", zone.id)
							if r.ok then
								app.closeWindows()
							end
						else
							local r = act("UnlockZone", zone.id)
							if r.ok then
								app.toast(`{zone.name} unlocked!`, Theme.Good)
							end
						end
					end,
				}, i)
			end
		end
	end

	window.setTabs({ "Rods", "Bait", "Boats", "Zones" }, function(name)
		currentTab = name
		render()
	end)

	local baseOpen = window.open
	window.open = function()
		baseOpen()
		window.selectTab(currentTab)
	end

	local function refresh(state: Types.ClientState)
		lastState = state
		if window.isOpen() then
			render()
		end
	end

	return { window = window, refresh = refresh }
end

return UpgradeScreen
