--!strict
-- 0.47 C01: writes every live Config/Items template (generated tomes, spell
-- scrolls, lore, cosmetics, blueprints and the regional catalog items
-- included) to JSON for tools/audit/items047.py.
--   rojo sourcemap default.project.json -o sourcemap.json
--   lune run tools/audit/items047 <out.json>   (a scratch path; not committed)
local fs = require("@lune/fs")
local process = require("@lune/process")
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")

local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
local rows = {}
for id, template in Items do
	local detail = template.trait
		or template.materialId
		or (template.consumable and `{template.consumable.effect} {template.consumable.amount}`)
		or template.theme
	table.insert(rows, {
		id = id,
		kind = template.kind,
		tier = template.tier,
		rarity = template.rarity,
		goldValue = template.goldValue,
		theme = template.theme,
		detail = detail,
		sourcePending = template.sourcePending == true,
	})
end
table.sort(rows, function(a, b)
	return a.id < b.id
end)
local out = assert(process.args[1], "usage: lune run tools/audit/items047 <out.json>")
fs.writeFile(out, serde.encode("json", { items = rows }))
print(`wrote {#rows} item templates to {out}`)
