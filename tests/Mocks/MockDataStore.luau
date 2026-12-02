--!strict
-- In-memory DataStore with failure injection. Values are deep-copied on the
-- way in and out to mimic DataStore serialization.

local MockDataStore = {}

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local out = {}
	for k, x in v do
		out[deepCopy(k)] = deepCopy(x)
	end
	return out
end

export type Mock = {
	values: { [string]: any },
	failNext: number, -- number of upcoming calls that throw
	calls: number,
	UpdateAsync: (self: Mock, key: string, transform: (any) -> any) -> any,
	GetAsync: (self: Mock, key: string) -> any,
	SetAsync: (self: Mock, key: string, value: any) -> (),
	IncrementAsync: (self: Mock, key: string, delta: number) -> number,
}

function MockDataStore.new(): Mock
	local self = {
		values = {},
		failNext = 0,
		calls = 0,
	} :: any

	local function maybeFail()
		self.calls += 1
		if self.failNext > 0 then
			self.failNext -= 1
			error("502: mock DataStore failure")
		end
	end

	function self.UpdateAsync(_: any, key: string, transform: (any) -> any): any
		maybeFail()
		local result = transform(deepCopy(self.values[key]))
		if result ~= nil then
			self.values[key] = deepCopy(result)
		end
		return deepCopy(result)
	end

	function self.GetAsync(_: any, key: string): any
		maybeFail()
		return deepCopy(self.values[key])
	end

	function self.SetAsync(_: any, key: string, value: any)
		maybeFail()
		self.values[key] = deepCopy(value)
	end

	function self.IncrementAsync(_: any, key: string, delta: number): number
		maybeFail()
		self.values[key] = (self.values[key] or 0) + delta
		return self.values[key]
	end

	return self :: Mock
end

return MockDataStore
