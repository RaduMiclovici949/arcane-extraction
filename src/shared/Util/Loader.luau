--!strict
-- Lifecycle loader for both server and client bootstraps (0.25 WP2).
-- Every Service/Controller is a ModuleScript returning a table with optional
--   :Init(registry)  set up own state, grab references to other modules. Must
--                    not yield (a yielding Init is cancelled and is a failure).
--   :Start()         connect events, begin loops (long-lived loops belong in
--                    task.spawn inside Start). Runs after ALL modules Init'd.
-- and optional fields
--   OptionalDependencies = { "Name", ... }   registry names this module may
--                    use that don't exist in every place (they read as nil).
--   StartAfter = { "Name", ... }   start only after these modules' Start
--                    returned (ordering; cycles are rejected).
--
-- Guarantees:
--   * Deterministic order: modules sorted by name; StartAfter applied as a
--     stable topological sort (ties by name). Never table-iteration order.
--   * Duplicate module names, unknown StartAfter names and cycles are errors.
--   * Reading a registry name that doesn't exist (and isn't in
--     OptionalDependencies) fails that module's Init with a clear message.
--   * critical = true (server): any Init/Start failure, a yielding Init, or a
--     Start still running after `startTimeout` seconds -> Lifecycle "Failed",
--     and no further Start runs after an Init failure.
--     critical = false (client): failures are recorded, the rest keeps going
--     ("Degraded").
--   * Runs once per Luau VM; a second call errors.
-- Takes several folders (e.g. Common + Map); all modules share one registry.

local Lifecycle = require(script.Parent.Lifecycle)

local Loader = {}

export type Module = {
	Init: ((self: any, registry: { [string]: any }) -> ())?,
	Start: ((self: any) -> ())?,
	OptionalDependencies: { string }?,
	StartAfter: { string }?,
	[any]: any,
}

export type Options = {
	critical: boolean?, -- default true
	startTimeout: number?, -- seconds to wait for every Start to return (default 30)
	label: string?, -- for messages ("Server" / "Client")
}

export type Report = {
	state: Lifecycle.State,
	order: { string },
	failures: { Lifecycle.Failure },
}

local ran = false
local failedModules: { [string]: boolean } = {}

local function fail(label: string, report: Report, module: string, phase: string, message: string)
	failedModules[module] = true
	local failure = { module = module, phase = phase, message = message }
	table.insert(report.failures, failure)
	Lifecycle._record(failure)
	warn(`[Loader:{label}] {module}:{phase} failed: {message}`)
end

-- Stable topological sort by StartAfter (ties broken by name).
local function startOrder(names: { string }, registry: { [string]: Module }): { string }
	local before: { [string]: { string } } = {}
	local remaining: { [string]: number } = {}
	for _, name in names do
		remaining[name] = 0
		before[name] = {}
	end
	for _, name in names do
		for _, dependency in (registry[name].StartAfter or {}) :: { string } do
			if not registry[dependency] then
				error(`[Loader] {name}.StartAfter names unknown module "{dependency}"`, 0)
			end
			table.insert(before[dependency], name)
			remaining[name] += 1
		end
	end
	local order: { string } = {}
	local ready: { string } = {}
	for _, name in names do
		if remaining[name] == 0 then
			table.insert(ready, name)
		end
	end
	while #ready > 0 do
		table.sort(ready)
		local name = table.remove(ready, 1) :: string
		table.insert(order, name)
		for _, dependent in before[name] do
			remaining[dependent] -= 1
			if remaining[dependent] == 0 then
				table.insert(ready, dependent)
			end
		end
	end
	if #order < #names then
		local stuck: { string } = {}
		for _, name in names do
			if remaining[name] > 0 then
				table.insert(stuck, name)
			end
		end
		table.sort(stuck)
		error(`[Loader] StartAfter cycle between: {table.concat(stuck, ", ")}`, 0)
	end
	return order
end

-- What a module sees as `registry` in Init: read-only, and missing names
-- error unless declared optional.
local function guardedRegistry(name: string, registry: { [string]: Module }): { [string]: any }
	local optional: { [string]: boolean } = {}
	for _, dependency in (registry[name].OptionalDependencies or {}) :: { string } do
		optional[dependency] = true
	end
	return setmetatable({}, {
		__index = function(_, key)
			local found = registry[key]
			if found == nil and not optional[key] then
				error(
					`missing dependency "{tostring(key)}" (not loaded in this place; add it to OptionalDependencies if that is expected)`,
					2
				)
			end
			return found
		end,
		__newindex = function()
			error("the registry is read-only", 2)
		end,
		__iter = function()
			return next, registry
		end,
	}) :: any
end

function Loader.run(folders: { Instance? }, options: Options?): ({ [string]: any }, Report)
	if ran then
		error("[Loader] run() called twice", 0)
	end
	ran = true
	local opts: Options = options or {}
	local critical = opts.critical ~= false
	local label = opts.label or "Loader"
	local timeout = opts.startTimeout or 30
	local report: Report = { state = "Booting", order = {}, failures = {} }

	-- 1. Collect (duplicates are a hard error)
	local registry: { [string]: Module } = {}
	local names: { string } = {}
	for _, folder in folders do
		if not folder then
			continue -- a place kind with no modules yet
		end
		for _, child in folder:GetChildren() do
			if child:IsA("ModuleScript") then
				if registry[child.Name] or failedModules[child.Name] then
					error(`[Loader] Duplicate module name "{child.Name}" in {folder:GetFullName()}`, 0)
				end
				-- A module that errors while loading is a boot failure, not a
				-- crash of the Loader (0.25 corrective M02)
				local ok, result = pcall(require, child)
				if ok and type(result) == "table" then
					registry[child.Name] = result :: any
					table.insert(names, child.Name)
				else
					fail(
						label,
						report,
						child.Name,
						"Require",
						if ok then `returned {typeof(result)}, not a table` else tostring(result)
					)
				end
			end
		end
	end
	table.sort(names)
	report.order = startOrder(names, registry)
	if #report.failures > 0 and critical then
		report.state = "Failed"
		Lifecycle._finish("Failed")
		return registry, report
	end

	-- 2. Init (sorted by name; must not yield)
	local initFailed = false
	for _, name in names do
		local module = registry[name]
		if module.Init then
			local thread = coroutine.create(function()
				(module.Init :: any)(module, guardedRegistry(name, registry))
			end)
			local ok, err = coroutine.resume(thread)
			if not ok then
				initFailed = true
				fail(label, report, name, "Init", tostring(err))
			elseif coroutine.status(thread) ~= "dead" then
				pcall(task.cancel, thread)
				initFailed = true
				fail(label, report, name, "Init", "Init yielded (Init must not yield)")
			end
		end
	end
	if initFailed and critical then
		report.state = "Failed"
		Lifecycle._finish("Failed")
		return registry, report
	end

	-- 3. Start (StartAfter order; each in its own thread)
	local pending: { [string]: boolean } = {}
	local threads: { [string]: thread } = {}
	local finished: { [string]: boolean } = {}
	for _, name in report.order do
		local module = registry[name]
		if critical and #report.failures > 0 then
			break -- a server never starts more modules once something failed
		end
		if module.Start then
			local blocked: string? = nil
			for _, dependency in (module.StartAfter or {}) :: { string } do
				local waited = 0
				while pending[dependency] and waited < timeout do
					waited += task.wait()
				end
				if pending[dependency] then
					blocked = `dependency {dependency} did not finish starting within {timeout}s`
				elseif failedModules[dependency] then
					blocked = `dependency {dependency} failed`
				end
				if blocked then
					break
				end
			end
			if blocked then
				fail(label, report, name, "Start", `not started: {blocked}`)
				continue
			end
			pending[name] = true
			threads[name] = task.spawn(function()
				local ok, err = pcall(module.Start :: any, module)
				pending[name] = nil
				finished[name] = true
				if not ok then
					fail(label, report, name, "Start", tostring(err))
				end
			end)
		end
	end

	-- 4. Readiness barrier: every Start must return within `timeout`
	local started = os.clock()
	while next(pending) ~= nil and os.clock() - started < timeout do
		task.wait()
	end
	for name in pending do
		-- Containment (0.25 corrective M02 round 2): a Start that missed the
		-- deadline is cancelled, so it can never resume and finish initializing
		-- late. Side effects it already made are isolated by BootGuard.
		if threads[name] then
			pcall(task.cancel, threads[name])
		end
		fail(
			label,
			report,
			name,
			"Start",
			`still running after {timeout}s, cancelled (long-lived loops belong in task.spawn)`
		)
	end

	if #report.failures == 0 then
		report.state = "Ready"
	elseif critical then
		report.state = "Failed"
	else
		report.state = "Degraded"
	end
	Lifecycle._finish(report.state)
	return registry, report
end

return Loader
