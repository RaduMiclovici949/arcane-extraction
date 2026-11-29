--!strict
-- Utility spells.
--   Knock       : aim at a locked door; it opens silently after the
--                 building's break-in time minus `timeSaved` (a short
--                 channel: stay close). Still a break-in: you turn Red.
--   Telekinesis : aim at a container to search it from up to `range`, or at
--                 an enemy player to yank them `distance` toward you
--   Dispel      : removes spell walls/zones/summons within `radius`,
--                 enemies' shields and buffs there, and your own debuffs

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Util.MovementGuard)

local Statuses = require(ReplicatedStorage.Shared.Config.Statuses)
local Context = require(script.Parent.Context)

local Utility = {}

local MIN_KNOCK_SECONDS = 0.5

-- What the caster's aim hits within `range` (first part, ignoring self).
local function aimHit(cast: Context.Cast, range: number): RaycastResult?
	local eye = cast.root.Position + Vector3.new(0, 1.5, 0)
	local direction = cast.aim - eye
	if direction.Magnitude < 0.01 then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { cast.character }
	return workspace:Spherecast(eye, 0.75, direction.Unit * range, params)
end

local function knock(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	if not ctx.BreakIn then
		return false, "NoDoors"
	end
	local range = spell.range or 12
	local result = aimHit(cast, range)
	local building = result and ctx.BreakIn:GetBuildingOf(result.Instance)
	if not result or not building or (result.Instance.Name ~= "Door" and result.Instance.Name ~= "Lever") then
		return false, "NoDoor"
	end
	if ctx.BreakIn:IsOpen(building) then
		return false, "AlreadyOpen"
	end
	local doorPart = result.Instance :: BasePart
	local seconds = math.max(MIN_KNOCK_SECONDS, (ctx.BreakIn:GetBreakInSeconds(building) or 3) - (spell.timeSaved or 0))
	ctx.startChannel(cast.player, {
		spell = spell,
		seconds = seconds,
		tick = function(): boolean
			return cast.humanoid.Health > 0 and MovementGuard.withinRange(cast.player, doorPart.Position, range + 4)
		end,
		finish = function()
			if ctx.BreakIn and ctx.BreakIn:OpenBy(cast.player, building, "knocked open") then
				ctx.fx(spell.id, "Burst", { position = doorPart.Position, radius = 3 })
			end
		end,
	})
	return true
end

local function telekinesis(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local result = aimHit(cast, spell.range or 30)
	if not result then
		return false, "NoTarget"
	end
	local humanoid = Context.humanoidOf(result.Instance)
	if humanoid then
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		local root = Context.rootOf(humanoid)
		if not victim or not root or not Context.canAffect(ctx, cast.player, humanoid) then
			return false, "NoTarget"
		end
		local toward = cast.root.Position - root.Position
		local flat = Vector3.new(toward.X, 0, toward.Z)
		if flat.Magnitude > 0.01 then
			-- impulse lasts ~0.2s on the client: distance / 0.2 = speed
			ctx.impulse(humanoid, flat.Unit * ((spell.distance or 10) / 0.2) + Vector3.new(0, 12, 0))
		end
		Context.hit(ctx, cast.player, spell, humanoid) -- interrupt (breaks their channel)
		ctx.fx(spell.id, "Chain", { points = { cast.root.Position, root.Position } })
		return true
	end
	if ctx.Loot and result.Instance:IsA("BasePart") and ctx.Loot:SearchFrom(cast.player, result.Instance) then
		ctx.fx(spell.id, "Chain", { points = { cast.root.Position, result.Position } })
		return true
	end
	return false, "NoTarget"
end

local function dispel(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local radius = spell.radius or 8
	local center = cast.root.Position
	for _, entry in ctx.objects.near(center, radius) do
		entry.destroy()
	end
	for _, humanoid in Context.inRadius(center, radius) do
		if humanoid ~= cast.humanoid and Context.canAffect(ctx, cast.player, humanoid) then
			ctx.Combat:ClearShields(humanoid)
			ctx.Status:Clear(humanoid, function(_, def: Statuses.StatusDef)
				return def.buff == true
			end)
		end
	end
	ctx.Status:Clear(cast.humanoid, function(_, def: Statuses.StatusDef)
		return def.negative == true
	end)
	ctx.fx(spell.id, "Burst", { position = center, radius = radius })
	return true
end

local MODES: { [string]: (Context.Ctx, Context.Cast) -> (boolean, string?) } = {
	Knock = knock,
	Telekinesis = telekinesis,
	Dispel = dispel,
}

function Utility.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local mode = MODES[cast.spell.mode or ""]
	if not mode then
		return false, "UnknownMode"
	end
	return mode(ctx, cast)
end

return Utility
