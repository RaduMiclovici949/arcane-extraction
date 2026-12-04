--!strict
-- 0.46 WP16 combat rules (pure, unit-tested in CombatLaw046). Data:
-- Config/CombatFeel.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CombatFeel = require(ReplicatedStorage.Shared.Config.CombatFeel)

local CombatRules = {}

-- M5.3: wind-up seconds before a spell lands (0 = instant).
function CombatRules.windUp(spell: any): number
	if type(spell) ~= "table" or CombatFeel.WindUp.InstantKinds[spell.kind] then
		return 0
	end
	local base = CombatFeel.WindUp.ByTier[spell.tier or 1] or 0
	-- 0.47 G02 mastery scalars (only on an equipped choice's effective
	-- definition, and only on a real wind-up: an instant spell stays instant)
	if base > 0 and (spell.windUpScale or spell.windUpAdd) then
		return math.max(0, base * (spell.windUpScale or 1) + (spell.windUpAdd or 0))
	end
	return base
end

-- M5.8: does this hit interrupt casts / channels / consumables?
function CombatRules.interrupts(effective: number?, maxHealth: number?, info: any?): boolean
	if type(info) == "table" and info.interrupt == true then
		return true
	end
	local amount = if type(effective) == "number" and effective == effective then effective else 0
	local max = if type(maxHealth) == "number" and maxHealth == maxHealth and maxHealth > 0 then maxHealth else 100
	return amount >= math.min(CombatFeel.HeavyHit.Flat, max * CombatFeel.HeavyHit.MaxHealthShare)
end

-- M5.10: diminishing returns for hard crowd control on one target.
export type CcState = { count: number, last: number, immuneUntil: number }

function CombatRules.newCc(): CcState
	return { count = 0, last = -math.huge, immuneUntil = -math.huge }
end

-- Returns the duration to apply (0 = immune) and updates the state.
function CombatRules.diminish(state: CcState, now: number, duration: number): number
	local rules = CombatFeel.HardCC
	if now < state.immuneUntil then
		return 0
	end
	if now - state.last > rules.Window then
		state.count = 0
	end
	state.count += 1
	state.last = now
	local factor = rules.Factors[state.count]
	if not factor then
		state.count = 0
		state.immuneUntil = now + rules.Immunity
		return 0
	end
	if state.count == #rules.Factors then
		state.immuneUntil = now + duration * factor + rules.Immunity
	end
	return duration * factor
end

-- M5.13: healing per second for a heal scroll of `amount` (over time).
function CombatRules.healPerSecond(amount: number): (number, number)
	local seconds = CombatFeel.HealOverTimeSeconds
	return math.max(0, amount) / seconds, seconds
end

-- M5.15: may this player strike with the wand, and for how much?
function CombatRules.meleeDamage(mana: number, hasWand: boolean): number?
	local melee = CombatFeel.Melee
	if type(mana) ~= "number" or mana ~= mana or mana >= melee.ManaBelow then
		return nil
	end
	return if hasWand then melee.Damage else melee.UnarmedDamage
end

-- M10.10: boss health factor for an encounter id like "M.B2" (region tier).
function CombatRules.bossTierScale(tier: number?): number
	local list = CombatFeel.BossTierHealth
	if type(tier) ~= "number" or tier ~= tier then
		return 1
	end
	return list[math.clamp(math.floor(tier), 1, #list)]
end

-- M5.5: walk speed factor of a movement mode.
function CombatRules.modeFactor(mode: string): number?
	local m = CombatFeel.Movement
	if mode == "Sprint" then
		return m.Sprint / m.Walk
	elseif mode == "Crouch" then
		return m.Crouch / m.Walk
	elseif mode == "Walk" then
		return 1
	end
	return nil
end

-- M5.5: dodge velocity (studs/s) along a flat direction; nil if invalid.
function CombatRules.dodgeVelocity(direction: Vector3): Vector3?
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.1 or flat.Magnitude ~= flat.Magnitude or flat.Magnitude > 1e4 then
		return nil
	end
	local m = CombatFeel.Movement
	return flat.Unit * (m.DodgeStuds / m.DodgeSeconds)
end

return CombatRules
