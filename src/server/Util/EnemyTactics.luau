--!strict
-- 0.46 WP16 enemy behaviour rules (WS.53, WS.56). Pure, unit-tested
-- (tests/NpcEnemy046.spec.luau). AIService gathers the facts, asks these
-- rules, then moves bodies and applies hits. Data: Config/EnemyBehavior +
-- Config/Guards (`rank`, `telegraph`, `hazard`).
--
--   state       : one shared state machine for every enemy (replicated as
--                 the "AIState" model attribute, drawn by the client)
--   telegraph   : windup / marker radius of an attack (never below MinWindup)
--   landed      : whether a telegraphed hit still connects after the windup
--   traits      : the tactics an enemy's rank gives it (filtered by attack kind)
--   flankPoint, rangedMove, strafePoint, coverCandidates : where tactics move
--   shouldRetreat, shouldCover : when hurt enemies change tactic
--   hazardKindsAt, combo : hazard zones and the combos they compose

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Behavior = require(ReplicatedStorage.Shared.Config.EnemyBehavior)

local EnemyTactics = {}

export type StateId = Behavior.StateId
export type Traits = { [string]: boolean }
export type Facts = {
	flees: boolean?, -- a flee-type enemy (golden goblin)
	threatened: boolean?, -- a flee-type enemy with a player close
	windingUp: boolean?, -- an attack telegraph is running
	retreating: boolean?,
	inCover: boolean?,
	hasTarget: boolean?,
	inRange: boolean?,
	diverted: boolean?, -- walking to a noise / diversion
	awayFromPost: boolean?,
}
export type Telegraph = { windup: number, radius: number, grace: number }
export type Zone = { kind: string, position: Vector3, radius: number, endsAt: number }

type GuardLike = {
	attack: string?,
	attackRange: number,
	rank: number?,
	telegraph: { windup: number?, radius: number? }?,
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The shared state machine, highest priority first.
function EnemyTactics.state(f: Facts): StateId
	if f.windingUp then
		return "Telegraph"
	elseif f.flees then
		return if f.threatened then "Flee" else "Idle"
	elseif f.retreating then
		return "Retreat"
	elseif f.inCover then
		return "Cover"
	elseif f.hasTarget then
		return if f.inRange then "Attack" else "Chase"
	elseif f.diverted then
		return "Investigate"
	elseif f.awayFromPost then
		return "Leash"
	end
	return "Idle"
end

function EnemyTactics.rankOf(def: GuardLike, elite: boolean?): number
	local rank = math.floor(def.rank or 1) + (if elite then 1 else 0)
	return math.clamp(rank, 1, #Behavior.Ranks)
end

function EnemyTactics.rankName(rank: number): string
	local entry = Behavior.Ranks[math.clamp(rank, 1, #Behavior.Ranks)]
	return entry.id
end

-- The tactics this enemy uses: its rank's traits that fit its attack kind.
function EnemyTactics.traits(def: GuardLike, elite: boolean?): Traits
	local out: Traits = {}
	local attack = def.attack or "Melee"
	if attack == "None" then
		return out
	end
	local rank = Behavior.Ranks[EnemyTactics.rankOf(def, elite)]
	for _, trait in rank.traits do
		local fits = (Behavior.TraitAttacks :: any)[trait]
		if fits and fits[attack] then
			out[trait] = true
		end
	end
	return out
end

function EnemyTactics.telegraph(def: GuardLike, kind: Behavior.TelegraphKind): Telegraph
	local base = Behavior.Telegraph[kind]
	local override = def.telegraph
	local windup = (override and override.windup) or base.windup
	local radius = (override and override.radius) or base.radius or def.attackRange
	return {
		windup = math.max(windup, Behavior.MinWindup),
		radius = radius,
		grace = base.grace or 0,
	}
end

-- After the windup: does the hit still connect? Melee checks reach from
-- where the enemy stands now; Ranged / Special check the marked circle.
function EnemyTactics.landed(
	kind: Behavior.TelegraphKind,
	def: GuardLike,
	tele: Telegraph,
	from: Vector3,
	marked: Vector3,
	target: Vector3
): boolean
	if target ~= target then
		return false
	end
	if kind == "Melee" then
		return (flat(target) - flat(from)).Magnitude <= def.attackRange + tele.grace
	end
	return (flat(target) - flat(marked)).Magnitude <= tele.radius
end

-- Flank: approach the target from the side (`side` = 1 or -1) so an ally
-- can hold the front. Returns a point at the enemy's reach.
function EnemyTactics.flankPoint(
	enemy: Vector3,
	target: Vector3,
	side: number,
	angleDegrees: number,
	reach: number
): Vector3
	local dir = flat(enemy - target)
	if dir.Magnitude < 0.01 then
		dir = Vector3.xAxis
	end
	local a = math.rad(angleDegrees) * (if side < 0 then -1 else 1)
	local u = dir.Unit
	local rotated = Vector3.new(u.X * math.cos(a) - u.Z * math.sin(a), 0, u.X * math.sin(a) + u.Z * math.cos(a))
	return Vector3.new(target.X, enemy.Y, target.Z) + rotated * math.max(reach, 2)
end

-- Ranged movement: back off when too close, close in when too far, else
-- hold (or strafe, with the Kite trait, which also keeps a wider band).
function EnemyTactics.rangedMove(
	distance: number,
	attackRange: number,
	kite: boolean
): "Back" | "Forward" | "Strafe" | "Hold"
	local low, high = 0.4, 0.9
	if kite then
		low, high = Behavior.Traits.Kite.min, Behavior.Traits.Kite.max
	end
	if distance < attackRange * low then
		return "Back"
	elseif distance > attackRange * high then
		return "Forward"
	end
	return if kite then "Strafe" else "Hold"
end

function EnemyTactics.strafePoint(enemy: Vector3, target: Vector3, side: number, step: number): Vector3
	local dir = flat(target - enemy)
	if dir.Magnitude < 0.01 then
		return enemy
	end
	local perpendicular = Vector3.new(-dir.Unit.Z, 0, dir.Unit.X) * (if side < 0 then -1 else 1)
	return enemy + perpendicular * step
end

function EnemyTactics.shouldRetreat(traits: Traits, healthFraction: number, now: number, lastRetreat: number): boolean
	local p = Behavior.Traits.RetreatHeal
	return traits.RetreatHeal == true
		and healthFraction > 0
		and healthFraction <= p.below
		and now - lastRetreat >= p.cooldown
end

function EnemyTactics.shouldCover(traits: Traits, healthFraction: number, now: number, lastCover: number): boolean
	local p = Behavior.Traits.Cover
	return traits.Cover == true and healthFraction > 0 and healthFraction <= p.below and now - lastCover >= p.cooldown
end

-- Candidate cover spots around the enemy, the ones farthest from the
-- target first (AIService keeps the first one the target cannot see).
function EnemyTactics.coverCandidates(enemy: Vector3, target: Vector3, radius: number, samples: number): { Vector3 }
	local out: { Vector3 } = {}
	for i = 1, samples do
		local a = (i - 1) / samples * math.pi * 2
		table.insert(out, enemy + Vector3.new(math.cos(a), 0, math.sin(a)) * radius)
	end
	table.sort(out, function(a, b)
		return (flat(a) - flat(target)).Magnitude > (flat(b) - flat(target)).Magnitude
	end)
	return out
end

-- Kinds of live hazard zones covering `position`.
function EnemyTactics.hazardKindsAt(zones: { Zone }, position: Vector3, now: number): { string }
	local kinds: { string } = {}
	for _, zone in zones do
		if now < zone.endsAt and (flat(zone.position) - flat(position)).Magnitude <= zone.radius then
			if not table.find(kinds, zone.kind) then
				table.insert(kinds, zone.kind)
			end
		end
	end
	return kinds
end

-- The first combo (Config/EnemyBehavior.Combos order) a hit of `trigger`
-- makes on a target standing in hazards of `kinds`.
function EnemyTactics.combo(kinds: { string }, trigger: string): Behavior.ComboDef?
	for _, combo in Behavior.Combos do
		if combo.trigger == trigger and table.find(kinds, combo.hazard) then
			return combo
		end
	end
	return nil
end

-- What a landed hit counts as for combos: knockback wins over the attack kind.
function EnemyTactics.trigger(kind: Behavior.TelegraphKind, knockback: number?): string
	if kind == "Melee" and knockback and knockback > 0 then
		return "Knockback"
	end
	return kind
end

return EnemyTactics
