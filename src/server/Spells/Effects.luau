--!strict
-- 0.47A shared spell effects used by several kinds (not a handler):
--   patch    : a lingering ground patch (Phoenix Arc wake, Comet of Winter
--              ice, Cinder Step trail) that ticks on enemies inside
--   pattern  : timed shaped strikes (Util/SpellPatterns) with a telegraph
--              every client draws from the same data
--   nodes    : Thunder Relay's node, set off once by the caster's next
--              Storm direct hit near it
-- All timings run on the server; clients only draw (SpellFx facts).

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Spells = require(Shared.Config.Spells)
local SpellPatterns = require(Shared.Util.SpellPatterns)
local Context = require(script.Parent.Context)

local Effects = {}

local PATCH_TICK = 1

---------------------------------------------------------------------------
-- Ground patches
---------------------------------------------------------------------------

-- Spawns one patch at `position` (snapped to the ground when possible).
-- Enemies inside take `wake.dps` and `wake.statuses` once per second, up to
-- `wake.cap` per target over the patch's life. Patches from one cast (a
-- Cinder Step trail) pass one `shared` state: the cap and the once-per-
-- second rate count across all of them, so overlapping patches never stack.
export type PatchShare = { dealt: { [Humanoid]: number }, last: { [Humanoid]: number } }

function Effects.share(): PatchShare
	return {
		dealt = setmetatable({}, { __mode = "k" }) :: any,
		last = setmetatable({}, { __mode = "k" }) :: any,
	}
end

function Effects.patch(
	ctx: Context.Ctx,
	caster: Player,
	spell: Spells.SpellDef,
	position: Vector3,
	wake: Spells.Wake,
	shared: PatchShare?
)
	local ground = Context.groundBelow(position + Vector3.new(0, 2, 0), 12) or position
	local disc = Context.visualPart(
		`{spell.id}Patch`,
		Vector3.new(0.4, wake.radius * 2, wake.radius * 2),
		CFrame.new(ground + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		spell.color,
		0.55
	)
	disc.Shape = Enum.PartType.Cylinder
	ctx.fx(spell.id, "Marker", { position = ground, radius = wake.radius, duration = wake.duration })
	local share = shared or Effects.share()
	local dealt = share.dealt
	local lived, tick = 0, PATCH_TICK -- first tick right away
	local connection: RBXScriptConnection
	connection = RunService.Heartbeat:Connect(function(dt)
		lived += dt
		if lived >= wake.duration then
			connection:Disconnect()
			disc:Destroy()
			return
		end
		tick += dt
		if tick < PATCH_TICK then
			return
		end
		tick -= PATCH_TICK
		for _, humanoid in Context.inRadius(ground, wake.radius + 1.5) do
			local now = os.clock()
			if
				Context.canAffect(ctx, caster, humanoid)
				and now - (share.last[humanoid] or -math.huge) >= PATCH_TICK * 0.9
			then
				share.last[humanoid] = now
				local already = dealt[humanoid] or 0
				local amount = SpellPatterns.capped(wake.dps or 0, already, wake.cap)
				if amount > 0 then
					dealt[humanoid] = already + amount
					Context.hit(ctx, caster, spell, humanoid, { damage = amount, origin = ground, skipStatuses = true })
				end
				for _, status in (wake.statuses or {}) :: { Spells.StatusApply } do
					ctx.Status:Apply(humanoid, status.id, {
						duration = status.duration,
						magnitude = status.magnitude,
						source = caster,
						element = spell.element,
					})
				end
			end
		end
	end)
end

---------------------------------------------------------------------------
-- Timed shaped strikes (Area spells with a `pattern`)
---------------------------------------------------------------------------

-- Facts the client needs to draw every strike's telegraph.
local function strikeFacts(spell: Spells.SpellDef): { { [string]: any } }
	local list = {}
	for _, strike in spell.pattern :: { Spells.Strike } do
		table.insert(list, {
			at = strike.at,
			shape = strike.shape,
			offset = strike.offset,
			radius = strike.radius,
			inner = strike.inner,
			angle = strike.angle,
			width = strike.width,
			length = strike.length,
		})
	end
	return list
end

-- Runs the pattern at `center` facing `facing`. Every target is hit at most
-- once per strike and at most perTargetCap over the whole cast.
function Effects.runPattern(
	ctx: Context.Ctx,
	cast: Context.Cast,
	center: Vector3,
	facing: Vector3,
	onStrike: ((Spells.Strike, { Humanoid }) -> ())?
)
	local spell = cast.spell
	local frame = SpellPatterns.frame(center, facing)
	local budget = Context.budget()
	ctx.fx(spell.id, "Pattern", { frame = frame, strikes = strikeFacts(spell), lead = 0 })
	for _, strike in spell.pattern :: { Spells.Strike } do
		task.delay(strike.at, function()
			local struck: { Humanoid } = {}
			local reach = (strike.radius or strike.length or 0)
				+ (if strike.offset then math.abs(strike.offset[1]) + math.abs(strike.offset[2]) else 0)
				+ 2
			for _, humanoid in Context.inRadius(center, reach) do
				local root = Context.rootOf(humanoid)
				if
					root
					and Context.canAffect(ctx, cast.player, humanoid)
					and SpellPatterns.contains(strike :: any, frame, root.Position)
				then
					Context.hit(ctx, cast.player, spell, humanoid, {
						damage = strike.damage or spell.damage,
						origin = center,
						budget = budget,
						direct = spell.consumeMark ~= nil,
					})
					if strike.dismount and humanoid.Health > 0 then
						local victim = game:GetService("Players"):GetPlayerFromCharacter(humanoid.Parent)
						if victim then
							ctx.Broom:Dismount(victim, nil)
						end
					end
					table.insert(struck, humanoid)
				end
			end
			if onStrike then
				onStrike(strike, struck)
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Thunder Relay nodes
---------------------------------------------------------------------------

type Node = { caster: Player, spell: Spells.SpellDef, position: Vector3, expires: number, part: BasePart }
local nodes: { Node } = {}

function Effects.placeNode(ctx: Context.Ctx, caster: Player, spell: Spells.SpellDef, position: Vector3)
	local spec = spell.node :: { duration: number, radius: number, damage: number }
	local part = Context.visualPart(`{spell.id}Node`, Vector3.one * 1.6, CFrame.new(position), spell.color, 0.1)
	part.Shape = Enum.PartType.Ball
	local node: Node = {
		caster = caster,
		spell = spell,
		position = position,
		expires = os.clock() + spec.duration,
		part = part :: BasePart,
	}
	table.insert(nodes, node)
	ctx.fx(spell.id, "Marker", { position = position, radius = spec.radius, duration = spec.duration })
	task.delay(spec.duration, function()
		part:Destroy()
	end)
end

-- A Storm direct hit by the node's owner within its radius sets it off:
-- one bolt to the nearest OTHER enemy around the node. Never self-triggered
-- by the relay itself.
local function onDirectHit(ctx: Context.Ctx, caster: Player, spell: Spells.SpellDef, humanoid: Humanoid)
	if spell.element ~= "Storm" or spell.node then
		return
	end
	local root = Context.rootOf(humanoid)
	if not root then
		return
	end
	local now = os.clock()
	for i = #nodes, 1, -1 do
		local node = nodes[i]
		if node.expires <= now then
			table.remove(nodes, i)
		elseif node.caster == caster then
			local spec = node.spell.node :: { duration: number, radius: number, damage: number }
			if (root.Position - node.position).Magnitude <= spec.radius then
				table.remove(nodes, i)
				node.part:Destroy()
				local best: Humanoid? = nil
				local bestDistance = math.huge
				for _, other in Context.inRadius(node.position, spec.radius * 2) do
					local otherRoot = Context.rootOf(other)
					if other ~= humanoid and otherRoot and Context.canAffect(ctx, caster, other) then
						local distance = (otherRoot.Position - node.position).Magnitude
						if distance < bestDistance then
							best, bestDistance = other, distance
						end
					end
				end
				if best then
					Context.hit(
						ctx,
						caster,
						node.spell,
						best,
						{ damage = spec.damage, origin = node.position, skipStatuses = true }
					)
					local bestRoot = Context.rootOf(best)
					if bestRoot then
						ctx.fx(node.spell.id, "Chain", { points = { node.position, bestRoot.Position } })
					end
				end
				return
			end
		end
	end
end

function Effects.start(_ctx: Context.Ctx)
	Context.onDirectHit(onDirectHit)
end

return Effects
