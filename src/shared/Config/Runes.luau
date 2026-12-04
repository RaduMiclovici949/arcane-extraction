--!strict
-- 0.47A GDE.Utility.RuneRead: rune inscriptions Read Rune records as lore.
-- A fixture tagged MagicFixture with Fixture = "RuneRead" names one with
-- its Rune attribute. The first read grants the permanent unlock
-- "Rune_<id>" (UnlockService, once ever); every read shows the text.
-- Title / text are Config/Strings keys. Hollowmere's runes follow its lore
-- pages (Config/Lore): the fallen star, the crypt candle, the mill's night
-- cargo, the old mine, Old Marta. [DEFAULT] (0.47 autonomous design)

-- 0.47 D03: the rite runes and the 49 lineage inscriptions come from
-- Config/Exploration047 (`lineage` = the Config/Lineages id whose readers also
-- get that lineage's journal entry, ExplorationService).
export type Rune = { id: string, title: string, text: string, lineage: string? }

local list: { Rune } = {
	{ id = "StarStone", title = "Rune.StarStone.Title", text = "Rune.StarStone.Text" }, -- chapel
	{ id = "CryptCandle", title = "Rune.CryptCandle.Title", text = "Rune.CryptCandle.Text" }, -- crypt
	{ id = "OakOath", title = "Rune.OakOath.Title", text = "Rune.OakOath.Text" }, -- Old Oak shrine
	{ id = "MillTunnel", title = "Rune.MillTunnel.Title", text = "Rune.MillTunnel.Text" }, -- Old Mill
	{ id = "DeepSeam", title = "Rune.DeepSeam.Title", text = "Rune.DeepSeam.Text" }, -- Old Mine road
	{ id = "SwampWard", title = "Rune.SwampWard.Title", text = "Rune.SwampWard.Text" }, -- Witch's Hut
}

for _, rune in require(script.Parent.Exploration047).Runes do
	table.insert(list, table.clone(rune))
end

local byId: { [string]: Rune } = {}
for _, rune in list do
	assert(not byId[rune.id], `Duplicate rune {rune.id}`)
	byId[rune.id] = table.freeze(rune)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	UnlockPrefix = "Rune_",
})
