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
local Spells = require(Shared.Config.Spells)
local ProjectileMath = require(Shared.Util.Projectile)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)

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
}

local Projectile = {}

local live: { Live } = {}
local Gear: any -- GearService, set in start()
local reflectSeq = 0

local HOMING_CONE = math.cos(math.rad(45))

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
	reflected: boolean
)
	table.insert(live, {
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
		range = (spell.range :: number) * Gear:Get(caster, "projectileRange"),
		extraJumps = Gear:Get(caster, "chainJumps"),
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
	local ignore = { cast.character :: Instance }
	if spell.pellets then
		for i, pelletDirection in
			ProjectileMath.pelletDirections(direction, spell.pellets.count, spell.pellets.spread, cast.seq)
		do
			spawn(cast.player, spell, origin, pelletDirection, cast.seq, i, ignore, target, false)
		end
	else
		spawn(cast.player, spell, origin, direction, cast.seq, nil, ignore, target, false)
	end
	SpellCast:FireAllClients(cast.player, spell.id, origin, direction, cast.seq, if target then target.Parent else nil)
	return true
end

-- Where the projectile is after `elapsed` (straight or arc), or nil for homing.
local function pathPosition(p: Live, elapsed: number): Vector3
	local spell = p.spell
	if spell.gravity then
		return ProjectileMath.arcPositionAt(p.origin, p.direction, spell.speed :: number, spell.gravity, elapsed)
	end
	return ProjectileMath.positionAt(p.origin, p.direction, spell.speed :: number, elapsed)
end

local function chainFrom(ctx: Context.Ctx, p: Live, first: Humanoid)
	local chain = p.spell.chain
	if not chain then
		return
	end
	local points = { (Context.rootOf(first) :: BasePart).Position }
	local hit: { [Humanoid]: boolean } = { [first] = true }
	local current = first
	for jump = 1, chain.jumps + p.extraJumps do
		local from = Context.rootOf(current)
		if not from then
			break
		end
		local nextTarget: Humanoid? = nil
		local nearest = chain.range
		for _, humanoid in Context.inRadius(from.Position, chain.range) do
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
		Context.hit(ctx, p.caster, p.spell, nextTarget, { damage = chain.damage[jump] or chain.damage[#chain.damage] })
		table.insert(points, (Context.rootOf(nextTarget) :: BasePart).Position)
		current = nextTarget
	end
	if #points > 1 then
		ctx.fx(p.spell.id, "Chain", { points = points })
	end
end

-- Returns true if the projectile is done.
local function impact(ctx: Context.Ctx, p: Live, position: Vector3, humanoid: Humanoid?): boolean
	local spell = p.spell
	if humanoid then
		-- Mirror Shield: send it back once
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		if victim and victim ~= p.caster and not p.reflected and ctx.Status:Has(humanoid, "Reflect") then
			ctx.Status:Remove(humanoid, "Reflect")
			reflectSeq -= 1
			local back = -p.direction
			ctx.fx(spell.id, "Reflect", { position = position })
			spawn(victim, spell, position, back, reflectSeq, nil, { humanoid.Parent :: Instance }, nil, true)
			SpellCast:FireAllClients(victim, spell.id, position, back, reflectSeq, nil)
			return true
		end
	end
	if spell.impactRadius then
		Context.hitRadius(ctx, p.caster, spell, position, spell.impactRadius)
		ctx.fx(spell.id, "Burst", { position = position, radius = spell.impactRadius })
	elseif humanoid and not p.hitAlready[humanoid] and Context.canAffect(ctx, p.caster, humanoid) then
		p.hitAlready[humanoid] = true
		Context.hit(ctx, p.caster, spell, humanoid)
		chainFrom(ctx, p, humanoid)
	end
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
		else
			local result = workspace:Spherecast(from, spell.radius :: number, to - from, p.params)
			if result then
				local humanoid = Context.humanoidOf(result.Instance)
				hitSomething = humanoid ~= nil
				endPoint = result.Position
				finished = impact(ctx, p, result.Position, humanoid)
				to = result.Position
			end
		end
		p.position = to
		p.elapsed = nextElapsed
		if not finished and nextElapsed >= range / speed then
			finished = true
			if spell.impactRadius then
				impact(ctx, p, to, nil) -- bombs go off where they land
			end
		end
		if finished then
			SpellEnded:FireAllClients(p.caster, p.seq, endPoint, hitSomething, p.pellet)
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
