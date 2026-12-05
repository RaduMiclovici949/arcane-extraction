--!strict
-- 0.48 player-experience redesign (founder reassessment 2026-12-05; replaces
-- the WP08 eight-group / 22-tab strip): the menu is a BOOK of seven
-- destinations on a vertical rail, each with at most four sections, organised
-- around what the player wants to do, not around services.
--   Journal    what to do next: Goals (Guide + ambitions), Quests, Contracts
--   Character  who you are: Overview (+ records), Lineage, Paths, Progress
--   Spells     what you can cast: Spellbook, Mastery
--   Items      what you own: Storage, Enhance, Market, Store
--   World      where things are: Atlas, Grimoire, Directory, Home
--   Social     who you play with
--   Settings
-- Data only: MenuController draws it, Shared/Util/UiRules resolves it, and
-- tests/Ui048 proves every inherited page sits in exactly one section
-- (nothing locked, nothing lost). docs/audits/0.48/UI_ARCHITECTURE.md.
--   tabs    : the destination's sections, in order
--   actions : entries that open another controller's own surface (stat
--             sheet, Adventure Guide browse, run recovery status); shown only
--             while that surface is live
--   Parts   : the inherited pages a section is drawn from, in order; a part
--             whose snapshot has not arrived is skipped, and a section with
--             no live part is hidden (no teasers, no empty pages)
-- Physical services stay where canon puts them (Tavern / home stations): the
-- menu never opens a station window remotely.

export type Group = { id: string, tabs: { string }, actions: { string } }

local Groups: { Group } = {
	{ id = "Journal", tabs = { "Goals", "Quests", "Contracts", "Handbook" }, actions = { "Guide", "Status" } },
	{ id = "Character", tabs = { "Overview", "Lineage", "Paths", "Progress" }, actions = { "Stats" } },
	{ id = "Spells", tabs = { "Spellbook", "Mastery" }, actions = {} },
	{ id = "Items", tabs = { "Inventory", "Storage", "Enhance", "Trade" }, actions = {} },
	{ id = "World", tabs = { "Atlas", "Grimoire", "Directory", "Home" }, actions = {} },
	{ id = "Social", tabs = { "Social" }, actions = {} },
	{ id = "Settings", tabs = { "Settings" }, actions = {} },
}

for _, group in Groups do
	table.freeze(group.tabs)
	table.freeze(group.actions)
	table.freeze(group)
end

-- section -> inherited pages (MenuController `sections` keys). A section not
-- listed here is drawn from the page of the same name.
local Parts: { [string]: { string } } = {
	Goals = { "Goals" },
	Overview = { "IdentityOverview", "Journal" },
	Lineage = { "IdentityLineage" },
	Paths = { "IdentityPaths" },
	Progress = { "Ascension", "Professions", "Chronicle" },
	-- founder amendment: Items opens on the inventory; the player market and
	-- the store share one section
	Trade = { "Market", "Shop" },
}
for _, list in Parts do
	table.freeze(list)
end

-- Where the book opens the first time (afterwards: where the player left it).
local Landing = table.freeze({ destination = "Journal", section = "Goals" })

-- Sections that change items, gold or ownership: closed when the player's
-- state changes mid-transaction (UiRules.closesOn "StateChange").
local Transactional = table.freeze({
	Storage = true,
	Enhance = true,
	Market = true,
	Shop = true,
	Trade = true,
	Inventory = true,
	Home = true,
	Progress = true,
	Lineage = true,
	Paths = true,
	Spellbook = true,
})

-- Sections whose snapshot only exists in a hub (Tavern / home): on an
-- expedition they show as unavailable with that reason (PX06-27) instead of
-- silently vanishing. Flag-gated features are never listed (no teasers).
local HubOnly = table.freeze({ Spellbook = true, Directory = true })

return table.freeze({
	Groups = table.freeze(Groups),
	Parts = table.freeze(Parts),
	Landing = Landing,
	Transactional = Transactional,
	HubOnly = HubOnly,
})
