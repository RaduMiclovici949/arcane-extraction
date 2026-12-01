--!strict
-- What every spell handler gets: references to the services it may ask
-- (never store their data), plus shared targeting and the "payload" applier
-- that turns a spell's damage/statuses/knockback into calls on the owners.
-- Built once by SpellService:Init. Handlers never require services directly.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local MovementGuard = require(script.Parent.Parent.Util.MovementGuard)
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Spells = require(Shared.Config.Spells)
local CombatMath = require(Shared.Util.CombatMath)
local SpellBalance = require(Shared.Config.SpellBalance)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local Objects = require(script.Parent.Objects)

export type Cast = {
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	spell: Spells.SpellDef,
	aim: Vector3,
	seq: number,
}

export type Channel = {
	spell: Spells.SpellDef,
	seconds: number?, -- timed channel (Recall, Bind, Knock); nil = held until released
	breakOnDamage: boolean?,
	tick: ((dt: number) -> boolean)?, -- return false to end the channel
	finish: (() -> ())?, -- timed channel completed
	cancel: (() -> ())?, -- ended early (released, interrupted, died)
}

export type Ctx = {
	Combat: any,
	Status: any,
	PlayerState: any,
	State: any?, -- Map only
	Broom: any,
	BreakIn: any?, -- Map only
	Loot: any?, -- Map only
	Inventory: any,
	Raid: any,
	Squad: any,
	Gear: any,
	fx: (spellId: string, fx: string, data: { [string]: any }) -> (),
	impulse: (humanoid: Humanoid, velocity: Vector3) -> (),
	notify: (player: Player, text: string, kind: string) -> (),
	startChannel: (player: Player, channel: Channel) -> (),
	channelAim: (player: Player) -> Vector3?,
	objects: typeof(Objects),
}

local Context = {}

---------------------------------------------------------------------------
-- Targeting
---------------------------------------------------------------------------

function Context.humanoidOf(instance: Instance?): Humanoid?
	local model = instance and instance:FindFirstAncestorOfClass("Model")
	while model do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid then
			return humanoid
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

function Context.rootOf(humanoid: Humanoid): BasePart?
	local character = humanoid.Parent
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Every living humanoid a spell could touch: player characters + NPCs.
function Context.allHumanoids(): { Humanoid }
	local result: { Humanoid } = {}
	for _, player in Players:GetPlayers() do
		local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			table.insert(result, humanoid)
		end
	end
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 then
			table.insert(result, humanoid)
		end
	end
	return result
end

-- Living humanoids whose root is within `radius` of `center`.
function Context.inRadius(center: Vector3, radius: number): { Humanoid }
	local result: { Humanoid } = {}
	for _, humanoid in Context.allHumanoids() do
		local root = Context.rootOf(humanoid)
		if root and (root.Position - center).Magnitude <= radius then
			table.insert(result, humanoid)
		end
	end
	return result
end

-- The caster or one of their squadmates in this server.
function Context.isAlly(ctx: Ctx, caster: Player, humanoid: Humanoid): boolean
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if not player then
		return false
	end
	return player == caster or table.find(ctx.Squad:GetSquadmatesHere(caster), player) ~= nil
end

-- Raycast params for world checks (line of sight, ground): ignores
-- characters, NPCs and spell visuals that don't block (smoke).
function Context.worldParams(ignore: { Instance }?): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local list: { Instance } = table.clone(ignore or {})
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(list, player.Character)
		end
	end
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		table.insert(list, model)
	end
	params.FilterDescendantsInstances = list
	params.CollisionGroup = CollisionGroups.Projectile -- smoke doesn't block, walls do
	return params
end

-- Ground point under `position` (searching down `depth` studs), or nil.
function Context.groundBelow(position: Vector3, depth: number?): Vector3?
	local result = workspace:Raycast(
		position + Vector3.new(0, 3, 0),
		Vector3.new(0, -((depth or 30) + 3), 0),
		Context.worldParams()
	)
	return result and result.Position
end

-- Clamps a target point to `range` from `from` (horizontal and vertical).
function Context.clampRange(from: Vector3, target: Vector3, range: number): Vector3
	local offset = target - from
	if offset.Magnitude > range then
		return from + offset.Unit * range
	end
	return target
end

-- Moves a character so its root ends at `position`, facing `look`.
function Context.moveCharacter(character: Model, position: Vector3, look: Vector3?)
	local root = character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return
	end
	local flat = if look then Vector3.new(look.X, 0, look.Z) else root.CFrame.LookVector
	local facing = if flat.Magnitude > 0.01 then flat.Unit else Vector3.new(0, 0, -1)
	local offset = root.CFrame:ToObjectSpace(character:GetPivot())
	character:PivotTo(CFrame.lookAt(position, position + facing) * offset)
	local player = Players:GetPlayerFromCharacter(character)
	if player then
		MovementGuard.teleported(player, position) -- an authorized server move to exactly here
	end
end

---------------------------------------------------------------------------
-- Payload: what a spell does to one target
---------------------------------------------------------------------------

export type HitOptions = {
	origin: Vector3?, -- knockback pushes away from here (default: caster)
	damage: number?, -- overrides spell.damage (chain jumps, per-tick beams)
	scale: number?, -- multiplies damage (per-tick fraction)
	skipStatuses: boolean?,
}

-- Can this caster's spell affect this humanoid as an ENEMY?
function Context.canAffect(ctx: Ctx, caster: Player, humanoid: Humanoid): boolean
	return humanoid.Health > 0 and ctx.Combat:CanDamage(caster, humanoid)
end

-- Applies the spell's payload to one humanoid (caller checked canAffect).
-- Returns the damage dealt.
function Context.hit(ctx: Ctx, caster: Player, spell: Spells.SpellDef, humanoid: Humanoid, options: HitOptions?): number
	local o: HitOptions = options or {}
	local dealt = 0
	local isNpc = Players:GetPlayerFromCharacter(humanoid.Parent) == nil
	local baseDamage = spell.damage
	if baseDamage and FeatureFlags.isEnabled("CombatModel") then
		local balance = SpellBalance.ById[spell.id]
		baseDamage = if balance and balance.damage then balance.damage else baseDamage -- v0.1 balance
	end
	local amount = (o.damage or baseDamage or 0) * (o.scale or 1)
	if amount > 0 then
		if spell.combo and ctx.Status:HasElement(humanoid, spell.combo.element) then
			amount *= spell.combo.multiplier
		end
		if spell.vsNpcMultiplier and isNpc then
			amount *= spell.vsNpcMultiplier
		end
		-- Gear: +spell damage (Archmage's Staff), first hit after turning Red /
		-- leaving invisibility (Shadowthorn), shields ignored (Void Scepter)
		amount *= ctx.Gear:Get(caster, "spellDamage") * ctx.Gear:ConsumeAmbush(caster)
		-- 0.3 identity: lineage + Path additive bonuses, one shared cap (0 = flag off)
		local gearStats = ctx.Gear:GetAll(caster)
		local additive = CombatMath.additiveDamage(gearStats, spell.element)
		if additive > 0 then
			amount = CombatMath.damage({ base = amount, additive = additive })
		end
		-- 0.3 combat model (CombatModel flag, 1 / no crit when off): wand tier x
		-- enhancement once per hit; a real crit roll (capped chance, x1.5)
		amount *= ctx.Gear:WandMultiplier(caster)
		if CombatMath.rollCrit(gearStats.critChance or 0, math.random()) then
			amount *= CombatMath.critMultiplier()
		end
		dealt = ctx.Combat:ApplyDamage(humanoid, {
			amount = amount,
			source = caster,
			spellId = spell.id,
			element = spell.element,
			ignoreShield = ctx.Gear:Get(caster, "ignoreShield"),
		})
	end
	if humanoid.Health <= 0 then
		return dealt
	end
	if not o.skipStatuses then
		Context.applyStatuses(ctx, caster, spell, humanoid)
		-- Ember Staff: Fire spells also burn
		local burn = ctx.Gear:Get(caster, "fireBurnDps")
		if burn > 0 and spell.element == "Fire" and amount > 0 then
			ctx.Status:Apply(humanoid, "Burn", {
				duration = ctx.Gear:Get(caster, "fireBurnSeconds"),
				magnitude = burn,
				source = caster,
				element = "Fire",
			})
		end
	end
	if spell.extinguish then
		ctx.Status:Remove(humanoid, "Burn")
	end
	if spell.interrupt then
		ctx.Status:Interrupt(humanoid)
	end
	local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
	if spell.dismount and victim then
		ctx.Broom:Dismount(victim, "You were knocked off your broom!")
	end
	if spell.knockback or spell.knockUp then
		local root = Context.rootOf(humanoid)
		local casterRoot = caster.Character and caster.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		local from = o.origin or (casterRoot and casterRoot.Position)
		if root and from then
			local away = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
			local push = if away.Magnitude > 0.01 then away.Unit * (spell.knockback or 0) else Vector3.zero
			ctx.impulse(humanoid, push + Vector3.new(0, spell.knockUp or (if spell.knockback then 15 else 0), 0))
		end
	end
	if spell.lifesteal and dealt > 0 then
		local casterHumanoid = caster.Character and caster.Character:FindFirstChildOfClass("Humanoid")
		if casterHumanoid then
			ctx.Combat:Heal(casterHumanoid, dealt * spell.lifesteal)
		end
	end
	return dealt
end

-- Applies the spell's statuses to one humanoid, with the caster's gear:
-- stronger Frost slows (Frostbite Wand), stronger heals (Healer's Branch).
function Context.applyStatuses(ctx: Ctx, caster: Player, spell: Spells.SpellDef, humanoid: Humanoid)
	for _, status in (spell.statuses or {}) :: { Spells.StatusApply } do
		local magnitude = status.magnitude
		if status.id == "Slow" and spell.element == "Frost" and magnitude then
			magnitude = math.max(0, 1 - (1 - magnitude) * (1 + ctx.Gear:Get(caster, "frostSlowBonus")))
		elseif status.id == "Regen" and magnitude then
			magnitude =
				CombatMath.healing(magnitude * ctx.Gear:Get(caster, "healPower"), ctx.Gear:Get(caster, "healBonus"))
		end
		ctx.Status:Apply(humanoid, status.id, {
			duration = status.duration,
			magnitude = magnitude,
			source = caster,
			element = spell.element,
		})
	end
end

-- Applies the payload to every enemy in a radius. Returns how many were hit.
function Context.hitRadius(
	ctx: Ctx,
	caster: Player,
	spell: Spells.SpellDef,
	center: Vector3,
	radius: number,
	options: HitOptions?
): number
	local count = 0
	local o: HitOptions = table.clone(options or {})
	o.origin = o.origin or center
	for _, humanoid in Context.inRadius(center, radius) do
		if Context.canAffect(ctx, caster, humanoid) then
			Context.hit(ctx, caster, spell, humanoid, o)
			count += 1
		end
	end
	return count
end

-- Placeholder visual part for spell objects (walls, zones, markers).
function Context.visualPart(name: string, size: Vector3, cframe: CFrame, color: Color3, transparency: number): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Material = Enum.Material.Neon
	part.Transparency = transparency
	part.Parent = Objects.folder()
	return part
end

return Context
