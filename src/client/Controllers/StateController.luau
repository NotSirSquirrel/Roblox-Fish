--!strict
-- The client's view of the server: the latest ClientState snapshot, world
-- info (time, weather, events) and typed wrappers around remotes. The client
-- never computes rewards; it only shows what the server sent.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Remotes = require(Shared.Net.Remotes)
local Signal = require(Shared.Util.Signal)
local Types = require(Shared.Types)

local StateController = {}

export type WorldInfo = {
	timeOfDay: string,
	weather: string,
	hours: number,
	serverTime: number,
	events: { any },
}

StateController.Changed = Signal.new() :: Signal.Signal<Types.ClientState>
StateController.WorldChanged = Signal.new() :: Signal.Signal<WorldInfo>
StateController.Bite = Signal.new() :: Signal.Signal<Types.MiniGameParams>
StateController.FishingEnded = Signal.new() :: Signal.Signal<{ [string]: any }>
StateController.Notify = Signal.new() :: Signal.Signal<string>

StateController.state = nil :: Types.ClientState?
StateController.world = nil :: WorldInfo?
-- Offset between server os.time() and local os.time(), for countdowns.
StateController.timeOffset = 0

local folder: Folder

-- Calls a server RemoteFunction. Always returns a table with `ok`.
function StateController.request(name: string, ...: any): { [string]: any }
	local remote = folder:FindFirstChild(name)
	if not remote or not remote:IsA("RemoteFunction") then
		return { ok = false, err = "NoRemote" }
	end
	local ok, result = pcall(remote.InvokeServer, remote, ...)
	if not ok or type(result) ~= "table" then
		return { ok = false, err = "NetworkError" }
	end
	return result
end

function StateController.serverNow(): number
	return os.time() + StateController.timeOffset
end

function StateController.init()
	folder = ReplicatedStorage:WaitForChild(Remotes.FOLDER_NAME) :: Folder
end

function StateController.start()
	local function on(name: string, handler: (...any) -> ())
		local remote = folder:WaitForChild(name) :: RemoteEvent
		remote.OnClientEvent:Connect(handler)
	end
	on("StateChanged", function(state: Types.ClientState)
		StateController.state = state
		StateController.Changed:Fire(state)
	end)
	on("WorldInfo", function(info: WorldInfo)
		StateController.world = info
		StateController.timeOffset = info.serverTime - os.time()
		StateController.WorldChanged:Fire(info)
	end)
	on("Bite", function(params: Types.MiniGameParams)
		StateController.Bite:Fire(params)
	end)
	on("FishingEnded", function(payload: { [string]: any })
		StateController.FishingEnded:Fire(payload)
	end)
	on("Notify", function(message: string)
		StateController.Notify:Fire(message)
	end)
end

return StateController
