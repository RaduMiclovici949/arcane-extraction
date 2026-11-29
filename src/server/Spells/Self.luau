--!strict
-- Self spells: statuses on the caster (Night Eyes, Vanish, Frozen Tomb,
-- Feather Fall, Cat Form, Glamour), Overcharge's free casts, and heals that
-- may go to a squadmate you aim at (allyTarget: Regrowth).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Items = require(ReplicatedStorage.Shared.Config.Items)
local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Context = require(script.Parent.Context)

local Self = {}

local function carriesCursed(ctx: Context.Ctx, player: Player): boolean
	for _, item in ctx.Inventory:GetCarried(player) do
		local template = Items[item.id]
		if template and template.cursed then
			return true
		end
	end
	return false
end

-- The squadmate under your aim (within range), or yourself.
local function allyTarget(ctx: Context.Ctx, cast: Context.Cast): Humanoid
	local range = cast.spell.range or 40
	local eye = cast.root.Position + Vector3.new(0, 1.5, 0)
	local direction = (cast.aim - eye)
	if direction.Magnitude < 0.01 then
		return cast.humanoid
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { cast.character }
	local result = workspace:Spherecast(eye, 1.5, direction.Unit * range, params)
	local humanoid = result and Context.humanoidOf(result.Instance)
	if
		humanoid
		and humanoid.Health > 0
		and Players:GetPlayerFromCharacter(humanoid.Parent)
		and Context.isAlly(ctx, cast.player, humanoid)
	then
		return humanoid
	end
	return cast.humanoid
end

function Self.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	if spell.id == "Vanish" and carriesCursed(ctx, cast.player) then
		return false, "Cursed" -- cursed items glow; you can't hide while carrying one
	end
	local target = if spell.allyTarget then allyTarget(ctx, cast) else cast.humanoid
	for _, status in (spell.statuses or {}) :: { Spells.StatusApply } do
		ctx.Status:Apply(target, status.id, {
			duration = status.duration,
			magnitude = status.magnitude,
			source = cast.player,
			element = spell.element,
		})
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
