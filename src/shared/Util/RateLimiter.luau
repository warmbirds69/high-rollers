--!strict
-- Token-bucket rate limiter keyed by any value (usually a Player or user id).
-- Each key starts with `capacity` tokens; tokens refill continuously at
-- `refillPerSecond`. A request costs one token and is refused when none are left.

export type RateLimiter = {
	check: (self: RateLimiter, key: any) -> boolean,
	remaining: (self: RateLimiter, key: any) -> number,
	forget: (self: RateLimiter, key: any) -> (),
	capacity: number,
	refillPerSecond: number,
}

type Bucket = { tokens: number, updated: number }

local RateLimiter = {}

function RateLimiter.new(capacity: number, refillPerSecond: number, clock: (() -> number)?): RateLimiter
	assert(capacity >= 1, "capacity must be at least 1")
	assert(refillPerSecond > 0, "refillPerSecond must be positive")
	local now = clock or os.clock
	local buckets: { [any]: Bucket } = {}

	local self = {
		capacity = capacity,
		refillPerSecond = refillPerSecond,
	} :: RateLimiter

	local function refill(key: any): Bucket
		local t = now()
		local bucket = buckets[key]
		if bucket == nil then
			local fresh: Bucket = { tokens = capacity, updated = t }
			buckets[key] = fresh
			return fresh
		end
		local elapsed = math.max(0, t - bucket.updated)
		bucket.tokens = math.min(capacity, bucket.tokens + elapsed * refillPerSecond)
		bucket.updated = t
		return bucket
	end

	function self:check(key: any): boolean
		local bucket = refill(key)
		if bucket.tokens >= 1 then
			bucket.tokens -= 1
			return true
		end
		return false
	end

	function self:remaining(key: any): number
		return math.floor(refill(key).tokens)
	end

	-- Call when a player leaves so buckets do not accumulate.
	function self:forget(key: any)
		buckets[key] = nil
	end

	return self
end

return RateLimiter
