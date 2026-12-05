--!strict
-- 0.49 CH02 FA-0.49-02 F6: a spell's base cooldown and mana cost, the SAME
-- numbers on client and server. With the CombatModel flag on, the server
-- used Config/SpellBalance (Fireball 1.2 s) while the client predicted from
-- Config/Spells (Fireball 0.8 s): every click in between drew a predicted
-- Fireball the server then rejected (a "phantom"), and the rejection cleared
-- every local cooldown, so the next click drew another one.
-- Gear and mastery multipliers are applied by the caller (the server is the
-- authority); a cast refused on cooldown carries the real remaining time.

local Spells = require(script.Parent.Parent.Config.Spells)
local SpellBalance = require(script.Parent.Parent.Config.SpellBalance)

local SpellTiming = {}

local function balanceOf(spellId: string, combatModel: boolean): SpellBalance.Balance?
	return if combatModel then (SpellBalance.ById :: any)[spellId] else nil
end

-- Base cooldown in seconds (before gear and mastery scale).
function SpellTiming.cooldown(spell: Spells.SpellDef, combatModel: boolean): number
	local balance = balanceOf(spell.id, combatModel)
	return if balance and balance.cooldown then balance.cooldown else spell.cooldown
end

-- Base mana cost (before gear and mastery scale).
function SpellTiming.manaCost(spell: Spells.SpellDef, combatModel: boolean): number
	local balance = balanceOf(spell.id, combatModel)
	return if balance and balance.manaCost then balance.manaCost else spell.manaCost
end

return SpellTiming
