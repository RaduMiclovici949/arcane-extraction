--!strict
-- Research recipes (DESIGN §8, §12 "Research needs valuables, not just gold").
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
}

local byId: { [string]: ResearchDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate research id {def.id}`)
	assert(def.unlocksItem or def.unlocksSpellSlots, `Research {def.id} unlocks nothing`)
	byId[def.id] = table.freeze(def)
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
