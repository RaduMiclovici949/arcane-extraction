--!strict
-- 0.47 E01 enemy behavior-family rules (pure, tests/Enemies047.spec.luau).
-- server/Enemies/Families gathers the facts, asks these rules, then moves
-- bodies and applies hits. Data: Config/Enemies047.
--
--   state        : the 047 state machine (Patrol / Chase / Attack / Telegraph /
--                  Recover / Leash / Investigate / Idle while hidden)
--   route, patrol: three route anchors around the habitat post, 2 s dwell
--   outOfLeash   : no pursuit beyond the leash (target or enemy past it)
--   ledger, reset, commit : contribution; a full reset clears the uncommitted
--                  part and never touches settled claims
--   rollElite, eliteMods  : rare variants, only the enemy's listed ones
--   resolve      : a pattern -> the strikes of one attack (+ safe / decoy shapes)
--   damageFactor : exposed window, Warded shield, guardian front
--   packToken, separated  : pack turn taking and separation
--   spawnPoint   : habitat position (outside its built site's door; nil = not built)
--   validate     : config check for one enemy
--   OB-E-29 catalog bindings (Enemies047.Catalog, the 32 inherited H.E1..A.E8):
--   catalogEnemy (binding + its Config/Guards type -> the enemy record the
--   handlers run), validateBinding, tether posts (resolve -> plan.marks),
--   shield arc (turned), fleer perch (perchFacing, caught), moveStrike

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage.Shared
local Enemies047 = require(Shared.Config.Enemies047)
local Behavior = require(Shared.Config.EnemyBehavior)
local SpellPatterns = require(Shared.Util.SpellPatterns)

local EnemyFamilies = {}

export type Phase = "Hidden" | "Patrol" | "Engage" | "Tell" | "Recover" | "Return"
export type Facts = {
	phase: Phase,
	hasTarget: boolean?,
	inRange: boolean?,
	diverted: boolean?,
}
export type PatrolState = { index: number, dwellUntil: number? }
export type Ledger = { pending: { [any]: number }, settled: { [any]: boolean } }
-- A tether post: offset {right, forward} in the anchor frame; `links` = the
-- tether links a hit on it breaks (empty = a plain post that cannot be hit).
export type Mark = { offset: { number }, links: { number } }
export type Plan = {
	anchor: string,
	strikes: { Enemies047.Strike },
	safe: { Enemies047.Shape },
	decoys: { Enemies047.Shape },
	label: string?,
	marks: { Mark },
	links: number, -- tether links in this attack (0 = none)
}
export type Mods = { hp: number, damage: number, speed: number, windup: number, recover: number }
export type DamageFacts = {
	phase: Phase,
	shielded: boolean?, -- Warded and the shield is closed
	frontal: boolean?, -- the hit came from the front arc
	frontalFactor: number?, -- the family's front factor (guardian)
	holdShield: boolean?, -- OB-E-29 plate shift: the guarded arc still guards while exposed
}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- Every family has its own action handler (server/Enemies/Families.Handlers).
EnemyFamilies.Families = { "caster", "guardian", "skirmisher", "ambusher", "hunter", "pack", "fleer" }

function EnemyFamilies.state(f: Facts): string
	if f.phase == "Tell" then
		return "Telegraph"
	elseif f.phase == "Recover" then
		return "Recover"
	elseif f.phase == "Return" then
		return "Leash"
	elseif f.phase == "Hidden" then
		return "Idle"
	elseif f.hasTarget then
		return if f.inRange then "Attack" else "Chase"
	elseif f.diverted then
		return "Investigate"
	end
	return "Patrol"
end

-- Three route anchors `radius` around the post, the first at `turn` degrees.
function EnemyFamilies.route(post: Vector3, radius: number, turn: number): { Vector3 }
	local out: { Vector3 } = {}
	for i = 0, 2 do
		local a = math.rad(turn + i * 120)
		table.insert(out, post + Vector3.new(math.cos(a) * radius, 0, math.sin(a) * radius))
	end
	return out
end

-- Where to walk now, and the next patrol state: reach an anchor, dwell
-- `dwell` seconds, then head for the next one (1 -> 2 -> 3 -> 1).
function EnemyFamilies.patrol(
	p: PatrolState,
	position: Vector3,
	route: { Vector3 },
	now: number,
	dwell: number,
	arrive: number
): (Vector3, PatrolState)
	local index = math.clamp(p.index, 1, #route)
	local goal = route[index]
	if (flat(position) - flat(goal)).Magnitude > arrive then
		return goal, { index = index, dwellUntil = nil }
	end
	if p.dwellUntil == nil then
		return goal, { index = index, dwellUntil = now + dwell }
	elseif now < p.dwellUntil then
		return goal, p
	end
	local nextIndex = index % #route + 1
	return route[nextIndex], { index = nextIndex, dwellUntil = nil }
end

-- No player pursuit beyond the leash: the target stands past it from the
-- post, or the enemy itself drifted past it (plus slack).
function EnemyFamilies.outOfLeash(post: Vector3, enemy: Vector3, target: Vector3?, leash: number): boolean
	if (flat(enemy) - flat(post)).Magnitude > leash + Enemies047.LeashSlack then
		return true
	end
	return target ~= nil and (flat(target) - flat(post)).Magnitude > leash
end

function EnemyFamilies.ledger(): Ledger
	return { pending = {}, settled = {} }
end

function EnemyFamilies.contribute(ledger: Ledger, who: any, amount: number)
	if amount == amount and amount > 0 and not ledger.settled[who] then
		ledger.pending[who] = (ledger.pending[who] or 0) + amount
	end
end

-- Full reset: the uncommitted contribution is gone; settled claims stay.
function EnemyFamilies.reset(ledger: Ledger)
	table.clear(ledger.pending)
end

-- On defeat: everyone with uncommitted contribution becomes a settled
-- (verified) contributor exactly once. Returns them.
function EnemyFamilies.commit(ledger: Ledger): { any }
	local out = {}
	for who, amount in ledger.pending do
		if amount > 0 and not ledger.settled[who] then
			ledger.settled[who] = true
			table.insert(out, who)
		end
	end
	table.clear(ledger.pending)
	return out
end

-- A rare variant: one of the enemy's own listed profiles, `chance` per
-- spawn. `forced` (Studio test hook) only works for a listed profile.
function EnemyFamilies.rollElite(rng: any, rare: { string }, chance: number, forced: string?): string?
	if forced then
		return if table.find(rare, forced) then forced else nil
	end
	if #rare == 0 or rng:NextNumber() >= chance then
		return nil
	end
	return rare[math.clamp(math.floor(rng:NextNumber() * #rare) + 1, 1, #rare)]
end

function EnemyFamilies.eliteMods(eliteId: string?): Mods
	local mods: Mods = { hp = 1, damage = 1, speed = 1, windup = 1, recover = 1 }
	local elite = eliteId and Enemies047.EliteById[eliteId]
	if not elite then
		return mods
	end
	mods.hp = 1 + (elite.hpPct or 0) / 100
	mods.damage = 1 + (elite.damagePct or 0) / 100
	mods.speed = 1 + (elite.speedPct or 0) / 100
	if elite.key == "Ancient" then
		mods.windup = Enemies047.Ancient.windup
		mods.damage *= Enemies047.Ancient.damage
		mods.recover = Enemies047.Ancient.recover
	end
	return mods
end

-- The strikes of one attack. Lanes: per wave, `safe` random lanes stay
-- unmarked (returned as safe shapes); variants: one picked, its label shown.
function EnemyFamilies.resolve(pattern: Enemies047.Pattern, rng: any): Plan
	local plan: Plan = {
		anchor = pattern.anchor,
		strikes = {},
		safe = table.clone(pattern.safe or {}),
		decoys = table.clone(pattern.decoys or {}),
		label = nil,
		marks = {},
		links = 0,
	}
	if pattern.variants and #pattern.variants > 0 then
		local pick =
			pattern.variants[math.clamp(math.floor(rng:NextNumber() * #pattern.variants) + 1, 1, #pattern.variants)]
		plan.anchor = pick.anchor
		plan.label = pick.label
		plan.strikes = table.clone(pick.strikes)
		return plan
	end
	local lanes = pattern.lanes
	if lanes then
		local function pickFree(): { [number]: boolean }
			local free: { [number]: boolean } = {}
			local left = math.clamp(lanes.safe, 1, lanes.count - 1)
			while left > 0 do
				local i = math.clamp(math.floor(rng:NextNumber() * lanes.count) + 1, 1, lanes.count)
				if not free[i] then
					free[i] = true
					left -= 1
				end
			end
			return free
		end
		-- alternate (OB-E-29): the unlit lanes stay the same; the lit ones are
		-- swept one per wave in turn
		local unlit = if lanes.alternate then pickFree() else nil
		local lit: { number } = {}
		for i = 1, lanes.count do
			if unlit and not unlit[i] then
				table.insert(lit, i)
			end
		end
		for wave = 0, lanes.waves - 1 do
			local free: { [number]: boolean } = unlit or pickFree()
			local sweep = if unlit then lit[wave % #lit + 1] else nil
			for i = 1, lanes.count do
				local lane: Enemies047.Strike = {
					shape = "Line",
					offset = { (i - (lanes.count + 1) / 2) * lanes.width, 0 },
					angle = 0,
					width = lanes.width,
					length = lanes.length,
					at = wave * lanes.gap,
				}
				if free[i] then
					table.insert(plan.safe, lane)
				elseif sweep == nil or sweep == i then
					table.insert(plan.strikes, lane)
				end
			end
		end
	end
	for _, strike in (pattern.strikes or {}) :: { Enemies047.Strike } do
		table.insert(plan.strikes, strike)
	end
	local tether = pattern.tether
	if tether then
		-- each link is a strip from one post to the other, striking every tick
		for i, link in tether.links do
			local a, b = tether.points[link[1]], tether.points[link[2]]
			local right, forward = b[1] - a[1], b[2] - a[2]
			for _, tick in tether.ticks do
				table.insert(plan.strikes, {
					shape = "Line",
					offset = { a[1], a[2] },
					angle = math.deg(math.atan2(right, forward)),
					width = tether.width,
					length = math.sqrt(right * right + forward * forward),
					at = tick,
					link = i,
				})
			end
			if tether.sever == "Valve" then
				table.insert(plan.marks, { offset = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }, links = { i } })
			end
		end
		plan.links = #tether.links
		if tether.sever ~= "Valve" then
			for p, point in tether.points do
				local links: { number } = {}
				if tether.sever == "Ends" then
					for i, link in tether.links do
						if link[1] == p or link[2] == p then
							table.insert(links, i)
						end
					end
				end
				table.insert(plan.marks, { offset = { point[1], point[2] }, links = links })
			end
		end
	end
	table.sort(plan.strikes, function(a, b)
		return a.at < b.at
	end)
	return plan
end

-- The strike a dash (first Line) or leap (first Circle) moves the enemy along /
-- onto; it moves when that strike lands (its `at` after the windup).
function EnemyFamilies.moveStrike(strikes: { Enemies047.Strike }, leap: boolean): Enemies047.Strike?
	for _, strike in strikes do
		if strike.shape == (if leap then "Circle" else "Line") then
			return strike
		end
	end
	return nil
end

-- `look` turned `degrees` clockwise seen from above (the SpellPatterns angle sense).
function EnemyFamilies.turned(look: Vector3, degrees: number): Vector3
	local l = flat(look)
	if l.Magnitude < 0.01 then
		return l
	end
	l = l.Unit
	local right = Vector3.new(-l.Z, 0, l.X)
	local a = math.rad(degrees)
	return l * math.cos(a) + right * math.sin(a)
end

-- Fleer: the heading of its next bolt, straight away from the threat turned
-- `turn` degrees to `side` (+1 / -1).
function EnemyFamilies.perchFacing(enemy: Vector3, threat: Vector3, turn: number, side: number): Vector3
	local away = flat(enemy - threat)
	if away.Magnitude < 0.01 then
		away = Vector3.new(0, 0, -1)
	end
	return EnemyFamilies.turned(away, turn * side)
end

-- Fleer: does any of `points` stand on a catch (safe) shape when it lands?
function EnemyFamilies.caught(shapes: { Enemies047.Shape }, frame: CFrame, points: { Vector3 }): boolean
	for _, point in points do
		if SpellPatterns.anyContains(shapes :: any, frame, point) then
			return true
		end
	end
	return false
end

-- OB-E-29: the enemy record a catalog enemy runs: its own binding (family,
-- pattern, bible tell + counter) on its Config/Guards type's numbers (health,
-- damage, cooldown, leash, speed are unchanged; the tell lasts at least
-- Enemies047.CatalogWindup).
function EnemyFamilies.catalogEnemy(binding: Enemies047.Binding, def: any): Enemies047.Enemy
	local windup = math.max(def.telegraph and def.telegraph.windup or 0, Enemies047.CatalogWindup)
	return {
		id = binding.id,
		name = binding.name,
		region = binding.region,
		district = binding.habitat,
		family = binding.family,
		habitat = binding.habitat,
		lore = "",
		attack = binding.telegraph,
		counter = binding.counter,
		signature = binding.mechanic,
		stats = {
			hp = def.health,
			damage = def.damage,
			telegraph = windup,
			cooldown = def.attackCooldown,
			leash = def.leashRange,
		},
		rare = {},
		pool = binding.pool,
		pattern = binding.pattern,
		walkSpeed = def.walkSpeed,
	}
end

-- Indices of the strikes containing `point` (frame = the attack's anchor frame).
function EnemyFamilies.struck(strikes: { Enemies047.Strike }, frame: CFrame, point: Vector3): { number }
	local out: { number } = {}
	for i, strike in strikes do
		if SpellPatterns.contains(strike :: any, frame, point) then
			table.insert(out, i)
		end
	end
	return out
end

-- Is `source` in the front arc (120 degrees) of an enemy facing `facing`?
function EnemyFamilies.frontal(enemy: Vector3, facing: Vector3, source: Vector3): boolean
	local to = flat(source - enemy)
	local look = flat(facing)
	if to.Magnitude < 0.01 or look.Magnitude < 0.01 then
		return false
	end
	return to.Unit:Dot(look.Unit) >= math.cos(math.rad(60))
end

-- Damage taken multiplier: a recovery window is always the counter window.
function EnemyFamilies.damageFactor(f: DamageFacts): number
	if f.phase == "Recover" then
		if f.holdShield and f.frontal and f.frontalFactor then
			return Enemies047.Exposed * f.frontalFactor -- the shifted plate still guards its side
		end
		return Enemies047.Exposed
	end
	local factor = 1
	if f.shielded then
		factor *= Enemies047.WardedShield
	end
	if f.frontal and f.frontalFactor then
		factor *= f.frontalFactor
	end
	return factor
end

-- A hit during an interruptible tell cancels it when it took this much.
function EnemyFamilies.interrupts(healthLost: number, maxHealth: number, pct: number): boolean
	return healthLost == healthLost and maxHealth > 0 and healthLost >= maxHealth * pct
end

-- Pack turn taking: of the living members, the one that attacked longest
-- ago goes next (alone = always itself).
export type Member = { key: any, alive: boolean, lastAttack: number }
function EnemyFamilies.packToken(members: { Member }): any
	local best: Member? = nil
	for _, member in members do
		if member.alive and (best == nil or member.lastAttack < best.lastAttack) then
			best = member
		end
	end
	return if best then best.key else nil
end

-- A pack member with no living packmate within `radius` is separated.
function EnemyFamilies.separated(position: Vector3, mates: { Vector3 }, radius: number): boolean
	for _, other in mates do
		if (flat(other) - flat(position)).Magnitude <= radius then
			return false
		end
	end
	return true
end

-- Skirmisher fallback point: `distance` straight away from the target.
function EnemyFamilies.retreatPoint(enemy: Vector3, target: Vector3, distance: number): Vector3
	local away = flat(enemy - target)
	if away.Magnitude < 0.01 then
		away = Vector3.xAxis
	end
	return enemy + away.Unit * distance
end

-- Guardian: where it may stand to reach `target` without leaving its guard radius.
function EnemyFamilies.guardPoint(post: Vector3, target: Vector3, guardRadius: number): Vector3
	local offset = flat(target - post)
	if offset.Magnitude <= guardRadius then
		return Vector3.new(target.X, post.Y, target.Z)
	end
	return post + offset.Unit * guardRadius
end

-- The habitat post: just outside its built site's door ("N" = -Z, "S" =
-- +Z). nil = the site is not built here: the enemy is not placed (no
-- district substitute, FA-0.47-02 / OB-E-03).
function EnemyFamilies.spawnPoint(site: { at: Vector3, facing: string, size: Vector3 }?): Vector3?
	if not site then
		return nil
	end
	local dir = if site.facing == "N" then Vector3.new(0, 0, -1) else Vector3.new(0, 0, 1)
	return site.at + dir * (site.size.Z / 2 + Enemies047.SiteDoorGap)
end

-- Seconds from the windup's end until the last strike lands.
function EnemyFamilies.span(strikes: { Enemies047.Strike }): number
	return if #strikes > 0 then SpellPatterns.span(strikes :: any) else 0
end

-- The shape checks shared by enemies and catalog bindings.
local function validatePattern(id: string, pattern: Enemies047.Pattern): string?
	if pattern.anchor ~= "Self" and pattern.anchor ~= "Target" then
		return `{id}: anchor must be Self or Target`
	end
	local lists: { { Enemies047.Strike } } = {}
	if pattern.strikes then
		table.insert(lists, pattern.strikes)
	end
	for _, variant in (pattern.variants or {}) :: { Enemies047.Variant } do
		table.insert(lists, variant.strikes)
	end
	if #lists == 0 and not pattern.lanes and not pattern.tether then
		return `{id}: no attack shape`
	end
	for _, list in lists do
		local problem = SpellPatterns.validate(list :: any)
		if problem then
			return `{id}: {problem}`
		end
	end
	if
		pattern.lanes
		and (pattern.lanes.count < 2 or pattern.lanes.safe < 1 or pattern.lanes.safe >= pattern.lanes.count)
	then
		return `{id}: lanes need at least one marked and one safe lane`
	end
	local tether = pattern.tether
	if tether then
		if #tether.points < 2 or #tether.links < 1 or #tether.ticks < 1 or tether.width <= 0 then
			return `{id}: a tether needs two posts, a link, a tick and a width`
		end
		for _, link in tether.links do
			local a, b = tether.points[link[1]], tether.points[link[2]]
			if not a or not b or link[1] == link[2] then
				return `{id}: tether link between unknown posts`
			end
		end
		if tether.sever and tether.sever ~= "Ends" and tether.sever ~= "Valve" then
			return `{id}: tether sever must be Ends or Valve`
		end
	end
	return nil
end

-- Config check for one enemy: nil when valid, else the problem.
function EnemyFamilies.validate(enemy: Enemies047.Enemy): string?
	local family = Enemies047.Families[enemy.family]
	if not family then
		return `{enemy.id}: unknown family {enemy.family}`
	end
	local s = enemy.stats
	if not (s.hp > 0 and s.damage > 0 and s.cooldown > 0 and s.leash > 0) then
		return `{enemy.id}: stats must be positive`
	end
	if s.telegraph < Behavior.MinWindup then
		return `{enemy.id}: telegraph below the accessibility floor`
	end
	if family.aggro > s.leash then
		return `{enemy.id}: sight range beyond its leash`
	end
	if
		string.sub(enemy.habitat, 1, #("GDE.Site." .. enemy.district .. "."))
		~= "GDE.Site." .. enemy.district .. "."
	then
		return `{enemy.id}: habitat {enemy.habitat} is not in {enemy.district}`
	end
	if string.sub(enemy.pool, 1, #("GDE.Pool." .. enemy.district .. ".")) ~= "GDE.Pool." .. enemy.district .. "." then
		return `{enemy.id}: pool {enemy.pool} is not in {enemy.district}`
	end
	for _, rare in enemy.rare do
		if not Enemies047.EliteById[rare] then
			return `{enemy.id}: unknown rare variant {rare}`
		end
	end
	return validatePattern(enemy.id, enemy.pattern)
end

-- OB-E-29 config check for one catalog binding: nil when valid, else the problem.
function EnemyFamilies.validateBinding(binding: Enemies047.Binding): string?
	local family = Enemies047.Families[binding.family]
	if not family then
		return `{binding.id}: unknown family {binding.family}`
	end
	if #binding.telegraph == 0 or #binding.counter == 0 then
		return `{binding.id}: needs its bible telegraph and counter`
	end
	local problem = validatePattern(binding.id, binding.pattern)
	if problem then
		return problem
	end
	local pattern = binding.pattern
	if family.flees then
		if not pattern.catch or not pattern.perch or pattern.perch <= 0 or #(pattern.safe or {}) == 0 then
			return `{binding.id}: a fleer needs a perch and a catch area`
		end
	elseif pattern.catch or pattern.perch then
		return `{binding.id}: only a fleer has a perch`
	end
	if pattern.shield and not family.frontal then
		return `{binding.id}: only a guardian shifts its shield`
	end
	return nil
end

return EnemyFamilies
