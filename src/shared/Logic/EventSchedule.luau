--!strict
-- Recurring event windows: an event runs for `durationHours` starting at
-- anchorUnix + k * periodHours for k >= 0. Pure; the server passes the time.
local Types = require(script.Parent.Parent.Types)

export type Instance = {
	event: Types.EventDef,
	index: number, -- k: which occurrence (stable key for leaderboards/goals)
	key: string, -- "<eventId>#<index>"
	startsAt: number,
	endsAt: number,
	active: boolean,
}

local EventSchedule = {}

local HOUR = 3600

function EventSchedule.instanceAt(event: Types.EventDef, now: number): Instance
	local period = event.periodHours * HOUR
	local duration = event.durationHours * HOUR
	local index = math.max(0, math.floor((now - event.anchorUnix) / period))
	local startsAt = event.anchorUnix + index * period
	local endsAt = startsAt + duration
	local active = now >= startsAt and now < endsAt
	if now >= endsAt then
		-- The current occurrence is over; report the next one.
		index += 1
		startsAt += period
		endsAt += period
	end
	return {
		event = event,
		index = index,
		key = `{event.id}#{index}`,
		startsAt = startsAt,
		endsAt = endsAt,
		active = active,
	}
end

function EventSchedule.active(events: { Types.EventDef }, now: number): { Instance }
	local list = {}
	for _, event in events do
		local inst = EventSchedule.instanceAt(event, now)
		if inst.active then
			table.insert(list, inst)
		end
	end
	return list
end

function EventSchedule.activeIds(events: { Types.EventDef }, now: number): { [string]: boolean }
	local ids = {}
	for _, inst in EventSchedule.active(events, now) do
		ids[inst.event.id] = true
	end
	return ids
end

-- Seconds until the instance starts (if upcoming) or ends (if active).
function EventSchedule.secondsRemaining(inst: Instance, now: number): number
	if inst.active then
		return math.max(0, inst.endsAt - now)
	end
	return math.max(0, inst.startsAt - now)
end

return EventSchedule
