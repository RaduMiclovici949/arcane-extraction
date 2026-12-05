--!strict
-- 0.48 WP03 discovery registry (Bible §12 progressive feature exposure, §13
-- overwhelm register; contract C-DISC). Data only: rules in
-- Shared/Util/DiscoveryRules, runtime in DiscoveryService (owner of
-- Experience.Discovery / DiscoveryMode), hints in DiscoveryController,
-- knowledge pages in Client/Util/KnowledgeView. Flag Discovery048.
--
-- A feature row:
--   id        stable id (saved in Experience.Discovery: never rename)
--   family    Bible §12 trigger family / 0.47 family it explains
--   trigger   the REAL owner fact or the public place that encounters it
--   server    owner hooks DiscoveryService listens to (documentation; the
--             wiring lives in the service, one hook = one fact)
--   stations  client presentation triggers: walking up to / opening these
--             public stations shows the first-use hint (Shared/Util/MapTags Station)
--   client    other client presentation triggers (a pre-commit window:
--             "MapBoard", "BulkSalvage", "CrimeWarning", "Restricted",
--             "AscensionPreview", "SellWindow", "MapOpen")
--   safety    a consequential first action: its hint explains BEFORE commitment
--             in every mode, even Off (Bible §12, PX02-42); it still gates nothing
--   advanced  Bible PX01-26: never pushed early. It hints only on its own
--             trigger, and the knowledge list keeps it under "More topics"
--             until encountered (always one tap away: PX02-43)
--   flag      release flag(s) of the feature itself: a gated feature never
--             hints or lists (removed / deferred scope never surfaces)
-- Text keys (Config/Strings048/Discovery): Discovery.Title.<id>,
-- Discovery.Hint.<id> (primary: one short imperative), Discovery.More.<id>
-- (advanced layer, on demand).
--
-- Excluded scope never surfaces (Bible §12 "Removed/deferred features:
-- never"; tests/Discovery048): GDE-C06 micro-dungeons, GDE-M03 Tavern games,
-- GDE-N01 / N02 familiars, GDE-N05 sanctuary, and GDE-J02 magical fishing
-- (retired by FA-0.47-09).

export type Feature = {
	id: string,
	family: string,
	trigger: string,
	server: { string }?,
	stations: { string }?,
	client: { string }?,
	safety: boolean?,
	advanced: boolean?,
	flag: { string }?, -- any of these on (nil = always live)
}

local features: { Feature } = {
	-- Bible §12 core triggers
	{
		id = "Combat.Cast",
		family = "Cast / mana / dodge",
		trigger = "first accepted cast",
		server = { "SpellService:OnCastAccepted" },
	},
	{
		id = "Combat.Telegraph",
		family = "Cast / mana / dodge; enemies (GDE-F)",
		trigger = "an enemy prepares an attack you can see",
		server = { "AIService:OnObserved" },
	},
	{
		id = "Loot.First",
		family = "First loot",
		trigger = "first item found in a search",
		server = { "LootService:OnFound", "RaidService:OnSettle (Extracted)" },
	},
	{
		id = "Gear.Upgrade",
		family = "First upgrade",
		trigger = "first equip comparison",
		server = { "InventoryService:OnEquipPreviewed", "InventoryService:OnEquippedChanged" },
	},
	{
		id = "Law.Crime",
		family = "First crime / access",
		trigger = "the first crime warning (before the crime happens)",
		server = { "StateService:OnTurnedRed" },
		client = { "CrimeWarning" },
		safety = true,
	},
	{
		id = "Law.Restricted",
		family = "First crime / access",
		trigger = "walking up to a restricted area",
		client = { "Restricted" },
		safety = true,
	},
	{
		id = "Merchant.Sell",
		family = "First merchant",
		trigger = "the first sale window (a Ghost who sells turns Red)",
		client = { "SellWindow" },
		safety = true,
	},
	{
		id = "Expedition.Risk",
		family = "Loss-bearing entry",
		trigger = "the Map Board, before joining an expedition",
		stations = { "MapBoard" },
		client = { "MapBoard" },
		safety = true,
	},
	{
		id = "Extraction.Waygate",
		family = "Extraction",
		trigger = "the first expedition start",
		server = { "RaidService:OnRunStarted", "RaidService:OnSettle (Extracted)" },
	},
	{
		id = "Item.Salvage",
		family = "Irreversible destroy",
		trigger = "the first salvage quote (before anything is destroyed)",
		client = { "BulkSalvage" },
		safety = true,
	},
	{
		id = "Item.Unidentified",
		family = "Unknown item",
		trigger = "first unidentified find",
		server = { "LootService:OnFound (u)", "AppraisalService:OnAppraised" },
		stations = { "Appraiser" },
		flag = { "Unidentified047" },
	},
	{
		id = "Item.Cursed",
		family = "Cursed item",
		trigger = "first cursed find",
		server = { "LootService:OnFound (cursed)", "CursedGearService:OnPurified" },
		flag = { "GearProgression" },
	},
	{
		id = "Item.Runestone",
		family = "Sockets",
		trigger = "first runestone found",
		server = { "LootService:OnFound (Runestone)", "RunestoneService:OnSocketed" },
		flag = { "GearProgression" },
	},
	{
		id = "Item.Provenance",
		family = "Provenance / rare finds",
		trigger = "first Mythical or Divine find",
		server = { "LootService:OnFound (rarity)" },
	},
	{
		id = "Property.Room",
		family = "First room / property",
		trigger = "the house office or the builder",
		stations = { "HouseOffice", "Builder" },
	},
	{
		id = "Identity.Path",
		family = "Path / Lineage",
		trigger = "the identity panel (lineage revealed, Path choice)",
		server = { "IdentityService:OnChanged" },
		flag = { "Identities" },
	},
	{
		id = "Craft.Recipe",
		family = "Material / recipe",
		trigger = "the first crafting station",
		server = { "RaidService:CountStat (Crafts)" },
		stations = { "Workbench", "Workshop", "Cauldron", "Enchanting" },
	},
	{
		id = "Event.Nearby",
		family = "First nearby event",
		trigger = "a world event running during your expedition",
		server = { "Workspace ActiveEvent during a run" },
		flag = { "LivingWorld", "WorldEvents047" },
	},
	{
		id = "Boss.Nearby",
		family = "First nearby boss",
		trigger = "a boss in sight",
		server = { "AIService:OnObserved (boss)", "RaidService:CountStat (Bosses)" },
		flag = { "Bosses047", "Encounters" },
	},
	{
		id = "Collection.Log",
		family = "Collectible (active only)",
		trigger = "the first Grimoire entry",
		server = { "ProgressionService:OnGrimoireChanged" },
		advanced = true,
	},
	{
		id = "Research.Project",
		family = "Research project",
		trigger = "the Arcane Library",
		stations = { "Library", "LoreBook" },
	},
	{
		id = "Ascension.Reset",
		family = "Ascension",
		trigger = "the Ascension preview (before any commitment)",
		client = { "AscensionPreview" },
		safety = true,
		advanced = true,
		flag = { "Ascension" },
	},
	-- Bible §12 executive additions and the active 0.47 families
	{
		id = "School.Starter",
		family = "Seven school starter options",
		trigger = "the School Archive",
		server = { "SpellbookService:OnSchoolChosen" },
		stations = { "SchoolArchive" },
		flag = { "SpellLearning047" },
	},
	{
		id = "Knowledge.Tome",
		family = "Physical tomes vs knowledge",
		trigger = "first spell tome found",
		server = { "LootService:OnFound (tome)" },
	},
	{
		id = "Utility.Magic",
		family = "Noncombat utility spells (GDE-G02)",
		trigger = "first fixture used with a utility spell",
		server = { "FixtureService:OnUsed" },
		flag = { "Spells047" },
	},
	{
		id = "Mastery.Choice",
		family = "Mastery choices",
		trigger = "an eligible verified trial",
		advanced = true,
		flag = { "SpellMastery047" },
	},
	{
		id = "Profession.Start",
		family = "Professions / gathering / gardening / restoration",
		trigger = "a profession station you chose to use",
		stations = { "Greenhouse" },
		flag = { "Professions047" },
	},
	{
		id = "Hazard.Natural",
		family = "Natural hazard contracts",
		trigger = "a natural hazard warning in your district",
		flag = { "NaturalHazards047" },
	},
	{
		id = "Site.Explore",
		family = "Ordinary retained sites / secrets",
		trigger = "the first survey point you reach",
		server = { "ExplorationService:OnSurveyPoint" },
		flag = { "Exploration047" },
	},
	{
		id = "Quest.Tracker",
		family = "Quests (0.46 board, catalogue, 0.47 district)",
		trigger = "the first quest you accept",
		server = { "QuestService:OnChanged" },
		stations = { "Quests" },
	},
	{
		id = "Map.Directory",
		family = "Map layers / service directory",
		trigger = "the first time you open the map",
		client = { "MapOpen" },
	},
	{
		id = "Identity.DualLineage",
		family = "Dual lineage",
		trigger = "a second lineage becomes possible",
		advanced = true,
		flag = { "DualLineage047" },
	},
	{
		id = "Sigil.Insurance",
		family = "Restoration sigils (insurance)",
		trigger = "the sigil station",
		stations = { "SigilShrine", "Sigils" },
		flag = { "RestorationSigils" },
	},
	{
		id = "Contract.Board",
		family = "Contracts",
		trigger = "the contract board",
		stations = { "Contracts" },
		flag = { "Contracts" },
	},
	{
		id = "Faction.Standing",
		family = "Regional / faction reputation",
		trigger = "the first standing change",
		advanced = true,
		flag = { "Factions047" },
	},
	{
		id = "Kit.Field",
		family = "Specialized exploration kits",
		trigger = "the first field kit",
		flag = { "FieldKit047" },
	},
	{
		id = "Squad.Together",
		family = "Voluntary social play",
		trigger = "the squad window",
		stations = { "Squad" },
	},
	{
		id = "Broom.Flight",
		family = "Brooms",
		trigger = "the broom shed",
		stations = { "BroomShed" },
	},
}

-- Plain-language terms (PX02-78): Discovery.Term.<id> + Discovery.TermText.<id>.
local terms = {
	"Ghost",
	"Red",
	"Watch",
	"Waygate",
	"Carried",
	"Stash",
	"GearScore",
	"Bound",
	"Sigil",
	"Catalogued",
	"Discovered",
	"Tier",
	"Rarity",
	"Condition",
	"Appraisal",
	"Admission",
}

-- Bible Registers/Great_depth_exposure.csv (132 rows) -> the feature that
-- exposes it. false = excluded, never surfaces (4 inactive rows + J02, fishing
-- retired by FA-0.47-09). "audit" = a delivery / validation requirement, not a
-- player-facing feature (covered by the overwhelm register in DISCOVERY.md).
local gde: { [string]: string | false } = {
	["GDE-A01"] = "Loot.First",
	["GDE-A02"] = "Gear.Upgrade",
	["GDE-A03"] = "Gear.Upgrade",
	["GDE-A04"] = "Gear.Upgrade",
	["GDE-A05"] = "Gear.Upgrade",
	["GDE-A06"] = "Loot.First",
	["GDE-A07"] = "Item.Unidentified",
	["GDE-A08"] = "Item.Cursed",
	["GDE-A09"] = "Item.Runestone",
	["GDE-A10"] = "Item.Provenance",
	["GDE-A11"] = "Loot.First",
	["GDE-A12"] = "Loot.First",
	["GDE-B01"] = "Item.Provenance",
	["GDE-B02"] = "Item.Provenance",
	["GDE-B03"] = "Item.Provenance",
	["GDE-B04"] = "Collection.Log",
	["GDE-B05"] = "Collection.Log",
	["GDE-B06"] = "Collection.Log",
	["GDE-B07"] = "Property.Room",
	["GDE-B08"] = "Collection.Log",
	["GDE-B09"] = "Item.Provenance",
	["GDE-B10"] = "Item.Provenance",
	["GDE-C01"] = "Site.Explore",
	["GDE-C02"] = "Site.Explore",
	["GDE-C03"] = "Site.Explore",
	["GDE-C04"] = "Site.Explore",
	["GDE-C05"] = "Site.Explore",
	["GDE-C07"] = "Site.Explore",
	["GDE-C08"] = "Site.Explore",
	["GDE-C09"] = "Site.Explore",
	["GDE-C10"] = "Hazard.Natural",
	["GDE-D01"] = "Event.Nearby",
	["GDE-D02"] = "Hazard.Natural",
	["GDE-D03"] = "Event.Nearby",
	["GDE-D04"] = "Event.Nearby",
	["GDE-D05"] = "Merchant.Sell",
	["GDE-D06"] = "Merchant.Sell",
	["GDE-D07"] = "Combat.Telegraph",
	["GDE-D08"] = "Utility.Magic",
	["GDE-E01"] = "Expedition.Risk",
	["GDE-E02"] = "Expedition.Risk",
	["GDE-E03"] = "Extraction.Waygate",
	["GDE-E04"] = "Event.Nearby",
	["GDE-E05"] = "Quest.Tracker",
	["GDE-E06"] = "Quest.Tracker",
	["GDE-E07"] = "Kit.Field",
	["GDE-E08"] = "Expedition.Risk",
	["GDE-F01"] = "Combat.Telegraph",
	["GDE-F02"] = "Boss.Nearby",
	["GDE-F03"] = "Boss.Nearby",
	["GDE-F04"] = "Combat.Telegraph",
	["GDE-F05"] = "Combat.Telegraph",
	["GDE-F06"] = "Combat.Telegraph",
	["GDE-F07"] = "Boss.Nearby",
	["GDE-F08"] = "Boss.Nearby",
	["GDE-F09"] = "Collection.Log",
	["GDE-F10"] = "Boss.Nearby",
	["GDE-G01"] = "Mastery.Choice",
	["GDE-G02"] = "Utility.Magic",
	["GDE-G03"] = "Knowledge.Tome",
	["GDE-G04"] = "Utility.Magic",
	["GDE-G05"] = "Utility.Magic",
	["GDE-G06"] = "Identity.Path",
	["GDE-G07"] = "Identity.DualLineage",
	["GDE-G08"] = "Gear.Upgrade",
	["GDE-G09"] = "Research.Project",
	["GDE-G10"] = "Mastery.Choice",
	["GDE-H01"] = "Quest.Tracker",
	["GDE-H02"] = "Quest.Tracker",
	["GDE-H03"] = "Law.Crime",
	["GDE-H04"] = "Map.Directory",
	["GDE-H05"] = "Faction.Standing",
	["GDE-H06"] = "Faction.Standing",
	["GDE-H07"] = "Faction.Standing",
	["GDE-H08"] = "Quest.Tracker",
	["GDE-H09"] = "Quest.Tracker",
	["GDE-H10"] = "Quest.Tracker",
	["GDE-I01"] = "Quest.Tracker",
	["GDE-I02"] = "Quest.Tracker",
	["GDE-I03"] = "Quest.Tracker",
	["GDE-I04"] = "Quest.Tracker",
	["GDE-I05"] = "Site.Explore",
	["GDE-I06"] = "Quest.Tracker",
	["GDE-I07"] = "Quest.Tracker",
	["GDE-I08"] = "Site.Explore",
	["GDE-J01"] = "Profession.Start",
	["GDE-J02"] = false, -- magical fishing: retired (FA-0.47-09)
	["GDE-J03"] = "Profession.Start",
	["GDE-J04"] = "Craft.Recipe",
	["GDE-J05"] = "Item.Runestone",
	["GDE-J06"] = "Profession.Start",
	["GDE-J07"] = "Profession.Start",
	["GDE-J08"] = "Profession.Start",
	["GDE-J09"] = "Craft.Recipe",
	["GDE-J10"] = "Research.Project",
	["GDE-K01"] = "Property.Room",
	["GDE-K02"] = "Property.Room",
	["GDE-K03"] = "Property.Room",
	["GDE-K04"] = "Property.Room",
	["GDE-K05"] = "Property.Room",
	["GDE-K06"] = "Property.Room",
	["GDE-K07"] = "Property.Room",
	["GDE-L01"] = "Mastery.Choice",
	["GDE-L02"] = "Expedition.Risk",
	["GDE-L03"] = "Collection.Log",
	["GDE-L04"] = "Expedition.Risk",
	["GDE-L05"] = "Craft.Recipe",
	["GDE-L06"] = "Collection.Log",
	["GDE-L07"] = "Ascension.Reset",
	["GDE-L08"] = "Quest.Tracker",
	["GDE-M01"] = "Squad.Together",
	["GDE-M02"] = "Squad.Together",
	["GDE-M03"] = false, -- Tavern games: AUTHORIZED_NA
	["GDE-M04"] = "Squad.Together",
	["GDE-M05"] = "Event.Nearby",
	["GDE-N01"] = false, -- permanent familiars: AUTHORIZED_DEFERRED
	["GDE-N02"] = false, -- familiar journeys: AUTHORIZED_DEFERRED
	["GDE-N03"] = "Broom.Flight",
	["GDE-N04"] = "Site.Explore",
	["GDE-N05"] = false, -- creature sanctuary: AUTHORIZED_DEFERRED
	["GDE-O01"] = "audit",
	["GDE-O02"] = "audit",
	["GDE-O03"] = "audit",
	["GDE-O04"] = "audit",
	["GDE-O05"] = "audit",
	["GDE-O06"] = "audit",
	["GDE-X01"] = "Loot.First",
	["GDE-X02"] = "Boss.Nearby",
	["GDE-X03"] = "Item.Provenance",
	["GDE-X04"] = "Gear.Upgrade",
	["GDE-X05"] = "audit",
	["GDE-X06"] = "Collection.Log",
}

-- Scope that must never surface anywhere (Bible §12, C-GUIDE excluded scope).
local excluded = { "GDE-C06", "GDE-M03", "GDE-N01", "GDE-N02", "GDE-N05", "GDE-J02" }
-- Words that would name excluded scope in player text (tests scan the strings).
local excludedWords = { "familiar", "sanctuary", "micro%-dungeon", "minigame", "fishing" }

local byId: { [string]: Feature } = {}
local byStation: { [string]: string } = {}
local byClient: { [string]: string } = {}
for _, feature in features do
	assert(byId[feature.id] == nil, `Duplicate discovery feature {feature.id}`)
	byId[feature.id] = table.freeze(feature)
	for _, station in (feature.stations or {}) :: { string } do
		assert(byStation[station] == nil, `Station {station} explains two features`)
		byStation[station] = feature.id
	end
	for _, event in (feature.client or {}) :: { string } do
		assert(byClient[event] == nil, `Client trigger {event} explains two features`)
		byClient[event] = feature.id
	end
end

return table.freeze({
	Version = 1,
	List = table.freeze(features),
	ById = table.freeze(byId),
	ByStation = table.freeze(byStation),
	ByClient = table.freeze(byClient),
	Terms = table.freeze(terms),
	Gde = table.freeze(gde),
	Excluded = table.freeze(excluded),
	ExcludedWords = table.freeze(excludedWords),
	Modes = table.freeze({ "Full", "Brief", "Off" }),
	-- [DEFAULT] (0.48 autonomous design), tuned in 0.65:
	StruggleAfter = 3, -- failures of the same kind in one session before help is offered (PX02-06)
	HintCooldown = 8, -- seconds between two non-safety hints (one short imperative at a time, §13)
	RequestRate = 0.25, -- seconds between RequestDiscovery calls
	MaxStates = 200, -- saved states kept (unknown ids are pruned on load)
})
