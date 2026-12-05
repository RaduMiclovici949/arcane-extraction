--!strict
-- 0.48 WP02 Adventure Guide activity registry (docs/audits/0.48/CONTRACTS.md
-- C-GUIDE, Bible §11 / §30). Data only: Shared/Util/GuideRules decides, the
-- server's AdventureGuideService fills the facts from the real owners
-- (server Util/GuideSources). Other lanes add rows here (or register rows +
-- facts at runtime with AdventureGuideService:RegisterSource); they never fork
-- the guide.
--
-- A row is one activity family bound to a REAL runtime source:
--   key          stable id (also the Strings key part: Guide.Act.<key>.Title)
--   category     one of Categories (alternatives come from distinct categories)
--   tags         interest tags (Interests): what kind of play it is
--   source       the owner / config it is bound to (documentation + audit)
--   scope        Bible scope id; an excluded scope never reaches scoring
--   flags        every Config/Features flag that must be on (ReleaseGates.live)
--   places       hub kinds where it may be suggested (PlaceInfo.kind())
--   when         eligibility: every condition must pass on the server's facts
--   preview      ineligible but these pass: listed under "Not yet" with the
--                owner's actual reason (public activities only)
--   at           known public destination(s), first matching place wins; a
--                Station id must be in GuideStations, a Menu id in GuideMenus
--   duration     Short / Medium / Long band, nil when not predictable
--   risk         Safe (no combat) / Guarded (PvE) / Contested (PvP possible)
--   reward       reward category (never a promise), nil when none
--   requires     Strings keys of the requirements shown on the card
--   squad        Solo / Either: Either rows are checked for every squad member
--   progress     fact holding the goal progress shown on the card (optional)
--   action       next action enum (Guide.Action.<action>)
--   intro / recovery / objective / chain / milestone: decision order and score
--                inputs (§30); objective / chain / milestone name a fact
--   base         [DEFAULT] (0.48 autonomous design) small tie-shaping weight so
--                the ordinary Hollowmere adventure is the normal first
--                suggestion (§11); configurable, not a balance lock
--   args         Strings placeholder -> fact name

export type Value = string | number | boolean
export type Condition = {
	fact: string,
	is: Value?,
	isNot: Value?,
	min: number?,
	max: number?,
	truthy: boolean?, -- true: non-nil, not false / 0 / ""
	reason: string?, -- GuideRules reason enum when this fails (default "Unavailable")
	reasonFact: string?, -- fact holding the owner's reason enum
	detailFact: string?, -- fact holding the owner's own reason text (shown as-is)
	squad: boolean?, -- also checked on every squad member's facts
}
export type Stop = { place: string, kind: "Station" | "Menu" | "Here", id: string }
export type Activity = {
	key: string,
	category: string,
	tags: { string },
	source: string,
	scope: string?,
	flags: { string }?,
	places: { string },
	when: { Condition },
	preview: { Condition }?,
	at: { Stop },
	duration: ("Short" | "Medium" | "Long")?,
	risk: "Safe" | "Guarded" | "Contested",
	reward: string?,
	requires: { string },
	squad: "Solo" | "Either",
	progress: string?,
	action: string,
	intro: boolean?,
	recovery: boolean?,
	objective: string?,
	chain: string?,
	milestone: string?,
	base: number,
	args: { [string]: string }?,
}

local HUBS = { "Tavern", "Neighborhood" }
local TAVERN = { "Tavern" }

-- Hollowmere-style expedition row for one map (QueueService admission).
local function expedition(key: string, mapId: string, base: number, duration: "Medium" | "Long"): Activity
	return {
		key = key,
		category = "Expedition",
		tags = { "Combat", "Exploration" },
		source = `Config/Maps {mapId} + QueueService:Admission`,
		places = HUBS,
		when = {
			{
				fact = `admit.{mapId}`,
				is = "",
				reasonFact = `admitWhy.{mapId}`,
				detailFact = `admit.{mapId}`,
				squad = true,
			},
		},
		preview = {
			{ fact = `admitWhy.{mapId}`, isNot = "Closed" } :: Condition,
			{ fact = `admitWhy.{mapId}`, truthy = true } :: Condition,
		},
		at = {
			{ place = "Tavern", kind = "Station", id = "MapBoard" },
			{ place = "Neighborhood", kind = "Station", id = "TeleportCircle" },
		},
		duration = duration,
		risk = "Contested",
		reward = "Loot",
		requires = { "Guide.Req.Admission" },
		squad = "Either",
		action = "Queue",
		chain = "lossStreak",
		base = base,
	}
end

local list: { Activity } = {
	{
		key = "Intro.Continue",
		category = "Intro",
		tags = {},
		source = "TutorialService (Onboarding.Tutorial)",
		places = { "Tavern", "Neighborhood", "Map" },
		when = { { fact = "tutorialActive", truthy = true } },
		at = { { place = "Any", kind = "Here", id = "Tutorial" } },
		duration = "Short",
		risk = "Safe",
		requires = {},
		squad = "Solo",
		action = "Continue",
		intro = true,
		base = 0,
	},
	{
		key = "School.Starter",
		category = "School",
		tags = { "Combat", "Collection" },
		source = "SpellbookService (Spellbook.Starter) + Config/SchoolStudy",
		flags = { "SpellLearning047" },
		places = HUBS,
		when = { { fact = "starterDue", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "SchoolArchive" } },
		duration = "Short",
		risk = "Safe",
		reward = "Spell",
		requires = { "Guide.Req.Free" },
		squad = "Solo",
		action = "Choose",
		milestone = "starterDue",
		base = 30,
	},
	{
		key = "Recovery.StarterKit",
		category = "Recovery",
		tags = { "Combat" },
		source = "InventoryService (Config/Player.FreeClaims.StarterKit)",
		places = HUBS,
		when = { { fact = "starterKitDue", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "Quartermaster" } },
		duration = "Short",
		risk = "Safe",
		reward = "Gear",
		requires = { "Guide.Req.Free" },
		squad = "Solo",
		action = "Claim",
		recovery = true,
		base = 20,
	},
	{
		key = "Recovery.Inbox",
		category = "Recovery",
		tags = {},
		source = "InventoryService (Recovery.Inbox)",
		places = HUBS,
		when = { { fact = "recoveryInbox", min = 1 } },
		at = {
			{ place = "Tavern", kind = "Station", id = "Stash" },
			{ place = "Neighborhood", kind = "Station", id = "Stash" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Items",
		requires = {},
		squad = "Solo",
		action = "Collect",
		recovery = true,
		progress = "recoveryInbox",
		base = 15,
	},
	expedition("Expedition.Hollowmere", "Map1", 10, "Medium"),
	expedition("Expedition.Silverport", "Silverport", 11, "Medium"),
	expedition("Expedition.Moonspire", "Moonspire", 12, "Long"),
	expedition("Expedition.Astral", "AstralDominion", 13, "Long"),
	{
		key = "Quest.Continue",
		category = "Quest",
		tags = { "Exploration", "Combat" },
		source = "QuestService (Quests.Active)",
		places = HUBS,
		when = { { fact = "questActive", min = 1 } },
		at = { { place = "Any", kind = "Menu", id = "Quests" } },
		duration = "Medium",
		risk = "Guarded",
		reward = "Gold",
		requires = {},
		squad = "Solo",
		action = "Continue",
		objective = "questActive",
		chain = "questActive",
		progress = "questActive",
		base = 12,
		args = { title = "questTitle" },
	},
	{
		key = "Quest.Board",
		category = "Quest",
		tags = { "Exploration", "Combat" },
		source = "QuestService (Config/Quests board offers)",
		places = TAVERN,
		when = { { fact = "questAvailable", min = 1 }, { fact = "questSlots", min = 1, reason = "Full" } },
		at = { { place = "Tavern", kind = "Station", id = "Quests" } },
		duration = "Short",
		risk = "Safe",
		reward = "Gold",
		requires = {},
		squad = "Solo",
		action = "Talk",
		base = 8,
	},
	{
		key = "Quest047.Continue",
		category = "Quest",
		tags = { "Exploration", "Social" },
		source = "QuestService (Quests.Authored, Config/Quests047)",
		flags = { "Quests047" },
		places = HUBS,
		when = { { fact = "quest047Active", min = 1 } },
		at = { { place = "Any", kind = "Menu", id = "Quests" } },
		duration = "Medium",
		risk = "Guarded",
		reward = "Progress",
		requires = {},
		squad = "Solo",
		action = "Continue",
		objective = "quest047Active",
		chain = "quest047Active",
		progress = "quest047Active",
		base = 12,
	},
	{
		key = "Contract.Continue",
		category = "Contract",
		tags = { "Combat" },
		source = "ContractService (Contracts.Active)",
		flags = { "Contracts" },
		places = HUBS,
		when = { { fact = "contractsActive", min = 1 } },
		at = { { place = "Any", kind = "Menu", id = "Contracts" } },
		duration = "Medium",
		risk = "Contested",
		reward = "Gold",
		requires = {},
		squad = "Solo",
		action = "Continue",
		objective = "contractsActive",
		chain = "contractsActive",
		progress = "contractsActive",
		base = 9,
	},
	{
		key = "Contract.Board",
		category = "Contract",
		tags = { "Combat" },
		source = "ContractService (Config/Contracts boards)",
		flags = { "Contracts" },
		places = HUBS,
		when = { { fact = "contractSlots", min = 1, reason = "Full" } },
		at = { { place = "Any", kind = "Menu", id = "Contracts" } },
		duration = "Short",
		risk = "Safe",
		reward = "Gold",
		requires = {},
		squad = "Solo",
		action = "Choose",
		base = 5,
	},
	{
		key = "School.Collect",
		category = "School",
		tags = { "Collection" },
		source = "SchoolStudyService (Study.Active)",
		flags = { "SpellLearning047" },
		places = HUBS,
		when = { { fact = "studyCollect", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "SchoolArchive" } },
		duration = "Short",
		risk = "Safe",
		reward = "Spell",
		requires = {},
		squad = "Solo",
		action = "Collect",
		objective = "studyCollect",
		chain = "studyCollect",
		base = 25,
	},
	{
		key = "School.Study",
		category = "School",
		tags = { "Collection", "Artisan" },
		source = "SchoolStudyService (Shared/Util/SchoolStudy.catalogue)",
		flags = { "SpellLearning047" },
		places = HUBS,
		when = {
			{ fact = "studyActive", isNot = true, reason = "Busy" },
			{ fact = "studyAvailable", min = 1 },
		},
		at = { { place = "Tavern", kind = "Station", id = "SchoolArchive" } },
		duration = "Short",
		risk = "Safe",
		reward = "Spell",
		requires = { "Guide.Req.StudyCost" },
		squad = "Solo",
		action = "Start",
		base = 7,
	},
	{
		key = "Tavern.CraftCollect",
		category = "Artisan",
		tags = { "Artisan" },
		source = "CraftingService (Crafting.Jobs.Tavern)",
		places = HUBS,
		when = { { fact = "craftReady.Tavern", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "Workbench" } },
		duration = "Short",
		risk = "Safe",
		reward = "Items",
		requires = {},
		squad = "Solo",
		action = "Collect",
		objective = "craftReady.Tavern",
		base = 18,
	},
	{
		key = "Home.CraftWorkshop",
		category = "Artisan",
		tags = { "Artisan", "Housing" },
		source = "CraftingService (Crafting.Jobs.Workshop, FA-0.47-11 home)",
		places = HUBS,
		when = { { fact = "craftReady.Workshop", truthy = true } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Workshop" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Items",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Collect",
		objective = "craftReady.Workshop",
		base = 18,
	},
	{
		key = "Home.CraftCauldron",
		category = "Artisan",
		tags = { "Artisan", "Housing" },
		source = "CraftingService (Crafting.Jobs.Cauldron, FA-0.47-11 home)",
		places = HUBS,
		when = { { fact = "craftReady.Cauldron", truthy = true } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Cauldron" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Items",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Collect",
		objective = "craftReady.Cauldron",
		base = 18,
	},
	{
		key = "Home.ResearchCollect",
		category = "Home",
		tags = { "Artisan", "Collection" },
		source = "ResearchService (Research.Active, home Arcane Library)",
		places = HUBS,
		when = { { fact = "researchReady", truthy = true } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Library" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Knowledge",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Collect",
		objective = "researchReady",
		base = 20,
	},
	{
		key = "Home.Research",
		category = "Home",
		tags = { "Artisan", "Housing" },
		source = "ResearchService (Config/Research, home Arcane Library)",
		places = HUBS,
		when = { { fact = "researchIdle", truthy = true } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Library" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Knowledge",
		requires = { "Guide.Req.House", "Guide.Req.ResearchCost" },
		squad = "Solo",
		action = "Start",
		base = 3,
	},
	{
		key = "Home.GardenHarvest",
		category = "Home",
		tags = { "Housing", "Artisan" },
		source = "ProfessionService:Garden + GardenService (home Greenhouse)",
		flags = { "Professions047" },
		places = HUBS,
		when = { { fact = "gardenReady", min = 1 } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Greenhouse" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Materials",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Collect",
		objective = "gardenReady",
		progress = "gardenReady",
		base = 18,
	},
	{
		key = "Home.GardenPlant",
		category = "Home",
		tags = { "Housing", "Artisan" },
		source = "ProfessionService:Garden + PropertyRooms.greenhouseSlots",
		flags = { "Professions047" },
		places = HUBS,
		when = { { fact = "gardenFree", min = 1 } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Greenhouse" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Short",
		risk = "Safe",
		reward = "Materials",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Start",
		base = 3,
	},
	{
		key = "Home.Visit",
		category = "Home",
		tags = { "Housing" },
		source = "HouseService (House.Tier)",
		places = TAVERN,
		when = { { fact = "houseOwned", truthy = true } },
		at = { { place = "Tavern", kind = "Station", id = "TravelNeighborhood" } },
		duration = "Medium",
		risk = "Safe",
		reward = "Comfort",
		requires = { "Guide.Req.House" },
		squad = "Either",
		action = "Go",
		base = 4,
	},
	{
		key = "Artisan.Gather",
		category = "Artisan",
		tags = { "Artisan", "Exploration" },
		source = "GatherService (Config/Gathering047 work sources in Hollowmere)",
		flags = { "Professions047", "Gathering047" },
		places = HUBS,
		when = {
			{ fact = "admit.Map1", is = "", reasonFact = "admitWhy.Map1", detailFact = "admit.Map1", squad = true },
		},
		at = {
			{ place = "Tavern", kind = "Station", id = "MapBoard" },
			{ place = "Neighborhood", kind = "Station", id = "TeleportCircle" },
		},
		duration = "Medium",
		risk = "Contested",
		reward = "Materials",
		requires = { "Guide.Req.Admission" },
		squad = "Either",
		action = "Queue",
		base = 4,
	},
	{
		key = "Trail.Hunt",
		category = "Exploration",
		tags = { "Exploration" },
		source = "TreasureMapService (server Config/TreasureTrails, Val_TreasureMap)",
		flags = { "TreasureTrails", "AuthoredWorld" },
		places = HUBS,
		when = {
			{ fact = "admit.Map1", is = "", reasonFact = "admitWhy.Map1", detailFact = "admit.Map1", squad = true },
		},
		at = {
			{ place = "Tavern", kind = "Station", id = "MapBoard" },
			{ place = "Neighborhood", kind = "Station", id = "TeleportCircle" },
		},
		duration = "Long",
		risk = "Contested",
		reward = "Loot",
		requires = { "Guide.Req.Admission", "Guide.Req.TreasureMap" },
		squad = "Either",
		action = "Queue",
		progress = "trailsDone",
		base = 5,
	},
	{
		key = "Watch.Patrol",
		category = "Watch",
		tags = { "Combat", "Social" },
		source = "QueueService police admission (LawRules) + HubBountyService:Rows",
		places = TAVERN,
		when = { { fact = "watchAdmit", is = "", reasonFact = "watchWhy", detailFact = "watchAdmit" } },
		at = { { place = "Tavern", kind = "Station", id = "MapBoard" } },
		duration = "Medium",
		risk = "Contested",
		reward = "Gold",
		requires = { "Guide.Req.Watch" },
		squad = "Solo",
		action = "Queue",
		chain = "bountyRows",
		base = 4,
	},
	{
		key = "Community.Restore",
		category = "Community",
		tags = { "Social", "Housing", "Artisan" },
		source = "CommunityRestorationService (Config/Social047, home Workshop restorations)",
		flags = { "Social047" },
		places = HUBS,
		when = { { fact = "houseOwned", truthy = true, reason = "NoHouse" } },
		at = {
			{ place = "Neighborhood", kind = "Station", id = "Workshop" },
			{ place = "Tavern", kind = "Station", id = "TravelNeighborhood" },
		},
		duration = "Medium",
		risk = "Safe",
		reward = "Recognition",
		requires = { "Guide.Req.House" },
		squad = "Solo",
		action = "Start",
		base = 3,
	},
	{
		key = "Grimoire.Chapter",
		category = "Collection",
		tags = { "Collection" },
		source = "GrimoireService + Shared/Util/GrimoireRules.progress (live denominator, ED-0.48-01)",
		places = HUBS,
		when = { { fact = "grimoireNear", truthy = true } },
		at = { { place = "Any", kind = "Menu", id = "Grimoire" } },
		duration = "Medium",
		risk = "Guarded",
		reward = "Recognition",
		requires = {},
		squad = "Either",
		action = "Open",
		milestone = "grimoireNear",
		base = 2,
		args = { chapter = "grimoireChapter" },
	},
}

local byKey: { [string]: Activity } = {}
for _, row in list do
	assert(not byKey[row.key], `Config/Activities: duplicate key {row.key}`)
	byKey[row.key] = row
end

return table.freeze({
	List = list,
	ByKey = byKey,
	Categories = table.freeze({
		"Intro",
		"Recovery",
		"School",
		"Expedition",
		"Quest",
		"Contract",
		"Artisan",
		"Home",
		"Exploration",
		"Watch",
		"Community",
		"Collection",
	}),
	-- PX02-19: the progression identities the player can pick as interests.
	-- "Peaceful" is a preference: no unsolicited Contested / Guarded primary.
	Interests = table.freeze({ "Combat", "Collection", "Exploration", "Housing", "Artisan", "Social", "Peaceful" }),
	Sessions = table.freeze({ "", "Quick", "Long" }),
	Modes = table.freeze({ "Full", "Minimal", "Hidden" }),
	-- Non-activity statuses (§30 step 1), in priority order: fact "status.<id>".
	Statuses = table.freeze({ "Settlement" }),
	-- Known public places a card may point at. Never a secret, never an
	-- authored site anchor; "Show me the way" only beams to these.
	GuideStations = table.freeze({
		MapBoard = true,
		TeleportCircle = true,
		SchoolArchive = true,
		Quartermaster = true,
		Stash = true,
		Quests = true,
		Workbench = true,
		Workshop = true,
		Cauldron = true,
		Library = true,
		Greenhouse = true,
		TravelNeighborhood = true,
		TravelTavern = true,
		Shop = true,
		HomeShop = true,
		Bounties = true,
	}),
	GuideMenus = table.freeze({ Quests = true, Contracts = true, Grimoire = true, Tutorial = true }),
	-- 0.48 guidance pass: a Menu destination -> the book page it opens
	-- (Util/Nav.open(destination, section); Config/MenuGroups048). A menu id
	-- not listed (Tutorial) has no page: it is shown as text only.
	MenuNav = table.freeze({
		Quests = table.freeze({ destination = "Journal", section = "Quests" }),
		Contracts = table.freeze({ destination = "Journal", section = "Contracts" }),
		Grimoire = table.freeze({ destination = "World", section = "Grimoire" }),
	}),
	-- Bible executive filter: revoked / deferred scope never reaches scoring.
	ExcludedScopes = table.freeze({
		["GDE-C06"] = true, -- procedural micro-dungeons
		["GDE-M03"] = true, -- standalone Tavern minigames
		["GDE-N01"] = true, -- permanent companions / familiars
		["GDE-N02"] = true,
		["GDE-N05"] = true, -- sanctuary
	}),
	ExcludedCategories = table.freeze({ MicroDungeon = true, Minigame = true, Familiar = true, Sanctuary = true }),
	-- Scoring defaults (§30), [DEFAULT] (Bible initial values; tuning is 0.65).
	Score = table.freeze({
		Interest = 30,
		Milestone = 20,
		Duration = 15,
		Chain = 10,
		Friend = 10,
		Recent = -15,
	}),
	-- [DEFAULT] (0.48 autonomous design) windows and caps
	DismissSeconds = 24 * 3600, -- a dismissed suggestion counts as recent this long
	StopPointSeconds = 15 * 60, -- a safe extraction this recent is a natural stopping point
	LossStreakRecovery = 2, -- this many counted losses in a row = "repeated failure" (PX02-13)
	GrimoireNearPct = 10, -- a chapter within this many % of its next milestone is "near"
	MaxPins = 5,
	MaxAlternatives = 3,
	-- Ambition roadmaps (Shared/Util/GuideGoals): the ordinary activity that
	-- moves a goal forward. A region tier -> its expedition; a Grimoire
	-- chapter -> where its entries come from.
	TierExpedition = table.freeze({
		"Expedition.Hollowmere",
		"Expedition.Silverport",
		"Expedition.Moonspire",
		"Expedition.Astral",
	}),
	ChapterActivity = table.freeze({
		Arcana = "School.Study",
		Artifacts = "Expedition.Hollowmere",
		Bestiary = "Expedition.Hollowmere",
		Armory = "Expedition.Hollowmere",
		Atlas = "Expedition.Hollowmere",
		Chronicles = "Quest.Board",
		Feats = "Expedition.Hollowmere",
		SpellMastery = "Expedition.Hollowmere",
		EventRecords = "Expedition.Hollowmere",
	}),
	GoalKinds = table.freeze({ "Spell", "Item", "Room", "Collection", "Activity" }),
	-- Session preference -> the duration bands it favours (PX02-10)
	SessionBands = table.freeze({
		Quick = table.freeze({ Short = true }),
		Long = table.freeze({ Medium = true, Long = true }),
	}),
})
