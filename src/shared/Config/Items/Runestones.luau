--!strict
-- 0.47 C02: runestone item templates (kind "Runestone"), one per profile in
-- Config/Runestones. They are set into a gear socket by RunestoneService
-- and crafted at the Workshop (Config/Crafting). Not merchant loot (no sale
-- price); they trade like equipment. 0.47 C seams: also rare loot, pool
-- "Runestone" (Config/LootTables: safes and vault safes, the region's tier,
-- GearProgression flag).

local Types = require(script.Parent.Types)
local Runestones = require(script.Parent.Parent.Runestones)

local RARITY = { "Uncommon", "Uncommon", "Rare", "Rare" } -- [DEFAULT] (0.47 autonomous design)

local items: { Types.ItemTemplate } = {}
for _, profile in Runestones.List do
	table.insert(items, {
		id = profile.id,
		kind = "Runestone",
		displayName = profile.displayName,
		tier = profile.tier,
		goldValue = profile.fee,
		rarity = RARITY[profile.tier],
		dropPool = "Runestone",
	})
end

return items
