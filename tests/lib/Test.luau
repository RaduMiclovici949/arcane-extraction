--!strict
-- A tiny test library (describe / it / expect) for the Lune test runner.
-- Kept deliberately small: the specs test pure functions, so this is all
-- that's needed, and it runs anywhere Lune runs (no Roblox Studio).

local Test = {}

type Result = { name: string, ok: boolean, message: string?, seconds: number }
local results: { Result } = {}
local prefix: { string } = {}

function Test.describe(name: string, body: () -> ())
	table.insert(prefix, name)
	body()
	table.remove(prefix)
end

function Test.it(name: string, body: () -> ())
	local full = table.concat(prefix, " > ") .. " > " .. name
	local started = os.clock()
	local ok, err = pcall(body)
	table.insert(
		results,
		{ name = full, ok = ok, message = if ok then nil else tostring(err), seconds = os.clock() - started }
	)
end

local function fail(message: string)
	error(message, 3)
end

local function show(value: any): string
	if type(value) == "string" then
		return `"{value}"`
	end
	return tostring(value)
end

function Test.expect(actual: any)
	return {
		toBe = function(expected: any)
			if actual ~= expected then
				fail(`expected {show(expected)}, got {show(actual)}`)
			end
		end,
		toBeNear = function(expected: number, tolerance: number?)
			if math.abs(actual - expected) > (tolerance or 1e-4) then
				fail(`expected about {expected}, got {actual}`)
			end
		end,
		toBeTruthy = function()
			if not actual then
				fail(`expected a truthy value, got {show(actual)}`)
			end
		end,
		toBeNil = function()
			if actual ~= nil then
				fail(`expected nil, got {show(actual)}`)
			end
		end,
		toBeAtLeast = function(expected: number)
			if actual < expected then
				fail(`expected >= {expected}, got {actual}`)
			end
		end,
		toBeAtMost = function(expected: number)
			if actual > expected then
				fail(`expected <= {expected}, got {actual}`)
			end
		end,
	}
end

-- How many tests have run so far (the runner's optional timing table uses it).
function Test.count(): number
	return #results
end

-- The n slowest tests so far as { name, seconds } (the runner's optional timing table).
function Test.slowest(n: number): { { name: string, seconds: number } }
	local sorted = table.clone(results)
	table.sort(sorted, function(a, b)
		return a.seconds > b.seconds
	end)
	local out = {}
	for i = 1, math.min(n, #sorted) do
		table.insert(out, { name = sorted[i].name, seconds = sorted[i].seconds })
	end
	return out
end

-- The printed lines of results first..last (default: all), and how many of them failed.
function Test.lines(first: number?, last: number?): ({ string }, number)
	local out: { string } = {}
	local failed = 0
	for i = first or 1, last or #results do
		local result = results[i]
		if result.ok then
			table.insert(out, `  ok    {result.name}`)
		else
			failed += 1
			table.insert(out, `  FAIL  {result.name}\n        {result.message}`)
		end
	end
	return out, failed
end

-- Prints every result; returns how many failed.
function Test.report(): number
	local lines, failed = Test.lines()
	for _, line in lines do
		print(line)
	end
	print(`\n{#results - failed} passed, {failed} failed`)
	return failed
end

return Test
