--!strict
-- How gear stats combine (UPDATE_0.2 WP2). Each stat a trait can change
-- (Config/Traits `mods`) has one rule:
--   Mult : multiply all sources (default 1)   e.g. two 0.9 cooldowns = 0.81
--   Add  : add all sources (default 0)        e.g. +10 and +15 max mana = +25
--   Flag : true if any source has it (default false)
-- GearService:Get(player, stat) returns the combined value. Adding a new
-- stat = a rule here + the service that owns that number asks for it.

export type Rule = "Mult" | "Add" | "Flag"

local Rules: { [string]: Rule } = {
	-- Spells (SpellService, spell handlers)
	manaCost = "Mult",
	cooldown = "Mult",
	spellDamage = "Mult",
	projectileRange = "Mult",
	chainJumps = "Add",
	fireBurnDps = "Add",
	fireBurnSeconds = "Add",
	frostSlowBonus = "Add",
	ambush = "Add",
	ignoreShield = "Flag",
	killMana = "Add",
	-- Mana / healing (PlayerStateService, CombatService)
	maxMana = "Add",
	healPower = "Mult",
	-- Taking damage (CombatService, StatusService)
	burnTaken = "Mult",
	stormTaken = "Mult",
	slowResist = "Add",
	plateRegen = "Add", -- seconds per plate out of combat (0 = none)
	plateBreakHeal = "Add",
	lastStand = "Flag",
	noFallDamage = "Flag",
	-- Movement (StatusService walk speed, BroomService)
	walkSpeed = "Mult",
	broomSpeed = "Mult",
	-- Heists (Prompts hold times, StateService ghost time, MerchantService)
	breakInTime = "Mult",
	searchTime = "Mult",
	ghostTime = "Add", -- retired: no source since 0.47 C02 (the Ghost timer ended in 0.45)
	sellPrice = "Mult",
	containerSense = "Add",
	-- 0.47 F crafted gear (Config/CraftedGear047F): natural hazard damage taken
	-- (NaturalHazardService, Hazard Mantles) and gathering time (the F
	-- professions gather nodes read it; OB-F-23)
	hazardTaken = "Mult",
	gatherTime = "Mult",
	-- Loot (LootService, WP3)
	pristineChance = "Add",
	rareLuck = "Add",
	monocle = "Flag",
	-- Identity (0.3 WP2: lineage + Path, Config/Lineages, Config/Paths). All
	-- additive fractions, combined with gear and clamped by Config/StatCaps.
	-- Only read while the Identities feature flag is on.
	damageBonus = "Add", -- every damaging spell
	fireDamage = "Add",
	frostDamage = "Add",
	stormDamage = "Add",
	arcaneDamage = "Add",
	shadowDamage = "Add",
	earthDamage = "Add",
	lightDamage = "Add",
	healBonus = "Add", -- spell healing (not consumables)
	groundSpeed = "Add",
	maxHealthPct = "Add",
	maxManaPct = "Add",
	critChance = "Add",
	shieldBonus = "Add",
	armorRestore = "Add",
	burnResist = "Add",
	burnDamage = "Add",
	slowDurationResist = "Add",
	slowBonus = "Add",
	noiseReduction = "Add",
	trickMagnitude = "Add",
	trickCooldown = "Add",
	arcaneManaDiscount = "Add",
	healManaDiscount = "Add",
	mobilityManaDiscount = "Add",
	defensiveManaDiscount = "Add",
}

return table.freeze({
	Rules = table.freeze(Rules),
})
