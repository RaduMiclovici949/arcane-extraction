--!strict
-- Effective-power snapshot (0.25 WP6; 0.3 WP2 adds identity). 0.47 G-dual:
-- the admission facts read it (ExpeditionService:AdmissionMember.power, the
-- matchmaking power of Util/Admission.squadPower).
--
-- A snapshot is taken from persistent sources only (equipped gear, lineage,
-- Path level; later prestige / premium), never from transient buffs, and is
-- recomputed whenever those sources change.
--   gearScore   : the 0.2 gear score (Util/GearScore), unchanged
--   identity    : multiplier from identity stats (v1 proxy below; 1 = none)
--   power       : gearScore x identity (rounded to 0.01)
--   fingerprint : versioned build id; equal fingerprints = equal power, so
--                 the server can cache by it and must recompute when it changes
--
-- v1 identity proxy (EQUIPMENT_BALANCE "effective power prototype", O x D):
-- offense = 1 + best additive damage (capped), defense = 1 + maxHealthPct,
-- identity = sqrt(offense x defense). Candidate weights, not calibrated.
--
-- 0.47 G-dual dual term (OB-G-65, founder: both lineages count): with a valid
-- secondary, identity = proxy(primary lineage + Path) x dualFactor, where
-- dualFactor = 1 + ScoreWeight x min(share, ScoreShareCap) and share sums the
-- secondary's x0.5 effects as fractions of each stat's reference cap
-- (Config/Identity047.Dual). So every secondary, an off-element or utility one
-- included, adds a positive bounded amount (+1.6 % .. +17 % today, at most
-- +25 %). Without a secondary every snapshot is exactly as before.

local GearScore = require(script.Parent.GearScore)
local BossGearRules = require(script.Parent.BossGearRules)
local DualLineage = require(script.Parent.DualLineage)
local IdentityStats = require(script.Parent.IdentityStats)
local StatCaps = require(script.Parent.Parent.Config.StatCaps)
local Identity047 = require(script.Parent.Parent.Config.Identity047)

-- `dual` (0.47 G-dual) = the secondary's factor, present only with a secondary
export type Snapshot = { gearScore: number, identity: number, power: number, fingerprint: string, dual: number? }
-- 0.47 G01: `secondary` = a dual-identity secondary lineage (Util/DualLineage):
-- its numeric effects count at the A2 coefficient before the same caps, and it
-- joins the fingerprint. Without it every snapshot is exactly as before.
export type Identity = { lineage: string?, path: string?, pathLevel: number?, secondary: string? }

local EffectivePower = {}

EffectivePower.Version = 2

-- OB-G-65: the secondary's share of the reference caps (0 = no valid secondary).
function EffectivePower.secondaryShare(primary: string?, secondary: string?): number
	if not secondary or not DualLineage.pairAllowed(primary, secondary) then
		return 0
	end
	local share = 0
	for _, modifier in DualLineage.secondaryModifiers(secondary) do
		local cap = (StatCaps.Caps :: any)[modifier.stat]
		local ref = if cap and cap.max then cap.max else StatCaps.DamageAdditiveCap
		share += math.abs(modifier.value) / ref
	end
	return share
end

-- OB-G-65: the factor a secondary multiplies the identity term by (1 = none).
function EffectivePower.dualFactor(primary: string?, secondary: string?): number
	local share = EffectivePower.secondaryShare(primary, secondary)
	return 1 + Identity047.Dual.ScoreWeight * math.min(share, Identity047.Dual.ScoreShareCap)
end

local function identityMultiplier(identity: Identity?): number
	if not identity then
		return 1
	end
	local totals: { [string]: number } = {}
	-- the primary lineage + Path (the secondary is scored by the dual term)
	for _, modifier in IdentityStats.modifiers(identity.lineage, identity.path, identity.pathLevel) do
		totals[modifier.stat] = (totals[modifier.stat] or 0) + modifier.value
	end
	local bestDamage = 0
	for _, stat in StatCaps.ElementStat do
		bestDamage = math.max(bestDamage, (totals[stat] or 0) + (totals.damageBonus or 0))
	end
	local offense = 1 + math.min(bestDamage, StatCaps.DamageAdditiveCap)
	local defense = 1 + math.min(totals.maxHealthPct or 0, (StatCaps.Caps.maxHealthPct :: any).max)
	return math.sqrt(offense * defense) * EffectivePower.dualFactor(identity.lineage, identity.secondary)
end

-- 0.47 C02: a socketed runestone (rs) or a cleansed curse changes the key,
-- so the server recomputes; keys of gear without either are unchanged.
local function itemKey(item: any): string
	if type(item) ~= "table" then
		return "-"
	end
	local key = `{item.id}#{item.tier or 0}`
	if type(item.rs) == "string" then
		key ..= `+{item.rs}`
	end
	if item.cleansed then
		key ..= "~c"
	end
	-- 0.47 E closure: a Witnessed boss piece scores higher, so its key differs
	if BossGearRules.isWitnessed(item) then
		key ..= "@w"
	end
	return key
end

-- The identity multiplier alone (1 = no identity).
function EffectivePower.identity(identity: Identity?): number
	return identityMultiplier(identity)
end

local function scale(gearScore: number, multiplier: number): number
	return if multiplier == 1 then gearScore else math.floor(gearScore * multiplier * 100 + 0.5) / 100
end

-- gearScore x identity, rounded like a snapshot's power (admission facts).
function EffectivePower.power(gearScore: number, identity: Identity?): number
	return scale(gearScore, identityMultiplier(identity))
end

function EffectivePower.snapshot(equipped: GearScore.Equipped, identity: Identity?): Snapshot
	local gearScore = GearScore.compute(equipped)
	local multiplier = identityMultiplier(identity)
	local e: any = equipped or {}
	local parts = {
		`v{EffectivePower.Version}`,
		itemKey(e.Armor),
		itemKey(e.Bag),
		itemKey(e.Wand),
		itemKey(e.Trinket),
	}
	for _, spell in e.Spells or {} do
		table.insert(parts, itemKey(spell))
	end
	if identity then
		table.insert(parts, `{identity.lineage or ""}/{identity.path or ""}/{identity.pathLevel or 1}`)
		if identity.secondary then
			table.insert(parts, `+{identity.secondary}`)
		end
	end
	local power = scale(gearScore, multiplier)
	local snapshot: Snapshot = {
		gearScore = gearScore,
		identity = multiplier,
		power = power,
		fingerprint = table.concat(parts, "|"),
	}
	if identity and identity.secondary then
		snapshot.dual = EffectivePower.dualFactor(identity.lineage, identity.secondary)
	end
	return snapshot
end

return EffectivePower
