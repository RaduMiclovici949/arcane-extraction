--!strict
-- Shield spells: absorb damage for a while (Arcane Ward, Glacial Ward,
-- Stone Skin; CombatService owns shields) or reflect the next projectile
-- (Mirror Shield: the Reflect status, checked by Projectile).

local Context = require(script.Parent.Context)

local Shield = {}

function Shield.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local duration = spell.duration :: number
	if spell.absorb then
		ctx.Combat:AddShield(cast.humanoid, spell.absorb, duration, spell.color)
	end
	if spell.reflect then
		ctx.Status:Apply(
			cast.humanoid,
			"Reflect",
			{ duration = duration, source = cast.player, element = spell.element }
		)
	end
	ctx.fx(spell.id, "Burst", { position = cast.root.Position, radius = 3.5 })
	return true
end

return Shield
