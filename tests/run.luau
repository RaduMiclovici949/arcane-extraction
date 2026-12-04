--!strict
-- Runs every tests/*.spec.luau with Lune and exits non-zero if any fail.
-- From the project folder:
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tests/run                       -- the full suite (before every push / merge)
--   lune run tests/run Schools047 Recipes    -- only specs whose file name contains
--                                               one of the words (quick iteration)
--   lune run tests/run --timing              -- also print wall time per spec file and
--                                               module-load statistics (or TEST_TIMING=1)
--   lune run tests/run --jobs 4              -- opt-in parallel mode: every spec file runs
--                                               in its own lune process, at most 4 at a time;
--                                               the results are printed in the same order as
--                                               the serial run. Uses `lune` from PATH, or the
--                                               executable named by the LUNE env variable.
-- A filtered run says so in its last line; it is never evidence for a merge.
-- GitHub Actions runs the full suite on every push (.github/workflows/checks.yml).

local fs = require("@lune/fs")
local process = require("@lune/process")
local stdio = require("@lune/stdio")
local task = require("@lune/task")

local Runtime = require("./lib/Runtime")
local Test = require("./lib/Test")

local runStart = os.clock()

local filters: { string } = {}
local timing = process.env.TEST_TIMING ~= nil and process.env.TEST_TIMING ~= "" and process.env.TEST_TIMING ~= "0"
local jobs = 0 -- 0 = the default serial run in this process
local worker: string? = nil -- internal: `--worker <spec file>` runs one spec for a parallel parent
do
	local i = 1
	local args = process.args
	while i <= #args do
		local arg = args[i]
		if arg == "--timing" then
			timing = true
		elseif arg == "--jobs" or arg == "-j" then
			i += 1
			jobs = tonumber(args[i]) or 0
			assert(jobs >= 1 and jobs == math.floor(jobs), "--jobs needs a whole number >= 1")
		elseif string.sub(arg, 1, 7) == "--jobs=" then
			jobs = tonumber(string.sub(arg, 8)) or 0
			assert(jobs >= 1 and jobs == math.floor(jobs), "--jobs needs a whole number >= 1")
		elseif arg == "--worker" then
			i += 1
			worker = args[i]
		elseif arg ~= "" and arg ~= "--" then
			table.insert(filters, arg)
		end
		i += 1
	end
end

type SpecTime = { name: string, seconds: number, tests: number, executions: number }

local function printTiming(times: { SpecTime }, specCount: number, header: string?)
	table.sort(times, function(a, b)
		return a.seconds > b.seconds
	end)
	print(`\nTIMING  {specCount} spec file(s), {string.format("%.2f", os.clock() - runStart)} s total{header or ""}`)
	for i, entry in times do
		if i > 25 then
			break
		end
		print(
			`  {string.format("%7.2f", entry.seconds)} s  {string.format("%4d", entry.tests)} tests  {string.format(
				"%5d",
				entry.executions
			)} loads  {entry.name}`
		)
	end
end

-- Runs one spec file in this process; returns its timing entry.
local function runSpec(name: string): SpecTime
	local started, testsBefore, executionsBefore = os.clock(), Test.count(), Runtime.stats.executions
	local spec = require(`./{string.sub(name, 1, -6)}`) :: any
	spec(Runtime, Test)
	return {
		name = name,
		seconds = os.clock() - started,
		tests = Test.count() - testsBefore,
		executions = Runtime.stats.executions - executionsBefore,
	}
end

-------------------------------------------------------------------------------
-- worker (internal, started by a `--jobs` parent): one spec, machine-readable tail
-------------------------------------------------------------------------------
if worker then
	assert(string.sub(worker, -10) == ".spec.luau" and fs.isFile(`tests/{worker}`), "--worker needs a spec file name")
	Runtime.init("sourcemap.json")
	local entry = runSpec(worker)
	local lines, failed = Test.lines()
	print("@@results")
	for _, line in lines do
		print(line)
	end
	print(`@@summary {#lines - failed} {failed} {entry.seconds} {entry.executions}`)
	process.exit(if failed > 0 then 1 else 0)
end

local function wanted(name: string): boolean
	if #filters == 0 then
		return true
	end
	for _, word in filters do
		if string.find(name, word, 1, true) then
			return true
		end
	end
	return false
end

local specs = {}
for _, name in fs.readDir("tests") do
	if string.sub(name, -10) == ".spec.luau" and wanted(name) then
		table.insert(specs, name)
	end
end
table.sort(specs)

if #filters > 0 and #specs == 0 then
	print(`FILTERED RUN: no spec file matches {table.concat(filters, ", ")}`)
	process.exit(1)
end

local failed = 0

if jobs == 0 then
	---------------------------------------------------------------------------
	-- default: every spec in this process, in name order
	---------------------------------------------------------------------------
	Runtime.init("sourcemap.json")
	local sourcemapSeconds = os.clock() - runStart
	local times: { SpecTime } = {}
	for _, name in specs do
		table.insert(times, runSpec(name))
	end
	failed = Test.report()
	if timing then
		local stats = Runtime.stats
		printTiming(times, #specs)
		print(`  sourcemap parse {string.format("%.3f", sourcemapSeconds)} s`)
		print(
			`  module chunks run {stats.executions} ({stats.freshExecutions} under loadFresh), JSON decodes {stats.jsonDecodes}, file reads {stats.fileReads}`
		)
		print(
			`  read {string.format("%.2f", stats.readSeconds)} s, compile {string.format("%.2f", stats.compileSeconds)} s ({stats.compiles} compiles)`
		)
		local paths = {}
		for path, count in stats.perPath do
			table.insert(paths, { path = path, count = count, seconds = stats.selfSeconds[path] or 0 })
		end
		table.sort(paths, function(a, b)
			return a.seconds > b.seconds
		end)
		print("  slowest tests:")
		for _, entry in Test.slowest(15) do
			print(`    {string.format("%7.2f", entry.seconds)} s  {entry.name}`)
		end
		print("  modules by time running their own chunk (runs, seconds):")
		for i, entry in paths do
			if i > 10 then
				break
			end
			print(`    {string.format("%6d", entry.count)}  {string.format("%7.2f", entry.seconds)} s  {entry.path}`)
		end
	end
else
	---------------------------------------------------------------------------
	-- opt-in parallel: one process per spec file, at most `jobs` at a time.
	-- Each spec gets a brand-new runtime (stronger isolation than serial);
	-- results are printed in name order, so the output matches the serial run.
	---------------------------------------------------------------------------
	local lune = process.env.LUNE
	if lune == nil or lune == "" then
		lune = "lune"
	end
	-- largest files first (a cheap, deterministic stand-in for the slowest)
	local queue = table.clone(specs)
	local size: { [string]: number } = {}
	for _, name in queue do
		size[name] = #fs.readFile(`tests/{name}`)
	end
	table.sort(queue, function(a, b)
		if size[a] ~= size[b] then
			return size[a] > size[b]
		end
		return a < b
	end)

	-- out = what the spec printed itself; body = its result lines (as Test.report prints them)
	type Outcome = { out: string, body: string, passed: number, failed: number, crash: string?, time: SpecTime? }
	local outcomes: { [string]: Outcome } = {}
	local nextIndex, running = 1, 0

	local function parse(name: string, result: any): Outcome
		local stdout: string = result.stdout
		local marker = string.find(stdout, "@@results\n", 1, true) or string.find(stdout, "@@results\r\n", 1, true)
		local summaryAt = string.find(stdout, "\n@@summary ", 1, true)
		if not marker or not summaryAt then
			return {
				out = stdout,
				body = "",
				passed = 0,
				failed = 0,
				crash = `exit code {result.code}\n{result.stderr}`,
			}
		end
		local body = string.sub(stdout, (string.find(stdout, "\n", marker, true) :: number) + 1, summaryAt - 1)
		body = string.gsub(body, "\r\n", "\n")
		local passed, failedCount, seconds, executions =
			string.match(string.sub(stdout, summaryAt + 1), "^@@summary (%d+) (%d+) (%S+) (%d+)")
		assert(passed and failedCount and seconds and executions, `{name}: malformed worker summary`)
		return {
			out = string.sub(stdout, 1, marker - 1),
			body = body,
			passed = tonumber(passed) :: number,
			failed = tonumber(failedCount) :: number,
			time = {
				name = name,
				seconds = tonumber(seconds) :: number,
				tests = (tonumber(passed) :: number) + (tonumber(failedCount) :: number),
				executions = tonumber(executions) :: number,
			},
		}
	end

	local function startNext()
		local name = queue[nextIndex]
		nextIndex += 1
		running += 1
		task.spawn(function()
			local ok, result = pcall(process.exec, lune, { "run", "tests/run", "--worker", name })
			if ok then
				outcomes[name] = parse(name, result)
			else
				outcomes[name] = { out = "", body = "", passed = 0, failed = 0, crash = tostring(result) }
			end
			running -= 1
		end)
	end

	while nextIndex <= #queue or running > 0 do
		while running < jobs and nextIndex <= #queue do
			startNext()
		end
		task.wait(0.02)
	end

	local passed, crashed = 0, 0
	local times: { SpecTime } = {}
	for _, name in specs do
		local o = outcomes[name]
		if o.out ~= "" then
			stdio.write(o.out)
		end
	end
	for _, name in specs do
		local o = outcomes[name]
		if o.body ~= "" then
			print(o.body)
		end
		if o.crash then
			crashed += 1
			print(`  CRASH {name}\n        {o.crash}`)
		end
		passed += o.passed
		failed += o.failed
		if o.time then
			table.insert(times, o.time)
		end
	end
	print(`\n{passed} passed, {failed} failed`)
	if crashed > 0 then
		print(`{crashed} spec file(s) crashed before reporting (counted as failures)`)
		failed += crashed
	end
	print(`PARALLEL RUN: {#specs} spec file(s), one process each, {jobs} at a time`)
	if timing then
		printTiming(times, #specs, ` (wall), per-spec times are inside each worker`)
	end
end

if #filters > 0 then
	print(`FILTERED RUN: {#specs} spec file(s) matching {table.concat(filters, ", ")} (not the full suite)`)
end
process.exit(if failed > 0 then 1 else 0)
