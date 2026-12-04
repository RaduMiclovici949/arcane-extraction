--!strict
-- Single-use spells: the equipped tome burns when it triggers.
--   Phoenix : passive while in your loadout. A lethal hit leaves you at
--             reviveHealth instead (CombatService death-prevention hook).
--             Casting it does nothing.
--   Recall  : a `channelSeconds` channel, then you extract from where you
--             stand. Taking damage interrupts it (the tome is kept).
-- FA-0.47-13 (OB-G-13 / OB-G-15), with SpellMastery047 on:
--   * Phoenix runs the owner's equipped mastery definition (ctx.resolve):
--     reviveHealth, then `rebirth.hidden` seconds Invisible (Quiet Ash) or
--     `rebirth.revealed` seconds Revealed (Bright Return).
--   * Recall: `graceHits` heavy hits the channel holds through (Quiet Circle),
--     `channelReveal` = Revealed while channeling (Swift Circle).
--   * Meaningful use (mastery): a rebirth from a hostile lethal hit (not your
--     own, not a fall); a Recall that was started under a real threat and
--     completes. Never the cast alone.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Text = require(ReplicatedStorage.Shared.Util.Text)
local Context = require(script.Parent.Context)

local SingleUse = {}

local function recall(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	if not ctx.Raid:IsInRun(cast.player) or not ctx.State then
		return false, "NotInRun"
	end
	local seconds = spell.channelSeconds or 10
	local threatened = ctx.underThreat ~= nil and ctx.underThreat(cast.player)
	if spell.channelReveal then
		ctx.Status:Apply(cast.humanoid, "Revealed", { duration = seconds, source = cast.player })
	end
	ctx.startChannel(cast.player, {
		spell = spell,
		seconds = seconds,
		breakOnDamage = true,
		graceHits = spell.graceHits,
		tick = function(): boolean
			return cast.humanoid.Health > 0 and ctx.Raid:IsInRun(cast.player)
		end,
		finish = function()
			if spell.channelReveal then
				ctx.Status:Remove(cast.humanoid, "Revealed")
			end
			if ctx.Inventory:ConsumeEquippedSpell(cast.player, spell.id) then
				ctx.fx(spell.id, "Burst", { position = cast.root.Position, radius = 5 })
				if threatened then
					Context.report(ctx, cast.player, spell, "evade", nil, cast.root.Position)
				end
				ctx.Raid:Extract(cast.player) -- MapSessionService handles the trip home
			end
		end,
		cancel = function()
			if spell.channelReveal then
				ctx.Status:Remove(cast.humanoid, "Revealed")
			end
		end,
	})
	ctx.notify(cast.player, Text.get("SingleUse.RecallingDontGetHit"), "info")
	return true
end

function SingleUse.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	if cast.spell.mode == "Recall" then
		return recall(ctx, cast)
	end
	return false, "Passive" -- Phoenix Rebirth works on its own
end

-- After rising: Quiet Ash hides you, Bright Return reveals you (deferred so the
-- statuses land after the lethal hit has resolved).
local function afterRebirth(ctx: Context.Ctx, player: Player, humanoid: Humanoid, spell: Spells.SpellDef)
	local rebirth = spell.rebirth
	if not rebirth then
		return
	end
	task.defer(function()
		if humanoid.Health <= 0 then
			return
		end
		if rebirth.hidden and rebirth.hidden > 0 then
			ctx.Status:Apply(humanoid, "Invisible", { duration = rebirth.hidden, source = player })
		end
		if rebirth.revealed and rebirth.revealed > 0 then
			ctx.Status:Apply(humanoid, "Revealed", { duration = rebirth.revealed, source = player })
		end
	end)
end

function SingleUse.start(ctx: Context.Ctx)
	ctx.Combat:AddDeathPreventer(function(humanoid: Humanoid, info: any): number?
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if not player or not ctx.PlayerState:HasSpell(player, "PhoenixRebirth") then
			return nil
		end
		if not ctx.Inventory:ConsumeEquippedSpell(player, "PhoenixRebirth") then
			return nil
		end
		local spell = if ctx.resolve
			then ctx.resolve(player, Spells.PhoenixRebirth)
			else Spells.PhoenixRebirth :: Spells.SpellDef
		local root = Context.rootOf(humanoid)
		if root then
			ctx.fx("PhoenixRebirth", "Burst", { position = root.Position, radius = 6 })
		end
		ctx.notify(player, Text.get("SingleUse.PhoenixRebirthSavedYou"), "good")
		-- a save from a hostile lethal hit (someone else's, not a fall) is a meaningful use
		local hostile = info ~= nil and info.source ~= player and info.cause ~= "a fall"
		if hostile and ctx.triggered then
			ctx.triggered(player, spell, "heal", if root then root.Position else nil)
		end
		afterRebirth(ctx, player, humanoid, spell)
		return spell.reviveHealth or 25
	end)
end

return SingleUse
