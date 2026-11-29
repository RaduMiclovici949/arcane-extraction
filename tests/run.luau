--!strict
-- Runs every tests/*.spec.luau with Lune and exits non-zero if any fail.
-- From the project folder:
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tests/run
-- GitHub Actions runs the same thing on every push (.github/workflows/checks.yml).

local fs = require("@lune/fs")
local process = require("@lune/process")

local Runtime = require("./lib/Runtime")
local Test = require("./lib/Test")

Runtime.init("sourcemap.json")

local specs = {}
for _, name in fs.readDir("tests") do
	if string.sub(name, -10) == ".spec.luau" then
		table.insert(specs, name)
	end
end
table.sort(specs)

for _, name in specs do
	local spec = require(`./{string.sub(name, 1, -6)}`) :: any
	spec(Runtime, Test)
end

process.exit(if Test.report() > 0 then 1 else 0)
