--!strict
-- Procedural rod animation: no animation assets, it just swings the held
-- rod by changing the Tool's Grip every frame. Runs on this client only (other
-- players see the rod at rest). FishingController calls the cues:
--   windup() lean back as the cast charges
--   cast()   whip forward, then settle
--   bite()   tip yanks down and shakes
--   press()  a small lift on each reel press
--   finish() lift on a catch, a shake on an escape, then back to rest
--   reset()  straight back to rest
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RodModel = require(Shared.Visual.RodModel)

local RodAnimator = {}

local REST = Config.ROD_REST_PITCH
local player = Players.LocalPlayer

local pitch = REST -- current angle (degrees up)
local target = REST -- angle being eased towards
local kick = 0 -- extra lift that decays quickly (reel presses)
local shake = 0 -- shake amplitude in degrees, decays
local bobbing = false -- gentle bob while waiting for a bite
local clock = 0
local token = 0 -- cancels older sequences
local lastAngle = math.huge -- last angle written to the Grip
local lastRod: Tool? = nil

local function heldRod(): Tool?
	local character = player.Character
	local rod = character and character:FindFirstChild(Config.ROD_TOOL_NAME)
	if rod and rod:IsA("Tool") then
		return rod
	end
	return nil
end

-- Steps: { angle, seconds to hold before the next step }.
local function sequence(steps: { { number } }, after: (() -> ())?)
	token += 1
	local mine = token
	task.spawn(function()
		for _, step in steps do
			if token ~= mine then
				return
			end
			target = step[1]
			task.wait(step[2])
		end
		if token == mine and after then
			after()
		end
	end)
end

-- While charging: lean the rod back over the shoulder as power builds.
function RodAnimator.windup(power: number)
	token += 1
	bobbing = false
	target = REST + 60 * power
end

function RodAnimator.cast()
	bobbing = false
	shake = 0
	sequence({ { REST - 25, 0.25 }, { REST - 8, 0 } }, function()
		bobbing = true
	end)
end

function RodAnimator.bite()
	bobbing = false
	sequence({ { REST - 20, 0.15 }, { REST + 10, 0 } })
	shake = 6
end

function RodAnimator.press()
	kick = math.min(kick + 7, 14)
	shake = math.max(shake, 1.5)
end

function RodAnimator.finish(caught: boolean)
	bobbing = false
	if caught then
		sequence({ { REST + 45, 0.6 }, { REST, 0 } })
	else
		shake = 5
		sequence({ { REST - 10, 0.4 }, { REST, 0 } })
	end
end

function RodAnimator.reset()
	token += 1
	bobbing = false
	target = REST
	shake = 0
	kick = 0
end

local function step(dt: number)
	local rod = heldRod()
	if not rod then
		return
	end
	clock += dt
	pitch += (target - pitch) * math.min(1, dt * 14)
	kick *= math.exp(-dt * 10)
	shake *= math.exp(-dt * 3)
	local bob = if bobbing then math.sin(clock * 2) * 2 else 0
	local jitter = if shake > 0.05 then math.sin(clock * 45) * shake else 0
	local angle = pitch + kick + bob + jitter
	-- Each Grip write re-applies the hand weld; skip it while at rest.
	if rod ~= lastRod or math.abs(angle - lastAngle) > 0.05 then
		rod.Grip = RodModel.grip(angle)
		lastAngle = angle
		lastRod = rod
	end
end

function RodAnimator.init() end

function RodAnimator.start()
	RunService.RenderStepped:Connect(step)
	player.CharacterAdded:Connect(function()
		RodAnimator.reset()
		pitch = REST
	end)
end

return RodAnimator
