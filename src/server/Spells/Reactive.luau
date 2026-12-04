--!strict
-- 0.47A reactive spell effects: things that happen when a warded wizard is
-- hit (not a handler; Shield and Self set them up):
--   ward     : incoming hostile spell projectiles lose `share` of their
--              damage, `count` times, at most once per `interval` (Prism
--              Seal, Constellation Ward). Never affects areas or beams.
--   halo     : Searing Halo, while the Halo status lasts, each hostile hit
--              (not a damage-over-time tick) pulses damage at enemies close
--              by, `count` times with an internal cooldown
--   exchange : Spectral Exchange, while the Exchange status lasts, the
--              first hit that costs health leaves a decoy where you stood
--              and gives some of that health back (never prevents death)
-- Health changes go through CombatService; statuses through StatusService.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Spells = require(ReplicatedStorage.Shared.Config.Spells)
local Context = require(script.Parent.Context)

local Reactive = {}

type Ward = { share: number, left: number, interval: number, nextAt: number, expires: number, spell: Spells.SpellDef }
type Halo = { owner: Player, spell: Spells.SpellDef, left: number, nextAt: number }
type Exchange = { spell: Spells.SpellDef }

local wards: { [Humanoid]: Ward } = setmetatable({}, { __mode = "k" }) :: any
local halos: { [Humanoid]: Halo } = setmetatable({}, { __mode = "k" }) :: any
local exchanges: { [Humanoid]: Exchange } = setmetatable({}, { __mode = "k" }) :: any

local PROJECTILE_DELIVERY = { Projectile = true, Status = true }
local reactiveCtx: Context.Ctx? = nil -- set by start (0.47 G02 mastery reports)

function Reactive.addWard(humanoid: Humanoid, spell: Spells.SpellDef)
	local spec = spell.ward :: { share: number, count: number, interval: number? }
	wards[humanoid] = {
		share = spec.share,
		left = spec.count,
		interval = spec.interval or 0,
		nextAt = 0,
		expires = os.clock() + (spell.duration :: number),
		spell = spell,
	}
end

function Reactive.addHalo(humanoid: Humanoid, owner: Player, spell: Spells.SpellDef)
	local spec = spell.retaliate :: { damage: number, radius: number, count: number, cooldown: number }
	halos[humanoid] = { owner = owner, spell = spell, left = spec.count, nextAt = 0 }
end

function Reactive.addExchange(humanoid: Humanoid, spell: Spells.SpellDef)
	exchanges[humanoid] = { spell = spell }
end

-- A short-lived, harmless look-alike where the wizard stood (no collision,
-- no targeting): Umbral Screen, Spectral Exchange.
function Reactive.decoy(ctx: Context.Ctx, spell: Spells.SpellDef, position: Vector3, seconds: number)
	local part = Context.visualPart(`{spell.id}Decoy`, Vector3.new(2, 5, 1.2), CFrame.new(position), spell.color, 0.45)
	part.Material = Enum.Material.Glass
	ctx.fx(spell.id, "Burst", { position = position, radius = 2 })
	task.delay(seconds, function()
		part:Destroy()
	end)
end

-- Incoming modifier: projectile wards.
local function wardFactor(humanoid: Humanoid, info: any): number
	local ward = wards[humanoid]
	if not ward then
		return 1
	end
	local now = os.clock()
	if ward.expires <= now or ward.left <= 0 then
		wards[humanoid] = nil
		return 1
	end
	if not PROJECTILE_DELIVERY[info.delivery or ""] or info.isTick or now < ward.nextAt then
		return 1
	end
	ward.left -= 1
	ward.nextAt = now + ward.interval
	-- 0.47 G02: a ward that blunted a real hostile projectile was a meaningful use
	local owner = Players:GetPlayerFromCharacter(humanoid.Parent)
	if reactiveCtx and owner and info.source ~= owner then
		Context.report(reactiveCtx, owner, ward.spell, "shield", humanoid)
	end
	if ward.left <= 0 then
		wards[humanoid] = nil
	end
	return 1 - ward.share
end

local function onDamaged(ctx: Context.Ctx, humanoid: Humanoid, fact: any)
	if fact.isTick or humanoid.Health <= 0 then
		return
	end
	-- Searing Halo
	local halo = halos[humanoid]
	if halo then
		if not ctx.Status:Has(humanoid, "Halo") or halo.left <= 0 then
			halos[humanoid] = nil
		elseif os.clock() >= halo.nextAt and fact.source ~= halo.owner then
			local spec = halo.spell.retaliate :: { damage: number, radius: number, count: number, cooldown: number }
			local root = Context.rootOf(humanoid)
			if root then
				halo.left -= 1
				halo.nextAt = os.clock() + spec.cooldown
				for _, enemy in Context.inRadius(root.Position, spec.radius) do
					if enemy ~= humanoid and Context.canAffect(ctx, halo.owner, enemy) then
						Context.hit(ctx, halo.owner, halo.spell, enemy, {
							damage = spec.damage,
							origin = root.Position,
							skipStatuses = true,
						})
					end
				end
				ctx.fx(halo.spell.id, "Burst", { position = root.Position, radius = spec.radius })
			end
		end
	end
	-- Spectral Exchange
	local exchange = exchanges[humanoid]
	if exchange and (fact.healthLost or 0) > 0 then
		exchanges[humanoid] = nil
		if ctx.Status:Has(humanoid, "Exchange") then
			ctx.Status:Remove(humanoid, "Exchange")
			local spec = exchange.spell.restoreAfterHit :: { max: number, decoy: number }
			local root = Context.rootOf(humanoid)
			if root then
				Reactive.decoy(ctx, exchange.spell, root.Position, spec.decoy)
			end
			local owner = Players:GetPlayerFromCharacter(humanoid.Parent)
			local healed = ctx.Combat:Heal(humanoid, math.min(spec.max, fact.healthLost), owner)
			if owner then
				Context.healed(ctx, owner, exchange.spell, humanoid, healed) -- 0.47 G02
			end
		end
	end
end

function Reactive.start(ctx: Context.Ctx)
	reactiveCtx = ctx
	ctx.Combat:AddIncomingModifier(wardFactor)
	ctx.Combat:OnDamaged(function(humanoid, fact)
		onDamaged(ctx, humanoid, fact)
	end)
end

return Reactive
