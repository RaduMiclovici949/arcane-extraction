--!strict
-- Caps and constants of the unified combat model (Update 0.3 WP2,
-- balance/COMBAT_MODEL_v0.1 + LINEAGE_AND_PATH_BALANCE_v0.1). Candidate
-- values: adjustable, not final balance. Applied by Util/Modifiers (per-stat
-- caps) and Util/CombatMath (the shared additive damage cap).

return table.freeze({
	Version = 1,

	-- Per stat (Config/GearStats ids), after all sources are added up
	Caps = table.freeze({
		healBonus = table.freeze({ min = 0, max = 0.35 }),
		groundSpeed = table.freeze({ min = 0, max = 0.15 }),
		critChance = table.freeze({ min = 0, max = 0.20 }),
		maxHealthPct = table.freeze({ min = 0, max = 0.20 }),
		maxManaPct = table.freeze({ min = 0, max = 0.20 }),
		shieldBonus = table.freeze({ min = 0, max = 0.25 }),
		armorRestore = table.freeze({ min = 0, max = 0.10 }),
		burnResist = table.freeze({ min = 0, max = 0.30 }),
		slowDurationResist = table.freeze({ min = 0, max = 0.30 }),
		noiseReduction = table.freeze({ min = 0, max = 0.45 }),
		trickCooldown = table.freeze({ min = 0, max = 0.20 }),
		arcaneManaDiscount = table.freeze({ min = 0, max = 0.20 }),
		healManaDiscount = table.freeze({ min = 0, max = 0.20 }),
		mobilityManaDiscount = table.freeze({ min = 0, max = 0.20 }),
		defensiveManaDiscount = table.freeze({ min = 0, max = 0.20 }),
		-- 0.47 C02: floors for the multiplicative spell stats that runestone
		-- sockets add to (Config/Runestones). No 0.46 gear combination comes
		-- near them (best is about 0.85). [DEFAULT] (0.47 autonomous design)
		manaCost = table.freeze({ min = 0.70 }),
		cooldown = table.freeze({ min = 0.70 }),
		-- 0.47 F crafted gear: a mantle never makes natural hazards harmless
		-- [DEFAULT] (0.47 autonomous design)
		hazardTaken = table.freeze({ min = 0.70 }),
		gatherTime = table.freeze({ min = 0.70 }),
	} :: { [string]: { min: number?, max: number? } }),

	-- Sum of every additive damage bonus that applies to one hit (element +
	-- damageBonus + others) is capped here.
	DamageAdditiveCap = 0.50,
	CritMultiplier = 1.5,
	ResistanceCap = 0.30,

	-- Spell element -> its additive damage stat
	ElementStat = table.freeze({
		Fire = "fireDamage",
		Frost = "frostDamage",
		Storm = "stormDamage",
		Arcane = "arcaneDamage",
		Shadow = "shadowDamage",
		Earth = "earthDamage",
		Nature = "earthDamage", -- earth/nature share one bonus (never counted twice)
		Light = "lightDamage",
	} :: { [string]: string }),

	-- 0.47 E closure (FA-0.47-06): caps on the boss piece traits
	-- (Config/BossGear047, Util/BossGearRules), after the Witnessed scale.
	-- [DEFAULT] (0.47 autonomous design)
	BossTraits = table.freeze({
		outgoing = 0.25, -- most +damage fraction one hit gains from a trait
		incomingMin = 0.6, -- lowest continuous incoming multiplier (reduce / perPlate / calm)
		reflect = 0.2, -- most of a hit reflected
		heal = 0.15, -- most of a hit healed back
		slowMin = 0.6, -- strongest trait slow (speed multiplier)
		frailty = 0.2, -- most extra damage taken from a trait mark
	}),

	-- Wand offensive multiplier by tier (applied once per eligible hit).
	-- Used by CombatMath; NOT applied in live combat until the combat
	-- calibration gate (it would change every damage number).
	WandMultiplier = table.freeze({ 1, 1.25, 1.6, 2.1 }),
})
