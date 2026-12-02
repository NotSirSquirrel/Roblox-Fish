--!strict
-- Deterministic seeded PRNG (mulberry32) in pure Luau so rolls are testable
-- outside Roblox and reproducible from a seed. Not cryptographic; the server
-- seeds it and never accepts client-provided seeds for rewards.

export type Rng = {
	float: () -> number, -- [0, 1)
	range: (min: number, max: number) -> number, -- [min, max)
	int: (min: number, max: number) -> number, -- [min, max] inclusive
	chance: (p: number) -> boolean,
	pickWeighted: <T>(items: { T }, weightOf: (T) -> number) -> T?,
}

local TWO_32 = 4294967296

-- 32-bit integer multiply (like JS Math.imul) without losing precision.
local function imul(a: number, b: number): number
	local aHi, aLo = bit32.rshift(a, 16), bit32.band(a, 0xFFFF)
	local bHi, bLo = bit32.rshift(b, 16), bit32.band(b, 0xFFFF)
	local high = bit32.band(aHi * bLo + aLo * bHi, 0xFFFF)
	return (aLo * bLo + high * 65536) % TWO_32
end

local Rng = {}

-- Hash any number/string into a 32-bit seed.
function Rng.hash(value: number | string): number
	local s = tostring(value)
	local h = 2166136261
	for i = 1, #s do
		h = bit32.bxor(h, string.byte(s, i))
		h = imul(h, 16777619)
	end
	return h
end

function Rng.new(seed: number): Rng
	local state = math.floor(seed) % TWO_32

	local function float(): number
		state = (state + 0x6D2B79F5) % TWO_32
		local t = state
		t = imul(bit32.bxor(t, bit32.rshift(t, 15)), bit32.bor(t, 1))
		t = bit32.bxor(t, (t + imul(bit32.bxor(t, bit32.rshift(t, 7)), bit32.bor(t, 61))) % TWO_32)
		return bit32.bxor(t, bit32.rshift(t, 14)) / TWO_32
	end

	local function range(min: number, max: number): number
		return min + (max - min) * float()
	end

	local function int(min: number, max: number): number
		return min + math.floor(float() * (max - min + 1))
	end

	local function chance(p: number): boolean
		return float() < p
	end

	local function pickWeighted<T>(items: { T }, weightOf: (T) -> number): T?
		local total = 0
		for _, item in items do
			total += math.max(0, weightOf(item))
		end
		if total <= 0 then
			return nil
		end
		local roll = float() * total
		for _, item in items do
			roll -= math.max(0, weightOf(item))
			if roll < 0 then
				return item
			end
		end
		return items[#items]
	end

	return {
		float = float,
		range = range,
		int = int,
		chance = chance,
		pickWeighted = pickWeighted,
	}
end

return Rng
