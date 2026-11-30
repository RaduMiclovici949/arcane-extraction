--!strict
-- The 12 Arcane Paths (Update 0.3 WP2). Generated from the approved handoff
-- balance/PATH_CATALOGUE_v0.1.csv (candidate numbers). Ids are stable.
--
-- Path level 1-50 (mastery):
--   primary   = level1 + (level50 - level1) * (level - 1) / 49
--   secondary = level50 * (level - 1) / 49        (zero at level 1)
-- primary.element = additive damage bonus for that spell element;
-- primary.stat / secondary.stat = a stat id in Config/StatCaps.
-- The first choice is free (the tutorial recommends one from the lineage).

export type Bonus = { element: string?, stat: string?, level1: number, level50: number }
export type PathDef = { id: string, primary: Bonus, secondary: { stat: string, level50: number } }

local list: { PathDef } = {
	{
		id = "Pyromancer",
		primary = { element = "Fire", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "burnDamage", level50 = 0.1 },
	},
	{
		id = "Cryomancer",
		primary = { element = "Frost", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "slowBonus", level50 = 0.1 },
	},
	{
		id = "Stormcaller",
		primary = { element = "Storm", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "groundSpeed", level50 = 0.05 },
	},
	{
		id = "Arcanist",
		primary = { element = "Arcane", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "arcaneManaDiscount", level50 = 0.1 },
	},
	{
		id = "Nightweaver",
		primary = { element = "Shadow", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "noiseReduction", level50 = 0.15 },
	},
	{
		id = "Geomancer",
		primary = { element = "Earth", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "armorRestore", level50 = 0.1 },
	},
	{
		id = "Lifebinder",
		primary = { stat = "healBonus", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "healManaDiscount", level50 = 0.1 },
	},
	{
		id = "Luminary",
		primary = { element = "Light", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "shieldBonus", level50 = 0.15 },
	},
	{
		id = "Trickster",
		primary = { stat = "trickMagnitude", level1 = 0.1, level50 = 0.15 },
		secondary = { stat = "trickCooldown", level50 = 0.1 },
	},
	{
		id = "Wayfarer",
		primary = { stat = "groundSpeed", level1 = 0.03, level50 = 0.05 },
		secondary = { stat = "mobilityManaDiscount", level50 = 0.1 },
	},
	{
		id = "Spellwarden",
		primary = { stat = "shieldBonus", level1 = 0.12, level50 = 0.2 },
		secondary = { stat = "defensiveManaDiscount", level50 = 0.1 },
	},
	{
		id = "Battlemage",
		primary = { stat = "damageBonus", level1 = 0.05, level50 = 0.08 },
		secondary = { stat = "critChance", level50 = 0.05 },
	},
}

local byId: { [string]: PathDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate path {def.id}`)
	assert((def.primary.element == nil) ~= (def.primary.stat == nil), `Path {def.id}: primary needs element or stat`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	MaxLevel = 50,
	-- Path mastery XP (0.3 completion; candidate curve pending telemetry):
	-- level = 1 + floor(xp / XPPerLevel), max 50. Sources: settled runs only
	-- (practice and idle time give nothing): activity XP whatever the
	-- outcome, a bonus only for extracting.
	XPPerLevel = 100,
	RunXP = 10,
	ExtractBonusXP = 20,
})
