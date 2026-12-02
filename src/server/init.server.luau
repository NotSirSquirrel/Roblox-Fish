--!strict
-- Server entry point. Two-phase bootstrap: every system's init() runs first
-- (create remotes, read config), then start() (connect events, loops).
-- Order matters: a system may only use systems listed before it during init.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Data = require(Shared.Data)
local Schema = require(Shared.Logic.Schema)

-- Refuse to run on invalid data: a typo in a data table should fail loudly
-- in Studio, not silently in a live server.
local dataErrors = Schema.validate(Data :: any)
if #dataErrors > 0 then
	for _, message in dataErrors do
		warn("[Data] " .. message)
	end
	error(`[Server] {#dataErrors} data error(s); see warnings above`)
end

local Systems = script:WaitForChild("Systems")

local ORDER = {
	"RemoteService",
	"DataService",
	"MonetizationService",
	"EnvironmentService",
	"EventService",
	"WorldService",
	"PlayerService",
	"FishingService",
	"ShopService",
}

type System = { init: (() -> ())?, start: (() -> ())? }

local loaded: { System } = {}
for _, name in ORDER do
	local module = Systems:FindFirstChild(name)
	if module and module:IsA("ModuleScript") then
		table.insert(loaded, (require :: any)(module) :: System)
	else
		warn(`[Server] missing system {name}`)
	end
end

for _, system in loaded do
	if system.init then
		system.init()
	end
end

for _, system in loaded do
	if system.start then
		task.spawn(system.start)
	end
end
