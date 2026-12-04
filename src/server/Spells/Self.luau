--!strict
-- Self spells: statuses on the caster (Night Eyes, Vanish, Frozen Tomb,
-- Feather Fall, Cat Form, Glamour), Overcharge's free casts, and heals that
-- may go to a squadmate you aim at (allyTarget: Regrowth).
-- 0.47A: heal (Mercy Touch: instant, no overheal), cleanse + allyCount
-- (Purity Wave: one harmful status from you and the nearest squadmates),
-- retaliate (Searing Halo) and restoreAfterHit (Spectral Exchange), both
-- run by Spells/Reactive while their status lasts.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)
local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local Context = require(script.Parent.Context)
local Reactive = require(script.Parent.Reactive)

local Self = {}

-- Statuses a cleanse never removes: being downed and the Cursed Idol's
-- weight come from game state, not from a spell.
local NOT_CLEANSABLE = { Downed = true, CurseWeight = true }

-- Removes one harmful status (hard crowd control first). True if it did.
local function cleanseOne(ctx: Context.Ctx, humanoid: Humanoid): boolean
	local best: string? = nil
	for id, def in Statuses do
		if def.negative and not NOT_CLEANSABLE[id] and ctx.Status:Has(humanoid, id) then
			if
				not best
				or (def.hardCC and not Statuses[best].hardCC)
				or (def.hardCC == Statuses[best].hardCC and id < best)
			then
				best = id
			end
		end
	end
	if best then
		ctx.Status:Remove(humanoid, best)
		return true
	end
	return false
end

local function carriesCursed(ctx: Context.Ctx, player: Player): boolean
	for _, item in ctx.Inventory:GetCarried(player) do
		local template = Items[item.id]
		if template and template.cursed and not item.cleansed then
			return true
		end
	end
	return false
end

function Self.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	if spell.id == "Vanish" and carriesCursed(ctx, cast.player) then
		return false, "Cursed" -- cursed items glow; you can't hide while carrying one
	end
	local target = if spell.allyTarget then Context.allyTarget(ctx, cast) else cast.humanoid
	-- 0.47 G02: healing over time on a target that is really hurt is a meaningful use
	if target.Health < target.MaxHealth then
		for _, status in (spell.statuses or {}) :: { any } do
			if status.id == "Regen" then
				Context.report(ctx, cast.player, spell, "heal", target)
			end
		end
	end
	Context.applyStatuses(ctx, cast.player, spell, target)
	if spell.heal then
		Context.healed(ctx, cast.player, spell, target, ctx.Combat:Heal(target, spell.heal, cast.player))
	end
	if spell.cleanse then
		local targets = { target }
		if spell.allyCount then
			for _, ally in
				Context.nearbyAllies(ctx, cast.player, cast.root.Position, spell.range or 20, spell.allyCount)
			do
				table.insert(targets, ally)
			end
		end
		for _, humanoid in targets do
			for _ = 1, spell.cleanse do
				if cleanseOne(ctx, humanoid) then
					Context.report(ctx, cast.player, spell, "heal", humanoid) -- 0.47 G02
				end
			end
		end
	end
	if spell.retaliate then
		Reactive.addHalo(target, cast.player, spell)
	end
	if spell.restoreAfterHit then
		Reactive.addExchange(target, spell)
	end
	if spell.freeCasts then
		ctx.PlayerState:GrantFreeCasts(cast.player, spell.freeCasts, spell.regenPause or 0)
	end
	local root = Context.rootOf(target)
	if root then
		ctx.fx(spell.id, "Burst", { position = root.Position, radius = 3 })
	end
	if spell.id == "FrozenTomb" then
		-- Ice block around the caster while it lasts (placeholder look)
		local block = Context.visualPart("FrozenTomb", Vector3.new(5, 7, 5), cast.root.CFrame, spell.color, 0.4)
		block.Material = Enum.Material.Ice
		task.delay(spell.statuses and spell.statuses[1].duration or 3, function()
			block:Destroy()
		end)
	end
	return true
end

return Self
