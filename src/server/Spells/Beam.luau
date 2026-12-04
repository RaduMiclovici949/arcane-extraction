--!strict
-- Beam spells: held channels (Ember Spray cone, Radiant Beam line, Mana
-- Siphon). manaCost and damage are PER SECOND. The client keeps sending
-- where it aims (RequestChannelAim); the server ticks 10 times a second
-- and stops when you release, run out of mana, hit maxDuration, get
-- interrupted or die. Clients draw the beam from the caster's
-- "ChannelSpell" / "ChannelAim" attributes.
-- 0.47A: maxDuration channels with tickInterval damage ticks, perTargetCap,
-- maxTargets (nearest first), casterSpeed (Focus slow while channeling),
-- turnRate (the beam swings toward your aim at a limited rate), heal
-- (a healing thread to squadmates in the line instead of damage). Beam hits
-- are direct hits (they cash in marks once).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local ProjectileMath = require(Shared.Util.Projectile)
local MasteryRules = require(Shared.Util.MasteryRules)
local Context = require(script.Parent.Context)

local Beam = {}

local TICK = 0.1
local BODY_RADIUS = 1.5

-- Enemies (or, for healing threads, squadmates) the beam touches this tick,
-- nearest first.
local function targetsOf(ctx: Context.Ctx, cast: Context.Cast, spell: Spells.SpellDef, aim: Vector3): { Humanoid }
	local origin = ProjectileMath.castOrigin(cast.root)
	local toAim = aim - origin
	if toAim.Magnitude < 0.01 then
		return {}
	end
	local direction = toAim.Unit
	local range = spell.range :: number
	-- Walls stop the beam
	local wall = workspace:Raycast(origin, direction * range, Context.worldParams({ cast.character :: Instance }))
	local reach = if wall then (wall.Position - origin).Magnitude else range

	local result: { Humanoid } = {}
	local distances: { [Humanoid]: number } = {}
	local coneCos = if spell.coneAngle then math.cos(math.rad(spell.coneAngle / 2)) else nil
	for _, humanoid in Context.inRadius(origin, reach + BODY_RADIUS) do
		local root = Context.rootOf(humanoid)
		local eligible = if spell.heal
			then humanoid ~= cast.humanoid and Context.isAlly(ctx, cast.player, humanoid)
			else Context.canAffect(ctx, cast.player, humanoid)
		if root and eligible then
			local offset = root.Position - origin
			local along = offset:Dot(direction)
			local inside: boolean
			if coneCos then
				inside = offset.Magnitude > 0.01 and offset.Unit:Dot(direction) >= coneCos
			else
				local sideways = (offset - direction * along).Magnitude
				inside = along >= 0 and along <= reach and sideways <= (spell.width or 2) / 2 + BODY_RADIUS
			end
			if inside then
				table.insert(result, humanoid)
				distances[humanoid] = offset.Magnitude
			end
		end
	end
	table.sort(result, function(a, b)
		return distances[a] < distances[b]
	end)
	if spell.maxTargets then
		while #result > spell.maxTargets do
			table.remove(result)
		end
	end
	return result
end

function Beam.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local elapsed = 0
	local total = 0
	local sinceDamage = 0
	local interval = spell.tickInterval or TICK
	local budget = Context.budget()
	local origin0 = ProjectileMath.castOrigin(cast.root)
	local heading = if (cast.aim - origin0).Magnitude > 0.01
		then (cast.aim - origin0).Unit
		else cast.root.CFrame.LookVector
	ctx.startChannel(cast.player, {
		spell = spell,
		tick = function(dt: number): boolean
			if cast.humanoid.Health <= 0 or not cast.root.Parent then
				return false
			end
			total += dt
			-- 0.47A: a timed channel with its own damage ticks lands its last
			-- (partial) tick when it runs out; inherited beams keep the 0.46 rule
			local ending = spell.maxDuration ~= nil and total >= spell.maxDuration
			if ending and not spell.tickInterval then
				return false
			end
			elapsed += dt
			if elapsed < TICK and not ending then
				return true
			end
			local step = elapsed
			elapsed = 0
			local manaGear = ctx.Gear:Get(cast.player, "manaCost", spell.element)
			if spell.manaScale then -- 0.47 G02 mastery x gear, under the StatCaps floor
				manaGear = MasteryRules.costMultiplier(manaGear, spell.manaScale, "manaCost")
			end
			if spell.manaCost > 0 and not ctx.PlayerState:SpendMana(cast.player, spell.manaCost * manaGear * step) then
				ctx.notify(cast.player, Text.get("Beam.OutOfMana"), "info")
				return false
			end
			if spell.casterSpeed then
				ctx.Status:Apply(cast.humanoid, "Focus", { duration = 0.35, magnitude = spell.casterSpeed })
			end
			local aim = ctx.channelAim(cast.player) or cast.aim
			if spell.turnRate then
				local origin = ProjectileMath.castOrigin(cast.root)
				heading = ProjectileMath.steer(heading, aim - origin, spell.turnRate * step)
				aim = origin + heading * (spell.range :: number)
				cast.player:SetAttribute("ChannelAim", aim) -- clients draw the limited swing
			elseif spell.sweep then
				-- 0.47 G02 Prism Sweep: the beam sweeps +-angle around your manual
				-- aim (no auto-aim; walls still stop it); clients draw the swing
				local origin = ProjectileMath.castOrigin(cast.root)
				local swing = math.sin(total / spell.sweep.period * 2 * math.pi) * spell.sweep.angle
				aim = origin + CFrame.Angles(0, math.rad(swing), 0):VectorToWorldSpace(aim - origin)
				cast.player:SetAttribute("ChannelAim", aim)
			end
			sinceDamage += step
			if sinceDamage + 1e-6 < interval and not ending then
				return true
			end
			local scale = sinceDamage
			sinceDamage = 0
			local targets = targetsOf(ctx, cast, spell, aim)
			if spell.heal and #targets == 0 and cast.humanoid.Health > 0 then
				targets = { cast.humanoid } -- Restoring Thread: yourself when no squadmate is in line
			end
			for _, humanoid in targets do
				if spell.heal then
					local already = budget[humanoid] or 0
					local amount = math.min(spell.heal * scale, (spell.perTargetCap or math.huge) - already)
					if amount > 0 then
						budget[humanoid] = already
							+ Context.healed(
								ctx,
								cast.player,
								spell,
								humanoid,
								ctx.Combat:Heal(humanoid, amount, cast.player)
							)
					end
					continue
				end
				Context.hit(
					ctx,
					cast.player,
					spell,
					humanoid,
					{ scale = scale, skipStatuses = false, direct = true, budget = budget }
				)
				if spell.manaSteal then
					local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
					if victim then
						ctx.PlayerState:GiveMana(cast.player, ctx.PlayerState:DrainMana(victim, spell.manaSteal * step))
					end
				end
			end
			return not ending
		end,
	})
	return true
end

return Beam
