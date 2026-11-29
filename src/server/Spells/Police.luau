--!strict
-- Police-issued spells (Config/Roles loadout). Only police may cast them.
--   Bind  : a `channelSeconds` hold on a Red player within `range` whose
--           health is at or below `healthThreshold`. Completing it is an
--           arrest: the Red player goes down (their death is a normal Red
--           death, so the bounty goes to this officer via kill credit).
--           [DEFAULT until surrender/downed exist: "downed" = low health]
--   Siren : Red players within `radius` glow through walls (Revealed)

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)

local Context = require(script.Parent.Context)

local Police = {}

local ARREST_DAMAGE = 1e6 -- through shields and plates; arrests can't be prevented

local function bindTarget(cast: Context.Cast, state: any): Humanoid?
	local spell = cast.spell
	local best: Humanoid? = nil
	local bestDistance = spell.range or 8
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local root = humanoid and Context.rootOf(humanoid)
		if humanoid and root and player ~= cast.player and state:IsRed(player) and humanoid.Health > 0 then
			local distance = (root.Position - cast.root.Position).Magnitude
			if distance <= bestDistance and humanoid.Health <= humanoid.MaxHealth * (spell.healthThreshold or 0.25) then
				best = humanoid
				bestDistance = distance
			end
		end
	end
	return best
end

local function bind(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local target = bindTarget(cast, ctx.State)
	if not target then
		return false, "NoTarget"
	end
	local targetRoot = Context.rootOf(target) :: BasePart
	local reach = (spell.range or 8) + 3
	ctx.startChannel(cast.player, {
		spell = spell,
		seconds = spell.channelSeconds or 3,
		breakOnDamage = true,
		tick = function(): boolean
			local victim = Players:GetPlayerFromCharacter(target.Parent)
			return cast.humanoid.Health > 0
				and target.Health > 0
				and victim ~= nil
				and (ctx.State :: any):IsRed(victim)
				and targetRoot.Parent ~= nil
				and (targetRoot.Position - cast.root.Position).Magnitude <= reach
		end,
		finish = function()
			ctx.Combat:ApplyDamage(target, { amount = ARREST_DAMAGE, source = cast.player, unpreventable = true })
			ctx.fx(spell.id, "Burst", { position = targetRoot.Position, radius = 4 })
		end,
	})
	ctx.fx(spell.id, "Chain", { points = { cast.root.Position, targetRoot.Position } })
	return true
end

local function siren(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		local root = humanoid and Context.rootOf(humanoid)
		if
			humanoid
			and root
			and (ctx.State :: any):IsRed(player)
			and (root.Position - cast.root.Position).Magnitude <= (spell.radius or 30)
		then
			for _, status in (spell.statuses or {}) :: { Spells.StatusApply } do
				ctx.Status:Apply(humanoid, status.id, { duration = status.duration, source = cast.player })
			end
		end
	end
	ctx.fx(spell.id, "Burst", { position = cast.root.Position, radius = spell.radius or 30 })
	return true
end

function Police.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	if not ctx.State or not ctx.State:IsPolice(cast.player) then
		return false, "PoliceOnly"
	end
	if cast.spell.mode == "Bind" then
		return bind(ctx, cast)
	elseif cast.spell.mode == "Siren" then
		return siren(ctx, cast)
	end
	return false, "UnknownMode"
end

return Police
