--!strict
-- Cosmetics (UPDATE_0.2 §3.6, §5 Broom Shed, §6 level rewards) [DEFAULT].
-- Unlocks, never lost. Found as rare loot ("Cosmetic_<id>" items, turned
-- into unlocks when you get home), or given by levels / collections.
-- UnlockService owns what you've unlocked and what you wear.
--   slot : Hat | Dye (robe color) | Trail (broom trail) | BroomSkin | Aura | Title
--   0.46 M12.9: WandSkin (wand in your hand) | CastEffect (small flash where
--   you cast) | ImpactEffect (small ring where your spell hits) | ExtractEffect
--   (ring while you channel a Waygate). Effect slots never change a spell's
--   element colours, size or timing (readability) and never give stats.

export type Slot =
	"Hat"
	| "Dye"
	| "Trail"
	| "BroomSkin"
	| "Aura"
	| "Title"
	| "WandSkin"
	| "CastEffect"
	| "ImpactEffect"
	| "ExtractEffect"
export type CosmeticDef = {
	displayName: string,
	slot: Slot,
	color: Color3?, -- Dye / Trail / Aura / Hat tint
	droppable: boolean?, -- can be found as loot (else rewards only)
	paid: boolean?, -- 0.46 M12.9: a paid-only cosmetic (mock products), never power
	club: boolean?, -- 0.46 A23: wearable only while the Archmage Club is active
}

local Cosmetics: { [string]: CosmeticDef } = {
	-- Hats
	PointyHat = { displayName = "Pointy Hat", slot = "Hat", color = Color3.fromRGB(70, 50, 120), droppable = true },
	WitchHat = { displayName = "Crooked Witch Hat", slot = "Hat", color = Color3.fromRGB(30, 30, 35), droppable = true },
	FeatheredCap = {
		displayName = "Feathered Cap",
		slot = "Hat",
		color = Color3.fromRGB(150, 40, 40),
		droppable = true,
	},
	StarCrown = { displayName = "Star Crown", slot = "Hat", color = Color3.fromRGB(255, 210, 80) }, -- level 30
	-- Robe dyes
	CrimsonDye = { displayName = "Crimson Dye", slot = "Dye", color = Color3.fromRGB(170, 30, 40), droppable = true },
	MidnightDye = { displayName = "Midnight Dye", slot = "Dye", color = Color3.fromRGB(25, 25, 70), droppable = true },
	EmeraldDye = { displayName = "Emerald Dye", slot = "Dye", color = Color3.fromRGB(30, 140, 70), droppable = true },
	ApprenticeDye = { displayName = "Apprentice Blue", slot = "Dye", color = Color3.fromRGB(60, 110, 200) }, -- level 10
	GrandArchmageRobe = { displayName = "Grand Archmage Robe", slot = "Dye", color = Color3.fromRGB(240, 230, 255) }, -- level 100
	-- Broom trails
	SparkleTrail = {
		displayName = "Sparkle Trail",
		slot = "Trail",
		color = Color3.fromRGB(255, 240, 150),
		droppable = true,
	},
	EmberTrail = { displayName = "Ember Trail", slot = "Trail", color = Color3.fromRGB(255, 110, 30), droppable = true },
	FrostTrail = { displayName = "Frost Trail", slot = "Trail", color = Color3.fromRGB(150, 220, 255) }, -- level 15
	-- Broom skins / auras
	MagisterBroom = { displayName = "Magister's Broom", slot = "BroomSkin", color = Color3.fromRGB(120, 60, 160) }, -- level 50
	ArchmageAura = { displayName = "Archmage Aura", slot = "Aura", color = Color3.fromRGB(200, 160, 255) }, -- level 75
	-- Titles
	TitleApprentice = { displayName = "Apprentice", slot = "Title" },
	TitleAdept = { displayName = "Adept", slot = "Title" },
	TitleMagister = { displayName = "Magister", slot = "Title" },
	TitleArchmage = { displayName = "Archmage", slot = "Title" },
	TitleGrandArchmage = { displayName = "Grand Archmage", slot = "Title" },
	TitleLorekeeper = { displayName = "Lorekeeper of Hollowmere", slot = "Title" }, -- all 20 lore pages
	TitleCareerH = { displayName = "Hollowmere Explorer", slot = "Title" },
	TitleCareerS = { displayName = "Silverport Pathfinder", slot = "Title" },
	TitleCareerM = { displayName = "Moonspire Surveyor", slot = "Title" },
	TitleCareerA = { displayName = "Dominion Wayfinder", slot = "Title" },
	TitleAngler = { displayName = "Angler", slot = "Title" }, -- full fish index (WP5)
	-- 0.46 M9.9 / CC.10 achievement titles (Config/Achievements; were "Title_<x>"
	-- unlocks the wardrobe couldn't wear, converted by the v25 migration)
	TitleFirstEscape = { displayName = "First Escape", slot = "Title" },
	TitleSeasoned = { displayName = "Seasoned", slot = "Title" },
	TitleLawbringer = { displayName = "Lawbringer", slot = "Title" },
	TitleCollector = { displayName = "The Collector", slot = "Title" },
	TitleUnseen = { displayName = "The Unseen", slot = "Title" },
	TitleMasterThief = { displayName = "Master Thief", slot = "Title" },
	TitleTreasureHunter = { displayName = "Treasure Hunter", slot = "Title" },
	TitleAgainstAllOdds = { displayName = "Against All Odds", slot = "Title" },
	TitleTimeless = { displayName = "The Timeless", slot = "Title" },
	TitleMonsterHunter = { displayName = "Monster Hunter", slot = "Title" },
	TitlePathfinder = { displayName = "Pathfinder", slot = "Title" },
	TitleMagnate = { displayName = "Magnate", slot = "Title" },
	TitleArtificer = { displayName = "Artificer", slot = "Title" },
	TitleTrader = { displayName = "Trusted Trader", slot = "Title" },
	TitleBossSlayer = { displayName = "Bossbane", slot = "Title" },
	-- 0.46 FB.32 Ascension rank titles (one per rank)
	TitleAscendant1 = { displayName = "Ascendant I", slot = "Title" },
	TitleAscendant2 = { displayName = "Ascendant II", slot = "Title" },
	TitleAscendant3 = { displayName = "Ascendant III", slot = "Title" },
	TitleAscendant4 = { displayName = "Ascendant IV", slot = "Title" },
	TitleAscendant5 = { displayName = "Ascendant V", slot = "Title" },
	TitleAscendant6 = { displayName = "Ascendant VI", slot = "Title" },
	TitleAscendant7 = { displayName = "Ascendant VII", slot = "Title" },
	TitleAscendant8 = { displayName = "Ascendant VIII", slot = "Title" },
	TitleAscendant9 = { displayName = "Ascendant IX", slot = "Title" },
	TitleAscendant10 = { displayName = "Ascendant X", slot = "Title" },
	-- 0.47 F professions: rank 5 (regional collection title) and rank 6 (Grandmaster)
	-- of each profession track (ProfessionService; cosmetic only) [DEFAULT] names
	TitleProfHerbalismCollector = { displayName = "Herbalism Collector", slot = "Title" },
	TitleProfHerbalismGrandmaster = { displayName = "Herbalism Grandmaster", slot = "Title" },
	TitleProfAlchemyCollector = { displayName = "Alchemy Collector", slot = "Title" },
	TitleProfAlchemyGrandmaster = { displayName = "Alchemy Grandmaster", slot = "Title" },
	TitleProfRunecraftingCollector = { displayName = "Runecrafting Collector", slot = "Title" },
	TitleProfRunecraftingGrandmaster = { displayName = "Runecrafting Grandmaster", slot = "Title" },
	TitleProfRestorationCollector = { displayName = "Restoration Collector", slot = "Title" },
	TitleProfRestorationGrandmaster = { displayName = "Restoration Grandmaster", slot = "Title" },
	TitleProfArchaeologyCollector = { displayName = "Archaeology Collector", slot = "Title" },
	TitleProfArchaeologyGrandmaster = { displayName = "Archaeology Grandmaster", slot = "Title" },
	TitleProfGardeningCollector = { displayName = "Gardening Collector", slot = "Title" },
	TitleProfGardeningGrandmaster = { displayName = "Gardening Grandmaster", slot = "Title" },
	TitleProfArcaneScholarshipCollector = { displayName = "Arcane Scholarship Collector", slot = "Title" },
	TitleProfArcaneScholarshipGrandmaster = { displayName = "Arcane Scholarship Grandmaster", slot = "Title" },
	TitleTrial1 = { displayName = "Trial-Proven I", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial2 = { displayName = "Trial-Proven II", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial3 = { displayName = "Trial-Proven III", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial4 = { displayName = "Trial-Proven IV", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial5 = { displayName = "Trial-Proven V", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial6 = { displayName = "Trial-Proven VI", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial7 = { displayName = "Trial-Proven VII", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial8 = { displayName = "Trial-Proven VIII", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial9 = { displayName = "Trial-Proven IX", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	TitleTrial10 = { displayName = "Trial-Proven X", slot = "Title" }, -- 0.46 FB.32 Ascension trial
	-- 0.47 D04 faction / regional recognition (Config/Factions.Rewards047, Factions047 flag)
	TitleCollegiumWitness = { displayName = "Witness of the Collegium", slot = "Title" },
	TitleCollegiumArchivist = { displayName = "Collegium Archivist", slot = "Title" },
	TitleFarRouteSurveyor = { displayName = "Far Route Surveyor", slot = "Title" },
	TitleFarRoutePathmaster = { displayName = "Far Route Pathmaster", slot = "Title" },
	TitleLocalHeroH = { displayName = "Hero of Hollowmere", slot = "Title" },
	TitleLocalHeroS = { displayName = "Hero of Silverport", slot = "Title" },
	TitleLocalHeroM = { displayName = "Hero of Moonspire", slot = "Title" },
	TitleLocalHeroA = { displayName = "Hero of the Astral Dominion", slot = "Title" },
	-- 0.47 E02 boss challenge titles (Config/Bosses047 `title`, Bosses047 flag)
	TitleWitnessReedwheel = { displayName = "Witness of the Reedwheel", slot = "Title" },
	TitleWitnessMournroot = { displayName = "Witness of Mournroot", slot = "Title" },
	TitleWitnessGaleheart = { displayName = "Witness of the Galeheart", slot = "Title" },
	TitleWitnessTempest = { displayName = "Witness of the Tempest", slot = "Title" },
	TitleWitnessAsterion = { displayName = "Witness of Asterion", slot = "Title" },
	TitleWitnessGatekeeper = { displayName = "Witness of the Broken Road", slot = "Title" },
	TitleWitnessVharax = { displayName = "Witness of the Last Wyrm", slot = "Title" },
	TitleWitnessHorizon = { displayName = "Witness of the Horizon", slot = "Title" },
	-- 0.47 E catalogue audit: the inherited bosses' bible challenge titles (Config/Bosses047.InheritedTitles)
	TitleWitnessBellkeeper = { displayName = "Bellkeeper Under the Weir Witness", slot = "Title" },
	TitleWitnessBlackstoneHound = { displayName = "The Blackstone Hound Witness", slot = "Title" },
	TitleWitnessBellDiver = { displayName = "The Bell Diver Witness", slot = "Title" },
	TitleWitnessExchequerGolem = { displayName = "The Exchequer Golem Witness", slot = "Title" },
	TitleWitnessErrataChoir = { displayName = "The Errata Choir Witness", slot = "Title" },
	TitleWitnessRelayCustodian = { displayName = "Relay Custodian Witness", slot = "Title" },
	TitleWitnessCrownsProxy = { displayName = "The Crown's Proxy Witness", slot = "Title" },
	TitleWitnessLastAnchorage = { displayName = "Keeper of Last Anchorage Witness", slot = "Title" },
	-- 0.47 G04 expedition ladder titles (Config/Endgame047, bible GDE.Ladder.<R>.<n> reward titles)
	TitleLadderH1 = { displayName = "Hollowmere Trial 1 Witness", slot = "Title" },
	TitleLadderH2 = { displayName = "Hollowmere Trial 2 Witness", slot = "Title" },
	TitleLadderH3 = { displayName = "Hollowmere Trial 3 Witness", slot = "Title" },
	TitleLadderS1 = { displayName = "Silverport Trial 1 Witness", slot = "Title" },
	TitleLadderS2 = { displayName = "Silverport Trial 2 Witness", slot = "Title" },
	TitleLadderS3 = { displayName = "Silverport Trial 3 Witness", slot = "Title" },
	TitleLadderM1 = { displayName = "Moonspire Trial 1 Witness", slot = "Title" },
	TitleLadderM2 = { displayName = "Moonspire Trial 2 Witness", slot = "Title" },
	TitleLadderM3 = { displayName = "Moonspire Trial 3 Witness", slot = "Title" },
	TitleLadderA1 = { displayName = "Astral Dominion Trial 1 Witness", slot = "Title" },
	TitleLadderA2 = { displayName = "Astral Dominion Trial 2 Witness", slot = "Title" },
	TitleLadderA3 = { displayName = "Astral Dominion Trial 3 Witness", slot = "Title" },
	-- 0.46 M12.9 paid cosmetics (mock), M12.10 founder bundle, A23 club aura
	StarfallAura = { displayName = "Starfall Aura", slot = "Aura", color = Color3.fromRGB(255, 240, 180), paid = true },
	CometTrail = { displayName = "Comet Trail", slot = "Trail", color = Color3.fromRGB(180, 220, 255), paid = true },
	MoonlitBroom = {
		displayName = "Moonlit Broom",
		slot = "BroomSkin",
		color = Color3.fromRGB(200, 210, 255),
		paid = true,
	},
	CrystalHat = { displayName = "Crystal Hat", slot = "Hat", color = Color3.fromRGB(170, 240, 255), paid = true },
	AuroraDye = { displayName = "Aurora Dye", slot = "Dye", color = Color3.fromRGB(120, 230, 190), paid = true },
	FounderHat = { displayName = "Founder's Hat", slot = "Hat", color = Color3.fromRGB(230, 190, 90), paid = true },
	FounderDye = { displayName = "Founder's Robe", slot = "Dye", color = Color3.fromRGB(120, 60, 30), paid = true },
	FounderTrail = {
		displayName = "Founder's Trail",
		slot = "Trail",
		color = Color3.fromRGB(255, 200, 120),
		paid = true,
	},
	TitleFounder = { displayName = "Founder", slot = "Title", paid = true },
	ClubAura = { displayName = "Archmage Club Aura", slot = "Aura", color = Color3.fromRGB(150, 120, 255), club = true },
	-- 0.46 A22 season rewards (Arcane Chronicle season 1)
	ChronicleHat = { displayName = "Chronicler's Hood", slot = "Hat", color = Color3.fromRGB(90, 70, 140) },
	ChronicleTrail = { displayName = "Ink Trail", slot = "Trail", color = Color3.fromRGB(40, 30, 70) },
	TitleChronicler = { displayName = "Chronicler", slot = "Title" },
	-- 0.46 M9.8 Grimoire chapter rewards (Config/Grimoire): a cosmetic at 75 %
	-- and a title at 100 % of each chapter. [DEFAULT] (0.46 autonomous design)
	GrimoireArcanaTrail = { displayName = "Arcanist's Trail", slot = "Trail", color = Color3.fromRGB(150, 110, 255) },
	GrimoireArtifactsHat = { displayName = "Curator's Cap", slot = "Hat", color = Color3.fromRGB(150, 110, 60) },
	GrimoireBestiaryDye = { displayName = "Hunter's Green", slot = "Dye", color = Color3.fromRGB(60, 90, 40) },
	GrimoireArmoryAura = { displayName = "Forgelight Aura", slot = "Aura", color = Color3.fromRGB(255, 150, 70) },
	GrimoireAtlasTrail = { displayName = "Wayfarer's Trail", slot = "Trail", color = Color3.fromRGB(120, 200, 160) },
	GrimoireChroniclesDye = { displayName = "Storyteller's Robe", slot = "Dye", color = Color3.fromRGB(110, 40, 60) },
	GrimoireFeatsAura = { displayName = "Laurel Aura", slot = "Aura", color = Color3.fromRGB(230, 220, 120) },
	GrimoireSpellMasteryHat = { displayName = "Spellwright's Hat", slot = "Hat", color = Color3.fromRGB(50, 70, 160) },
	GrimoireEventRecordsTrail = {
		displayName = "Festival Trail",
		slot = "Trail",
		color = Color3.fromRGB(255, 130, 200),
	},
	TitleGrimoireArcana = { displayName = "Arcanist", slot = "Title" },
	TitleGrimoireArtifacts = { displayName = "Curator", slot = "Title" },
	TitleGrimoireBestiary = { displayName = "Beastwarden", slot = "Title" },
	TitleGrimoireArmory = { displayName = "Armorer", slot = "Title" },
	TitleGrimoireAtlas = { displayName = "Cartographer", slot = "Title" },
	TitleGrimoireChronicles = { displayName = "Keeper of Tales", slot = "Title" },
	TitleGrimoireFeats = { displayName = "Paragon", slot = "Title" },
	TitleGrimoireSpellMastery = { displayName = "Spellwright", slot = "Title" },
	TitleGrimoireEventRecords = { displayName = "Witness of Wonders", slot = "Title" },
	-- 0.46 M12.9 wand skins and effect slots. [DEFAULT] (0.46 autonomous design)
	OakWand = {
		displayName = "Gnarled Oak Wand",
		slot = "WandSkin",
		color = Color3.fromRGB(120, 85, 50),
		droppable = true,
	},
	BoneWand = { displayName = "Bone Wand", slot = "WandSkin", color = Color3.fromRGB(225, 215, 190), droppable = true },
	StarlightWand = {
		displayName = "Starlight Wand",
		slot = "WandSkin",
		color = Color3.fromRGB(200, 230, 255),
		paid = true,
	},
	EmberSpark = {
		displayName = "Ember Spark",
		slot = "CastEffect",
		color = Color3.fromRGB(255, 140, 60),
		droppable = true,
	},
	StarlightCast = {
		displayName = "Starlight Flash",
		slot = "CastEffect",
		color = Color3.fromRGB(200, 230, 255),
		paid = true,
	},
	PetalBurst = {
		displayName = "Petal Burst",
		slot = "ImpactEffect",
		color = Color3.fromRGB(255, 160, 200),
		droppable = true,
	},
	StarlightImpact = {
		displayName = "Starlight Ring",
		slot = "ImpactEffect",
		color = Color3.fromRGB(200, 230, 255),
		paid = true,
	},
	MoonbeamExit = {
		displayName = "Moonbeam Exit",
		slot = "ExtractEffect",
		color = Color3.fromRGB(170, 190, 255),
		droppable = true,
	},
	StarlightExit = {
		displayName = "Starlight Exit",
		slot = "ExtractEffect",
		color = Color3.fromRGB(200, 230, 255),
		paid = true,
	},
}

-- 0.47 G03: the regional collection, completion and legendary journey titles
-- (Config/Collections047; RegionalCollectionService grants them; no stats)
for id, displayName in require(script.Parent.Collections047).Titles do
	assert(Cosmetics[id] == nil, `Duplicate cosmetic {id}`)
	Cosmetics[id] = { displayName = displayName, slot = "Title" }
end

-- 0.47 G01: the 12 Path Grandmaster titles (Config/Identity047; the Path
-- journeys pay them once through IdentityService; no stats)
for id, displayName in require(script.Parent.Identity047).Titles do
	assert(Cosmetics[id] == nil, `Duplicate cosmetic {id}`)
	Cosmetics[id] = { displayName = displayName, slot = "Title" }
end

-- 0.47 H02: the unranked cup recognition titles (Config/Social047;
-- TournamentService grants each once; no stats)
for id, displayName in require(script.Parent.Social047).Titles do
	assert(Cosmetics[id] == nil, `Duplicate cosmetic {id}`)
	Cosmetics[id] = { displayName = displayName, slot = "Title" }
end

for _, def in Cosmetics do
	table.freeze(def)
end

return table.freeze(Cosmetics)
