--!strict
-- 0.47 H generators (run by tools/audit/regen047.py; never hand-edit their output):
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/h047 bosses   -> docs/audits/0.47/H/BOSS_RECONCILIATION.md (OB-H-02)
-- Fails (exit 1) on any reconciliation finding.
local fs = require("@lune/fs")
local process = require("@lune/process")
local Runtime = require("../../tests/lib/Runtime")
local Reconcile = require("./BossReconcile047")
Runtime.init("sourcemap.json")

local START, FINISH = "<!-- h047:bosses:start -->", "<!-- h047:bosses:end -->"

local function splice(path: string, body: string)
	local text = fs.readFile(path)
	local a = assert(string.find(text, START, 1, true), `{path}: no {START}`)
	local b = assert(string.find(text, FINISH, 1, true), `{path}: no {FINISH}`)
	fs.writeFile(path, string.sub(text, 1, a + #START - 1) .. "\n\n" .. body .. "\n\n" .. string.sub(text, b))
end

local mode = process.args[1]
if mode == "bosses" then
	local report = Reconcile.build(Runtime)
	splice("docs/audits/0.47/H/BOSS_RECONCILIATION.md", Reconcile.markdown(report))
	print(`{#report.bosses} bosses, {#report.findings} findings`)
	for _, f in report.findings do
		print(`FINDING: {f}`)
	end
	process.exit(if #report.findings == 0 then 0 else 1)
else
	error("usage: lune run tools/audit/h047 bosses")
end
