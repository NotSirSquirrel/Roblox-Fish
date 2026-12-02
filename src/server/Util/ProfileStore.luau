--!strict
-- Session-locked profile storage on top of a DataStore.
--
-- Stored value: { data = <profile>, lock = { jobId, at }?, savedAt = number }
-- `lock.jobId` holds a per-LOAD session id ("<jobId>#<n>"), not just the
-- server's JobId, so a player who leaves and rejoins the same server waits
-- for the old session's release instead of reading stale data through it.
--   * load(): UpdateAsync claims the lock and returns the session id. If another server holds a fresh
--     lock, nothing is written and we retry with backoff; a lock older than
--     lockExpire is treated as stale (that server crashed) and taken over.
--   * save(): UpdateAsync writes only while WE still hold the lock, so a
--     server that lost its session can never overwrite newer data.
--   * release = true clears the lock (player left / server closing).
-- Every DataStore call is wrapped in pcall and retried with exponential backoff.
--
-- The DataStore, clock and wait function are injected so this module is unit
-- tested with a mock (tests/Server/ProfileStore.spec.luau).

export type DataStoreLike = {
	UpdateAsync: (self: any, key: string, transform: (any) -> any) -> any,
}

export type Options = {
	jobId: string,
	now: () -> number,
	wait: (seconds: number) -> (),
	lockExpire: number,
	retries: number,
	log: ((string) -> ())?,
}

export type LoadResult = { ok: boolean, data: any, err: string?, session: string? }

export type ProfileStore = {
	load: (key: string) -> LoadResult,
	save: (key: string, session: string, data: any, release: boolean) -> (boolean, string?),
}

local ProfileStore = {}

function ProfileStore.new(store: DataStoreLike, opts: Options): ProfileStore
	local function log(msg: string)
		if opts.log then
			opts.log(msg)
		end
	end

	-- Runs fn with retries. fn returns (done, ...) — done=false means "retry".
	local function withRetries(
		label: string,
		fn: () -> (boolean, any, string?)
	): (boolean, any, string?)
		local lastErr = "Unknown"
		for attempt = 1, opts.retries do
			local ok, done, value, err = pcall(fn)
			if ok and done then
				return true, value, err
			end
			if ok then
				lastErr = err or "Retry"
				if err == "LockLost" then
					return false, nil, err -- not retryable
				end
			else
				lastErr = tostring(done)
				log(`[ProfileStore] {label} attempt {attempt} failed: {lastErr}`)
			end
			if attempt < opts.retries then
				opts.wait(math.min(2 ^ (attempt - 1), 16))
			end
		end
		return false, nil, lastErr
	end

	local sessionCounter = 0

	local function load(key: string): LoadResult
		sessionCounter += 1
		local session = `{opts.jobId}#{sessionCounter}`
		local ok, data, err = withRetries("load " .. key, function()
			local lockedElsewhere = false
			local result: any = nil
			store:UpdateAsync(key, function(stored: any)
				local now = opts.now()
				if type(stored) ~= "table" then
					stored = { data = stored }
				end
				local lock = stored.lock
				if
					type(lock) == "table"
					and lock.jobId ~= session
					and type(lock.at) == "number"
					and now - lock.at < opts.lockExpire
				then
					lockedElsewhere = true
					return nil -- cancel the write
				end
				stored.lock = { jobId = session, at = now }
				result = stored.data
				return stored
			end)
			if lockedElsewhere then
				return false, nil, "SessionLocked"
			end
			return true, result, nil
		end)
		if not ok then
			return { ok = false, data = nil, err = err }
		end
		return { ok = true, data = data, session = session }
	end

	local function save(
		key: string,
		session: string,
		data: any,
		release: boolean
	): (boolean, string?)
		local ok, _, err = withRetries("save " .. key, function()
			local lost = false
			store:UpdateAsync(key, function(stored: any)
				if
					type(stored) ~= "table"
					or type(stored.lock) ~= "table"
					or stored.lock.jobId ~= session
				then
					lost = true
					return nil
				end
				local now = opts.now()
				stored.data = data
				stored.savedAt = now
				stored.lock = if release then nil else { jobId = session, at = now }
				return stored
			end)
			if lost then
				return false, nil, "LockLost"
			end
			return true, nil, nil
		end)
		return ok, err
	end

	return { load = load, save = save }
end

return ProfileStore
