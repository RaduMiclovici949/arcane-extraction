--!strict
-- 0.47 F (lane F-items): the pure rules of the crafted restore kit
-- (Config/Items/Crafted047F Mending Tonics, Focus Draughts, Repair Pastes:
-- bible hp_restore / mana_restore / plate_restore). CraftedKitService applies
-- them; ConsumableService keeps the bag, the cast bar and the remote.
--
-- A Heal / Mana / Plate consumable WITH a `cooldown` is a crafted kit item.
-- Bible server_gate: "shared category cooldown; existing combat restrictions;
-- no overfill, no use on invalid target; debit only on successful committed
-- use". So, in order, a use is refused (and the item is kept) when:
--   dead -> the category (Heal / Mana / Plate) is cooling down -> nothing is
--   missing (full health / mana / plates, or no armor) -> outOfCombat and you
--   took damage in the last CombatWindow seconds -> safeOnly and you are not
--   at the run's safe arrival point.
-- A restore is capped at what is missing (Heal / GiveMana / MendPlates cap);
-- an over-time restore ticks once a second and hostile damage ends the rest
-- when breakOnDamage.

local CraftedKitRules = {}

-- [DEFAULT] (0.47 autonomous design): seconds since your last damage that
-- still count as "in combat" for an outOfCombat item.
CraftedKitRules.CombatWindow = 5
CraftedKitRules.Categories = table.freeze({ Heal = true, Mana = true, Plate = true })

export type Facts = {
	alive: boolean,
	now: number, -- os.clock()
	readyAt: number, -- when this category may be used again (0 = now)
	health: number,
	maxHealth: number,
	mana: number,
	maxMana: number,
	plateHp: number,
	plateMax: number,
	lastDamagedAt: number, -- os.clock() of the last damage taken (0 = never)
	safe: boolean, -- at the run's safe arrival point
}

-- Is this consumable a crafted kit item (handled by CraftedKitService)?
function CraftedKitRules.handles(def: any): boolean
	return type(def) == "table" and CraftedKitRules.Categories[def.effect] == true and type(def.cooldown) == "number"
end

-- The Strings key of why `def` can't be used now (nil = it can).
function CraftedKitRules.blocked(def: any, facts: Facts): string?
	if not facts.alive then
		return "CraftedKit.Dead"
	end
	if facts.now < facts.readyAt then
		return "CraftedKit.Cooldown"
	end
	if def.effect == "Heal" then
		if facts.health >= facts.maxHealth then
			return "CraftedKit.HealthFull"
		end
	elseif def.effect == "Mana" then
		if facts.mana >= facts.maxMana then
			return "CraftedKit.ManaFull"
		end
	elseif def.effect == "Plate" then
		if facts.plateMax <= 0 then
			return "CraftedKit.NoArmor"
		elseif facts.plateHp >= facts.plateMax then
			return "CraftedKit.PlatesFull"
		end
	end
	if
		def.outOfCombat
		and facts.lastDamagedAt > 0
		and facts.now - facts.lastDamagedAt < CraftedKitRules.CombatWindow
	then
		return "CraftedKit.InCombat"
	end
	if def.safeOnly and not facts.safe then
		return "CraftedKit.NotSafe"
	end
	return nil
end

-- An over-time restore: amount per tick and the number of 1 s ticks (count
-- 0 = all at once).
function CraftedKitRules.ticks(def: any): (number, number)
	local seconds = math.floor(tonumber(def.overSeconds) or 0)
	if seconds <= 0 then
		return def.amount, 0
	end
	return def.amount / seconds, seconds
end

-- Repair Paste: the plate HP mended for a pool at `hp` of `max` when up to
-- `count` missing plates of `plateHealth` each get at most `hpEach` HP each
-- (0 = nothing missing; never above max; CombatService:MendPlates).
function CraftedKitRules.mendAmount(hp: number, max: number, count: number, hpEach: number, plateHealth: number): number
	if max <= 0 or hp >= max or plateHealth <= 0 then
		return 0
	end
	local each = math.clamp(hpEach, 0, plateHealth)
	local missing = max - hp
	local missingPlates = math.ceil(missing / plateHealth - 1e-9)
	return math.max(0, math.min(missing, math.min(count, missingPlates) * each))
end

return table.freeze(CraftedKitRules)
