--!strict
-- Shield spells: absorb damage for a while (Arcane Ward, Glacial Ward,
-- Stone Skin; CombatService owns shields) or reflect the next projectile
-- (Mirror Shield: the Reflect status, checked by Projectile).
-- 0.47A additions (all data in Config/Spells):
--   allyTarget        : may go on a squadmate you aim at (Solar Aegis)
--   major             : refuses to stack with another major shield
--   selfSlow          : the warded wizard is slowed while it lasts (Braced)
--   onBreak           : when a HIT breaks it (not when it expires): damage
--                       around you (Cinder Guard), slow the attacker
--                       (Hoarfrost Mantle), leave a harmless decoy (Umbral Screen)
--   onProjectileAbsorb: first spell projectile it soaks hastes you (Cyclone Ward)
--   ward              : incoming spell projectiles lose a share (Spells/Reactive)

local Text = require(game:GetService("ReplicatedStorage").Shared.Util.Text)
local Context = require(script.Parent.Context)
local Reactive = require(script.Parent.Reactive)

local Shield = {}

local PROJECTILE_DELIVERY = { Projectile = true, Status = true }

local function breakEffects(ctx: Context.Ctx, cast: Context.Cast, target: Humanoid): ((info: any) -> ())?
	local spell = cast.spell
	local spec = spell.onBreak
	if not spec then
		return nil
	end
	return function(info: any)
		local root = Context.rootOf(target)
		if not root or target.Health <= 0 then
			return
		end
		if spec.damage and spec.radius then
			for _, enemy in Context.inRadius(root.Position, spec.radius) do
				if enemy ~= target and Context.canAffect(ctx, cast.player, enemy) then
					Context.hit(
						ctx,
						cast.player,
						spell,
						enemy,
						{ damage = spec.damage, origin = root.Position, skipStatuses = true }
					)
				end
			end
			ctx.fx(spell.id, "Burst", { position = root.Position, radius = spec.radius })
		end
		if spec.slow and info.source then
			-- the wizard who broke it, if still close (shared slow rules)
			local attacker = (info.source :: Player).Character
			local attackerHumanoid = attacker and attacker:FindFirstChildOfClass("Humanoid")
			local attackerRoot = attackerHumanoid and Context.rootOf(attackerHumanoid)
			if
				attackerHumanoid
				and attackerRoot
				and (attackerRoot.Position - root.Position).Magnitude <= (spec.radius or 12)
				and Context.canAffect(ctx, cast.player, attackerHumanoid)
			then
				ctx.Status:Apply(attackerHumanoid, "Slow", {
					duration = spec.slowSeconds or 1,
					magnitude = spec.slow,
					source = cast.player,
					element = spell.element,
				})
			end
		end
		if spec.decoy then
			Reactive.decoy(ctx, spell, root.Position, spec.decoy)
		end
	end
end

local function absorbEffect(ctx: Context.Ctx, cast: Context.Cast, target: Humanoid): ((info: any, used: number) -> ())?
	local spec = cast.spell.onProjectileAbsorb
	local used = false
	return function(info: any, amount: number)
		-- 0.47 G02: a shield that absorbed real hostile damage was a meaningful use
		if amount > 0 and info.source ~= cast.player and info.cause ~= "a fall" then
			Context.report(ctx, cast.player, cast.spell, "shield", target)
		end
		if not spec or used or not PROJECTILE_DELIVERY[info.delivery or ""] then
			return
		end
		used = true
		ctx.Status:Apply(target, "Haste", { duration = spec.duration, magnitude = spec.speed, source = cast.player })
	end
end

function Shield.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local duration = spell.duration :: number
	local target = if spell.allyTarget then Context.allyTarget(ctx, cast) else cast.humanoid
	if spell.absorb then
		local ok = ctx.Combat:AddShield(target, spell.absorb, duration, spell.color, {
			major = spell.major,
			onBreak = breakEffects(ctx, cast, target),
			onAbsorb = absorbEffect(ctx, cast, target),
		})
		if not ok then
			ctx.notify(cast.player, Text.get("Spell.ShieldActive"), "info")
			return false, "ShieldActive"
		end
	end
	if spell.selfSlow then
		ctx.Status:Apply(target, "Braced", { duration = duration, magnitude = spell.selfSlow, source = cast.player })
	end
	if spell.ward then
		Reactive.addWard(target, spell)
	end
	if spell.reflect then
		ctx.Status:Apply(target, "Reflect", { duration = duration, source = cast.player, element = spell.element })
	end
	local root = Context.rootOf(target)
	ctx.fx(spell.id, "Burst", { position = if root then root.Position else cast.root.Position, radius = 3.5 })
	return true
end

return Shield
