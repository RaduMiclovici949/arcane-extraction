--!strict
-- Runs every tests/*.spec.luau with Lune and exits non-zero if any fail.
-- From the project folder:
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tests/run                       -- the full suite (before every push / merge)
--   lune run tests/run Schools047 Recipes    -- only specs whose file name contains
--                                               one of the words (quick iteration)
-- A filtered run says so in its last line; it is never evidence for a merge.
-- GitHub Actions runs the full suite on every push (.github/workflows/checks.yml).

local fs = require("@lune/fs")
local process = require("@lune/process")

local Runtime = require("./lib/Runtime")
local Test = require("./lib/Test")

Runtime.init("sourcemap.json")

local filters: { string } = {}
for _, arg in process.args do
	if arg ~= "" and arg ~= "--" then
		table.insert(filters, arg)
	end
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

for _, name in specs do
	local spec = require(`./{string.sub(name, 1, -6)}`) :: any
	spec(Runtime, Test)
end

local failed = Test.report()
if #filters > 0 then
	print(`FILTERED RUN: {#specs} spec file(s) matching {table.concat(filters, ", ")} (not the full suite)`)
end
process.exit(if failed > 0 then 1 else 0)
