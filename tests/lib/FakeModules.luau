--!strict
-- Drives the real Shared/Util/Loader (+ Lifecycle) with fake module folders
-- under Lune. Each call to `loader()` gives a fresh Loader and Lifecycle.

local task = require("@lune/task")

local FakeModules = {}

export type Env = { Loader: any, Lifecycle: any, log: { string } }

function FakeModules.loader(Runtime: any): Env
	local log: { string } = {}
	local function fakeWarn(...: any)
		local parts = {}
		for _, v in { ... } do
			table.insert(parts, tostring(v))
		end
		table.insert(log, "warn: " .. table.concat(parts, " "))
	end
	local Lifecycle = Runtime.loadFresh("ReplicatedStorage/Shared/Util/Lifecycle", { task = task })
	local function fakeRequire(target: any): any
		if type(target) == "table" and rawget(target, "requireError") then
			error(rawget(target, "requireError"))
		end
		if type(target) == "table" and rawget(target, "module") ~= nil then
			return target.module
		end
		return Lifecycle -- the only real module Loader requires
	end
	local Loader = Runtime.loadFresh(
		"ReplicatedStorage/Shared/Util/Loader",
		{ task = task, warn = fakeWarn, require = fakeRequire }
	)
	return { Loader = Loader, Lifecycle = Lifecycle, log = log }
end

function FakeModules.folder(name: string, modules: { [string]: any }): any
	local children = {}
	for moduleName, module in modules do
		table.insert(children, {
			Name = moduleName,
			module = if type(module) == "table" and module.__requireError then nil else module,
			requireError = if type(module) == "table" then module.__requireError else nil,
			IsA = function(_, className: string)
				return className == "ModuleScript"
			end,
		})
	end
	return {
		GetChildren = function()
			return children
		end,
		GetFullName = function()
			return name
		end,
	}
end

-- A module that logs "init X" / "start X". options: failInit, failStart,
-- yieldInit, startSeconds (Start yields this long), uses (registry names
-- read in Init), optional, startAfter.
function FakeModules.service(log: { string }, name: string, options: { [string]: any }?): any
	local o = options or {}
	return {
		OptionalDependencies = o.optional,
		StartAfter = o.startAfter,
		Init = function(_, registry)
			table.insert(log, `init {name}`)
			for _, dependency in o.uses or {} do
				local _ = registry[dependency]
			end
			if o.yieldInit then
				task.wait(0.01)
			end
			if o.failInit then
				error(`{name} init boom`)
			end
		end,
		Start = function()
			table.insert(log, `start {name}`)
			if o.startSeconds then
				task.wait(o.startSeconds)
				table.insert(log, `started {name}`)
			end
			if o.failStart then
				error(`{name} start boom`)
			end
		end,
	}
end

function FakeModules.count(log: { string }, prefix: string): number
	local n = 0
	for _, line in log do
		if string.sub(line, 1, #prefix) == prefix then
			n += 1
		end
	end
	return n
end

function FakeModules.indexOf(log: { string }, line: string): number
	return table.find(log, line) or -1
end

return FakeModules
