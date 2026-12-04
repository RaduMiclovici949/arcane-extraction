--!strict
-- 0.47 H05 acceptance crosswalk: runtime side for tools/audit/h047_acceptance.py.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/h047_acceptance <requests.json> <out.json>
-- requests.json = { rows = [{ family, id, bind }] }; out = the same rows with
-- `runtime` = Acceptance047H.facts(row) and, for spells, nothing else: the
-- facts carry the definition's numbers. Scratch paths only (never the repo).
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
local Acceptance = require("../../tests/lib/Acceptance047H")
Runtime.init("sourcemap.json")

local input = assert(process.args[1], "usage: lune run tools/audit/h047_acceptance <requests.json> <out.json>")
local out = assert(process.args[2], "usage: lune run tools/audit/h047_acceptance <requests.json> <out.json>")
local requests = serde.decode("json", fs.readFile(input))
local rows = {}
for _, row in requests.rows do
	table.insert(rows, { family = row.family, id = row.id, runtime = Acceptance.facts(Runtime, row) })
end
fs.writeFile(out, serde.encode("json", { rows = rows }))
print(`wrote {#rows} rows to {out}`)
