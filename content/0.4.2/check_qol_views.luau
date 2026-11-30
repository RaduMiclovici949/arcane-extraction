--!strict
local Views = require("./qol_views")

local first = {
	uid = "a",
	name = "Wand",
	kind = "gear",
	rarityRank = 2,
	tier = 1,
	value = 10,
	acquiredAt = 2,
	favorite = true,
	locked = true,
}
local second = table.clone(first)
second.uid = "b"
second.favorite = false
local source = { second, first }
local sorted = Views.inventory(source, { query = " GEAR ", sort = "value", descending = true })
assert(#sorted == 2 and sorted[1].uid == "a" and source[1].uid == "b")
sorted[1].locked = false
assert(first.locked)
assert(#Views.inventory(source, { kind = "gear", tier = 1, rarityRank = 2, favoritesOnly = true }) == 1)
assert(#Views.inventory(source, { query = "[" }) == 0)
assert(#Views.directory({ { id = "hub", label = "Town Hall", kind = "property" } }, " hall ") == 1)
assert(#Views.menu({ { id = "trade", label = "Trade", available = false } }) == 0)
assert(table.concat(Views.hud({ compass = false, minimap = true, objectives = false }), ",") == "combat,minimap")
local facilities = Views.facilities({ { id = "research", label = "Research", readyAt = 1, state = "running" } }, 2)
assert(facilities[1].remainingSeconds == 0 and facilities[1].state == "running")
print("Offline inventory, directory, menu, HUD and facility checks passed")
