--!strict
-- Zone spells: an area that lasts `duration` (Blizzard, Static Field, Mist
-- Veil, Sanctuary, Gravity Well). A visible sphere marks it.
--   damage + statuses : applied to enemies inside once per second
--   interrupt         : breaks enemies' channels while they're inside
--   blocksVision      : the sphere blocks normal raycasts (guards, aiming)
--                       but not spells (CollisionGroups.SpellVision)
--   blocksProjectiles : no projectile crosses the edge (Objects.crossesBarrier)
--   castPenalty       : enemies who cast inside take that damage (SpellService)
--   pull              : drags enemies toward the center
-- 0.47A shapes and rules (Util/SpellPatterns; clients draw them from the
-- "ZoneShape" fact): innerRadius (safe middle), spokes (rotating lines),
-- lanes (alternating lines), delay (warning first), perTargetCap,
-- maxTargets, rootAfterTicks (root after N ticks in a row, once),
-- firstContactRoot, entryPush (one outward shove), heal + allyCount
-- (healing circle for you and squadmates; overlapping circles don't stack).

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CollisionGroups = require(ReplicatedStorage.Shared.Util.CollisionGroups)
local SpellPatterns = require(ReplicatedStorage.Shared.Util.SpellPatterns)
local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Context = require(script.Parent.Context)
local Objects = require(script.Parent.Objects)
local Area = require(script.Parent.Area)

local Zone = {}

local PULL_TICK = 0.1

-- Healing circles: last time each humanoid was healed by one (no stacking)
local lastCircleHeal: { [Humanoid]: number } = setmetatable({}, { __mode = "k" }) :: any

local function shaped(spell: Spells.SpellDef): boolean
	return spell.innerRadius ~= nil or spell.spokes ~= nil or spell.lanes ~= nil
end

-- Is `position` inside the zone's live area on tick `tickIndex` at `lived` seconds?
local function inside(
	spell: Spells.SpellDef,
	frame: CFrame,
	position: Vector3,
	lived: number,
	tickIndex: number
): boolean
	local duration = spell.duration :: number
	if spell.spokes then
		return SpellPatterns.anyContains(SpellPatterns.spokes(spell.spokes, lived, duration), frame, position)
	elseif spell.lanes then
		return SpellPatterns.anyContains(SpellPatterns.lanes(spell.lanes, tickIndex), frame, position)
	end
	return SpellPatterns.contains(
		{ shape = "Ring", inner = spell.innerRadius or 0, radius = spell.radius :: number },
		frame,
		position
	)
end

-- One damage/status tick on enemies in the live area.
local function damageTick(
	ctx: Context.Ctx,
	cast: Context.Cast,
	frame: CFrame,
	center: Vector3,
	lived: number,
	tickIndex: number,
	state: {
		budget: { [Humanoid]: number },
		streak: { [Humanoid]: number },
		rooted: { [Humanoid]: boolean },
		seen: { [Humanoid]: boolean },
	}
)
	local spell = cast.spell
	local radius = spell.radius :: number
	local candidates: { { humanoid: Humanoid, distance: number } } = {}
	for _, humanoid in Context.inRadius(center, radius + 2) do
		local root = Context.rootOf(humanoid)
		if root and Context.canAffect(ctx, cast.player, humanoid) then
			if inside(spell, frame, root.Position, lived, tickIndex) then
				table.insert(candidates, { humanoid = humanoid, distance = (root.Position - center).Magnitude })
			else
				state.streak[humanoid] = 0
			end
		end
	end
	table.sort(candidates, function(a, b)
		return a.distance < b.distance
	end)
	local limit = math.min(#candidates, spell.maxTargets or #candidates)
	for i = 1, limit do
		local humanoid = candidates[i].humanoid
		Context.hit(ctx, cast.player, spell, humanoid, { origin = center, budget = state.budget })
		local streak = (state.streak[humanoid] or 0) + 1
		state.streak[humanoid] = streak
		local rootSeconds: number? = nil
		if spell.rootAfterTicks and streak >= spell.rootAfterTicks.ticks then
			rootSeconds = spell.rootAfterTicks.duration
		elseif spell.firstContactRoot and not state.seen[humanoid] then
			rootSeconds = spell.firstContactRoot
		end
		if rootSeconds and not state.rooted[humanoid] then
			state.rooted[humanoid] = true
			ctx.Status:Apply(humanoid, "Root", {
				duration = rootSeconds,
				source = cast.player,
				element = spell.element,
			})
		end
		if spell.entryPush and not state.seen[humanoid] then
			local root = Context.rootOf(humanoid)
			if root then
				local away = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z)
				if away.Magnitude > 0.01 then
					ctx.impulse(humanoid, away.Unit * spell.entryPush + Vector3.new(0, 8, 0))
				end
			end
		end
		state.seen[humanoid] = true
	end
end

-- One healing tick for the caster and the nearest squadmates inside.
local function healTick(ctx: Context.Ctx, cast: Context.Cast, center: Vector3, budget: { [Humanoid]: number })
	local spell = cast.spell
	local radius = spell.radius :: number
	local targets: { Humanoid } = {}
	local selfRoot = Context.rootOf(cast.humanoid)
	if cast.humanoid.Health > 0 and selfRoot and (selfRoot.Position - center).Magnitude <= radius + 1.5 then
		table.insert(targets, cast.humanoid)
	end
	for _, ally in Context.nearbyAllies(ctx, cast.player, center, radius + 1.5, spell.allyCount or 0) do
		table.insert(targets, ally)
	end
	local now = os.clock()
	for _, humanoid in targets do
		if now - (lastCircleHeal[humanoid] or -math.huge) >= 0.9 then
			local already = budget[humanoid] or 0
			local amount = SpellPatterns.capped(spell.heal :: number, already, spell.perTargetCap)
			if amount > 0 then
				lastCircleHeal[humanoid] = now
				budget[humanoid] = already
					+ Context.healed(ctx, cast.player, spell, humanoid, ctx.Combat:Heal(humanoid, amount, cast.player))
			end
		end
	end
end

function Zone.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local found, reason = Area.centerOf(cast)
	if not found then
		return false, reason
	end
	local center: Vector3 = found
	local radius = spell.radius :: number
	local duration = spell.duration :: number
	local isShaped = shaped(spell)
	local legacyFree = spell.maxTargets ~= nil
		or spell.rootAfterTicks ~= nil
		or spell.firstContactRoot ~= nil
		or spell.entryPush ~= nil
		or spell.perTargetCap ~= nil
	local frame = SpellPatterns.frame(center, cast.aim - cast.root.Position)
	local delay = spell.delay or 0
	if isShaped or delay > 0 then
		ctx.fx(spell.id, "ZoneShape", {
			frame = frame,
			delay = delay,
			duration = duration,
			radius = radius,
			inner = spell.innerRadius,
			spokes = spell.spokes,
			lanes = spell.lanes,
		})
	end
	local sphere = Context.visualPart(
		spell.id,
		Vector3.one * radius * 2,
		CFrame.new(center),
		spell.color,
		if spell.blocksVision then 0.15 elseif isShaped then 1 else 0.75
	)
	sphere.Shape = Enum.PartType.Ball
	sphere.Material = if spell.blocksVision then Enum.Material.SmoothPlastic else Enum.Material.ForceField
	if spell.blocksVision then
		sphere.CanQuery = true -- blocks guard line of sight and aiming...
		sphere.CollisionGroup = CollisionGroups.SpellVision -- ...but not spells
	end

	local connection: RBXScriptConnection? = nil
	local entry: Objects.Entry = {
		kind = "Zone",
		spellId = spell.id,
		owner = cast.player,
		position = center,
		radius = radius,
		blocksProjectiles = spell.blocksProjectiles,
		castPenalty = spell.castPenalty,
		destroy = function()
			if connection then
				connection:Disconnect()
			end
			sphere:Destroy()
		end,
	}
	local remove = Objects.add(entry)
	-- 0.47 G02 Moving Mist / Pilgrim Light: the zone drifts along the cast
	-- direction at a capped pace (its sphere, barrier and ticks move with it)
	local drift = spell.drift
	local driftDirection = Vector3.zero
	if drift then
		local look = cast.aim - cast.root.Position
		local flat = Vector3.new(look.X, 0, look.Z)
		driftDirection = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	end
	local drifted = 0

	local ticks = spell.damage ~= nil or spell.statuses ~= nil or spell.interrupt == true
	local tickElapsed = 1 -- first tick right away
	local tickIndex = 0
	local pullElapsed = 0
	local lived = -delay -- negative while the warning shows
	local state = {
		budget = Context.budget(),
		streak = setmetatable({}, { __mode = "k" }) :: any,
		rooted = setmetatable({}, { __mode = "k" }) :: any,
		seen = setmetatable({}, { __mode = "k" }) :: any,
	}
	connection = RunService.Heartbeat:Connect(function(dt)
		lived += dt
		if lived >= duration then
			remove()
			return
		end
		if lived < 0 then
			return -- still telegraphing
		end
		if drift and drifted < drift.max then
			local step = math.min(drift.speed * dt, drift.max - drifted)
			drifted += step
			center += driftDirection * step
			frame = SpellPatterns.frame(center, cast.aim - cast.root.Position)
			sphere.Position = center
			entry.position = center
		end
		if ticks or spell.heal then
			tickElapsed += dt
			if tickElapsed >= 1 then
				tickElapsed -= 1
				if spell.heal then
					healTick(ctx, cast, center, state.budget)
				end
				if ticks and not isShaped and not legacyFree then
					-- inherited zones keep their exact 0.46 rule (sphere radius)
					Context.hitRadius(ctx, cast.player, spell, center, radius, { origin = center })
				elseif ticks then
					damageTick(ctx, cast, frame, center, lived, tickIndex, state)
				end
				tickIndex += 1
			end
		end
		if spell.pull then
			pullElapsed += dt
			if pullElapsed >= PULL_TICK then
				pullElapsed = 0
				for _, humanoid in Context.inRadius(center, radius) do
					local root = Context.rootOf(humanoid)
					if root and Context.canAffect(ctx, cast.player, humanoid) then
						local toCenter = center - root.Position
						local flat = Vector3.new(toCenter.X, 0, toCenter.Z)
						if spell.orbit and flat.Magnitude > 0.01 then
							-- 0.47 G02 Orbit Well: around the center, drawn onto the orbit
							local inward = flat.Unit
							local tangent = Vector3.new(-inward.Z, 0, inward.X)
							local correction = math.clamp((flat.Magnitude - spell.orbit) / spell.orbit, -1, 1)
							ctx.impulse(humanoid, (tangent + inward * correction).Unit * spell.pull)
							Context.report(ctx, cast.player, spell, "control", humanoid)
						elseif flat.Magnitude > 1.5 then
							ctx.impulse(humanoid, flat.Unit * spell.pull)
							Context.report(ctx, cast.player, spell, "control", humanoid)
						end
					end
				end
			end
		end
	end)
	return true
end

return Zone
