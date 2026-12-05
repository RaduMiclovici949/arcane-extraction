--!strict
-- 0.48 WP08 (Ui048; PX06-21, PX02-71, Bible §23): the one menu root and its
-- eight groups. Data only: MenuController draws it, Shared/Util/UiRules
-- resolves it and tests/Ui048 proves every existing menu tab sits in exactly
-- one group (nothing locked, nothing lost).
--   tabs    : MenuController sections (each still appears only after its
--             server snapshot arrives, exactly as with the flag off)
--   actions : entries that open another controller's own surface (the stat
--             sheet, the Adventure Guide, the Recovery status); each is shown
--             only while that surface is live (its flag / snapshot)
-- Physical services stay where canon puts them (Tavern stations, home
-- stations): the menu never opens a station window remotely.

export type Group = { id: string, tabs: { string }, actions: { string } }

local Groups: { Group } = {
	{ id = "Character", tabs = { "Identity" }, actions = { "Stats" } },
	{ id = "Magic", tabs = { "Spellbook", "Grimoire", "Mastery" }, actions = {} },
	{ id = "Possessions", tabs = { "Storage", "Enhance", "Market", "Shop" }, actions = {} },
	{ id = "Adventure", tabs = { "Quests", "Journal", "Atlas", "Contracts", "Directory" }, actions = { "Guide" } },
	{ id = "Progression", tabs = { "Professions", "Chronicle", "Ascension" }, actions = { "Status" } },
	{ id = "Home", tabs = { "Home" }, actions = {} },
	{ id = "Social", tabs = { "Social" }, actions = {} },
	{ id = "Settings", tabs = { "Settings" }, actions = {} },
}

for _, group in Groups do
	table.freeze(group.tabs)
	table.freeze(group.actions)
	table.freeze(group)
end

-- Tabs that change items, gold or ownership: closed when the player's state
-- changes mid-transaction (UiRules.closesOn "StateChange").
local Transactional = table.freeze({
	Storage = true,
	Enhance = true,
	Market = true,
	Shop = true,
	Home = true,
	Ascension = true,
	Identity = true,
	Spellbook = true,
})

-- Tabs whose snapshot only exists in a hub (Tavern / home): on an
-- expedition they show as unavailable with that reason (PX06-27) instead of
-- silently vanishing. Flag-gated features are never listed (no teasers).
local HubOnly = table.freeze({ Spellbook = true, Directory = true })

return table.freeze({
	Groups = table.freeze(Groups),
	Transactional = Transactional,
	HubOnly = HubOnly,
})
