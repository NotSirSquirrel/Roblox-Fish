--!strict
local MockDataStore = require(Tests.Mocks.MockDataStore)
local ProfileStore = require(Server.Util.ProfileStore)

local now = 0
local waits: { number } = {}

local function make(store: any, jobId: string)
	return ProfileStore.new(store, {
		jobId = jobId,
		now = function()
			return now
		end,
		wait = function(s)
			table.insert(waits, s)
			now += s
		end,
		lockExpire = 600,
		retries = 4,
	})
end

describe("ProfileStore", function()
	beforeEach(function()
		now = 1000
		waits = {}
	end)

	it("loads nil for a new player and claims the lock", function()
		local store = MockDataStore.new()
		local ps = make(store, "A")
		local r = ps.load("u1")
		expect(r.ok).toBe(true)
		expect(r.data).toBe(nil)
		expect(store.values.u1.lock.jobId).toBe("A")
	end)

	it("save then load round-trips data", function()
		local store = MockDataStore.new()
		local ps = make(store, "A")
		ps.load("u1")
		expect(ps.save("u1", { coins = 5 }, true)).toBe(true)
		expect(store.values.u1.lock).toBe(nil)
		local r = ps.load("u1")
		expect(r.data.coins).toBe(5)
	end)

	it("a second server cannot load while the session is locked", function()
		local store = MockDataStore.new()
		make(store, "A").load("u1")
		local r = make(store, "B").load("u1")
		expect(r.ok).toBe(false)
		expect(r.err).toBe("SessionLocked")
		expect(#waits).toBe(3) -- backed off between attempts
		expect(waits[1] < waits[2] and waits[2] < waits[3]).toBe(true)
	end)

	it("a stale lock (crashed server) is taken over", function()
		local store = MockDataStore.new()
		make(store, "A").load("u1")
		now += 601
		local r = make(store, "B").load("u1")
		expect(r.ok).toBe(true)
		expect(store.values.u1.lock.jobId).toBe("B")
	end)

	it("a server that lost the lock cannot overwrite newer data", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		a.load("u1")
		a.save("u1", { coins = 1 }, false)
		now += 601
		local b = make(store, "B")
		b.load("u1")
		b.save("u1", { coins = 99 }, false)
		local ok, err = a.save("u1", { coins = 2 }, true)
		expect(ok).toBe(false)
		expect(err).toBe("LockLost")
		expect(store.values.u1.data.coins).toBe(99)
	end)

	it("lock is released after the player leaves so another server can load", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		a.load("u1")
		a.save("u1", { coins = 3 }, true)
		local r = make(store, "B").load("u1")
		expect(r.ok).toBe(true)
		expect(r.data.coins).toBe(3)
	end)

	it("retries transient DataStore errors", function()
		local store = MockDataStore.new()
		store.failNext = 2
		local r = make(store, "A").load("u1")
		expect(r.ok).toBe(true)
		expect(#waits).toBe(2)
	end)

	it("gives up after max retries", function()
		local store = MockDataStore.new()
		store.failNext = 10
		local r = make(store, "A").load("u1")
		expect(r.ok).toBe(false)
	end)

	it("saving refreshes the lock timestamp (autosave keeps the session alive)", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		a.load("u1")
		now += 500
		a.save("u1", {}, false)
		now += 500 -- 1000s after load, but only 500 after last save
		expect(make(store, "B").load("u1").ok).toBe(false)
	end)

	it("same server can reload its own session (rejoin to same server)", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		a.load("u1")
		expect(a.load("u1").ok).toBe(true)
	end)
end)

return nil
