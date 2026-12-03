--!strict
-- Single-use spells: the equipped tome burns when it triggers.
--   Phoenix : passive while in your loadout. A lethal hit leaves you at
--             reviveHealth instead (CombatService death-prevention hook).
--             Casting it does nothing.
--   Recall  : a `channelSeconds` channel, then you extract from where you
--             stand. Taking damage interrupts it (the tome is kept).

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
	ctx.startChannel(cast.player, {
		spell = spell,
		seconds = spell.channelSeconds or 10,
		breakOnDamage = true,
		tick = function(): boolean
			return cast.humanoid.Health > 0 and ctx.Raid:IsInRun(cast.player)
		end,
		finish = function()
			if ctx.Inventory:ConsumeEquippedSpell(cast.player, spell.id) then
				ctx.fx(spell.id, "Burst", { position = cast.root.Position, radius = 5 })
				ctx.Raid:Extract(cast.player) -- MapSessionService handles the trip home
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

function SingleUse.start(ctx: Context.Ctx)
	ctx.Combat:AddDeathPreventer(function(humanoid: Humanoid): number?
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if not player or not ctx.PlayerState:HasSpell(player, "PhoenixRebirth") then
			return nil
		end
		if not ctx.Inventory:ConsumeEquippedSpell(player, "PhoenixRebirth") then
			return nil
		end
		local root = Context.rootOf(humanoid)
		if root then
			ctx.fx("PhoenixRebirth", "Burst", { position = root.Position, radius = 6 })
		end
		ctx.notify(player, Text.get("SingleUse.PhoenixRebirthSavedYou"), "good")
		return Spells.PhoenixRebirth.reviveHealth or 25
	end)
end

return SingleUse
