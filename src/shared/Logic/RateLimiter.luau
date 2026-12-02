--!strict
-- Token bucket rate limiter keyed by (key, bucket). The clock is injected so
-- it is testable; the server passes os.clock.

export type Limit = { rate: number, burst: number }
export type RateLimiter = {
	allow: (key: any, bucket: string) -> boolean,
	clear: (key: any) -> (),
}

local RateLimiter = {}

function RateLimiter.new(limits: { [string]: Limit }, clock: () -> number): RateLimiter
	local state: { [any]: { [string]: { tokens: number, at: number } } } = {}

	local function allow(key: any, bucket: string): boolean
		local limit = limits[bucket] or limits.Default
		assert(limit, `no rate limit for bucket {bucket} and no Default`)
		local now = clock()
		local perKey = state[key]
		if not perKey then
			perKey = {}
			state[key] = perKey
		end
		local b = perKey[bucket]
		if not b then
			b = { tokens = limit.burst, at = now }
			perKey[bucket] = b
		end
		b.tokens = math.min(limit.burst, b.tokens + (now - b.at) * limit.rate)
		b.at = now
		if b.tokens >= 1 then
			b.tokens -= 1
			return true
		end
		return false
	end

	local function clear(key: any)
		state[key] = nil
	end

	return { allow = allow, clear = clear }
end

return RateLimiter
