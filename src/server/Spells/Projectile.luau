--!strict
-- Projectile and Status spells: simulated on the server every frame (the
-- client only draws them, from SpellCast/SpellEnded facts).
--
--   straight / gravity arc : closed-form path (Util/Projectile), so the
--                            client's prediction matches exactly
--   homing                 : steers toward a target chosen at cast time
--   pellets                : several projectiles, spread derived from seq
--   pierce / chain / impactRadius / breach : see Config/Spells
--   Mirror Shield          : a target with the Reflect status sends it back
--   Sanctuary              : crossing a dome's edge stops it

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Spells = require(Shared.Config.Spells)
local ProjectileMath = require(Shared.Util.Projectile)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)
local Effects = require(script.Parent.Effects)

local SpellCast = Net.get("SpellCast")
local SpellEnded = Net.get("SpellEnded")

type Live = {
	caster: Player,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3, -- initial (straight/arc) or current (homing)
	position: Vector3,
	elapsed: number,
	seq: number,
	pellet: number?,
	params: RaycastParams,
	ignore: { Instance },
	pierceLeft: number,
	hitAlready: { [Humanoid]: boolean },
	target: Humanoid?, -- homing
	reflected: boolean,
	range: number, -- spell range x gear (Oak Wand)
	extraJumps: number, -- gear chain jumps (Stormcaller Rod)
	hits: number, -- 0.47A: targets hit so far (falloff, firstStatusesOnly)
	landed: boolean, -- 0.47A: wake / node already placed
	result: string?, -- 0.48 WP04: how the last impact ended (FeedbackRules.outcome)
	levelAt: number?, -- 0.49 F5: a downward shot flies level past its aim point
}

local Projectile = {}

local live: { Live } = {}
local Gear: any -- GearService, set in start()
local reflectSeq = 0

local HOMING_CONE = math.cos(math.rad(45))

-- 0.47 G02: the reflecting shield spell (Mirror Shield), credited when it
-- sends a projectile back
local REFLECT_SPELL: Spells.SpellDef? = nil
for _, def in Spells do
	if def.reflect then
		REFLECT_SPELL = def
	end
end

local function makeParams(ignore: { Instance }): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	params.CollisionGroup = CollisionGroups.Projectile -- passes through ghosts and smoke
	return params
end

-- Nearest enemy in front of the caster, for homing spells.
local function pickTarget(
	ctx: Context.Ctx,
	caster: Player,
	origin: Vector3,
	direction: Vector3,
	range: number
): Humanoid?
	local best: Humanoid? = nil
	local bestDistance = range
	for _, humanoid in Context.allHumanoids() do
		local root = Context.rootOf(humanoid)
		if root and Context.canAffect(ctx, caster, humanoid) then
			local offset = root.Position - origin
			local distance = offset.Magnitude
			if distance > 0.1 and distance < bestDistance and offset.Unit:Dot(direction) >= HOMING_CONE then
				best = humanoid
				bestDistance = distance
			end
		end
	end
	return best
end

local function spawn(
	caster: Player,
	spell: Spells.SpellDef,
	origin: Vector3,
	direction: Vector3,
	seq: number,
	pellet: number?,
	ignore: { Instance },
	target: Humanoid?,
	reflected: boolean,
	levelAt: number?
)
	table.insert(live, {
		levelAt = levelAt,
		caster = caster,
		spell = spell,
		origin = origin,
		direction = direction,
		position = origin,
		elapsed = 0,
		seq = seq,
		pellet = pellet,
		params = makeParams(ignore),
		ignore = ignore,
		pierceLeft = spell.pierce or 0,
		hitAlready = {},
		target = target,
		reflected = reflected,
		range = (spell.range :: number) * Gear:Get(caster, "projectileRange", spell.element),
		extraJumps = Gear:Get(caster, "chainJumps"),
		hits = 0,
		landed = false,
	})
end

function Projectile.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local origin = ProjectileMath.castOrigin(cast.root)
	local toAim = cast.aim - origin
	if toAim.Magnitude < 0.01 then
		return false, "BadAim"
	end
	local direction = toAim.Unit
	local target = if spell.homing then pickTarget(ctx, cast.player, origin, direction, spell.range :: number) else nil
	-- 0.47 G02 Orbit Break: a homing shot with a target launches off its
	-- heading (alternating sides) and its own homing curves it back
	if spell.curve and target then
		local side = if cast.seq % 2 == 0 then 1 else -1
		direction = CFrame.Angles(0, math.rad(spell.curve * side), 0):VectorToWorldSpace(direction)
	end
	local ignore = { cast.character :: Instance }
	local levelAt = if spell.gravity or spell.homing then nil else ProjectileMath.levelDistance(origin, cast.aim)
	if spell.pellets then
		for i, pelletDirection in
			ProjectileMath.pelletDirections(direction, spell.pellets.count, spell.pellets.spread, cast.seq)
		do
			spawn(cast.player, spell, origin, pelletDirection, cast.seq, i, ignore, target, false, levelAt)
		end
	else
		spawn(cast.player, spell, origin, direction, cast.seq, nil, ignore, target, false, levelAt)
	end
	SpellCast:FireAllClients(
		cast.player,
		spell.id,
		origin,
		direction,
		cast.seq,
		if target then target.Parent else nil,
		levelAt
	)
	return true
end

-- Where the projectile is after `elapsed` (straight or arc), or nil for homing.
local function pathPosition(p: Live, elapsed: number): Vector3
	local spell = p.spell
	if spell.gravity then
		return ProjectileMath.arcPositionAt(p.origin, p.direction, spell.speed :: number, spell.gravity, elapsed)
	end
	return ProjectileMath.positionAt(p.origin, p.direction, spell.speed :: number, elapsed, p.levelAt)
end

local function chainFrom(ctx: Context.Ctx, p: Live, first: Humanoid)
	local chain = p.spell.chain
	if not chain then
		return
	end
	local points = { (Context.rootOf(first) :: BasePart).Position }
	local hit: { [Humanoid]: boolean } = { [first] = true }
	local current = first
	local lastJump = chain.jumps + p.extraJumps
	for jump = 1, lastJump do
		local from = Context.rootOf(current)
		if not from then
			break
		end
		-- 0.47 G02 Storm Relay: the final jump reaches further, for less
		local final = jump == lastJump and chain.finalRange ~= nil
		local reach = if final then chain.finalRange :: number else chain.range
		local nextTarget: Humanoid? = nil
		local nearest = reach
		for _, humanoid in Context.inRadius(from.Position, reach) do
			local root = Context.rootOf(humanoid)
			if root and not hit[humanoid] and Context.canAffect(ctx, p.caster, humanoid) then
				local distance = (root.Position - from.Position).Magnitude
				if distance <= nearest then
					nextTarget = humanoid
					nearest = distance
				end
			end
		end
		if not nextTarget then
			break
		end
		hit[nextTarget] = true
		local jumpDamage = chain.damage[jump] or chain.damage[#chain.damage]
		if final then
			jumpDamage *= chain.finalScale or 1
		end
		Context.hit(ctx, p.caster, p.spell, nextTarget, { damage = jumpDamage })
		table.insert(points, (Context.rootOf(nextTarget) :: BasePart).Position)
		current = nextTarget
	end
	if #points > 1 then
		ctx.fx(p.spell.id, "Chain", { points = points })
	end
end

-- 0.47A Forked Javelin: side arcs from the first target to the nearest
-- other enemies (each hit once, never the first target again).
local function forkFrom(ctx: Context.Ctx, p: Live, first: Humanoid)
	local fork = p.spell.fork
	local from = Context.rootOf(first)
	if not fork or not from then
		return
	end
	local candidates: { { humanoid: Humanoid, distance: number, position: Vector3 } } = {}
	for _, humanoid in Context.inRadius(from.Position, fork.range) do
		local root = Context.rootOf(humanoid)
		if root and humanoid ~= first and not p.hitAlready[humanoid] and Context.canAffect(ctx, p.caster, humanoid) then
			table.insert(
				candidates,
				{ humanoid = humanoid, distance = (root.Position - from.Position).Magnitude, position = root.Position }
			)
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	for i = 1, math.min(fork.count, #candidates) do
		local target = candidates[i]
		p.hitAlready[target.humanoid] = true
		Context.hit(ctx, p.caster, p.spell, target.humanoid, { damage = fork.damage, skipStatuses = true })
		ctx.fx(p.spell.id, "Chain", { points = { from.Position, target.position } })
	end
end

-- 0.47A: what a projectile leaves where it first lands (wake patch, relay node).
local function land(ctx: Context.Ctx, p: Live, position: Vector3, onTarget: boolean)
	if p.landed then
		return
	end
	p.landed = true
	local spell = p.spell
	-- 0.47 G02: Ember Wake lands only on a valid target hit, Splinter Frost only on terrain
	local wakeHere = spell.wakeOn == nil
		or (spell.wakeOn == "Hit" and onTarget)
		or (spell.wakeOn == "Terrain" and not onTarget)
	if spell.wake and wakeHere then
		Effects.patch(ctx, p.caster, spell, position, spell.wake)
	end
	if spell.node then
		Effects.placeNode(ctx, p.caster, spell, position)
	end
end

-- 0.47A Living Bastion / Glacier Sentinel: spells chip a wall's structure.
local function chipStructure(instance: Instance?, spell: Spells.SpellDef)
	local hp = instance and instance:GetAttribute("StructureHP")
	if instance and type(hp) == "number" then
		instance:SetAttribute("StructureHP", hp - math.max(spell.damage or 0, 5))
	end
end

-- Returns true if the projectile is done.
local function impact(ctx: Context.Ctx, p: Live, position: Vector3, humanoid: Humanoid?, instance: Instance?): boolean
	local spell = p.spell
	if humanoid then
		-- Mirror Shield: send it back once
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		if victim and victim ~= p.caster and not p.reflected and ctx.Status:Has(humanoid, "Reflect") then
			ctx.Status:Remove(humanoid, "Reflect")
			reflectSeq -= 1
			local back = -p.direction
			ctx.fx(spell.id, "Reflect", { position = position })
			p.result = "reflect"
			spawn(victim, spell, position, back, reflectSeq, nil, { humanoid.Parent :: Instance }, nil, true)
			SpellCast:FireAllClients(victim, spell.id, position, back, reflectSeq, nil)
			if REFLECT_SPELL then
				Context.report(ctx, victim, REFLECT_SPELL, "shield", humanoid) -- 0.47 G02
			end
			return true
		end
	end
	if not humanoid then
		chipStructure(instance, spell)
	end
	p.result = if spell.impactRadius then "blast" elseif humanoid then "blocked" else "surface"
	if spell.impactRadius then
		Context.hitRadius(ctx, p.caster, spell, position, spell.impactRadius)
		ctx.fx(spell.id, "Burst", { position = position, radius = spell.impactRadius })
		local ring = spell.impactRing
		if ring then
			-- Solar Rupture: the outer band takes less, and nobody is hit twice
			for _, target in Context.inRadius(position, ring.outer) do
				local root = Context.rootOf(target)
				if
					root
					and (root.Position - position).Magnitude > ring.inner
					and Context.canAffect(ctx, p.caster, target)
				then
					Context.hit(ctx, p.caster, spell, target, { damage = ring.damage, origin = position })
				end
			end
			ctx.fx(spell.id, "Burst", { position = position, radius = ring.outer })
		end
	elseif humanoid and not p.hitAlready[humanoid] and Context.canAffect(ctx, p.caster, humanoid) then
		p.hitAlready[humanoid] = true
		p.hits += 1
		p.result = "hit"
		local falloff = spell.falloff
		Context.hit(ctx, p.caster, spell, humanoid, {
			damage = if falloff then falloff[p.hits] or falloff[#falloff] else nil,
			direct = true,
			skipStatuses = spell.firstStatusesOnly == true and p.hits > 1,
		})
		chainFrom(ctx, p, humanoid)
		forkFrom(ctx, p, humanoid)
	elseif humanoid and not p.hitAlready[humanoid] then
		Context.offerCrime(ctx, p.caster, humanoid) -- 0.49 F5: ask, don't fizzle silently
	end
	land(ctx, p, position, humanoid ~= nil and p.hitAlready[humanoid] == true)
	if spell.breach and ctx.BreakIn then
		ctx.BreakIn:BreachNear(p.caster, position, spell.impactRadius or 4)
	end
	if humanoid and p.pierceLeft > 0 and not spell.impactRadius then
		p.pierceLeft -= 1
		table.insert(p.ignore, humanoid.Parent :: Instance)
		p.params.FilterDescendantsInstances = p.ignore
		return false
	end
	return true
end

local function step(ctx: Context.Ctx, dt: number)
	for i = #live, 1, -1 do
		local p = live[i]
		local spell = p.spell
		local speed = spell.speed :: number
		local range = p.range
		local nextElapsed = math.min(p.elapsed + dt, range / speed)
		local from = p.position
		local to: Vector3
		if spell.homing and not spell.gravity then
			local target = p.target
			local targetRoot = if target and target.Health > 0 then Context.rootOf(target) else nil
			if targetRoot then
				p.direction = ProjectileMath.steer(p.direction, targetRoot.Position - from, spell.homing * dt)
			end
			to = from + p.direction * speed * (nextElapsed - p.elapsed)
		else
			to = pathPosition(p, nextElapsed)
		end

		local finished = false
		local endPoint = to
		local hitSomething = false
		if Objects.crossesBarrier(from, to) then
			finished = true
			endPoint = from
			p.result = "barrier"
		else
			local result = workspace:Spherecast(from, spell.radius :: number, to - from, p.params)
			if result then
				local humanoid = Context.humanoidOf(result.Instance)
				hitSomething = humanoid ~= nil
				endPoint = result.Position
				finished = impact(ctx, p, result.Position, humanoid, result.Instance)
				to = result.Position
			end
		end
		p.position = to
		p.elapsed = nextElapsed
		if not finished and nextElapsed >= range / speed then
			finished = true
			p.result = if spell.impactRadius then "blast" else "expire"
			if spell.impactRadius then
				impact(ctx, p, to, nil) -- bombs go off where they land
			end
		end
		if finished then
			-- 0.48 WP04 (Feedback048): a 6th fact, how it ended (hit = the target was
			-- really affected), so the client never draws a false hit
			local result = if FeatureFlags.isEnabled("Feedback048") then p.result else nil
			SpellEnded:FireAllClients(p.caster, p.seq, endPoint, hitSomething, p.pellet, result)
			table.remove(live, i)
		end
	end
end

function Projectile.start(ctx: Context.Ctx)
	Gear = ctx.Gear
	RunService.Heartbeat:Connect(function(dt)
		step(ctx, dt)
	end)
	Players.PlayerRemoving:Connect(function(player)
		for i = #live, 1, -1 do
			if live[i].caster == (player :: Player) then
				table.remove(live, i)
			end
		end
	end)
end

return Projectile
