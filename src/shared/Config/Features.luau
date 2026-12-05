--!strict
-- Feature flags (Update 0.3 WP1). Read them through Shared/Util/FeatureFlags,
-- never by indexing this table: an unknown flag name is an error there, so a
-- typo can't silently read as "off".
--
-- Rules (docs/UPDATE_0.3.md §Feature flags):
--   * New high-risk 0.3 systems ship OFF and are turned on only after their
--     gate (tests + Studio/published evidence) passes.
--   * With every new flag off, the game plays like 0.25 except for approved
--     removals (RetireFishing).
--   * Bump Version whenever a flag is added, removed or changes default.
--   * Studio only: a Workspace attribute "Feature_<Name>" (boolean)
--     overrides the default for a playtest.

export type Flag = {
	default: boolean,
	since: string, -- update that added it
	gate: string, -- what must pass before it may be on outside Studio
	description: string,
}

local flags: { [string]: Flag } = {
	-- Approved removal (FINAL_DECISIONS: no active fishing). Historical fish
	-- items, quest history and Fishing Pond buildings stay in saves; only the
	-- activity, its quest offer and new ponds go away. Off = 0.25 fishing.
	RetireFishing = {
		default = true,
		since = "0.3.0",
		gate = "founder decision (approved)",
		description = "No fishing spots, fishing quest offers or new Fishing Ponds.",
	},
	-- Regions after Hollowmere (Config/Regions). Off until the region has a
	-- place, content bindings and the WP3 travel tests.
	RegionSilverport = {
		default = false,
		since = "0.3.0",
		gate = "WP3 admission + published travel test + bound content",
		description = "Silverport (tier 2) can be queued.",
	},
	RegionMoonspire = {
		default = false,
		since = "0.3.0",
		gate = "WP3 admission + published travel test + bound content",
		description = "Moonspire (tier 3) can be queued.",
	},
	RegionAstralDominion = {
		default = false,
		since = "0.3.0",
		gate = "WP3 admission + published travel test + bound content",
		description = "The Astral Dominion (tier 4) can be queued.",
	},
	-- WP2: lineage + Path. On: new profiles roll their random Common lineage
	-- (saved before it's shown), choose a Path once for free, and identity
	-- bonuses apply to damage / healing / mana / health / speed. Off = 0.25.
	Identities = {
		default = false,
		since = "0.3.1",
		gate = "WP2 identity tests + Studio roll/choose run + combat calibration sign-off",
		description = "Lineages and Paths: starting roll, Path choice and their stat bonuses.",
	},
	-- WP3: Util/Admission decides who may join a map (region open, level,
	-- tier-compatible gear, 120 s reentry cooldown). Off = 0.25 gear-score bracket.
	Admission = {
		default = false,
		since = "0.3.2",
		gate = "WP3 admission tests + published travel test (B1)",
		description = "0.3 expedition admission rules in QueueService.",
	},
	-- WP3 A11: Restoration Sigils (arm before entry, consumed per settled run,
	-- restore eligible lost pre-entry items on death).
	RestorationSigils = {
		default = false,
		since = "0.3.2",
		gate = "WP3 sigil tests + multi-client death/extract race run (B2)",
		description = "Restoration Sigil insurance.",
	},
	-- WP4: world clock / weather / eclipse attributes and scheduled world
	-- events (only events with a runtime run: Fairy Migration).
	LivingWorld = {
		default = false,
		since = "0.3.3",
		gate = "WP4 scheduler/contribution tests + Studio event run + low-population check",
		description = "Living Hollowmere: clock, weather, eclipse window, world events.",
	},
	AuthoredWorld = {
		default = false,
		since = "0.4",
		gate = "isolated Studio runtime bindings and B1 published travel",
		description = "Build the authored district and neighborhood layouts.",
	},
	HollowmereAdditionalGates = {
		default = false,
		since = "0.4",
		gate = "verify the three new gate routes and completed extraction in the isolated test universe",
		description = "Town Hall Arch, Chapel Road, and Manor Postern.",
	},
	-- WP6: global market + direct trade (Util/Escrow). Stays OFF until the
	-- escrow runs on real profiles with crash/recovery tests (founder rule:
	-- no cross-profile trading without durable recovery proof).
	Market = {
		default = false,
		since = "0.3.5",
		gate = "escrow on real DataStore profiles + crash-at-every-step test in the published test universe + security review",
		description = "Player marketplace and direct trade.",
	},
	-- WP7 F05: contract board (3 daily, 5 weekly, max 5 active, free reroll).
	Contracts = {
		default = false,
		since = "0.3.6",
		gate = "WP7 contract tests + Studio accept/complete/claim run",
		description = "Daily and weekly contracts.",
	},
	-- WP7: Ascension run stamping (F01 proof). Resetting real profiles also
	-- needs the founder's approval of the irreversible reset policy.
	Ascension = {
		default = false,
		since = "0.3.6",
		gate = "founder approval of the reset policy + full dry run + interrupted-reset recovery test",
		description = "Ascension ranks (staged; rank I first).",
	},
	-- WP8: onboarding goals (NextGoal banner, skippable; grants nothing).
	Onboarding = {
		default = false,
		since = "0.3.7",
		gate = "WP8 tests + fresh PC and mobile Studio run + formative playtest",
		description = "First-session goals and tutorial skip.",
	},
	-- WP9: MOCK entitlement fulfilment (Studio hook only). Real purchases
	-- additionally need product ids, PolicyService checks and the beta gate.
	Monetization = {
		default = false,
		since = "0.3.8",
		gate = "founder + beta policy/security/paid-power review; real receipts in the test universe",
		description = "Mock purchases and entitlements (no real money).",
	},
	-- 0.3 completion: lethal hits on Red players / officers down them;
	-- revive, finish, surrender, arrest (DownedService). Off = 0.25 deaths.
	Downed = {
		default = false,
		since = "0.3.9",
		gate = "2-3 client Studio run (revive, finish, arrest, bleedout races) + B2",
		description = "Downed state, revive, surrender and arrest.",
	},
	-- 0.3 completion: Soulbound Pouch, Eternal Vault, quick slots, presets.
	ExtraStorage = {
		default = false,
		since = "0.3.9",
		gate = "storage tests + Studio move run + load-time ledger audit clean on migrated profiles",
		description = "Soulbound Pouch, Eternal Vault, quick slots and presets.",
	},
	-- 0.3 completion: boss encounters (F02 personal claims, wipe/attempts).
	Encounters = {
		default = false,
		since = "0.3.9",
		gate = "encounter tests + Studio boss run + bound arena anchors (crosswalk G0-02) + multi-client contribution run",
		description = "Boss encounters with personal claims.",
	},
	-- 0.3 completion: scheduled NPCs walk to their anchors, shelter from
	-- danger, talk. Unbound anchors fail closed (NPC stays put).
	LivingNpcs = {
		default = false,
		since = "0.3.9",
		gate = "NpcRoutine tests + Studio walk run on bound anchors + server budget check (WP3-01)",
		description = "Scheduled NPC movement and interaction.",
	},
	-- 0.47 D01: the 79 new roster NPCs (server Config/NpcRoster047) on derived
	-- catalog anchors, relationship / rumor dialogue from saved facts
	-- (Util/NpcRapport), essential Tavern staff anchored at their stations.
	-- Needs LivingNpcs. Off = the 0.46 roster of 101.
	NpcRoster047 = {
		default = false,
		since = "0.47",
		gate = "Npcs047 tests + Studio roster run (derived anchors, schedules, essential Tavern staff, rumor talk)",
		description = "0.47 NPC roster, routines, relationships and rumors.",
	},
	-- 0.3 completion: item enhancement at the Tavern workbench (+1..+5).
	Enhancement = {
		default = false,
		since = "0.3.9",
		gate = "enhancement tests + Studio enhance run + economy sign-off on costs",
		description = "Equipment enhancement +1..+5 with pity.",
	},
	-- 0.3 completion: wand tier multiplier + real crits in live hits.
	CombatModel = {
		default = false,
		since = "0.3.9",
		gate = "combat calibration: human 1v1/3v3 TTK in Studio + founder approval of the damage change",
		description = "Unified combat model v0.1 (wand tier x enhancement, crits).",
	},
	-- 0.3 completion (WP7): achievements + Atlas.
	Achievements = {
		default = false,
		since = "0.3.9",
		gate = "achievement tests + Studio run",
		description = "Achievements, titles and the Atlas.",
	},
	-- 0.3 completion (WP7): squad pings, emotes, limited inspect.
	Social = {
		default = false,
		since = "0.3.9",
		gate = "2-3 client Studio run (squad-only pings, inspect privacy)",
		description = "Pings, emotes and inspect.",
	},
	-- 0.3 completion (WP7): friendly 1v1 duels outside expeditions (no rewards).
	Duels = {
		default = false,
		since = "0.3.9",
		gate = "2-client Studio duel run (consent, no death, no rewards)",
		description = "Dueling Grounds.",
	},
	-- 0.3 completion: rested XP, login rewards, reputation, history, spell mastery.
	ProgressExtras = {
		default = false,
		since = "0.3.10",
		gate = "progression tests + Studio run",
		description = "Rested XP, daily login rewards, reputation, expedition history, spell mastery.",
	},
	-- 0.3 completion: leaderboards (OrderedDataStore live; memory in Studio).
	Leaderboards = {
		default = false,
		since = "0.3.10",
		gate = "published test universe run (B1: real ordered stores)",
		description = "Leaderboards.",
	},
	-- 0.3 completion: migrated property, physical chests, house visits.
	Property = {
		default = false,
		since = "0.3.10",
		gate = "property tests + Studio Neighborhood run + migrated-profile ledger audit",
		description = "Property, physical chests, house visits and neighborhood relocation (0.46 FD46-01).",
	},
	-- 0.3 completion: found equipment rolls rarity secondaries.
	GearRarity = {
		default = false,
		since = "0.3.10",
		gate = "rarity tests + Studio loot run + economy sign-off",
		description = "Rarity secondary stats on dropped equipment.",
	},
	-- 0.3 completion: opt-in squad fill in the Tavern.
	AutoFill = {
		default = false,
		since = "0.3.10",
		gate = "Studio fill run (deferred multiplayer verification: 0.6)",
		description = "Opt-in squad auto-fill.",
	},
	-- 0.3 completion: 60 s disconnect body + reconnect.
	DisconnectBody = {
		default = false,
		since = "0.3.10",
		gate = "B1 published universe (real DataStore marker + reconnect)",
		description = "60-second vulnerable disconnect body and reconnection.",
	},
	-- 0.3 completion: native Roblox voice eligibility only.
	Voice = {
		default = false,
		since = "0.3.10",
		gate = "voice enabled in Game Settings + real eligibility test (0.6)",
		description = "Native Roblox voice eligibility.",
	},
	-- 0.45: squad channel + Watch Radio (text, presets, typed pings).
	SquadComms = {
		default = false,
		since = "0.45.0",
		gate = "Studio channel run + 2-3 client membership test (multiplayer: 0.6)",
		description = "Private squad and Arcane Watch text channels, quick messages and typed pings.",
	},
	-- 0.45: native audio-API voice for those channels (needs Voice too).
	VoiceChannels = {
		default = false,
		since = "0.45.0",
		gate = "real voice-eligible accounts on the test universe: eligibility, blocks, age groups (0.6)",
		description = "Private squad and Watch Radio voice channels (Roblox audio API).",
	},
	-- WP5: every interaction goes through Util/CrimePolicy. Off = the 0.25
	-- StateService rules decide.
	CrimePolicy = {
		default = false,
		since = "0.3.0",
		gate = "WP5 action matrix + 2-3 client Studio run",
		description = "Central crime classifier decides Ghost/Red for every action.",
	},
	-- 0.47 B01: Config/ExtractionRoutes profiles on the inherited gates
	-- (conditional window, secret route clue, marked recovery gate, fallback sign).
	ExtractionRoutes = {
		default = false,
		since = "0.47.0",
		gate = "B01 route tests + Studio normal / alternate / closed-window / clue run",
		description = "Extraction route profiles: conditional and secret gates, recovery route, fallback gate.",
	},
	-- 0.47 B01: ExpeditionModifierService (one scheduled modifier per region).
	ExpeditionModifiers = {
		default = false,
		since = "0.47.0",
		gate = "B01 modifier tests + Studio run of each modifier kind",
		description = "Scheduled expedition modifiers announced on the map board and on arrival.",
	},
	-- 0.47 B01: optional multi-stage deep routes inside one region run
	-- (DeepExpeditionService, Config/DeepExpeditions). Needs AuthoredWorld too
	-- (stage sites are catalog anchors). Off = no deep route markers.
	DeepExpeditions = {
		default = false,
		since = "0.47",
		gate = "Deep047 tests + Studio deep route run (start, stages, death, extraction payout)",
		description = "Optional deep expedition routes paid at settlement after extraction.",
	},
	-- 0.47 B05: treasure maps start an authored trail (server Config/TreasureTrails)
	-- with puzzle clues instead of the random 3-site hunt. Needs AuthoredWorld.
	-- Off = the 0.46 random hunt.
	-- 0.47 D03: functional exploration (Config/Exploration047): greybox site
	-- buildings with their planned district-pool loot sockets, three-step
	-- secrets (once per account), rites and lineage inscriptions. Built by
	-- Util/ExploreWorld with AuthoredWorld + the region flag; run by
	-- ExplorationService. Off = nothing is built, no prompt exists.
	Exploration047 = {
		default = false,
		since = "0.47",
		gate = "Explore047 tests + Studio exploration run (traverse, secret, rite, lineage, sockets)",
		description = "Explorable district sites, secrets, rites and lineage inscriptions.",
	},
	-- 0.47 E01: the 32 bible enemies (Config/Enemies047) at their habitats with
	-- one action handler per behavior family (server/Enemies/Families), rare
	-- variants, district-pool drops and Bestiary journal entries. Needs
	-- AuthoredWorld + the region flag (sites from Exploration047 when on).
	-- Off = none spawns (their Bestiary entries wait).
	Enemies047 = {
		default = false,
		since = "0.47",
		gate = "Enemies047 tests + Studio run (one enemy per family: tell, dodge, counter window, leash reset, rare variant, drop, Bestiary)",
		description = "The 32 new district enemies with behavior families and rare variants.",
	},
	TreasureTrails = {
		default = false,
		since = "0.47",
		gate = "Deep047 trail tests + Studio trail run (clues, expiry, claim, extraction)",
		description = "Authored treasure trails with landmark riddles and puzzle clues.",
	},
	-- 0.47 Chapter A learning (founder FA-0.47-16 "Gate it"; FA-0.47-01): the
	-- one-time School Starter choice, public study at the Tavern School
	-- Archive (SchoolStudyService, its extraction proof step) and studying a
	-- secured stash tome (SpellbookService). Off = 0.46 learning: equipping a
	-- tome in a safe hub or extracting with it teaches it, the free kit stays
	-- the 0.46 kit, no Archive station or School tutorial step, and the v28
	-- Spellbook.Starter / Study records stay untouched.
	SpellLearning047 = {
		default = false,
		since = "0.47",
		gate = "Schools047 + TomeLearning047 + Onboarding047H tests + Studio run (School Starter, public study, study a secured tome)",
		description = "School Starter choice, public school study and studying secured tomes (FA-0.47-01).",
	},
	-- 0.47 H release (FA-0.47-16 / bible H04 "Release defaults remain 0.45";
	-- docs/audits/0.47/H/INTEGRITY.md "Release reachability"): the 72 Chapter A
	-- spells (Config/Spells `flag`) through the 0.46 owners: their Tavern / home
	-- tome offers, their research, their tomes in loot pools, and the Hollowmere
	-- utility-magic fixtures (MapBuilderService, FixtureService). The School
	-- Starter (SpellLearning047) names some of them, so it needs this flag.
	-- Off = the 62 inherited spells only (0.46).
	Spells047 = {
		default = false,
		since = "0.47",
		gate = "Spells047 + UtilityMagic047 + Release047H tests + Studio run (buy / research / loot a new spell, a fixture)",
		description = "The 72 Chapter A spells and the utility-magic fixtures.",
	},
	-- 0.47 H release: the Chapter F recipes and boss forges (Config/Recipes047F)
	-- at the home Workshop / Cauldron (CraftingService) and the 68 knowledge
	-- research projects (Config/Research047) in the Arcane Library
	-- (ResearchService). The recipes' region-proof gates read Study.Proven,
	-- which only SpellLearning047 records. Off = the 0.46 recipes and research.
	Recipes047 = {
		default = false,
		since = "0.47",
		gate = "Recipes047F + Research047F + Release047H tests + Studio run (research a project, craft a gated recipe at home)",
		description = "0.47 recipes, boss forges and knowledge research.",
	},
	-- 0.47 H release: the Chapter F neighborhood site row (Util/HomeSites:
	-- arrival lodge, property registry, furnishing showroom with the 0.47
	-- furniture catalogue, guest gallery, courier kiosk, quiet pavilion) and the
	-- property rooms / Trophy Gallery panel of the house snapshot (HouseService).
	-- Off = the 0.46 neighborhood square and house panel.
	Housing047 = {
		default = false,
		since = "0.47",
		gate = "Housing047F + HouseUnlock047F + Release047H tests + Studio Neighborhood run (site row, showroom, rooms panel)",
		description = "0.47 neighborhood site row, furnishing showroom and property rooms panel.",
	},
	-- 0.47 H02 (lane H-social): unranked cups through DuelService (Equal Focus
	-- Cup with normalized practice gear, Bracket Masters), the opt-in property
	-- exhibition list and the four community restorations (cross-server
	-- MemoryStore aggregate, fail closed). Needs Duels for the cups. Off =
	-- no cup, no listing, no contribution or payout.
	Social047 = {
		default = false,
		since = "0.47",
		gate = "Social047H tests + Studio cup / exhibition / community run (single client; multi-client 0.6)",
		description = "Unranked cups, property exhibitions and community restorations.",
	},
	-- 0.47 G01 (lane G-identity): lineage evolution (same family, Ascension
	-- I/II/III/V/VII/X, confirmed in the hub) and the 12 Path journeys (title
	-- paid once). Needs Identities on. Off = no evolution, no journey payment,
	-- no extra snapshot fields; saved identities untouched.
	Identity047 = {
		default = false,
		since = "0.47",
		gate = "Identity047G tests + Studio run (evolution preview/confirm/pending, journey steps, title paid once, Ascension interrupt recovery)",
		description = "Lineage evolution and Path journeys.",
	},
	-- 0.47 G-dual: the dual-identity secondary lineage (founder A2 + D04; save v32
	-- Identity.Secondary, RequestSetSecondary in the hub, x0.5 before the caps,
	-- counted in EffectivePower and the admission power). Needs Identities and
	-- Identity047 on. Off = no secondary is applied or can be chosen; a saved
	-- choice is kept untouched. Premium early access is a MOCK entitlement
	-- (Monetization flag, OB-G-66, live gated by A24).
	DualLineage047 = {
		default = false,
		since = "0.47",
		gate = "Dual047G tests + Studio run (picker, rank V gate, mock early access, run lock, clear on primary change, stats within caps)",
		description = "Dual lineage: a secondary lineage at 50 %.",
	},
	-- 0.47 G03 (lane G-collections): the 24 regional collections (discovery
	-- journal, never custody), 20 live completion achievements and the 4
	-- legendary journeys; titles + display plaque recognition paid once
	-- (RegionalCollectionService). Off = nothing paid or sent (saved records
	-- untouched).
	Collections047 = {
		default = false,
		since = "0.47",
		gate = "Collections047G tests + Studio run (record entries, milestone paid once, journey step facts, menu view)",
		description = "Regional collections, completion achievements and legendary journeys.",
	},
	-- 0.47 G04 contracts and endgame (EndgameService, Config/Endgame047): the
	-- 12 expedition ladders (need DeepExpeditions, AuthoredWorld,
	-- ExpeditionModifiers and Ascension), veteran contract variants on the
	-- authored Daily / Weekly boards (need Contracts + AuthoredWorld; shown in
	-- the Contracts menu tab) and earned Aether Shards for veteran contracts.
	-- Off = the 0.46 / 0.47 F boards exactly, no ladder, no veteran shards.
	Endgame047 = {
		default = false,
		since = "0.47",
		gate = "Endgame047G tests + Studio run (veteran offer accepted and completed, ladder paid once after a deep route in its modifier window)",
		description = "Expedition ladders, veteran contracts and earned shards for veterans.",
	},
	-- 0.47 F professions (bible F04, GDE-J01-10): the seven profession tracks
	-- (ProfessionService: xp from verified outcomes, ranks, titles), material
	-- service sinks and restoration at the district sites (ServiceDeskService),
	-- the home Greenhouse and the home Workshop's stash restoration
	-- (GardenService, founder FA-0.47-11). Off = no xp, no desk, bench,
	-- Greenhouse or Workshop restoration acts (saved records stay untouched).
	Professions047 = {
		default = false,
		since = "0.47",
		gate = "Professions047F tests + Studio run (deliver a sink, restore an item, plant + harvest, ranks panel)",
		description = "Profession ranks, material service sinks, restoration and magical gardening.",
	},
	-- 0.47 G02 spell mastery choices (Config/Mastery047, Util/MasteryRules,
	-- owner ProgressExtrasService): mastery XP only from meaningful use (a valid
	-- hit / heal / shield / control), verified trials, one equipped choice per
	-- spell at safe preparation, modifiers and behavioral variants through the
	-- same SpellService pipeline. Off = 0.46 mastery (XP per accepted cast in an
	-- expedition), every cast runs its base spell; saved choices stay untouched.
	SpellMastery047 = {
		default = false,
		since = "0.47",
		gate = "Mastery047G tests + Studio run (meaningful XP, trial at a site, equip at the Tavern, a variant cast)",
		description = "Spell mastery choices: meaningful-use XP, verified trials, equipped sidegrades.",
	},
	-- 0.47 F professions: the 143 gather nodes and 26 work sources at their
	-- authored sites (GatherService, Config/Gathering047). Needs the explored
	-- sites (Exploration047). Off = no node is built.
	Gathering047 = {
		default = false,
		since = "0.47",
		gate = "Professions047F tests + Studio run (gather a node, quality, respawn, a work source)",
		description = "Gather nodes and site work sources with seeded quality and respawn.",
	},
	-- 0.47 E03: supply caravans (Config/Caravans047, CaravanService) travel
	-- their district routes on the world clock and sell capped stock at stops;
	-- a failed escort leaves a public fallback supply. Off = no caravans.
	Caravans047 = {
		default = false,
		since = "0.47",
		gate = "Caravans047 tests + Studio caravan run (departure, stop, purchase, fallback)",
		description = "Scheduled supply caravans selling capped stock at district stops.",
	},
	-- 0.47 E03: natural hazard contracts (Config/NaturalHazards047,
	-- NaturalHazardService): event-only marked patches; never near exits or
	-- spawns, never on Ghosts. Off = no hazard patches.
	NaturalHazards047 = {
		default = false,
		since = "0.47",
		gate = "Caravans047 hazard tests + Studio hazard run (warning, ticks, exposure cap, Ghost immunity)",
		description = "Event-only natural hazard patches with capped exposure.",
	},
	-- 0.47 E closure (OB-E-15 / OB-D-02): the field kit (Config/FieldKit047):
	-- Warmth Elixir wards and Clarity Tea cleanses against natural hazards,
	-- private route marks (FieldKitService, RouteMarkController) and the
	-- S.D03 / A.D08 site tools (SiteToolService). Off = those consumables do
	-- nothing and are never used up; no site tool fixtures.
	FieldKit047 = {
		default = false,
		since = "0.47",
		gate = "tests/ItemSeams047E + Studio: ward vs a hazard tick, mark placed and seen by its owner only, seal read",
		description = "Field kit: hazard wards / cleanses, private route marks, site tools.",
	},
	-- 0.47 E03: the 40 district events and 12 chains (Config/Events047) join
	-- the existing world event scheduler (WorldService, Util/DistrictEvents047,
	-- Util/DistrictEventField047) with verified phase objectives, success /
	-- failure aftermath and once-per-instance contribution settlement. Needs
	-- AuthoredWorld + LivingWorld. Off = only the 28 existing variants run.
	WorldEvents047 = {
		default = false,
		since = "0.47",
		gate = "Events047 spec + Studio run of each verb, one chain, a failure and cleanup (docs/audits/0.47/E/EVENTS.md)",
		description = "District world events and event chains with phase objectives and world state changes.",
	},
	-- 0.47 E02: eight new permanent bosses (Config/Bosses047) with threshold
	-- phases, challenges, summon rituals and wandering variants, and the
	-- per-boss signature roll for all 16 permanent bosses (same activity claim
	-- as the jackpot). Needs AuthoredWorld + Encounters. Off = the inherited
	-- bosses exactly as before.
	Bosses047 = {
		default = false,
		since = "0.47",
		gate = "Bosses047 spec + Studio boss run (three phases solo, reward, no duplicate draw)",
		description = "New permanent bosses, boss challenges, summons, wandering bosses and signature rewards.",
	},
	-- 0.47 E closure special loot (founder FA-0.47-05, OB-C-01; Config/SpecialLoot047,
	-- server Util/SpecialLoot047): Perfect Echoes / the Wyrm's Skull as a share of
	-- a boss jackpot outcome (rates unchanged), the named relics' cache and event
	-- rolls, broom items flown from the bag and appraisal lenses. The secrets'
	-- own artifacts need only Exploration047 (no substitute exists any more).
	SpecialLoot047 = {
		default = false,
		since = "0.47",
		gate = "SpecialLoot047 spec + Studio: one Perfect Echo path, a secret artifact extracted, a broom item flown",
		description = "Special loot: boss Perfect Echoes, named relics, broom items and appraisal lenses.",
	},
	-- 0.47 E closure OB-E-22 (founder FA-0.47-07): the few mysterious finds of
	-- Config/Unidentified047 spawn unidentified (Shared/Util/Identification):
	-- their rarity shows, their identity waits for an appraisal (fee or lens).
	-- Needs RareProvenance (the appraiser). Off = everything spawns identified;
	-- an item already unidentified can still be appraised.
	Unidentified047 = {
		default = false,
		since = "0.47",
		gate = "Custody047E spec + Studio: find the Mirror (A.D04.06 cache), see its rarity teaser, appraise it",
		description = "A few mysterious finds stay unidentified until appraised.",
	},
	-- 0.47 D02: the 180 new authored quests (Config/Quests047): QuestService
	-- runs them on the existing quest records, DistrictQuestService builds
	-- their sites (identify / fixture / route / defeat / recover branch law /
	-- civic present / extract). Needs AuthoredWorld.
	Quests047 = {
		default = false,
		since = "0.47",
		gate = "Quests047 spec + Studio run of the representative batch (docs/audits/0.47/D/QUESTS.md)",
		description = "180 new district, finale, Path and region quests with real site mechanics.",
	},
	-- 0.47 C03: noncombat rare flex (your rarest certified find on your
	-- nameplate in hubs, RareFlexService) and the Tavern appraiser
	-- (AppraisalService, a gold sink that changes nothing on the item).
	-- Off = no flex line, the appraiser refuses.
	RareProvenance = {
		default = false,
		since = "0.47",
		gate = "Economy047 tests + Studio appraisal and nameplate flex run",
		description = "Rare-find flex on hub nameplates and the Tavern appraiser.",
	},
	-- 0.47 C04: extra vendor stock in the Tavern / home shop (Config/Shops
	-- Vendor047: sidegrade offers and material sinks through ShopService).
	-- Off = the 0.46 shop lists.
	EconomyVendors = {
		default = false,
		since = "0.47",
		gate = "Economy047 quiet-server model tests + Studio shop purchase run",
		description = "0.47 sidegrade and material-sink vendor offers.",
	},
	-- 0.47 C02: runestone sockets (RunestoneService), secondary-only
	-- Enchanting Table rerolls (primary traits stay fixed), cursed-equipment
	-- disclosure + purification (CursedGearService) and masterwork projects
	-- (GearProjectService). Off = the 0.46 Enchanting Table (trait reroll)
	-- and no socket / purification / project requests.
	GearProgression = {
		default = false,
		since = "0.47",
		gate = "Gear047 tests + Studio socket / reroll / purify / masterwork run through the real remotes",
		description = "Runestone sockets, fixed primary traits, cursed equipment and masterwork projects.",
	},
	-- 0.47 D04: faction identities (Scholars, Explorers; Merchants alias) and
	-- independent regional standing, credited once per verified fact through
	-- receipts (FactionService, Util/FactionCredit). Needs ProgressExtras.
	-- Off = the five 0.46 factions only, nothing new is credited.
	Factions047 = {
		default = false,
		since = "0.47",
		gate = "Factions047 tests + Studio credit run (Atlas record, rune read, extraction) through the real remotes",
		description = "Scholar and Explorer identities and per-region standing with cosmetic recognition.",
	},
	-- 0.48 Player Experience (docs/audits/0.48/CONTRACTS.md). Every 0.48 system ships
	-- OFF in Release (Release stays the 0.46 game, as in 0.47) and ON in the Gameplay
	-- profile; its gate is its lane tests + a recorded Studio benchmark.
	Prologue048 = {
		default = false,
		since = "0.48",
		gate = "WP01 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Protected Hollowmere opening (forecourt, Training Sentry, salvage recess, Flood Bell), Ward lesson, wand trial, lesson replay and the keepsake catch-up claim.",
	},
	Guide048 = {
		default = false,
		since = "0.48",
		gate = "WP02 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Adventure Guide: one deterministic eligible recommendation, up to three alternatives and pinned personal goals.",
	},
	Discovery048 = {
		default = false,
		since = "0.48",
		gate = "WP03 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Persistent feature discovery state, contextual first-use hints and plain-language quest objectives.",
	},
	Targeting048 = {
		default = false,
		since = "0.48",
		gate = "FA-0.48-02 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Adaptive spell targeting: spell-aware soft targets, lock / switch / release, highlights and AoE placement preview.",
	},
	Feedback048 = {
		default = false,
		since = "0.48",
		gate = "WP04 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "0.48 gameplay feedback for spells, encounters, events, hazards, flight, professions and extraction.",
	},
	World048 = {
		default = false,
		since = "0.48",
		gate = "WP05 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "NPC contextual lines, ambient personality and magical world moments (presentation only).",
	},
	Loot048 = {
		default = false,
		since = "0.48",
		gate = "WP06 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Layered item cards, rarity reveals, collection / ownership views, favorites and museum presentation.",
	},
	Recovery048 = {
		default = false,
		since = "0.48",
		gate = "WP07 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Expedition outcome recap, readiness and risk previews, recovery recommendations and action-specific errors.",
	},
	Ui048 = {
		default = false,
		since = "0.48",
		gate = "WP08 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Unified menu groups, minimal HUD and the central notification queue.",
	},
	Access048 = {
		default = false,
		since = "0.48",
		gate = "WP09 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Touch layout editing, accessibility settings and input-aware hints.",
	},
	Social048 = {
		default = false,
		since = "0.48",
		gate = "WP10 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Squad readiness, no-chat cues, cooperative recognition and social safety UX.",
	},
	Return048 = {
		default = false,
		since = "0.48",
		gate = "WP11 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Welcome-back recap, restored goals and consolidated returning notices.",
	},
	Analytics048 = {
		default = false,
		since = "0.48",
		gate = "WP12 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Native AnalyticsService player-experience events (no gameplay dependency).",
	},
	-- 0.48 founder amendment (docs/audits/0.48/ENTRY.md): Main Menu -> Character
	-- Selection -> Lineage Awakening Chamber -> School Selection -> protected
	-- prologue -> Tavern. Off = Release unchanged (silent random Common lineage
	-- at load, prologue as before). Needs Identities on.
	Entry048 = {
		default = false,
		since = "0.48",
		gate = "Entry048 tests + recorded Studio benchmark (docs/audits/0.48/runtime/)",
		description = "Main menu, character slots, the free Lineage Awakening roll, school selection before the prologue and the Tavern lineage station.",
	},
	-- 0.48 final acceptance (founder, 2026-12-05): the Tavern interior is a
	-- non-casting social space (Shared/Util/CastZones). Off = casting as before.
	IndoorMagic048 = {
		default = false,
		since = "0.48",
		gate = "CastZones048 tests + recorded Studio check (docs/audits/0.48/runtime/B16_final_acceptance.md)",
		description = "Refuses live spellcasting inside the Tavern hall (training corner excepted) with a Tavern keeper line; no mana or cooldown is spent.",
	},
}

for name, flag in flags do
	assert(string.match(name, "^%u%w+$"), `Bad feature flag name {name}`)
	assert(flag.description ~= "" and flag.gate ~= "", `Feature flag {name} needs a description and a gate`)
	table.freeze(flag)
end

-- 0.46 (WP02): the intended gameplay configuration. `default` above is the
-- RELEASE gate (what may run outside Studio today); this profile is the
-- approved game as designed, used for Studio audits and journeys. Every flag
-- appears exactly once: `on` (approved gameplay) or `off` (with the reason it
-- stays off even in the intended configuration). Studio only: Workspace
-- attribute FeatureProfile = "Gameplay" applies it; a Feature_<Name>
-- attribute still overrides one flag. Outside Studio profiles do nothing.
local gameplay: { on: { string }, off: { [string]: string } } = {
	on = {
		"RetireFishing",
		"RegionSilverport",
		"RegionMoonspire",
		"RegionAstralDominion",
		"Identities",
		"Admission",
		"RestorationSigils",
		"LivingWorld",
		"AuthoredWorld",
		"HollowmereAdditionalGates",
		"Market",
		"Contracts",
		"Ascension",
		"Onboarding",
		"Downed",
		"ExtraStorage",
		"Encounters",
		"LivingNpcs",
		"Enhancement",
		"CombatModel",
		"Achievements",
		"Social",
		"Duels",
		"ProgressExtras",
		"Leaderboards",
		"Property",
		"GearRarity",
		"AutoFill",
		"DisconnectBody",
		"SquadComms",
		"CrimePolicy",
		"ExtractionRoutes",
		"ExpeditionModifiers",
		"DeepExpeditions",
		"TreasureTrails",
		"Spells047",
		"Recipes047",
		"Housing047",
		"SpellLearning047",
		"DualLineage047",
		"Social047",
		"Identity047",
		"Collections047",
		"Endgame047",
		"SpellMastery047",
		"Professions047",
		"Gathering047",
		"Unidentified047",
		"FieldKit047",
		"SpecialLoot047",
		"Caravans047",
		"NaturalHazards047",
		"Enemies047",
		"WorldEvents047",
		"Bosses047",
		"Factions047",
		"NpcRoster047",
		"Exploration047",
		"Quests047",
		"RareProvenance",
		"EconomyVendors",
		"GearProgression",
		"Prologue048",
		"Guide048",
		"Discovery048",
		"Targeting048",
		"Feedback048",
		"World048",
		"Loot048",
		"Recovery048",
		"Ui048",
		"Access048",
		"Social048",
		"Return048",
		"Analytics048",
		"Entry048",
		"IndoorMagic048",
	},
	off = {
		Monetization = "real-money products are a release gate (A24); mock purchases are a separate Studio check",
		Voice = "native voice eligibility needs real eligible accounts (0.6)",
		VoiceChannels = "custom voice wiring needs real eligible accounts (0.6)",
	},
}
local profile: { [string]: boolean } = {}
for _, name in gameplay.on do
	assert(flags[name] and profile[name] == nil, `Gameplay profile: unknown or repeated flag {name}`)
	profile[name] = true
end
for name in gameplay.off do
	assert(flags[name] and profile[name] == nil, `Gameplay profile: unknown or repeated flag {name}`)
	profile[name] = false
end
for name in flags do
	assert(profile[name] ~= nil, `Gameplay profile must place flag {name} in on or off`)
end

return table.freeze({
	Version = 43, -- 0.48 final acceptance: IndoorMagic048. 42 = 0.48 founder amendment: Entry048. 41 = 0.48 WP00: the 13 Player Experience flags (Prologue048 .. Analytics048). 40 = 0.47 G: Collections047, Endgame047, SpellMastery047, Identity047, DualLineage047; H: Social047, SpellLearning047, Spells047, Recipes047, Housing047
	Flags = table.freeze(flags),
	Profiles = table.freeze({ Gameplay = table.freeze(profile) }),
	ProfileReasons = table.freeze({ Gameplay = table.freeze(gameplay.off) }),
})
