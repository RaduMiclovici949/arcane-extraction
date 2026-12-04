--!strict
-- 0.47 G catalogue audit (FA-0.47-03): runtime side for tools/audit/g047_catalogue.py.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/g047_catalogue index <out.json>
--   lune run tools/audit/g047_catalogue facts <requests.json> <out.json>
-- requests.json = { rows = [{ family, id, bind }] }; out = the same rows with
-- `runtime` = Catalogue047G.facts(row). Scratch paths only (never the repo).
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
local Catalogue = require("../../tests/lib/Catalogue047G")
Runtime.init("sourcemap.json")

local mode = process.args[1]
if mode == "index" then
	local out = assert(process.args[2], "usage: index <out.json>")
	fs.writeFile(out, serde.encode("json", Catalogue.index(Runtime)))
	print(`wrote the runtime index to {out}`)
elseif mode == "facts" then
	local input = assert(process.args[2], "usage: facts <requests.json> <out.json>")
	local out = assert(process.args[3], "usage: facts <requests.json> <out.json>")
	local requests = serde.decode("json", fs.readFile(input))
	local rows = {}
	for _, row in requests.rows do
		table.insert(rows, { family = row.family, id = row.id, runtime = Catalogue.facts(Runtime, row) })
	end
	fs.writeFile(out, serde.encode("json", { rows = rows }))
	print(`wrote {#rows} rows to {out}`)
else
	error("usage: lune run tools/audit/g047_catalogue index|facts ...")
end
