--!strict
-- Loads the game's real ModuleScripts outside Roblox, under Lune, so pure
-- logic (config, item rules, loot rolls, math) can be unit-tested on any
-- machine and in GitHub Actions.
--
-- How: Rojo's sourcemap.json describes the instance tree (which file is
-- which ModuleScript). This builds lightweight stand-ins for those
-- instances, so `script.Parent.Config.Items`, `game:GetService(...)`,
-- `WaitForChild` and `require(module)` behave like in Roblox. Roblox data
-- types (Vector3, CFrame, Color3...) come from Lune's roblox library;
-- `Random` gets a small seeded stand-in.
--
-- Only for modules that don't touch live engine services (no Players,
-- RemoteEvents, physics). Test those in Studio instead.

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local serde = require("@lune/serde")
local roblox = require("@lune/roblox") :: any

type Node = {
	name: string,
	className: string,
	filePaths: { string }?,
	children: { Node }?,
}

local Runtime = {}

local proxies: { [Node]: any } = {}
local parents: { [Node]: Node } = {}
local loaded: { [Node]: any } = {}
local root: Node

-- Optional load statistics (read by `tests/run --timing`; never changes behaviour).
local stats = {
	executions = 0, -- module chunks run (cached returns are not counted)
	freshExecutions = 0, -- of those, runs under a loadFresh override set
	jsonDecodes = 0,
	fileReads = 0,
	compiles = 0,
	readSeconds = 0,
	compileSeconds = 0,
	perPath = {} :: { [string]: number },
	selfSeconds = {} :: { [string]: number }, -- time running each module's own chunk, minus nested loads
}
-- stack: time spent in nested loads of each chunk being run (stats only; a
-- chunk that errors leaves it unbalanced, which only skews the timing table)
local nestedSeconds = { 0 }

-- Deterministic stand-in for Roblox's Random (tests only need repeatability).
local Random = {}
Random.__index = Random
function Random.new(seed: number?)
	local state = math.floor(math.abs(seed or 1)) % 2147483647
	if state == 0 then
		state = 1
	end
	return setmetatable({ state = state }, Random)
end
function Random:NextNumber(min: number?, max: number?): number
	self.state = (self.state * 48271) % 2147483647
	local unit = self.state / 2147483647
	local lo, hi = min or 0, max or 1
	return lo + (hi - lo) * unit
end
function Random:NextInteger(min: number, max: number): number
	return math.floor(self:NextNumber(min, max + 1 - 1e-9))
end

local loadModule: (node: Node, overrides: { [string]: any }?) -> any

local function proxyOf(node: Node): any
	local existing = proxies[node]
	if existing then
		return existing
	end
	local proxy = {}
	local function child(name: string): any
		for _, c in node.children or {} do
			if c.name == name then
				return proxyOf(c)
			end
		end
		return nil
	end
	setmetatable(proxy, {
		__index = function(_, key)
			if key == "Name" then
				return node.name
			elseif key == "ClassName" then
				return node.className
			elseif key == "Parent" then
				local parent = parents[node]
				return parent and proxyOf(parent)
			elseif key == "WaitForChild" or key == "FindFirstChild" then
				return function(_, name: string)
					return child(name)
				end
			elseif key == "GetChildren" then
				return function()
					local list = {}
					for _, c in node.children or {} do
						table.insert(list, proxyOf(c))
					end
					return list
				end
			elseif key == "IsA" then
				return function(_, className: string)
					return node.className == className
				end
			elseif key == "GetService" then
				return function(_, name: string)
					return child(name)
				end
			elseif key == "__node" then
				return node
			end
			local found = child(key)
			if found == nil then
				error(`{key} is not a valid member of {node.name}`, 2)
			end
			return found
		end,
		__tostring = function()
			return node.name
		end,
	})
	proxies[node] = proxy
	return proxy
end

local function stubService(name: string): any
	if name == "RunService" then
		return {
			IsStudio = function()
				return false
			end,
			IsServer = function()
				return true
			end,
			IsClient = function()
				return false
			end,
		}
	end
	return nil
end

local function fileOf(node: Node): string?
	for _, path in node.filePaths or {} do
		if string.sub(path, -5) == ".luau" or string.sub(path, -4) == ".lua" or string.sub(path, -5) == ".json" then
			return path
		end
	end
	return nil
end

-- Source text and compiled bytecode, once per file per run. Both are pure
-- functions of the file (nothing writes under src/ or content/ during a run),
-- so this only skips repeated disk reads and compiles: every load still RUNS
-- the chunk in its own new environment, so loadFresh copies stay fresh.
local sources: { [string]: string } = {}
local bytecodes: { [string]: string } = {}

local function sourceOf(path: string): string
	local source = sources[path]
	if source == nil then
		local readStart = os.clock()
		source = fs.readFile(path)
		stats.fileReads += 1
		stats.readSeconds += os.clock() - readStart
		sources[path] = source
	end
	return source :: string
end

local function bytecodeOf(path: string, source: string): string
	local bytecode = bytecodes[path]
	if bytecode == nil then
		local compileStart = os.clock()
		local ok, compiled = pcall(luau.compile, source)
		if not ok then
			-- a syntax error: let luau.load report it with the file name, as before
			luau.load(source, { debugName = path })
		end
		bytecode = compiled
		stats.compiles += 1
		stats.compileSeconds += os.clock() - compileStart
		bytecodes[path] = bytecode
	end
	return bytecode :: string
end

function loadModule(node: Node, overrides: { [string]: any }?): any
	if overrides == nil and loaded[node] ~= nil then
		return loaded[node]
	end
	if overrides and overrides.__cache and overrides.__cache[node] ~= nil then
		return overrides.__cache[node]
	end
	local path = fileOf(node)
	assert(path, `{node.name} has no source file`)
	local source = sourceOf(path)
	if string.sub(path, -5) == ".json" then
		stats.jsonDecodes += 1
		return serde.decode("json", source)
	end
	local gameProxy = proxyOf(root)
	local environment = {
		script = proxyOf(node),
		game = setmetatable({}, {
			__index = function(_, key)
				if key == "GetService" then
					return function(_, name: string)
						return stubService(name) or (proxyOf(root) :: any)[name]
					end
				end
				return gameProxy[key]
			end,
		}),
		require = function(target: any)
			local targetNode = type(target) == "table" and target.__node
			assert(targetNode, "require() needs a ModuleScript")
			-- Service harness: substitute modules by name, and load everything
			-- else with the same overrides (fresh copies, cached per override set)
			local substitutes = overrides and overrides.__modules
			if substitutes and substitutes[targetNode.name] ~= nil then
				return substitutes[targetNode.name]
			end
			return loadModule(targetNode, overrides)
		end,
		Random = Random,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim = roblox.UDim,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		NumberRange = roblox.NumberRange,
	}
	for key, value in overrides or {} do
		if string.sub(key, 1, 2) ~= "__" then
			environment[key] = value
		end
	end
	local chunk = luau.load(bytecodeOf(path, source), { debugName = path, environment = environment })
	stats.executions += 1
	if overrides ~= nil then
		stats.freshExecutions += 1
	end
	stats.perPath[path] = (stats.perPath[path] or 0) + 1
	table.insert(nestedSeconds, 0)
	local runStart = os.clock()
	local result = chunk()
	local elapsed = os.clock() - runStart
	local nested = table.remove(nestedSeconds) :: number
	stats.selfSeconds[path] = (stats.selfSeconds[path] or 0) + elapsed - nested
	nestedSeconds[#nestedSeconds] += elapsed
	if overrides == nil then
		loaded[node] = result
	else
		overrides.__cache = overrides.__cache or {}
		overrides.__cache[node] = result
	end
	return result
end

local function index(node: Node, parent: Node?)
	if parent then
		parents[node] = parent
	end
	for _, c in node.children or {} do
		index(c, node)
	end
end

-- Loads the sourcemap (run `rojo sourcemap default.project.json -o sourcemap.json` first).
function Runtime.init(sourcemapPath: string?)
	local raw = fs.readFile(sourcemapPath or "sourcemap.json")
	root = serde.decode("json", raw) :: Node
	index(root, nil)
end

local function nodeAt(path: string): Node
	local node = root
	for _, part in string.split(path, "/") do
		local found: Node? = nil
		for _, c in node.children or {} do
			if c.name == part then
				found = c
				break
			end
		end
		assert(found, `No instance {part} in {path}`)
		node = found :: Node
	end
	return node
end

-- Requires a module by its path in the game tree, e.g.
-- Runtime.require("ReplicatedStorage/Shared/Config/Items").
function Runtime.require(path: string): any
	return loadModule(nodeAt(path))
end

-- Loads a fresh, uncached copy of a module with some globals replaced
-- (e.g. require, warn, task), so a test can drive code that would otherwise
-- need live Roblox instances. Test-only; game code is unchanged.
function Runtime.loadFresh(path: string, overrides: { [string]: any }): any
	return loadModule(nodeAt(path), overrides)
end

-- A top-level child of the game tree (ReplicatedStorage, ServerScriptService, ...), for the service harness.
function Runtime.rootChild(name: string): any
	for _, c in root.children or {} do
		if c.name == name then
			return proxyOf(c)
		end
	end
	return nil
end

Runtime.stats = stats

Runtime.Random = Random
Runtime.Vector3 = roblox.Vector3
Runtime.CFrame = roblox.CFrame

return Runtime
