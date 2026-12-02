--!nocheck
-- Lune test runner: `lune run tests/run.luau [filter]`
--
-- Roblox code uses `require(script.Parent.Foo)`. To run it outside Studio we
-- build a fake instance tree that mirrors Rojo's file -> instance mapping and
-- load each module with a custom `script` and `require`. Only pure modules (and
-- server code written against injected interfaces) can run here; anything that
-- touches real Roblox services is covered by the Studio checklist instead.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")

local ROOTS = {
	{ name = "Shared", path = "src/shared" },
	{ name = "Server", path = "src/server" },
	{ name = "Client", path = "src/client" },
	{ name = "Tests", path = "tests" },
}

-- ===== Fake instance tree =====

local Node = {}
Node.__index = function(self, key)
	local method = rawget(Node, key)
	if method then
		return method
	end
	local child = rawget(self, "_children")[key]
	if child then
		return child
	end
	error(`{key} is not a valid member of {rawget(self, "Name")}`, 2)
end

local function newNode(name: string, parent, file: string?)
	local node = setmetatable({ Name = name, Parent = parent, _file = file, _children = {} }, Node)
	if parent then
		rawget(parent, "_children")[name] = node
	end
	return node
end

function Node.FindFirstChild(self, name)
	return rawget(self, "_children")[name]
end

function Node.WaitForChild(self, name)
	local child = rawget(self, "_children")[name]
	assert(child, `WaitForChild({name}) would hang: no such child of {rawget(self, "Name")}`)
	return child
end

function Node.GetChildren(self)
	local list = {}
	for _, child in rawget(self, "_children") do
		table.insert(list, child)
	end
	table.sort(list, function(a, b)
		return a.Name < b.Name
	end)
	return list
end

function Node.IsA(self, className)
	if className == "ModuleScript" then
		return rawget(self, "_file") ~= nil
	end
	return className == "Instance"
end

function Node.GetFullName(self)
	local parent = rawget(self, "Parent")
	if parent then
		return parent:GetFullName() .. "." .. self.Name
	end
	return self.Name
end

local function stripExt(fileName: string): (string?, boolean)
	for _, ext in { ".server.luau", ".client.luau" } do
		if fileName:sub(-#ext) == ext then
			return nil, false -- scripts are not requirable
		end
	end
	if fileName:sub(-5) == ".luau" then
		return fileName:sub(1, -6), true
	end
	return nil, false
end

local function buildTree(dirPath: string, node)
	for _, entry in fs.readDir(dirPath) do
		local full = dirPath .. "/" .. entry
		if fs.isDir(full) then
			local initFile = full .. "/init.luau"
			local child = newNode(entry, node, if fs.isFile(initFile) then initFile else nil)
			buildTree(full, child)
		elseif entry ~= "init.luau" then
			local name, ok = stripExt(entry)
			if ok and name then
				newNode(name, node, full)
			end
		end
	end
end

local Game = newNode("game", nil, nil)
for _, root in ROOTS do
	buildTree(root.path, newNode(root.name, Game, nil))
end

-- ===== Module loader =====

local cache = {}
local loading = {}
local baseEnv -- set below

local function requireNode(node)
	if type(node) == "string" then
		return require(node)
	end
	local file = rawget(node, "_file")
	assert(file, `attempt to require non-module {node:GetFullName()}`)
	if cache[file] ~= nil then
		return cache[file]
	end
	assert(not loading[file], `cyclic require of {file}`)
	loading[file] = true
	local source = fs.readFile(file)
	-- Lune replaces the environment's metatable when injecting its globals,
	-- so copy our globals in directly instead of chaining __index.
	local env = table.clone(baseEnv)
	env.script = node
	env.require = requireNode
	local chunk = luau.load(source, { debugName = file, environment = env })
	local result = chunk()
	loading[file] = nil
	cache[file] = if result == nil then false else result
	return result
end

-- ===== Tiny test framework =====

local results = { passed = 0, failed = 0, failures = {} }
local stack = {}
local beforeEachStack = {}

local function deepEqual(a, b)
	if a == b then
		return true
	end
	if type(a) ~= "table" or type(b) ~= "table" then
		return false
	end
	for k, v in a do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local function fmt(v)
	if type(v) == "string" then
		return `"{v}"`
	end
	return tostring(v)
end

local function expect(actual)
	local e = {}
	function e.toBe(expected)
		if actual ~= expected then
			error(`expected {fmt(actual)} to be {fmt(expected)}`, 2)
		end
	end
	function e.toEqual(expected)
		if not deepEqual(actual, expected) then
			error(`expected tables to be deeply equal`, 2)
		end
	end
	function e.toBeNear(expected, eps)
		eps = eps or 1e-6
		if type(actual) ~= "number" or math.abs(actual - expected) > eps then
			error(`expected {fmt(actual)} to be within {eps} of {expected}`, 2)
		end
	end
	function e.toBeTruthy()
		if not actual then
			error(`expected {fmt(actual)} to be truthy`, 2)
		end
	end
	function e.toBeFalsy()
		if actual then
			error(`expected {fmt(actual)} to be falsy`, 2)
		end
	end
	function e.toBeGreaterThan(n)
		if not (actual > n) then
			error(`expected {fmt(actual)} > {fmt(n)}`, 2)
		end
	end
	function e.toBeLessThan(n)
		if not (actual < n) then
			error(`expected {fmt(actual)} < {fmt(n)}`, 2)
		end
	end
	function e.toBeAtLeast(n)
		if not (actual >= n) then
			error(`expected {fmt(actual)} >= {fmt(n)}`, 2)
		end
	end
	function e.toBeAtMost(n)
		if not (actual <= n) then
			error(`expected {fmt(actual)} <= {fmt(n)}`, 2)
		end
	end
	function e.toThrow(pattern)
		local ok, err = pcall(actual)
		if ok then
			error("expected function to throw", 2)
		end
		if pattern and not tostring(err):find(pattern, 1, true) then
			error(`expected error containing "{pattern}", got: {err}`, 2)
		end
	end
	return e
end

local function describe(name, fn)
	table.insert(stack, name)
	table.insert(beforeEachStack, {})
	fn()
	table.remove(beforeEachStack)
	table.remove(stack)
end

local function beforeEach(fn)
	table.insert(beforeEachStack[#beforeEachStack], fn)
end

local filter = process.args[1]

local function it(name, fn)
	local fullName = table.concat(stack, " > ") .. " > " .. name
	if filter and not fullName:lower():find(filter:lower(), 1, true) then
		return
	end
	local ok, err = pcall(function()
		for _, hooks in beforeEachStack do
			for _, hook in hooks do
				hook()
			end
		end
		fn()
	end)
	if ok then
		results.passed += 1
	else
		results.failed += 1
		table.insert(results.failures, { name = fullName, err = err })
	end
end

baseEnv = {
	describe = describe,
	it = it,
	expect = expect,
	beforeEach = beforeEach,
	Shared = Game.Shared,
	Server = Game.Server,
	Client = Game.Client,
	Tests = Game.Tests,
}

-- ===== Run every *.spec.luau =====

local specs = {}
local function collect(node)
	for _, child in node:GetChildren() do
		if child.Name:sub(-5) == ".spec" then
			table.insert(specs, child)
		end
		collect(child)
	end
end
collect(Game.Tests)

for _, spec in specs do
	beforeEachStack = { {} } -- file-level hooks apply to this spec file only
	local ok, err = pcall(requireNode, spec)
	if not ok then
		results.failed += 1
		table.insert(results.failures, { name = spec.Name .. " (load)", err = err })
	end
end

for _, failure in results.failures do
	print(`FAIL {failure.name}\n     {failure.err}`)
end
print(`\n{results.passed} passed, {results.failed} failed ({#specs} spec files)`)
process.exit(if results.failed > 0 then 1 else 0)
