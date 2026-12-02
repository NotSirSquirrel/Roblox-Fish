--!strict
-- In-memory stand-in for a DataStore, used ONLY in Studio when API access is
-- off, so the game is still playable there (nothing persists).
local MemoryDataStore = {}

function MemoryDataStore.new()
	local values: { [string]: any } = {}
	local self = {}
	function self.UpdateAsync(_: any, key: string, transform: (any) -> any): any
		local result = transform(values[key])
		if result ~= nil then
			values[key] = result
		end
		return result
	end
	function self.GetAsync(_: any, key: string): any
		return values[key]
	end
	function self.SetAsync(_: any, key: string, value: any)
		values[key] = value
	end
	function self.IncrementAsync(_: any, key: string, delta: number): number
		values[key] = (values[key] or 0) + delta
		return values[key]
	end
	return self
end

return MemoryDataStore
