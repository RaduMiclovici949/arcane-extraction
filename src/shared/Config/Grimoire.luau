--!strict
-- The Grimoire collection (0.46 M9.7, M9.8, CC.8, FD42.44, WS.49). Data
-- only; rules in Shared/Util/GrimoireRules, entry details in
-- Shared/Util/GrimoireDetails, runtime in GrimoireService.
-- [DEFAULT] (0.46 autonomous design): chapter split, reward values,
-- cosmetics, titles, enemy habitats.
--
-- Entry state lives in the save's `Grimoire` map (ProgressionService owns
-- it; no save version change): key absent = Unknown, false = Discovered (a
-- legitimate encounter), true = Catalogued (extraction / defeat /
-- completion). An entry never goes back.
-- Keys: item entries are the bare Config/Items id (every older save already
-- holds its extracted items as true); every other entry is "<Prefix>:<id>".
--
-- Chapters (CC.8; no Angler's Journal: fish are not an entry anywhere):
--   Arcana        items of kind Spell (tomes), Consumable, Material
--   Artifacts     items of kind Valuable, Unlock, Key, Tool (not fish / quest items)
--   Bestiary      "Enemy:<Config/Guards type>" + "Enemy:<subject>" of the live
--                 Config/Bestiary047 journal entries (0.47 E01: catalog enemies H.E1..)
--   Armory        items of kind Wand, Armor, Trinket, Bag, Broom (0.47 E special loot)
--   Atlas         "Place:<Config/Regions id>" + "Place:<Config/Secrets id>"
--   Chronicles    "Quest:<Config/Quests id>" (not retired ones); 0.47 F research:
--                 "Quest:<Config/Quests047 Path oath>" and "Lore:<research lore id>"
--                 (the grimoire_entry targets of Config/Research047)
--   Feats         "Feat:<Config/Achievements id>"
--   SpellMastery  "Spell:<Config/Spells id>" (not police-issued ones)
--   EventRecords  "Event:<Config/Events id>" (enabled ones)
--
-- Versioned denominator (M9.8): each chapter has `version` and `size` (its
-- entry count at that version). When content changes a chapter's count,
-- bump both (tests/Grimoire046 fails until you do). Milestone rewards are
-- granted once ever per chapter + milestone (receipt
-- "grimoire:<chapter>:<pct>:v<version>" plus the permanent unlock
-- "Grimoire_<chapter>_<pct>"), so a bigger denominator later never revokes
-- or re-grants anything.

local Config = script.Parent
local Items = require(Config.Items)
local Guards = require(Config.Guards)
local Regions = require(Config.Regions)
local Secrets = require(Config.Secrets)
local Quests = require(Config.Quests)
local Achievements = require(Config.Achievements)
local Spells = require(Config.Spells)
local Events = require(Config.Events)
local Bestiary047 = require(Config.Bestiary047)
local Wildlife047 = require(Config.Wildlife047)
local Exploration047 = require(Config.Exploration047)
local Research047 = require(Config.Research047)
local Quests047 = require(Config.Quests047)

export type ChapterId =
	"Arcana"
	| "Artifacts"
	| "Bestiary"
	| "Armory"
	| "Atlas"
	| "Chronicles"
	| "Feats"
	| "SpellMastery"
	| "EventRecords"

export type Chapter = {
	id: ChapterId,
	displayName: string,
	blurb: string,
	version: number,
	size: number, -- entry count at `version`
	cosmetic: string, -- Config/Cosmetics id granted at 75 %
	title: string, -- Config/Cosmetics Title id granted at 100 %
	entries: { string }, -- derived below, sorted
}

export type Milestone = {
	pct: number,
	gold: boolean?, -- GoldPerTier x the player's tier (tier-normalized)
	emblem: boolean?, -- unlock "Emblem_Grimoire<chapter>"
	cosmetic: boolean?, -- the chapter's cosmetic
	title: boolean?, -- the chapter's title
	trophy: boolean?, -- unlock "Trophy_Grimoire<chapter>" (trophy wall plaque)
}

local ITEM_KINDS: { [string]: ChapterId } = {
	Spell = "Arcana",
	Consumable = "Arcana",
	Material = "Arcana",
	Valuable = "Artifacts",
	Unlock = "Artifacts",
	Key = "Artifacts",
	Tool = "Artifacts",
	Wand = "Armory",
	Armor = "Armory",
	Trinket = "Armory",
	Bag = "Armory",
	Broom = "Armory", -- 0.47 E special loot (FA-0.47-05): broom items
}
-- Valuable themes that are not collectibles: fish (no Angler's Journal) and
-- quest props (removed when their quest completes).
local EXCLUDED_THEMES: { [string]: boolean } = { Fish = true, Quest = true }

local chapters: { Chapter } = {
	{
		id = "Arcana",
		displayName = "Arcana",
		blurb = "Spell tomes, scrolls, draughts and reagents.",
		-- 0.47A: +66 new spell tomes; v3: +6 noncombat utility tomes (GDE-G02);
		-- v4: + Bonding Lacquer (0.47 C seams: a vendor offer sells it)
		-- v5: + 38 materials / consumables of the 17 explored district pools (0.47 D03)
		-- v6: + 32 boss signature materials and 5 caravan stock items (0.47 E seams OB-E-12)
		-- v7: + 57 materials / consumables of the other 23 district pools (0.47 E OB-D-01; 3 were already v6 entries)
		-- v8: + 21 field kit consumables: 7 Warmth Elixirs, 7 Clarity Teas, 7 chalks (0.47 E closure OB-E-15 / OB-D-02)
		-- v9: + 16 boss Witness Seals, the boss challenge reward (0.47 E closure FA-0.47-06, OB-E-17)
		-- v10: + 28 named materials with a live pool / caravan / vendor source (0.47 F items)
		-- v12 (0.47 F professions): + the gathered materials and the crafted items whose
		-- inputs are live now (Config/Gathering047, Config/Recipes047F)
		-- v13 (0.47 G commissions, OB-F-50): + the Horizon Lock Resonator Chip (its
		-- commission source is bound: quest GDE.Quest.A.D08.4)
		version = 13, -- v11 0.47 F recipes: + 24 crafted consumables whose bible recipe is live
		size = 462,
		cosmetic = "GrimoireArcanaTrail",
		title = "TitleGrimoireArcana",
		entries = {},
	},
	{
		id = "Artifacts",
		displayName = "Artifacts",
		blurb = "Valuables, relics, keys, tools, lore pages and blueprints.",
		-- v2: + Hollow Heart (0.46 GC.D.13); v3: + 6 housing furniture blueprints/unlocks (0.46 WP11);
		-- v4: + 5 droppable wand-skin / effect cosmetics (0.46 M12.9)
		-- v5: + 14 valuables of the 17 explored district pools (0.47 D03 sockets)
		-- v6: + 48 boss signature valuables (Diorama / Witness Trophy / Emblem; 0.47 E seams OB-E-12)
		-- v7: + 16 valuables of the other 23 district pools (0.47 E OB-D-01 sockets)
		-- v8: + 2 site tools: Cargo Inspection Lens, Anchor Alignment Plumb (0.47 E closure OB-D-02)
		-- v9: + 164 special collectibles (16 Perfect Echoes, 40 Fracturing Relics, 8 named
		-- relics, 100 secret rewards) and 7 appraisal lenses (0.47 E special loot, FA-0.47-05)
		-- v10: + 7 puzzle-cache relics, now live at their authored sockets (0.47 E closure OB-E-24)
		-- v11: + 128 curated furniture pieces of the district pools (0.47 F housing, Unlock items)
		-- v12: + 30 crafted lenses and recipe furniture whose bible recipe is live (0.47 F recipes)
		-- v13 (0.47 F professions): + crafted tools / furniture now live, the 2 cache pieces
		version = 14, -- 0.47 H OB-G-24: + 5 regional relics, now live at their authored sources
		size = 683,
		cosmetic = "GrimoireArtifactsHat",
		title = "TitleGrimoireArtifacts",
		entries = {},
	},
	{
		id = "Bestiary",
		displayName = "Bestiary",
		blurb = "Every creature and guard you have faced.",
		-- v2: + the 32 bible enemies (Guards GDE.Enemy.*) and the 32 catalog
		-- enemies' journal entries (Enemy:H.E1 ...) (0.47 E01, Config/Bestiary047)
		-- v3: + the 16 bosses (OB-E-06) and the 14 wildlife at built habitat sites
		-- (OB-E-05; the other 18 join with their sites, OB-E-13) (0.47 E seams)
		-- v4: + the 18 wildlife whose habitat sites the E sites pass built
		-- (OB-E-13; all 32 placed)
		version = 4,
		size = 135,
		cosmetic = "GrimoireBestiaryDye",
		title = "TitleGrimoireBestiary",
		entries = {},
	},
	{
		id = "Armory",
		displayName = "Armory",
		blurb = "Wands, armor, trinkets, bags and brooms.",
		-- v2: + the 17 cursed wands / armors / trinkets (0.47 C seams: CursedGear loot pool)
		-- v3: + 101 wands / armors / trinkets of the 17 explored district pools (0.47 D03 sockets)
		-- v4: + 32 boss signature Focus wands / Wardcoats (0.47 E seams OB-E-12)
		-- v5: + 131 wands / armors / trinkets of the other 23 district pools (0.47 E OB-D-01 sockets)
		-- v6: + 19 broom items (0.47 E special loot, FA-0.47-05)
		-- v7: + 25 crafted wands / armors / trinkets / brooms whose bible recipe (or masterwork
		-- project) is live (0.47 F recipes, Config/Recipes047F)
		version = 8, -- 0.47 F professions: + crafted gear whose recipe inputs are live now
		size = 392,
		cosmetic = "GrimoireArmoryAura",
		title = "TitleGrimoireArmory",
		entries = {},
	},
	{
		id = "Atlas",
		displayName = "Atlas",
		blurb = "Regions you have explored and secrets you have solved.",
		-- v2: + the 44 exploration secrets (0.47 D03, Config/Exploration047)
		-- v3: + the 56 secrets of the other 23 districts (0.47 E OB-D-01)
		version = 3,
		size = 106,
		cosmetic = "GrimoireAtlasTrail",
		title = "TitleGrimoireAtlas",
		entries = {},
	},
	{
		id = "Chronicles",
		displayName = "Chronicles",
		blurb = "The stories you took part in.",
		-- v2: + the 12 Path oath quests and the 13 research lore entries named by
		-- the 0.47 research grimoire_entry projects (0.47 F research, Config/Research047)
		version = 2,
		size = 37,
		cosmetic = "GrimoireChroniclesDye",
		title = "TitleGrimoireChronicles",
		entries = {},
	},
	{
		id = "Feats",
		displayName = "Feats",
		blurb = "Deeds worth remembering.",
		version = 1,
		size = 23,
		cosmetic = "GrimoireFeatsAura",
		title = "TitleGrimoireFeats",
		entries = {},
	},
	{
		id = "SpellMastery",
		displayName = "Spell Mastery",
		blurb = "Spells you have cast in the field and trained to Apprentice mastery.",
		version = 3, -- 0.47A: +66 new spells; v3: +6 noncombat utility spells (GDE-G02)
		size = 132,
		cosmetic = "GrimoireSpellMasteryHat",
		title = "TitleGrimoireSpellMastery",
		entries = {},
	},
	{
		id = "EventRecords",
		displayName = "Event Records",
		blurb = "World events you witnessed and helped with.",
		version = 1,
		size = 3,
		cosmetic = "GrimoireEventRecordsTrail",
		title = "TitleGrimoireEventRecords",
		entries = {},
	},
}

local byId: { [string]: Chapter } = {}
for _, chapter in chapters do
	byId[chapter.id] = chapter
end

local function add(chapterId: string, key: string)
	table.insert(byId[chapterId].entries, key)
end

for id, item in Items do
	local chapterId = ITEM_KINDS[item.kind]
	-- 0.47 C01: catalogue items with no live source yet are not entries
	if chapterId and not (item.theme and EXCLUDED_THEMES[item.theme]) and not item.sourcePending then
		add(chapterId, id)
	end
end
for typeName in Guards do
	add("Bestiary", `Enemy:{typeName}`)
end
-- 0.47 E01: journal entries with a live source that are not a Guards type
for _, entry in Bestiary047.List do
	if entry.live and not Guards[entry.subject] then
		add("Bestiary", entry.key)
	end
end
-- 0.47 E seams (OB-E-05): wildlife placed at a built habitat site (observation)
for _, creature in Wildlife047.List do
	if Exploration047.SiteById[creature.habitat] then
		add("Bestiary", `Enemy:{creature.id}`)
	end
end
for _, region in Regions.List do
	add("Atlas", `Place:{region.id}`)
end
for _, secret in Secrets.List do
	add("Atlas", `Place:{secret.id}`)
end
for _, quest in Quests.List do
	if not quest.retiredBy then
		add("Chronicles", `Quest:{quest.id}`)
	end
end
-- 0.47 F research: each grimoire_entry project names a Chronicles entry: a
-- Path oath quest (Quests047) or a research lore entry (Research047.Lore)
for _, row in Research047.List do
	local target = row.unlock.target
	if row.unlock.kind == "grimoire_entry" then
		if Research047.LoreById[target] then
			add("Chronicles", `Lore:{target}`)
		else
			assert(Quests047.ById[target], `Research {row.id} names unknown Grimoire entry {target}`)
			add("Chronicles", `Quest:{target}`)
		end
	end
end
for _, achievement in Achievements.List do
	add("Feats", `Feat:{achievement.id}`)
end
for spellId, spell in Spells do
	if spell.source ~= "Issued" then
		add("SpellMastery", `Spell:{spellId}`)
	end
end
for _, event in Events.List do
	if event.enabled then
		add("EventRecords", `Event:{event.id}`)
	end
end

-- entry key -> its chapter id
local chapterOf: { [string]: ChapterId } = {}
for _, chapter in chapters do
	table.sort(chapter.entries)
	for _, key in chapter.entries do
		assert(chapterOf[key] == nil, `Grimoire entry {key} is in two chapters`)
		chapterOf[key] = chapter.id
	end
	table.freeze(chapter.entries)
	table.freeze(chapter)
end

-- Where each enemy lives (FD42.44 / WS.49 habitat). Building guards also show
-- the building they guard (Config/MapBuildings); these lines add the rest.
local habitats: { [string]: string } = {
	Warden = "Guards the Library.",
	RestlessBones = "Rises in the Crypt.",
	VaultKeeper = "Stands watch in the Moneylender's Strongroom.",
	Bandit = "Camps in the western bandit camp.",
	BanditArcher = "Covers the bandit camp from its edges.",
	BanditBrute = "Holds the middle of the bandit camp.",
	BanditChief = "Leads the bandit camp from the back.",
	GuardHound = "Patrols the watch post with its captain.",
	ManorGuard = "Guards the Lord's Manor.",
	PatrolCaptain = "Commands the watch post.",
	SwampWitch = "Lives in the Witch's Hut in the swamp.",
	Toad = "Summoned by the Swamp Witch.",
	MineGolem = "Wakes in the depths of the Old Mine.",
	GiantRat = "Swarms the tunnels under the village.",
	MoonRat = "Night only: replaces giant rats underground.",
	Nightstalker = "Night only: hunts where guard hounds patrol by day.",
	NightBandit = "Night only: raids from the bandit camp.",
	ConstableT1 = "Answers alarms in Hollowmere (NPC Watch).",
	ConstableT2 = "Answers alarms in Silverport (NPC Watch).",
	ConstableT3 = "Answers alarms in Moonspire (NPC Watch).",
	ConstableT4 = "Answers alarms in the Astral Dominion (NPC Watch).",
	Mimic = "Hides as an ordinary container anywhere.",
	GoldenGoblin = "Appears at random and flees with its treasure.",
}
-- 0.47 E01: the bible enemies' habitats come from their journal entries
for _, entry in Bestiary047.List do
	if Guards[entry.subject] then
		habitats[entry.subject] = entry.habitat
	end
end

return table.freeze({
	Version = 1,
	Chapters = table.freeze(chapters),
	ById = table.freeze(byId),
	ChapterOf = table.freeze(chapterOf),
	Milestones = table.freeze({
		table.freeze({ pct = 25, gold = true }),
		table.freeze({ pct = 50, emblem = true }),
		table.freeze({ pct = 75, cosmetic = true }),
		table.freeze({ pct = 100, title = true, trophy = true }),
	} :: { Milestone }),
	-- M9.8 "250 gold tier-normalized": 250 x the highest region tier the
	-- player's level admits (Config/Regions minLevel), so the reward keeps
	-- its weight later in the game. [DEFAULT] (0.46 autonomous design)
	GoldPerTier = 250,
	-- Spell Mastery: a spell is catalogued at this mastery rank
	-- (Config/Progression03.MasteryRanks; 2 = Apprentice). [DEFAULT]
	SpellCatalogueRank = 2,
	-- Feats: discovered once the counted stat has started (>= 1).
	Habitats = table.freeze(habitats),
	ItemKinds = table.freeze(ITEM_KINDS),
	ExcludedThemes = table.freeze(EXCLUDED_THEMES),
})
