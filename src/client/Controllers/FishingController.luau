--!strict
-- Input and flow for fishing on the client:
--   Idle     -> rod equipped (slot 1); hold the mouse on the world, the Cast
--               button or gamepad R2 -> Charging
--   Charging -> a power bar fills; release casts in the direction the
--               character faces, further the longer it was held -> Cast
--   Waiting -> server sends Bite -> mini-game starts
--   Reeling -> click/tap/Space/gamepad A records presses -> SubmitReel
--   any     -> server sends FishingEnded -> catch popup -> Idle
-- The client never decides the outcome; it just reports press times.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.AssetIds)
local Config = require(Shared.Config)
local RodAnimator = require(script.Parent.RodAnimator)
local StateController = require(script.Parent.StateController)
local UIController = require(script.Parent.UIController)
local UI = script.Parent.Parent:WaitForChild("UI")
local Format = require(UI.Format)
local Theme = require(UI.Theme)
local Ui = require(UI.Ui)

local FishingController = {}

type Phase = "Idle" | "Charging" | "Casting" | "Waiting" | "Reeling" | "Submitting"

local REEL_ACTION = "CozyFishingReel"

local player = Players.LocalPlayer
local phase: Phase = "Idle"

local function playSound(key: string)
	local id = AssetIds.Sounds[key]
	if not AssetIds.isSet(id) then
		return
	end
	local sound = Instance.new("Sound")
	sound.SoundId = id
	sound.Parent = SoundService
	sound:Play()
	-- Destroy even if the sound never loads (Ended would never fire).
	Debris:AddItem(sound, 15)
end

local function setPhase(newPhase: Phase)
	phase = newPhase
	local hud = UIController.hud
	if not hud then
		return
	end
	local button = hud.castButton
	if newPhase == "Idle" then
		button.Text = "Cast"
		button.BackgroundColor3 = Theme.Good
	elseif newPhase == "Charging" then
		button.Text = "Release!"
		button.BackgroundColor3 = Theme.Gold
	elseif newPhase == "Waiting" or newPhase == "Casting" then
		button.Text = "Reel in"
		button.BackgroundColor3 = Theme.Accent
	elseif newPhase == "Reeling" then
		button.Text = "Reel!"
		button.BackgroundColor3 = Theme.Gold
	end
end

local function waterParams(): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = CollectionService:GetTagged("FishingWater")
	return params
end

-- Where a cast with `power` (0..1) lands: straight ahead of the character,
-- CAST_MIN..CAST_MAX studs away, on the water. Nil if that spot is not water.
local function castTarget(power: number): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	if flat.Magnitude < 0.01 then
		return nil
	end
	local distance = Config.CAST_MIN_DISTANCE
		+ (Config.CAST_MAX_DISTANCE - Config.CAST_MIN_DISTANCE) * power
	local ahead = root.Position + flat.Unit * distance
	local hit =
		workspace:Raycast(ahead + Vector3.new(0, 40, 0), Vector3.new(0, -100, 0), waterParams())
	return hit and hit.Position
end

local function rodEquipped(): boolean
	local character = player.Character
	local rod = character and character:FindFirstChild(Config.ROD_TOOL_NAME)
	return rod ~= nil and rod:IsA("Tool")
end

local function cast(target: Vector3?)
	if phase ~= "Idle" then
		return
	end
	local app = UIController.app
	if not rodEquipped() then
		if app then
			app.toast(Format.error("NoRod"), Theme.Accent)
		end
		return
	end
	if not target then
		if app then
			app.toast("That lands on dry land. Face the water, or hold longer.", Theme.Accent)
		end
		return
	end
	setPhase("Casting")
	playSound("Cast")
	local result = StateController.request("Cast", target)
	if result.ok then
		if (phase :: string) == "Casting" then
			setPhase("Waiting")
		end
	else
		RodAnimator.reset()
		setPhase("Idle")
		if app then
			app.toast(Format.error(result.err), Theme.Bad)
		end
	end
end

local function cancel()
	if phase == "Waiting" then
		StateController.request("CancelFishing")
		RodAnimator.reset()
		setPhase("Idle")
	end
end

local function reelPress()
	local miniGame = UIController.miniGame
	if phase == "Reeling" and miniGame and miniGame.isActive() then
		miniGame.press()
		RodAnimator.press()
	end
end

local function unbindReel()
	ContextActionService:UnbindAction(REEL_ACTION)
end

local function onBite(params)
	if phase ~= "Waiting" then
		return
	end
	local miniGame = UIController.miniGame
	if not miniGame then
		return
	end
	setPhase("Reeling")
	playSound("Bite")
	RodAnimator.bite()
	-- Space / gamepad A press the reel without jumping while the game runs.
	ContextActionService:BindActionAtPriority(REEL_ACTION, function(_, state)
		if state == Enum.UserInputState.Begin then
			reelPress()
		end
		return Enum.ContextActionResult.Sink
	end, false, Enum.ContextActionPriority.High.Value, Enum.KeyCode.Space, Enum.KeyCode.ButtonA)

	local state = StateController.state
	local hasAuto = state ~= nil and state.passes.AutoReel == true
	miniGame.start(params, hasAuto, {
		onFinished = function(presses)
			unbindReel()
			setPhase("Submitting")
			StateController.request("SubmitReel", presses)
			-- The outcome arrives via FishingEnded.
		end,
		onAuto = function()
			unbindReel()
			setPhase("Submitting")
			local r = StateController.request("AutoReel")
			if not r.ok then
				setPhase("Idle")
				local app = UIController.app
				if app then
					app.toast(Format.error(r.err), Theme.Bad)
				end
			end
		end,
	})
end

local function onEnded(payload: { [string]: any })
	unbindReel()
	local miniGame = UIController.miniGame
	if miniGame and miniGame.isActive() then
		miniGame.stop()
	end
	setPhase("Idle")
	-- Reeling in with nothing on the line (or putting the rod away) is not a
	-- result worth a popup.
	if payload.reason == "Cancelled" then
		RodAnimator.reset()
		return
	end
	RodAnimator.finish(payload.caught == true)
	local popup = UIController.catchPopup
	if popup then
		popup.show(payload)
	end
	playSound(if payload.caught then "Catch" else "Escape")
end

-- ===== Charging a cast =====

local chargeStart = 0
local lastReleaseAt = 0
local chargeInput: InputObject? = nil -- only this input's release casts
local chargeBar: Frame? = nil
local chargeFill: Frame? = nil
local chargeConn: RBXScriptConnection? = nil

local function chargePower(): number
	return math.clamp((os.clock() - chargeStart) / Config.CAST_CHARGE_TIME, 0, 1)
end

local function buildChargeBar()
	local app = UIController.app
	if not app or chargeBar then
		return
	end
	-- Above the Cast button.
	local bar = Ui.create("Frame", {
		Name = "CastPower",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -100),
		Size = UDim2.fromOffset(240, 18),
		BackgroundColor3 = Theme.Panel,
		BorderSizePixel = 0,
		Visible = false,
		Parent = app.gui,
	}) :: Frame
	Ui.corner(UDim.new(0.5, 0)).Parent = bar
	Ui.stroke(Theme.Stroke, 2).Parent = bar
	local fill = Ui.create("Frame", {
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = Theme.Good,
		BorderSizePixel = 0,
		Parent = bar,
	}) :: Frame
	Ui.corner(UDim.new(0.5, 0)).Parent = fill
	chargeBar = bar
	chargeFill = fill
end

local function stopChargeUi()
	if chargeConn then
		chargeConn:Disconnect()
		chargeConn = nil
	end
	if chargeBar then
		chargeBar.Visible = false
	end
end

local cancelCharge: () -> ()

local function startCharge(input: InputObject)
	if phase ~= "Idle" or UIController.anyWindowOpen() then
		return
	end
	if not rodEquipped() then
		local app = UIController.app
		if app then
			app.toast(Format.error("NoRod"), Theme.Accent)
		end
		return
	end
	buildChargeBar()
	setPhase("Charging")
	chargeStart = os.clock()
	chargeInput = input
	if chargeBar then
		chargeBar.Visible = true
	end
	chargeConn = RunService.RenderStepped:Connect(function()
		-- Never get stuck charging (missed release, rod put away).
		if not rodEquipped() or os.clock() - chargeStart > Config.CAST_CHARGE_TIME + 3 then
			cancelCharge()
			return
		end
		local power = chargePower()
		local fill = chargeFill
		if fill then
			fill.Size = UDim2.fromScale(power, 1)
			fill.BackgroundColor3 = Theme.Good:Lerp(Theme.Gold, power)
		end
		RodAnimator.windup(power)
	end)
end

local function releaseCharge(input: InputObject)
	if phase ~= "Charging" or input ~= chargeInput then
		return
	end
	chargeInput = nil
	local power = chargePower()
	lastReleaseAt = os.clock()
	stopChargeUi()
	setPhase("Idle")
	RodAnimator.cast()
	cast(castTarget(power))
	if (phase :: Phase) == "Idle" then
		RodAnimator.reset() -- the cast was refused
	end
end

function cancelCharge()
	chargeInput = nil
	if phase == "Charging" then
		stopChargeUi()
		setPhase("Idle")
		RodAnimator.reset()
	end
end

function FishingController.init() end

function FishingController.start()
	-- The Cast button: hold to charge in Idle; tap to reel in while waiting,
	-- or to press during the mini-game.
	UIController.onCastPressed = function()
		-- The click that released a charge also "activates" the button.
		if os.clock() - lastReleaseAt < 0.5 then
			return
		end
		if phase == "Waiting" then
			cancel()
		elseif phase == "Reeling" then
			reelPress()
		end
	end
	local hud = UIController.hud
	if hud then
		hud.castButton.InputBegan:Connect(function(input)
			local t = input.UserInputType
			if t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch then
				startCharge(input)
			end
		end)
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local isClick = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		-- Gamepad: right trigger (X is taken by stall and gate prompts).
		if input.KeyCode == Enum.KeyCode.ButtonR2 then
			startCharge(input)
		elseif isClick then
			if phase == "Reeling" then
				reelPress()
			elseif input.UserInputType == Enum.UserInputType.MouseButton1 then
				-- Touches on the world turn the camera on phones; there the
				-- Cast button charges instead.
				startCharge(input)
			end
		end
	end)
	-- Release anywhere (even off the button or over UI) casts.
	UserInputService.InputEnded:Connect(releaseCharge)
	UserInputService.WindowFocusReleased:Connect(cancelCharge)
	GuiService.MenuOpened:Connect(cancelCharge)

	StateController.Bite:Connect(onBite)
	StateController.FishingEnded:Connect(onEnded)

	player.CharacterRemoving:Connect(function()
		cancelCharge()
		unbindReel()
		local miniGame = UIController.miniGame
		if miniGame and miniGame.isActive() then
			miniGame.stop()
		end
		if phase ~= "Idle" then
			StateController.request("CancelFishing")
		end
		setPhase("Idle")
	end)
end

return FishingController
