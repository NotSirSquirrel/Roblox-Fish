--!strict
-- Creates every remote from Shared.Net.Remotes and is the ONLY place server
-- code binds to them. Each client request goes through:
--   1. per-player, per-bucket rate limit (Config.RATE_LIMITS)
--   2. the handler's own argument validation (Shared.Net.Validate)
--   3. pcall, so a bad request can never break the server loop
-- Handlers return a table ({ ok = boolean, err = string?, ... }).
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local RateLimiter = require(Shared.Logic.RateLimiter)
local Remotes = require(Shared.Net.Remotes)

-- Results are plain tables sent to the client; typed `any` so handlers can
-- return named result types (ProfileOps.Result, ...) without casts.
export type Handler = (player: Player, ...unknown) -> any

local RemoteService = {}

local folder: Folder
local functions: { [string]: RemoteFunction } = {}
local events: { [string]: RemoteEvent } = {}
local handlers: { [string]: Handler } = {}
local limiter = RateLimiter.new(Config.RATE_LIMITS, os.clock)

local RATE_LIMITED = table.freeze({ ok = false, err = "RateLimited" })
local SERVER_ERROR = table.freeze({ ok = false, err = "ServerError" })

function RemoteService.init()
	folder = Instance.new("Folder")
	folder.Name = Remotes.FOLDER_NAME
	for name: string in Remotes.Functions :: { [string]: string } do
		local rf = Instance.new("RemoteFunction")
		rf.Name = name
		rf.Parent = folder
		functions[name] = rf
		-- Until a system binds a handler, refuse politely instead of yielding.
		rf.OnServerInvoke = function()
			return { ok = false, err = "NotReady" }
		end
	end
	for name: string in Remotes.Events :: { [string]: boolean } do
		local re = Instance.new("RemoteEvent")
		re.Name = name
		re.Parent = folder
		events[name] = re
		-- Server->client only: ignore anything a client fires at us.
		re.OnServerEvent:Connect(function() end)
	end
	folder.Parent = ReplicatedStorage
end

function RemoteService.start()
	Players.PlayerRemoving:Connect(function(player)
		limiter.clear(player)
	end)
end

function RemoteService.bind(name: string, handler: Handler)
	local rf = functions[name]
	assert(rf, `unknown remote function {name}`)
	local bucket = Remotes.Functions[name]
	handlers[name] = handler
	rf.OnServerInvoke = function(player: Player, ...: unknown)
		if not limiter.allow(player, bucket) then
			return RATE_LIMITED
		end
		local ok, result = pcall(handler, player, ...)
		if not ok then
			warn(`[RemoteService] {name} from {player.UserId} errored: {result}`)
			return SERVER_ERROR
		end
		return result
	end
end

-- Server-side call of a bound handler, as if `player` had sent it (skips the
-- rate limit). Only server code can reach this; used by the Studio self-test.
function RemoteService.call(name: string, player: Player, ...: unknown): any
	assert(RunService:IsStudio(), "RemoteService.call is Studio-only")
	local handler = handlers[name]
	assert(handler, `no handler bound for {name}`)
	local ok, result = pcall(handler, player, ...)
	if not ok then
		warn(`[RemoteService] {name} (call) errored: {result}`)
		return SERVER_ERROR
	end
	return result
end

function RemoteService.fire(name: string, player: Player, ...: any)
	local re = events[name]
	assert(re, `unknown remote event {name}`)
	re:FireClient(player, ...)
end

function RemoteService.fireAll(name: string, ...: any)
	local re = events[name]
	assert(re, `unknown remote event {name}`)
	re:FireAllClients(...)
end

return RemoteService
