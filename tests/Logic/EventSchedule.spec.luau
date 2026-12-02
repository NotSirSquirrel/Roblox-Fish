--!strict
local EventSchedule = require(Shared.Logic.EventSchedule)

local HOUR = 3600
local event: any = {
	id = "Test",
	anchorUnix = 1000000,
	periodHours = 168,
	durationHours = 48,
	luck = 0,
	variants = {},
	leaderboard = false,
	pointsPerCatch = {},
}

describe("EventSchedule", function()
	it("is upcoming before the anchor", function()
		local inst = EventSchedule.instanceAt(event, event.anchorUnix - 10)
		expect(inst.active).toBe(false)
		expect(inst.index).toBe(0)
		expect(EventSchedule.secondsRemaining(inst, event.anchorUnix - 10)).toBe(10)
	end)

	it("is active during the window (start inclusive, end exclusive)", function()
		expect(EventSchedule.instanceAt(event, event.anchorUnix).active).toBe(true)
		expect(EventSchedule.instanceAt(event, event.anchorUnix + 48 * HOUR - 1).active).toBe(true)
		expect(EventSchedule.instanceAt(event, event.anchorUnix + 48 * HOUR).active).toBe(false)
	end)

	it("after the window, reports the next occurrence", function()
		local now = event.anchorUnix + 50 * HOUR
		local inst = EventSchedule.instanceAt(event, now)
		expect(inst.active).toBe(false)
		expect(inst.index).toBe(1)
		expect(inst.startsAt).toBe(event.anchorUnix + 168 * HOUR)
		expect(inst.key).toBe("Test#1")
	end)

	it("repeats weekly with stable keys", function()
		local now = event.anchorUnix + 3 * 168 * HOUR + HOUR
		local inst = EventSchedule.instanceAt(event, now)
		expect(inst.active).toBe(true)
		expect(inst.key).toBe("Test#3")
		expect(EventSchedule.secondsRemaining(inst, now)).toBe(47 * HOUR)
	end)

	it("active() and activeIds() list only running events", function()
		local now = event.anchorUnix + HOUR
		expect(#EventSchedule.active({ event }, now)).toBe(1)
		expect(EventSchedule.activeIds({ event }, now).Test).toBe(true)
		expect(#EventSchedule.active({ event }, now + 60 * HOUR)).toBe(0)
	end)
end)

return nil
