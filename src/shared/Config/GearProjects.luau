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
-- 0.47 F recipes (OB-F-07): resolved to the bible. Each bible project IS its
-- bible recipe (Endgame_Equipment_Projects: chronicle GDE.Quest.Region.A.2 +
-- the boss Core Fragment + "use exact existing recipe transaction"): all 12
-- are Config/Crafting recipes (Config/Recipes047F, `recipe` below). These
-- four C02 rows stay the UPGRADE route of the same bible output: an owned
-- tier-3 piece of the same kind becomes it in place, with the same chronicle
-- and the same boss component as the bible recipe (tests/Recipes047F checks
-- they match). The C02 stand-in outputs (Armor_CelestialRobe ...) and quests
-- (ChiefsStrongbox ...) are gone. Upgrade materials / gold [DEFAULT]
-- (0.47 autonomous design).

export type Project = {
	id: string, -- bible project id
	base: string, -- Config/Items id (tier 3)
	output: string, -- Config/Items id (tier 4, same kind): the bible recipe's output
	recipe: string, -- the bible recipe (Config/Crafting) this project upgrades into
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
		output = "GDE.Equipment.0051",
		recipe = "GDE.Recipe.068",
		quest = "GDE.Quest.Region.A.2",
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
		output = "GDE.Equipment.0055",
		recipe = "GDE.Recipe.072",
		quest = "GDE.Quest.Region.A.2",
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
		output = "GDE.Equipment.0063",
		recipe = "GDE.Recipe.080",
		quest = "GDE.Quest.Region.A.2",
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
		output = "GDE.Equipment.0067",
		recipe = "GDE.Recipe.084",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0051", -- Crown Proxy Core Fragment (bible GDE.Recipe.084)
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Wood = 24, Essence = 20, Gem = 10 },
		gold = 3500,
	},
	-- 0.47 G04 (lane G-endgame): the upgrade route of the other bible projects
	-- whose output is wand / armor / trinket gear. Base = a tier-3 piece of the
	-- same archetype (name family) [DEFAULT]; materials / gold follow the C02
	-- rows of the same kind [DEFAULT] (0.47 autonomous design). Project 08
	-- (Horizonward Travel Broom) stays recipe-only: brooms have no enhancement
	-- and are not upgrade gear (docs/audits/0.47/G/ENDGAME.md).
	{
		id = "GDE.EndgameProject.03", -- bible: Starbloom Ritual Circlet (trinket)
		base = "GDE.Equipment.0350", -- Cloisterink Ritual Circlet
		output = "GDE.Equipment.0059",
		recipe = "GDE.Recipe.076",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0115", -- bible GDE.Recipe.076 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Metal = 16, Gem = 10, Essence = 12 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.06", -- bible: Crownwalk Reserve Vest (armor)
		base = "GDE.Equipment.0054", -- Quietquill Reserve Vest
		output = "GDE.Equipment.0071",
		recipe = "GDE.Recipe.088",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0059", -- bible GDE.Recipe.088 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Cloth = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.07", -- bible: Crownfolio Duelist Band (trinket)
		base = "GDE.Equipment.0058", -- Frostglass Duelist Band
		output = "GDE.Equipment.0075",
		recipe = "GDE.Recipe.092",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0115", -- bible GDE.Recipe.092 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Metal = 16, Gem = 10, Essence = 12 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.09", -- bible: Farrelic Field Medic Focus (wand)
		base = "GDE.Equipment.0066", -- Starwatch Field Medic Focus
		output = "GDE.Equipment.0083",
		recipe = "GDE.Recipe.100",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0051", -- bible GDE.Recipe.100 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Wood = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.10", -- bible: Lastanchor Surveyor Coat (armor)
		base = "GDE.Equipment.0070", -- Cloisterink Surveyor Coat
		output = "GDE.Equipment.0087",
		recipe = "GDE.Recipe.104",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0059", -- bible GDE.Recipe.104 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Cloth = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.11", -- bible: Ringward Reserve Vest (armor)
		base = "GDE.Equipment.0170", -- Courtscribe Reserve Vest
		output = "GDE.Equipment.0091",
		recipe = "GDE.Recipe.108",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0115", -- bible GDE.Recipe.108 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Cloth = 24, Essence = 16, Gem = 8 },
		gold = 3000,
	},
	{
		id = "GDE.EndgameProject.12", -- bible: Petitiongold Duelist Band (trinket)
		base = "GDE.Equipment.0174", -- Quietquill Duelist Band
		output = "GDE.Equipment.0095",
		recipe = "GDE.Recipe.112",
		quest = "GDE.Quest.Region.A.2",
		trophy = "GDE.Boss.0123", -- bible GDE.Recipe.112 boss component
		trophyCount = 1,
		level = 3,
		workshopLevel = 2,
		materials = { Metal = 16, Gem = 10, Essence = 12 },
		gold = 3000,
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
