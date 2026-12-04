--!strict
-- 0.47 C02 (GDE.EndgameProject.*): masterwork projects. A project upgrades
-- ONE tier-3 wand / armor / trinket in your stash into a tier-4 item of the
-- same kind, in place: the item keeps its UID, enhancement, rarity
-- secondaries and history (inherited custody); only its template and tier
-- change (and a legacy per-item trait is cleared, so the new item has its
-- own fixed primary trait). Steps, checked from facts the game already
-- saves (no new save fields):
--   1. Chronicle : the quest is in your finished quests (Quests.Done)
--   2. Boss      : `count` of the project's boss component in your stash
--                  (0.47 E closure, FA-0.47-06: the bible's signature boss
--                  Core Fragment, a distinct boss material, replaces the
--                  0.47 C02 stand-in trophy valuables, which stay collectibles)
--   3. Enhance   : the base item is at least +`level` (Util/Enhancement)
--   4. Craft     : at a Wand Workshop of `workshopLevel`, pay materials +
--                  gold; trophies, materials, gold and the upgrade are ONE
--                  InventoryService transaction (GearProjectService).
-- The output's tier counts for gear score and admission at once (tier 4
-- gear only enters tier-4 regions). No extra rarity, no second item.
--
-- The bible's outputs (GDE.Equipment.0051 ... via GDE.Recipe.068 ...),
-- regional chronicle GDE.Quest.Region.A.2 are not in the runtime yet (OPEN
-- seams: C01 items, F recipes). The representative set below maps four
-- bible projects (one per gear role) to existing tier-4 gear and quests,
-- with the bible's own boss component (GDE.Boss.* Core Fragments). Numbers [DEFAULT]
-- (0.47 autonomous design).

export type Project = {
	id: string, -- bible project id
	base: string, -- Config/Items id (tier 3)
	output: string, -- Config/Items id (tier 4, same kind)
	quest: string, -- Config/Quests id
	trophy: string, -- Config/Items id of the boss component (0.47 E: a boss material)
	trophyCount: number,
	level: number, -- minimum enhancement of the base
	workshopLevel: number,
	materials: { [string]: number },
	gold: number,
}

local list: { Project } = {
	{
		id = "GDE.EndgameProject.01", -- bible: Ringward Hazard Mantle (armor)
		base = "Armor_StormguardRobe",
		output = "Armor_CelestialRobe",
		quest = "ChiefsStrongbox",
		trophy = "GDE.Boss.0051", -- Crown Proxy Core Fragment (bible GDE.Recipe.068)
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Cloth = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.02", -- bible: Petitiongold Wayfinder Charm (trinket)
		base = "Trinket_LuckyClover",
		output = "Trinket_CollectorsMonocle",
		quest = "LostLetters",
		trophy = "GDE.Boss.0059", -- Last Anchorage Core Fragment (bible GDE.Recipe.072)
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Metal = 16, Gem = 10, Essence = 12 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.04", -- bible: Mirrorway Reservoir Staff (wand)
		base = "Wand_Stormcaller",
		output = "Wand_ArchmagesStaff",
		quest = "ToadTrouble",
		trophy = "GDE.Boss.0123", -- Horizonward Core Fragment (bible GDE.Recipe.080)
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Wood = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.05", -- bible: Anchorforge Counterspell Tome (wand role)
		base = "Wand_Shadowthorn",
		output = "Wand_VoidScepter",
		quest = "MayorsLedger",
		trophy = "GDE.Boss.0051", -- Crown Proxy Core Fragment (bible GDE.Recipe.084)
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Wood = 24, Essence = 20, Gem = 10 },
		gold = 3500,
	},
}

local byId: { [string]: Project } = {}
for _, project in list do
	assert(not byId[project.id], `Duplicate gear project {project.id}`)
	table.freeze(project.materials)
	byId[project.id] = table.freeze(project)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
