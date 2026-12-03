--!strict
-- Input and flow for fishing on the client:
--   Idle    -> rod equipped (slot 1), click/tap the water (or press Cast)
--              -> request Cast
--   Waiting -> server sends Bite -> mini-game starts
--   Reeling -> click/tap/Space/gamepad A records presses -> SubmitReel
--   any     -> server sends FishingEnded -> catch popup -> Idle
-- The client never decides the outcome; it just reports press times.
local CollectionService = game:GetService("CollectionService")
local ContextActionService = game:GetService("ContextActionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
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

local FishingController = {}

type Phase = "Idle" | "Casting" | "Waiting" | "Reeling" | "Submitting"

local REEL_ACTION = "CozyFishingReel"
local CAST_DISTANCE = 30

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

-- Water point under the cursor / touch position, if any.
local function waterAtScreen(position: Vector2): Vector3?
	local camera = workspace.CurrentCamera
	if not camera then
		return nil
	end
	local ray = camera:ViewportPointToRay(position.X, position.Y)
	local hit = workspace:Raycast(ray.Origin, ray.Direction * 500, waterParams())
	return hit and hit.Position
end

-- Water point in front of the character (Cast button / gamepad).
local function waterInFront(): Vector3?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return nil
	end
	local ahead = root.Position + root.CFrame.LookVector * CAST_DISTANCE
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
			app.toast("Face the water to cast.", Theme.Accent)
		end
		return
	end
	setPhase("Casting")
	playSound("Cast")
	RodAnimator.cast()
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
	RodAnimator.finish(payload.caught == true)
	local popup = UIController.catchPopup
	if popup then
		popup.show(payload)
	end
	playSound(if payload.caught then "Catch" else "Escape")
end

function FishingController.init() end

function FishingController.start()
	UIController.onCastPressed = function()
		if phase == "Idle" then
			cast(waterInFront())
		elseif phase == "Waiting" then
			cancel()
		elseif phase == "Reeling" then
			reelPress()
		end
	end

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		local isClick = input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch
		if not isClick then
			if input.KeyCode == Enum.KeyCode.ButtonX and phase == "Idle" then
				cast(waterInFront())
			end
			return
		end
		if phase == "Reeling" then
			reelPress()
		elseif phase == "Idle" and rodEquipped() and not UIController.anyWindowOpen() then
			local pos = input.Position
			local target = waterAtScreen(Vector2.new(pos.X, pos.Y))
			if target then
				cast(target)
			end
		end
	end)

	StateController.Bite:Connect(onBite)
	StateController.FishingEnded:Connect(onEnded)

	player.CharacterRemoving:Connect(function()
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
