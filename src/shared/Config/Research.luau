--!strict
-- Research recipes (DESIGN §8, §12 "Research needs valuables, not just gold").
-- 0.47 F: + the new knowledge research of Config/Research047 (appended below).
-- Research runs in an Arcane Library, one at a time, in real time (also
-- while offline); 0.46 adds queues (below). Finishing it either unlocks `unlocksItem` in the home shop
-- or raises your spell slots to `unlocksSpellSlots` (Util/SpellSlots).
--
-- Spell research uses the spell id as the research id. Costs:
--   * Arcane Missile, Thunderbolt: existing numbers (DESIGN §8)
--   * Shadow Bolt, Entangle, Blink, Regrowth: CONTENT_T1 §3 (Cottage list)
--   * everything else [DEFAULT], following UPDATE_0.2 §1.4's pattern:
--     house tier = spell tier; T2 1-2k gold + T2 materials, 30-60 min;
--     T3 3-6k + T3 materials, 2-4h; T4 10-20k + T4 materials, 6-12h.

export type ResearchDef = {
	id: string,
	displayName: string,
	minHouseTier: number,
	gold: number,
	valuables: { { templateId: string, count: number } }, -- taken from the stash when research starts
	seconds: number,
	unlocksItem: string?, -- Config/Items id that becomes buyable in the home shop
	unlocksSpellSlots: number?, -- spell slots you have once this is done
	-- 0.47 F research (Config/Research047, generated): knowledge, not an item
	unlock: { kind: string, target: string }?, -- Shared/Util/ResearchKnowledge applies it
	access: string?, -- FA-0.47-10: "public" (Util/PublicStations) or nil / "home"
	publicStation: string?, -- the SP.Public.<R>.Research reading room it is offered at
	region: string?,
	district: string?, -- the field observation: this district recorded in the Atlas
	site: string?,
	observation: string?,
	story: string?,
}

local MIN = 60
local HOUR = 3600

local function spell(
	spellId: string,
	displayName: string,
	houseTier: number,
	gold: number,
	seconds: number,
	valuables: { { templateId: string, count: number } }
): ResearchDef
	return {
		id = spellId,
		displayName = displayName,
		minHouseTier = houseTier,
		gold = gold,
		valuables = valuables,
		seconds = seconds,
		unlocksItem = `Spell_{spellId}`,
	}
end

local function v(templateId: string, count: number): { templateId: string, count: number }
	return { templateId = templateId, count = count }
end

local list: { ResearchDef } = {
	-- Spell slots (UPDATE_0.2 §1.3)
	{
		id = "ThirdCircle",
		displayName = "Third Circle (3rd spell slot)",
		minHouseTier = 2,
		gold = 4000,
		valuables = { v("Val_AncientTome", 2), v("Val_StarChart", 2) },
		seconds = 2 * HOUR,
		unlocksSpellSlots = 3,
	},
	{
		id = "FourthCircle",
		displayName = "Fourth Circle (4th spell slot)",
		minHouseTier = 3,
		gold = 12000,
		valuables = { v("Val_ArchmagesGrimoire", 2) },
		seconds = 6 * HOUR,
		unlocksSpellSlots = 4,
	},

	-- Cottage (CONTENT_T1 §3)
	spell("ShadowBolt", "Shadow Bolt", 1, 400, 10 * MIN, { v("Val_HerbBundle", 3) }),
	spell("ArcaneMissile", "Arcane Missile", 1, 500, 10 * MIN, { v("Val_SilverChalice", 2) }),
	spell("Entangle", "Entangle", 1, 700, 20 * MIN, { v("Val_SpellInkPot", 2) }),
	spell("Regrowth", "Regrowth", 1, 700, 20 * MIN, { v("Val_HerbBundle", 4) }),
	spell("Blink", "Blink", 1, 900, 30 * MIN, { v("Val_EnchantedQuill", 2), v("Val_JarOfFireflies", 1) }),

	-- Townhouse [DEFAULT]
	spell("Thunderbolt", "Thunderbolt", 2, 2000, 30 * MIN, { v("Val_AncientTome", 3) }), -- existing numbers
	spell("FrostNova", "Frost Nova", 2, 1000, 30 * MIN, { v("Val_EnchantedQuill", 2) }),
	spell("Dispel", "Dispel", 2, 1000, 30 * MIN, { v("Val_SpellInkPot", 2) }),
	spell("FlameWall", "Flame Wall", 2, 1200, 30 * MIN, { v("Val_SpellInkPot", 2), v("Val_SilverChalice", 1) }),
	spell("GlacialWard", "Glacial Ward", 2, 1200, 40 * MIN, { v("Val_SilverChalice", 2) }),
	spell("MistVeil", "Mist Veil", 2, 1300, 45 * MIN, { v("Val_SilverChalice", 2), v("Val_EnchantedQuill", 1) }),
	spell(
		"LightningDash",
		"Lightning Dash",
		2,
		1400,
		45 * MIN,
		{ v("Val_EnchantedQuill", 2), v("Val_SpellInkPot", 1) }
	),
	spell("Illusion", "Illusion", 2, 1500, 45 * MIN, { v("Val_EnchantedQuill", 3) }),
	spell("OwlFamiliar", "Owl Familiar", 2, 1800, 60 * MIN, { v("Val_SpellInkPot", 2), v("Val_SilverChalice", 2) }),

	-- Manor [DEFAULT]
	spell("Ignite", "Ignite", 3, 3000, 2 * HOUR, { v("Val_GriffinFeather", 2) }),
	spell("Telekinesis", "Telekinesis", 3, 3500, 2 * HOUR, { v("Val_StarChart", 2) }),
	spell("ThornBarrier", "Thorn Barrier", 3, 3500, 2 * HOUR, { v("Val_AncientTome", 2) }),
	spell("SoulLeech", "Soul Leech", 3, 4000, 2.5 * HOUR, { v("Val_GriffinFeather", 2), v("Val_AncientTome", 1) }),
	spell("FrozenTomb", "Frozen Tomb", 3, 4000, 3 * HOUR, { v("Val_StarChart", 2), v("Val_AncientTome", 1) }),
	spell("MirrorShield", "Mirror Shield", 3, 4000, 3 * HOUR, { v("Val_AncientTome", 2), v("Val_StarChart", 1) }),
	spell("ChainLightning", "Chain Lightning", 3, 4500, 3 * HOUR, { v("Val_AncientTome", 3) }),
	spell("Blizzard", "Blizzard", 3, 5000, 3 * HOUR, { v("Val_GriffinFeather", 2), v("Val_StarChart", 2) }),
	spell("RadiantBeam", "Radiant Beam", 3, 6000, 4 * HOUR, { v("Val_StarChart", 2), v("Val_GriffinFeather", 2) }),

	-- Wizard's Tower [DEFAULT]
	spell("WildGrowth", "Wild Growth", 4, 12000, 6 * HOUR, { v("Val_AngelFeather", 2) }),
	spell("PhaseDoor", "Phase Door", 4, 15000, 8 * HOUR, { v("Val_VoidCrystal", 2), v("Val_LivingCrystal", 1) }),

	-- 0.47A new school spells [DEFAULT] (0.47 autonomous design): T2 1.2k / 40 min,
	-- T3 4k / 2.5 h, T4 12k / 7 h, school-themed materials of the spell's tier
	spell("CinderStep", "Cinder Step", 2, 1200, 40 * MIN, { v("Val_SpellInkPot", 2) }),
	spell("Coalbrand", "Coalbrand", 2, 1200, 40 * MIN, { v("Val_SpellInkPot", 2) }),
	spell("ScorchingRay", "Scorching Ray", 2, 1200, 40 * MIN, { v("Val_SpellInkPot", 2) }),
	spell("AshenRing", "Ashen Ring", 3, 4000, 150 * MIN, { v("Val_PhoenixAsh", 2) }),
	spell("Cinderfall", "Cinderfall", 3, 4000, 150 * MIN, { v("Val_PhoenixAsh", 2) }),
	spell("FurnaceBreath", "Furnace Breath", 3, 4000, 150 * MIN, { v("Val_PhoenixAsh", 2) }),
	spell("SearingHalo", "Searing Halo", 3, 4000, 150 * MIN, { v("Val_PhoenixAsh", 2) }),
	spell("InfernoCrown", "Inferno Crown", 4, 12000, 7 * HOUR, { v("Val_EternalFlameLantern", 3) }),
	spell("PhoenixArc", "Phoenix Arc", 4, 12000, 7 * HOUR, { v("Val_EternalFlameLantern", 3) }),
	spell("SolarRupture", "Solar Rupture", 4, 12000, 7 * HOUR, { v("Val_EternalFlameLantern", 3) }),
	spell("IceBridge", "Ice Bridge", 2, 1200, 40 * MIN, { v("Val_SilverChalice", 2) }),
	spell("RimeDisk", "Rime Disk", 2, 1200, 40 * MIN, { v("Val_SilverChalice", 2) }),
	spell("IcicleRain", "Icicle Rain", 3, 4000, 150 * MIN, { v("Val_FrostGiantsTooth", 2) }),
	spell("ShatterOrb", "Shatter Orb", 3, 4000, 150 * MIN, { v("Val_FrostGiantsTooth", 2) }),
	spell("WhiteoutVeil", "Whiteout Veil", 3, 4000, 150 * MIN, { v("Val_FrostGiantsTooth", 2) }),
	spell(
		"AbsoluteZero",
		"Absolute Zero",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell(
		"CometOfWinter",
		"Comet of Winter",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell(
		"GlacierBloom",
		"Glacier Bloom",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell(
		"GlacierSentinel",
		"Glacier Sentinel",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell("Slipstream", "Slipstream", 2, 1200, 40 * MIN, { v("Val_EnchantedQuill", 2) }),
	spell("Thunderclap", "Thunderclap", 2, 1200, 40 * MIN, { v("Val_EnchantedQuill", 2) }),
	spell("WindShear", "Wind Shear", 2, 1200, 40 * MIN, { v("Val_EnchantedQuill", 2) }),
	spell("CycloneWard", "Cyclone Ward", 3, 4000, 150 * MIN, { v("Val_GriffinFeather", 2) }),
	spell("ForkedJavelin", "Forked Javelin", 3, 4000, 150 * MIN, { v("Val_GriffinFeather", 2) }),
	spell("CelestialConductor", "Celestial Conductor", 4, 12000, 7 * HOUR, { v("Val_StormGiantsHorn", 2) }),
	spell("EyeOfTheTempest", "Eye of the Tempest", 4, 12000, 7 * HOUR, { v("Val_StormGiantsHorn", 2) }),
	spell("Skybreak", "Skybreak", 4, 12000, 7 * HOUR, { v("Val_StormGiantsHorn", 2) }),
	spell("ThunderRelay", "Thunder Relay", 4, 12000, 7 * HOUR, { v("Val_StormGiantsHorn", 2) }),
	spell("PrismSeal", "Prism Seal", 3, 4000, 150 * MIN, { v("Val_AncientTome", 2) }),
	spell("AstralFracture", "Astral Fracture", 4, 12000, 7 * HOUR, { v("Val_ArcaneOrb", 3) }),
	spell("DuskNeedle", "Dusk Needle", 2, 1200, 40 * MIN, { v("Val_HexBag", 1), v("Val_SpellInkPot", 1) }),
	spell("FalseFootsteps", "False Footsteps", 2, 1200, 40 * MIN, { v("Val_HexBag", 1), v("Val_SpellInkPot", 1) }),
	spell("GraspingShade", "Grasping Shade", 2, 1200, 40 * MIN, { v("Val_HexBag", 1), v("Val_SpellInkPot", 1) }),
	spell("EclipseBlade", "Eclipse Blade", 4, 12000, 7 * HOUR, { v("Val_VoidCrystal", 2) }),
	spell("MoonlessScythe", "Moonless Scythe", 4, 12000, 7 * HOUR, { v("Val_VoidCrystal", 2) }),
	spell("NightfallPrison", "Nightfall Prison", 4, 12000, 7 * HOUR, { v("Val_VoidCrystal", 2) }),
	spell("SpectralExchange", "Spectral Exchange", 4, 12000, 7 * HOUR, { v("Val_VoidCrystal", 2) }),
	spell("BoulderRoll", "Boulder Roll", 3, 4000, 150 * MIN, { v("Val_UnicornHair", 2) }),
	spell("LivingBastion", "Living Bastion", 3, 4000, 150 * MIN, { v("Val_UnicornHair", 2) }),
	spell("Rootbridge", "Rootbridge", 3, 4000, 150 * MIN, { v("Val_UnicornHair", 2) }),
	spell(
		"MountainHeart",
		"Mountain Heart",
		4,
		12000,
		7 * HOUR,
		{ v("Val_LivingCrystal", 1), v("Val_AngelFeather", 1) }
	),
	spell("SeismicFault", "Seismic Fault", 4, 12000, 7 * HOUR, { v("Val_LivingCrystal", 1), v("Val_AngelFeather", 1) }),
	spell("TitansHand", "Titan's Hand", 4, 12000, 7 * HOUR, { v("Val_LivingCrystal", 1), v("Val_AngelFeather", 1) }),
	spell("Worldroot", "Worldroot", 4, 12000, 7 * HOUR, { v("Val_LivingCrystal", 1), v("Val_AngelFeather", 1) }),
	spell("BeaconGlyph", "Beacon Glyph", 2, 1200, 40 * MIN, { v("Val_SaintsIcon", 1), v("Val_EnchantedQuill", 1) }),
	spell("DawnCircle", "Dawn Circle", 2, 1200, 40 * MIN, { v("Val_SaintsIcon", 1), v("Val_EnchantedQuill", 1) }),
	spell("GuidingStar", "Guiding Star", 2, 1200, 40 * MIN, { v("Val_SaintsIcon", 1), v("Val_EnchantedQuill", 1) }),
	spell("PrismaticRay", "Prismatic Ray", 2, 1200, 40 * MIN, { v("Val_SaintsIcon", 1), v("Val_EnchantedQuill", 1) }),
	spell("PurityWave", "Purity Wave", 2, 1200, 40 * MIN, { v("Val_SaintsIcon", 1), v("Val_EnchantedQuill", 1) }),
	spell("JudgmentRing", "Judgment Ring", 3, 4000, 150 * MIN, { v("Val_StarChart", 2) }),
	spell("RadiantSpear", "Radiant Spear", 3, 4000, 150 * MIN, { v("Val_StarChart", 2) }),
	spell("RestoringThread", "Restoring Thread", 3, 4000, 150 * MIN, { v("Val_StarChart", 2) }),
	spell("SolarAegis", "Solar Aegis", 3, 4000, 150 * MIN, { v("Val_StarChart", 2) }),
	spell(
		"AuroraCovenant",
		"Aurora Covenant",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell(
		"ConstellationWard",
		"Constellation Ward",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
	spell("Daybreak", "Daybreak", 4, 12000, 7 * HOUR, { v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }),
	spell(
		"SeraphicVerdict",
		"Seraphic Verdict",
		4,
		12000,
		7 * HOUR,
		{ v("Val_CelestialPrism", 2), v("Val_AngelFeather", 1) }
	),
}

-- 0.47 F research: the 68 new projects, after every inherited one (their order,
-- ids and numbers above are unchanged).
for _, row in require(script.Parent.Research047).List do
	table.insert(list, row :: any)
end

local byId: { [string]: ResearchDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate research id {def.id}`)
	assert(def.unlocksItem or def.unlocksSpellSlots or def.unlock, `Research {def.id} unlocks nothing`)
	byId[def.id] = if table.isfrozen(def) then def else table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	-- 0.46 M8.27: one research runs at a time; research queues = how many you
	-- can line up (the running one included). One is free, one is earned at
	-- QueueLevel, one is the MOCK entitlement QueueEntitlement (Config/Products
	-- "ResearchQueue"). Queued research is paid when queued and starts by itself
	-- when the one before it ends (also offline). [DEFAULT] (0.46 autonomous design): QueueLevel.
	QueueLevel = 25,
	QueueEntitlement = "ResearchQueue",
	MaxQueues = 3,
})
