--!strict
-- Weekly events: which are active (Shared.Logic.EventSchedule), per-player
-- points, a cross-server community goal and an event leaderboard.
--
-- DataStore budget: contributions and points are batched locally and flushed
-- every Config.EVENT_FLUSH_INTERVAL seconds, not written per catch.
local DataStoreService = game:GetService("DataStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config)
local Data = require(Shared.Data)
local EventSchedule = require(Shared.Logic.EventSchedule)
local ProfileOps = require(Shared.Logic.ProfileOps)
local Types = require(Shared.Types)
local DataService = require(script.Parent.DataService)

local EventService = {}

export type LeaderboardRow = { rank: number, userId: number, name: string, points: number }

export type EventInfo = {
	id: string,
	name: string,
	description: string,
	active: boolean,
	key: string,
	startsAt: number,
	endsAt: number,
	goalTarget: number?,
	goalTotal: number?,
	rewardCoins: number?,
	previousKey: string,
	previousGoalReached: boolean,
}

local goalStore: any = nil
local pendingGoal: { [string]: number } = {} -- instance key -> uncommitted contributions
local goalTotals: { [string]: number } = {} -- instance key -> last known global total
local dirtyPoints: { [Player]: { [string]: number } } = {} -- player -> key -> points
local leaderboards: { [string]: { LeaderboardRow } } = {}
local nameCache: { [number]: string } = {}

local function now(): number
	return os.time()
end

function EventService.activeEvents(): { Types.EventDef }
	local list = {}
	for _, inst in EventSchedule.active(Data.EventList, now()) do
		table.insert(list, inst.event)
	end
	return list
end

-- The occurrence before `inst` (for an upcoming instance, the one that just ended).
local function previousKey(inst: EventSchedule.Instance): string
	return `{inst.event.id}#{inst.index - 1}`
end

function EventService.info(): { EventInfo }
	local t = now()
	local out = {}
	for _, event in Data.EventList do
		local inst = EventSchedule.instanceAt(event, t)
		local goal = event.communityGoal
		local prevKey = previousKey(inst)
		table.insert(out, {
			id = event.id,
			name = event.name,
			description = event.description,
			active = inst.active,
			key = inst.key,
			startsAt = inst.startsAt,
			endsAt = inst.endsAt,
			goalTarget = goal and goal.target,
			goalTotal = goal and ((goalTotals[inst.key] or 0) + (pendingGoal[inst.key] or 0)),
			rewardCoins = goal and goal.rewardCoins,
			previousKey = prevKey,
			previousGoalReached = goal ~= nil and (goalTotals[prevKey] or 0) >= goal.target,
		})
	end
	return out
end

-- Called by FishingService after a successful catch.
function EventService.onCatch(player: Player, profile: Types.Profile, fish: Types.FishDef)
	for _, inst in EventSchedule.active(Data.EventList, now()) do
		local event = inst.event
		local entry = ProfileOps.eventEntry(profile, inst.key)
		local points = event.pointsPerCatch[fish.rarity] or 0
		if fish.eventId == event.id then
			points *= 2
		end
		entry.points += points
		local goal = event.communityGoal
		if goal then
			local counts = goal.metric == "catches"
				or (goal.metric == "eventFishCatches" and fish.eventId == event.id)
			if counts then
				entry.contributed += 1
				pendingGoal[inst.key] = (pendingGoal[inst.key] or 0) + 1
			end
		end
		if event.leaderboard and points > 0 then
			local dirty = dirtyPoints[player] or {}
			dirty[inst.key] = entry.points
			dirtyPoints[player] = dirty
		end
	end
end

local function lbStore(key: string): OrderedDataStore?
	local ok, store = pcall(function()
		return DataStoreService:GetOrderedDataStore("EventLB_" .. key)
	end)
	return if ok then store else nil
end

local function nameOf(userId: number): string
	local cached = nameCache[userId]
	if cached then
		return cached
	end
	local ok, name = pcall(function()
		return Players:GetNameFromUserIdAsync(userId)
	end)
	local result = if ok then name else `#{userId}`
	nameCache[userId] = result
	return result
end

local function flush()
	-- Swap out the batches first: DataStore calls yield, and onCatch keeps
	-- adding to the live tables meanwhile. Never mutate a table mid-iteration.
	local goalBatch = pendingGoal
	pendingGoal = {}
	local pointsBatch = dirtyPoints
	dirtyPoints = {}

	-- Community goals: one IncrementAsync per active instance per flush.
	-- (A timed-out IncrementAsync may have committed; retrying can over-count
	-- slightly, which is acceptable for a community goal.)
	for key, delta in goalBatch do
		local ok, total = pcall(function()
			return goalStore:IncrementAsync(key, delta)
		end)
		if ok and type(total) == "number" then
			goalTotals[key] = total
		else
			pendingGoal[key] = (pendingGoal[key] or 0) + delta -- retry next flush
		end
	end
	-- Refresh totals we did not just write (other servers' progress).
	for _, inst in EventSchedule.active(Data.EventList, now()) do
		if inst.event.communityGoal then
			local ok, total = pcall(function()
				return goalStore:GetAsync(inst.key)
			end)
			if ok and type(total) == "number" then
				goalTotals[inst.key] = total
			end
		end
	end

	-- Leaderboards: write changed scores, then read the top N.
	local written: { [string]: OrderedDataStore } = {}
	for player, keys in pointsBatch do
		for key, points in keys do
			local store = written[key] or lbStore(key)
			if store then
				written[key] = store
				pcall(function()
					store:SetAsync(tostring(player.UserId), math.floor(points))
				end)
			end
		end
	end
	for _, inst in EventSchedule.active(Data.EventList, now()) do
		if inst.event.leaderboard then
			local store = written[inst.key] or lbStore(inst.key)
			if store then
				local ok, pages = pcall(function()
					return store:GetSortedAsync(false, Config.LEADERBOARD_SIZE)
				end)
				if ok and pages then
					local rows: { LeaderboardRow } = {}
					for rank, item in (pages :: DataStorePages):GetCurrentPage() do
						local userId = tonumber(item.key) or 0
						table.insert(rows, {
							rank = rank,
							userId = userId,
							name = nameOf(userId),
							points = item.value,
						})
					end
					leaderboards[inst.event.id] = rows
				end
			end
		end
	end
end

function EventService.leaderboard(eventId: string): { LeaderboardRow }
	return leaderboards[eventId] or {}
end

-- Claim the community-goal reward for the current (if reached) or previous
-- occurrence of an event.
function EventService.claim(
	profile: Types.Profile,
	eventId: string
): { ok: boolean, err: string?, coins: number? }
	local event = Data.Events[eventId]
	if not event or not event.communityGoal then
		return { ok = false, err = "NoReward" }
	end
	local goal = event.communityGoal
	local inst = EventSchedule.instanceAt(event, now())
	for _, key in { inst.key, previousKey(inst) } do
		local entry = profile.events[key]
		if
			entry
			and not entry.claimed
			and entry.contributed > 0
			and (goalTotals[key] or 0) >= goal.target
		then
			entry.claimed = true
			ProfileOps.addCoins(profile, goal.rewardCoins)
			return { ok = true, coins = goal.rewardCoins }
		end
	end
	return { ok = false, err = "NothingToClaim" }
end

function EventService.init()
	goalStore = DataService.openStore("EventGoals_v1")
end

function EventService.start()
	-- Drop progress for occurrences older than the previous one.
	DataService.ProfileLoaded:Connect(function(_player, profile)
		local keep: { [string]: boolean } = {}
		for _, info in EventService.info() do
			keep[info.key] = true
			keep[info.previousKey] = true
		end
		ProfileOps.pruneEvents(profile, keep)
	end)
	-- Load previous-occurrence totals once so rewards can be claimed after an event ends.
	task.spawn(function()
		for _, info in EventService.info() do
			if info.goalTarget then
				local ok, total = pcall(function()
					return goalStore:GetAsync(info.previousKey)
				end)
				if ok and type(total) == "number" then
					goalTotals[info.previousKey] = total
				end
			end
		end
	end)
	game:BindToClose(function()
		pcall(flush)
	end)
	while true do
		task.wait(Config.EVENT_FLUSH_INTERVAL)
		local ok, err = pcall(flush :: any)
		if not ok then
			warn(`[EventService] flush failed: {err}`)
		end
	end
end

return EventService
