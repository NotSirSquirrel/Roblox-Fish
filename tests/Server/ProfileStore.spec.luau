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
		expect(string.sub(store.values.u1.lock.jobId, 1, 2)).toBe("A#")
	end)

	it("save then load round-trips data", function()
		local store = MockDataStore.new()
		local ps = make(store, "A")
		local session = ps.load("u1").session :: string
		expect(ps.save("u1", session, { coins = 5 }, true)).toBe(true)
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
		expect(string.sub(store.values.u1.lock.jobId, 1, 2)).toBe("B#")
	end)

	it("a server that lost the lock cannot overwrite newer data", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		local sa = a.load("u1").session :: string
		a.save("u1", sa, { coins = 1 }, false)
		now += 601
		local b = make(store, "B")
		local sb = b.load("u1").session :: string
		b.save("u1", sb, { coins = 99 }, false)
		local ok, err = a.save("u1", sa, { coins = 2 }, true)
		expect(ok).toBe(false)
		expect(err).toBe("LockLost")
		expect(store.values.u1.data.coins).toBe(99)
	end)

	it("lock is released after the player leaves so another server can load", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		a.save("u1", a.load("u1").session :: string, { coins = 3 }, true)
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
		local sa = a.load("u1").session :: string
		now += 500
		a.save("u1", sa, {}, false)
		now += 500 -- 1000s after load, but only 500 after last save
		expect(make(store, "B").load("u1").ok).toBe(false)
	end)

	it("rejoining the same server waits for the old session's release", function()
		local store = MockDataStore.new()
		local a = make(store, "A")
		local first = a.load("u1").session :: string
		a.save("u1", first, { coins = 7 }, false)
		-- Old session still holds the lock: the new session on the same server is refused.
		expect(a.load("u1").err).toBe("SessionLocked")
		a.save("u1", first, { coins = 8 }, true)
		local r = a.load("u1")
		expect(r.ok).toBe(true)
		expect(r.data.coins).toBe(8)
		-- And the old session can no longer write.
		expect(a.save("u1", first, { coins = 0 }, false)).toBe(false)
	end)
end)

return nil
