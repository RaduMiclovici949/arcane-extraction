--!strict
-- Run from an isolated 0.3 snapshot with its Rojo sourcemap and test harness.
local serde = require("@lune/serde")
local Runtime = require("../../tests/lib/Runtime")
Runtime.init("sourcemap.json")

local config = "ReplicatedStorage/Shared/Config/"
local spells = Runtime.require(config .. "Spells")
local lineages = Runtime.require(config .. "Lineages")
local paths = Runtime.require(config .. "Paths")

local result = {
	spells = {},
	lineages = {},
	paths = {},
}
for id, spell in spells do
	table.insert(result.spells, {
		id = id,
		name = spell.displayName,
		school = spell.element,
		tier = spell.tier,
		source = spell.source,
	})
end
for _, lineage in lineages.List do
	table.insert(result.lineages, {
		id = lineage.id,
		name = lineage.displayName,
		family = lineage.family,
		rarity = lineage.rarity,
	})
end
for _, path in paths.List do
	table.insert(result.paths, { id = path.id, maximumMasteryLevel = paths.MaxLevel })
end

local function byId(left: any, right: any): boolean
	return left.id < right.id
end
table.sort(result.spells, byId)
table.sort(result.lineages, byId)
table.sort(result.paths, byId)
print(serde.encode("json", result))
