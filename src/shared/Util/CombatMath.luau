--!strict
-- Damage pipeline of the unified combat model v0.1 (Update 0.3 WP2).
-- Pure, shared, unit-tested; the server is the only caller for real hits.
--
--   hit = base * wandMultiplier * (1 + min(cap, sum of applicable additive bonuses))
--   expected crit: * (1 + critChance * (critMultiplier - 1))   (eligible hits only)
--   then resistance (capped), then shields / armor / HP (CombatService)
--
-- No NaN, infinite or negative results. Floats are kept; only UI rounds.

local StatCaps = require(script.Parent.Parent.Config.StatCaps)

local CombatMath = {}

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

local function safe(n: any): number
	return if finite(n) then n else 0
end

-- Sum of the additive damage bonuses from `stats` that apply to a hit of
-- `element`, capped at StatCaps.DamageAdditiveCap.
function CombatMath.additiveDamage(stats: { [string]: any }, element: string?): number
	local total = safe(stats.damageBonus)
	local elementStat = element and StatCaps.ElementStat[element]
	if elementStat then
		total += safe(stats[elementStat])
	end
	return math.clamp(total, 0, StatCaps.DamageAdditiveCap)
end

export type Hit = {
	base: number,
	wandMultiplier: number?,
	additive: number?, -- already capped (additiveDamage)
	critChance: number?, -- expected-value crit (0 = none)
	canCrit: boolean?,
	resistance: number?, -- target's ordinary resistance for this damage
}

function CombatMath.damage(hit: Hit): number
	local base = math.max(0, safe(hit.base))
	local wand = if finite(hit.wandMultiplier) then math.max(0, hit.wandMultiplier :: number) else 1
	local additive = math.clamp(safe(hit.additive), 0, StatCaps.DamageAdditiveCap)
	local amount = base * wand * (1 + additive)
	if hit.canCrit then
		local chance = math.clamp(safe(hit.critChance), 0, (StatCaps.Caps.critChance :: any).max)
		amount *= 1 + chance * (StatCaps.CritMultiplier - 1)
	end
	local resistance = math.clamp(safe(hit.resistance), 0, StatCaps.ResistanceCap)
	return amount * (1 - resistance)
end

-- A real crit roll (live hits). Only with the CombatModel flag; capped.
function CombatMath.rollCrit(critChance: number, roll: number): boolean
	local FeatureFlags = require(script.Parent.FeatureFlags)
	if not FeatureFlags.isEnabled("CombatModel") then
		return false
	end
	local chance = math.clamp(safe(critChance), 0, (StatCaps.Caps.critChance :: any).max)
	return roll < chance
end

function CombatMath.critMultiplier(): number
	return StatCaps.CritMultiplier
end

-- Healing with a capped outgoing bonus.
function CombatMath.healing(base: number, healBonus: number?): number
	local cap = (StatCaps.Caps.healBonus :: any).max
	return math.max(0, safe(base)) * (1 + math.clamp(safe(healBonus), 0, cap))
end

return CombatMath
