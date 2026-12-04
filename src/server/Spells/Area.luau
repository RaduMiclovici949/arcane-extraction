--!strict
-- Area spells: one burst (or a few strikes) at the caster or at the aimed
-- spot, optionally after a delay with a marker shown to everyone.
--   center "Self"   : around the caster (Frost Nova, Quake, Gust cone)
--   center "Target" : at the aim point, clamped to castRange, on the ground
--   coneAngle       : only targets in front of the caster (Gust)
--   strikes         : several smaller hits at random spots (Storm Call)
--   allies          : affects you + squadmates instead of enemies (Wild Growth)
--   pattern         : 0.47A timed shaped strikes (rings, wedges, lines) from
--                     Util/SpellPatterns, telegraphed to everyone, facing
--                     the caster's aim (Effects.runPattern)
--   wake            : 0.47A a lingering patch where it landed (Comet of Winter)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Context = require(script.Parent.Context)
local Effects = require(script.Parent.Effects)

local Area = {}

local rng = Random.new()

-- Center of the area, or nil + reason if there is no valid spot.
function Area.centerOf(cast: Context.Cast): (Vector3?, string?)
	local spell = cast.spell
	if spell.center == "Self" then
		return cast.root.Position - Vector3.new(0, 2.5, 0), nil -- at the feet
	end
	local point = Context.clampRange(cast.root.Position, cast.aim, spell.castRange or 60)
	local ground = Context.groundBelow(point, 40)
	if not ground then
		return nil, "NoGround"
	end
	return ground, nil
end

local function burst(ctx: Context.Ctx, cast: Context.Cast, spell: Spells.SpellDef, center: Vector3, radius: number)
	if spell.allies then
		for _, humanoid in Context.inRadius(center, radius) do
			if Context.isAlly(ctx, cast.player, humanoid) then
				if humanoid.Health < humanoid.MaxHealth then
					Context.report(ctx, cast.player, spell, "heal", humanoid) -- 0.47 G02: a hurt ally
				end
				Context.applyStatuses(ctx, cast.player, spell, humanoid)
			end
		end
	elseif spell.coneAngle then
		local look = cast.aim - cast.root.Position
		local flat = Vector3.new(look.X, 0, look.Z)
		local forward = if flat.Magnitude > 0.01 then flat.Unit else cast.root.CFrame.LookVector
		local coneCos = math.cos(math.rad(spell.coneAngle / 2))
		for _, humanoid in Context.inRadius(cast.root.Position, radius) do
			local root = Context.rootOf(humanoid)
			if root and Context.canAffect(ctx, cast.player, humanoid) then
				local offset = root.Position - cast.root.Position
				local flatOffset = Vector3.new(offset.X, 0, offset.Z)
				if flatOffset.Magnitude > 0.01 and flatOffset.Unit:Dot(forward) >= coneCos then
					Context.hit(ctx, cast.player, spell, humanoid, { origin = cast.root.Position })
				end
			end
		end
	else
		Context.hitRadius(ctx, cast.player, spell, center, radius)
	end
	ctx.fx(
		spell.id,
		"Burst",
		{ position = center, radius = radius, cone = spell.coneAngle, from = cast.root.Position, aim = cast.aim }
	)
end

function Area.cast(ctx: Context.Ctx, cast: Context.Cast): (boolean, string?)
	local spell = cast.spell
	local center, reason = Area.centerOf(cast)
	if not center then
		return false, reason
	end
	local radius = spell.radius :: number
	if spell.pattern then
		local facing = cast.aim - cast.root.Position
		local wake = spell.wake
		local last = #spell.pattern
		Effects.runPattern(ctx, cast, center, facing, function(strike, _struck)
			if wake and strike == (spell.pattern :: { Spells.Strike })[last] then
				Effects.patch(ctx, cast.player, spell, center, wake)
			end
		end)
		return true
	end
	local delay = spell.delay or 0
	if delay > 0 then
		ctx.fx(spell.id, "Marker", {
			position = center,
			radius = radius,
			duration = delay + (if spell.strikes then spell.strikes.count * spell.strikes.interval else 0),
		})
	end
	local strikes = spell.strikes
	if strikes then
		for i = 1, strikes.count do
			task.delay(delay + (i - 1) * strikes.interval, function()
				local angle = rng:NextNumber() * math.pi * 2
				local distance = rng:NextNumber() * math.max(0, radius - strikes.radius)
				local spot = center + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
				burst(ctx, cast, spell, spot, strikes.radius)
			end)
		end
	elseif delay > 0 then
		task.delay(delay, function()
			burst(ctx, cast, spell, center, radius)
		end)
	else
		burst(ctx, cast, spell, center, radius)
	end
	return true
end

return Area
