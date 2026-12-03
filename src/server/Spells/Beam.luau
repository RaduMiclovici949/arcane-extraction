--!strict
-- Beam spells: held channels (Ember Spray cone, Radiant Beam line, Mana
-- Siphon). manaCost and damage are PER SECOND. The client keeps sending
-- where it aims (RequestChannelAim); the server ticks 10 times a second
-- and stops when you release, run out of mana, hit maxDuration, get
-- interrupted or die. Clients draw the beam from the caster's
-- "ChannelSpell" / "ChannelAim" attributes.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local ProjectileMath = require(Shared.Util.Projectile)
local Context = require(script.Parent.Context)

local Beam = {}

local TICK = 0.1
local BODY_RADIUS = 1.5

-- Enemies the beam touches this tick.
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
	local coneCos = if spell.coneAngle then math.cos(math.rad(spell.coneAngle / 2)) else nil
	for _, humanoid in Context.inRadius(origin, reach + BODY_RADIUS) do
		local root = Context.rootOf(humanoid)
		if root and Context.canAffect(ctx, cast.player, humanoid) then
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
			end
		end
	end
	return result
end

function Beam.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local elapsed = 0
	local total = 0
	ctx.startChannel(cast.player, {
		spell = spell,
		tick = function(dt: number): boolean
			if cast.humanoid.Health <= 0 or not cast.root.Parent then
				return false
			end
			total += dt
			if spell.maxDuration and total >= spell.maxDuration then
				return false
			end
			elapsed += dt
			if elapsed < TICK then
				return true
			end
			local step = elapsed
			elapsed = 0
			if
				spell.manaCost > 0
				and not ctx.PlayerState:SpendMana(
					cast.player,
					spell.manaCost * ctx.Gear:Get(cast.player, "manaCost") * step
				)
			then
				ctx.notify(cast.player, Text.get("Beam.OutOfMana"), "info")
				return false
			end
			local aim = ctx.channelAim(cast.player) or cast.aim
			for _, humanoid in targetsOf(ctx, cast, spell, aim) do
				Context.hit(ctx, cast.player, spell, humanoid, { scale = step, skipStatuses = false })
				if spell.manaSteal then
					local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
					if victim then
						ctx.PlayerState:GiveMana(cast.player, ctx.PlayerState:DrainMana(victim, spell.manaSteal * step))
					end
				end
			end
			return true
		end,
	})
	return true
end

return Beam
