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
	ghostTime = "Add",
	sellPrice = "Mult",
	containerSense = "Add",
	-- Loot (LootService, WP3)
	pristineChance = "Add",
	rareLuck = "Add",
	monocle = "Flag",
}

return table.freeze({
	Rules = table.freeze(Rules),
})
