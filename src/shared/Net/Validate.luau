--!strict
-- Runtime argument checks for remote payloads. Everything from a client is
-- `unknown` until one of these says otherwise. Rejects NaN/inf, wrong types,
-- oversized strings and arrays.

local Validate = {}

function Validate.string(value: unknown, maxLen: number?): boolean
	return type(value) == "string" and #value > 0 and #value <= (maxLen or 64)
end

-- Short identifiers used as data ids / uids ("WillowRod", "42").
function Validate.id(value: unknown): boolean
	return Validate.string(value, 48) and string.match(value :: string, "^[%w]+$") ~= nil
end

function Validate.number(value: unknown, min: number?, max: number?): boolean
	if type(value) ~= "number" or value ~= value or value == math.huge or value == -math.huge then
		return false
	end
	if min and value < min then
		return false
	end
	if max and value > max then
		return false
	end
	return true
end

function Validate.integer(value: unknown, min: number?, max: number?): boolean
	return Validate.number(value, min, max) and (value :: number) % 1 == 0
end

function Validate.boolean(value: unknown): boolean
	return type(value) == "boolean"
end

-- A plain array (keys 1..n only) of at most maxLen items, each passing check.
function Validate.array(value: unknown, maxLen: number, check: (unknown) -> boolean): boolean
	if type(value) ~= "table" then
		return false
	end
	local t = value :: { [any]: any }
	if getmetatable(t :: any) ~= nil then
		return false
	end
	local n = #t
	if n > maxLen then
		return false
	end
	local count = 0
	for k, v in t do
		count += 1
		if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
			return false
		end
		if not check(v) then
			return false
		end
	end
	return count == n
end

return Validate
