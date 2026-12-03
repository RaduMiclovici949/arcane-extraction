--!strict
-- How enemies hurt you (Config/Guards `attack` and specials). Plain module
-- used by AIService; every hit goes through CombatService, every status
-- through StatusService. Visuals reuse the spell effects (SpellFx) with a
-- spell id only for its color.

local Players = game:GetService("Players")
local MovementGuard = require(script.Parent.Parent.Util.MovementGuard)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Guards = require(Shared.Config.Guards)
local Net = require(Shared.Net)

local Behavior = require(Shared.Config.EnemyBehavior)

local SpellFx = Net.get("SpellFx")
local ApplyImpulse = Net.get("ApplyImpulse")
local EnemyTelegraph = Net.get("EnemyTelegraph")

-- scale: 0.46 encounter damage (M10.7); provoked: 0.46 a hunted creature hitting back at a Ghost
export type Ctx = { Combat: any, Status: any, scale: number?, provoked: boolean? }

local Attacks = {}

local function push(humanoid: Humanoid, velocity: Vector3)
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		MovementGuard.allow(player, 1.5, velocity.Magnitude + 16) -- server-caused push (0.25 WP5)
		ApplyImpulse:FireClient(player, velocity)
	end
end

local function hit(ctx: Ctx, def: Guards.GuardDef, humanoid: Humanoid, from: Vector3)
	ctx.Combat:ApplyDamage(
		humanoid,
		{ amount = def.damage * (ctx.scale or 1), provoked = ctx.provoked, cause = def.displayName }
	)
	if def.knockback then
		local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
		if root then
			local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
			if away.Magnitude > 0.01 then
				push(humanoid, away.Unit * def.knockback + Vector3.new(0, 20, 0))
			end
		end
	end
end

function Attacks.melee(ctx: Ctx, def: Guards.GuardDef, from: Vector3, humanoid: Humanoid)
	hit(ctx, def, humanoid, from)
end

-- A bolt: shown as a line, lands after a short travel time.
function Attacks.ranged(ctx: Ctx, def: Guards.GuardDef, from: Vector3, humanoid: Humanoid, targetPosition: Vector3)
	SpellFx:FireAllClients("Spark", "Chain", { points = { from, targetPosition } })
	task.delay(math.min(0.5, (targetPosition - from).Magnitude / 120), function()
		if humanoid.Health > 0 then
			hit(ctx, def, humanoid, from)
		end
	end)
end

-- A thrown bomb: marker, then damage to everyone hurtable in the radius.
-- onLand (0.46 WS.56): where it burst (a Hazard-trait enemy leaves embers).
function Attacks.bomb(
	ctx: Ctx,
	bomb: { radius: number, damage: number },
	targetPosition: Vector3,
	onLand: ((Vector3) -> ())?
)
	local radius = bomb.radius
	SpellFx:FireAllClients("FireBomb", "Marker", { position = targetPosition, radius = radius, duration = 1 })
	task.delay(1, function()
		SpellFx:FireAllClients("FireBomb", "Burst", { position = targetPosition, radius = radius })
		for _, player in Players:GetPlayers() do
			local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
			local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if humanoid and root and (root.Position - targetPosition).Magnitude <= radius then
				ctx.Combat:ApplyDamage(humanoid, { amount = bomb.damage, element = "Fire", cause = "a fire bomb" })
			end
		end
		if onLand then
			onLand(targetPosition)
		end
	end)
end

-- Specials with their own cooldowns (entangle, hex).
function Attacks.status(ctx: Ctx, humanoid: Humanoid, statusId: string, duration: number, from: Vector3, to: Vector3)
	SpellFx:FireAllClients(if statusId == "Frog" then "Hex" else "Entangle", "Chain", { points = { from, to } })
	ctx.Status:Apply(humanoid, statusId, { duration = duration })
end

-- 0.46 WS.53: the ground marker of an attack that lands after `duration`
-- (client EnemyIntentController draws it; facts only, the server decides).
function Attacks.telegraph(kind: string, position: Vector3, radius: number, duration: number, model: Model?)
	EnemyTelegraph:FireAllClients({
		kind = kind,
		position = position,
		radius = radius,
		duration = duration,
		model = model,
	})
end

-- 0.46 WS.56: a hazard zone appeared (drawn for its lifetime).
function Attacks.hazard(hazardId: string, position: Vector3)
	local def = Behavior.Hazards[hazardId]
	if def then
		EnemyTelegraph:FireAllClients({
			kind = "Hazard",
			hazard = hazardId,
			position = position,
			radius = def.radius,
			duration = def.seconds,
		})
	end
end

-- 0.46 WS.56: a hazard combo (Config/EnemyBehavior.Combos) on top of a hit.
function Attacks.combo(ctx: Ctx, combo: Behavior.ComboDef, humanoid: Humanoid, position: Vector3)
	if combo.damage then
		ctx.Combat:ApplyDamage(
			humanoid,
			{ amount = combo.damage * (ctx.scale or 1), provoked = ctx.provoked, cause = combo.displayName }
		)
	end
	if combo.status and combo.seconds then
		ctx.Status:Apply(humanoid, combo.status, { duration = combo.seconds, magnitude = combo.magnitude })
	end
	EnemyTelegraph:FireAllClients({
		kind = "Combo",
		label = combo.displayName,
		position = position,
		radius = 3,
		duration = 1.2,
	})
end

return Attacks
