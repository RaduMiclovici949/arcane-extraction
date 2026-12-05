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
local Statuses = require(Shared.Config.Statuses)
local SpellPatterns = require(Shared.Util.SpellPatterns)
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
	graceHits: number?, -- FA-0.47-13 Recall Quiet Circle: heavy hits it holds through first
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
	Noise: any?, -- Map only (0.47A False Footsteps)
	Fixtures: any, -- FixtureService (0.47A noncombat utility fixtures)
	Inventory: any,
	Raid: any,
	Squad: any,
	Gear: any,
	BossGear: any?, -- 0.47 E closure (FA-0.47-06): BossGearService (boss piece traits)
	-- 0.47 G02 mastery: report a valid effect of the caster's spell (hit / heal /
	-- shield / control / evade) at a position; SpellService credits it once per cast
	meaningful: ((player: Player, spell: Spells.SpellDef, kind: string, at: Vector3?) -> ())?,
	-- FA-0.47-13: the caster's equipped mastery definition of a spell that is never
	-- cast through RequestCast (Phoenix Rebirth), a meaningful use of such a spell
	-- (opens its own credit), and whether the caster is under a real threat now
	resolve: ((player: Player, spell: Spells.SpellDef) -> Spells.SpellDef)?,
	triggered: ((player: Player, spell: Spells.SpellDef, kind: string, at: Vector3?) -> ())?,
	underThreat: ((player: Player) -> boolean)?,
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

-- The squadmate under the caster's aim (within the spell's range), or the
-- caster. Used by ally-targeted Self and Shield spells.
function Context.allyTarget(ctx: Ctx, cast: Cast): Humanoid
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

-- Up to `count` squadmates within `radius` of `center`, nearest first
-- (never the caster).
function Context.nearbyAllies(ctx: Ctx, caster: Player, center: Vector3, radius: number, count: number): { Humanoid }
	local found: { { humanoid: Humanoid, distance: number } } = {}
	for _, humanoid in Context.inRadius(center, radius) do
		local root = Context.rootOf(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if root and player and player ~= caster and Context.isAlly(ctx, caster, humanoid) then
			table.insert(found, { humanoid = humanoid, distance = (root.Position - center).Magnitude })
		end
	end
	table.sort(found, function(a, b)
		return a.distance < b.distance
	end)
	local result: { Humanoid } = {}
	for i = 1, math.min(count, #found) do
		table.insert(result, found[i].humanoid)
	end
	return result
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
	direct: boolean?, -- 0.47A: a direct hit (projectile impact, beam): may cash in marks
	budget: { [Humanoid]: number }?, -- 0.47A: damage already dealt per target this cast (perTargetCap)
}

-- 0.47A: called after every direct hit that dealt damage (Thunder Relay nodes)
local directHitHooks: { (Ctx, Player, Spells.SpellDef, Humanoid) -> () } = {}
function Context.onDirectHit(hook: (Ctx, Player, Spells.SpellDef, Humanoid) -> ())
	table.insert(directHitHooks, hook)
end

-- A new per-cast damage budget (perTargetCap bookkeeping).
function Context.budget(): { [Humanoid]: number }
	return setmetatable({}, { __mode = "k" }) :: any
end

-- 0.47A marks: does `humanoid` carry `status` applied by `caster` (and, for
-- element-tagged statuses like Frost slows, of that element)?
function Context.hasOwnMark(ctx: Ctx, caster: Player, humanoid: Humanoid, status: string, element: string?): boolean
	if not ctx.Status:Has(humanoid, status) or ctx.Status:GetSource(humanoid, status) ~= caster then
		return false
	end
	if element and ctx.Status.ElementOf then
		return ctx.Status:ElementOf(humanoid, status) == element
	end
	return true
end

-- Does this spell itself apply status `id`? (Coalbrand never cashes in its own brand.)
local function appliesStatus(spell: Spells.SpellDef, id: string): boolean
	for _, status in (spell.statuses or {}) :: { Spells.StatusApply } do
		if status.id == id then
			return true
		end
	end
	return false
end

-- Cashes in the caster's marks on a direct hit. Returns bonus damage and
-- the most this hit may heal the caster (from actual damage).
local function consumeMarks(ctx: Ctx, caster: Player, spell: Spells.SpellDef, humanoid: Humanoid): (number, number)
	local bonus, heal = 0, 0
	local own = spell.consumeMark
	if own then
		local statuses: { string } = if own.status == "FrostHold" then { "Slow", "Root" } else { own.status }
		for _, status in statuses do
			if Context.hasOwnMark(ctx, caster, humanoid, status, own.element) then
				ctx.Status:Remove(humanoid, status)
				bonus += own.bonus or 0
				heal = math.max(heal, own.heal or 0)
				break
			end
		end
	end
	for id, def in Statuses do
		local by = def.consumedBy
		if by and by.element == spell.element and (not own or own.status ~= id) and not appliesStatus(spell, id) then
			if Context.hasOwnMark(ctx, caster, humanoid, id) then
				ctx.Status:Remove(humanoid, id)
				bonus += by.bonus
			end
		end
	end
	return bonus, heal
end

-- Can this caster's spell affect this humanoid as an ENEMY?
function Context.canAffect(ctx: Ctx, caster: Player, humanoid: Humanoid): boolean
	return humanoid.Health > 0 and ctx.Combat:CanDamage(caster, humanoid)
end

-- 0.49 F5: a spell really struck this humanoid but may not affect it: if it
-- is a crime the Ghost hasn't confirmed, ask (CombatService:OfferCrime).
-- Call only at real impacts, never from target searches.
function Context.offerCrime(ctx: Ctx, caster: Player, humanoid: Humanoid)
	if ctx.Combat.OfferCrime then
		ctx.Combat:OfferCrime(caster, humanoid)
	end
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
	-- 0.47 G02 mastery: the equipped choice's damage scalars (before marks,
	-- gear and the shared CombatMath caps; 1 = no choice)
	amount *= (spell.damageScale or 1) * (if o.direct then spell.directScale or 1 else 1)
	local markHeal = 0
	if o.direct and amount > 0 then
		local bonus
		bonus, markHeal = consumeMarks(ctx, caster, spell, humanoid)
		amount += bonus
	end
	if o.budget and spell.perTargetCap then
		local already = o.budget[humanoid] or 0
		amount = SpellPatterns.capped(amount, already, spell.perTargetCap)
		o.budget[humanoid] = already + amount
	end
	if amount > 0 then
		local combo: string? = nil
		if spell.combo and ctx.Status:HasElement(humanoid, spell.combo.element) then
			amount *= spell.combo.multiplier
			combo = spell.combo.element -- 0.48 WP04: presentation fact (FeedbackService)
		end
		if spell.vsNpcMultiplier and isNpc then
			amount *= spell.vsNpcMultiplier
		end
		-- Gear: +spell damage (Archmage's Staff), first hit after turning Red /
		-- leaving invisibility (Shadowthorn), shields ignored (Void Scepter)
		amount *= ctx.Gear:Get(caster, "spellDamage", spell.element) * ctx.Gear:ConsumeAmbush(caster)
		-- 0.47 E closure (FA-0.47-06): a boss Focus trait's bonus on a direct
		-- hit (Long Leash, Audit Window, Pressure Valve...; capped, 1 = none)
		if ctx.BossGear and o.direct then
			amount *= ctx.BossGear:Outgoing(caster, spell, humanoid)
		end
		-- 0.3 identity: lineage + Path additive bonuses, one shared cap (0 = flag off)
		local gearStats = ctx.Gear:GetAll(caster, spell.element) -- 0.47 F: school-scoped crit
		local additive = CombatMath.additiveDamage(gearStats, spell.element)
		if additive > 0 then
			amount = CombatMath.damage({ base = amount, additive = additive })
		end
		-- 0.3 combat model (CombatModel flag, 1 / no crit when off): wand tier x
		-- enhancement once per hit; a real crit roll (capped chance, x1.5)
		amount *= ctx.Gear:WandMultiplier(caster, humanoid) -- 0.48 WP01: target-scoped trial loaner
		if CombatMath.rollCrit(gearStats.critChance or 0, math.random()) then
			amount *= CombatMath.critMultiplier()
		end
		dealt = ctx.Combat:ApplyDamage(humanoid, {
			amount = amount,
			source = caster,
			spellId = spell.id,
			element = spell.element,
			ignoreShield = ctx.Gear:Get(caster, "ignoreShield"),
			delivery = spell.kind,
			direct = o.direct,
			combo = combo,
		})
		if markHeal > 0 and dealt > 0 then
			local casterHumanoid = caster.Character and caster.Character:FindFirstChildOfClass("Humanoid")
			if casterHumanoid then
				ctx.Combat:Heal(casterHumanoid, math.min(markHeal, dealt), caster)
			end
		end
		-- 0.47 E closure: the boss Focus trait's on-hit actions (and the riders
		-- Outgoing armed for this hit)
		if ctx.BossGear and o.direct then
			ctx.BossGear:AfterHit(caster, spell, humanoid, dealt)
		end
		if o.direct and dealt > 0 then
			for _, hook in directHitHooks do
				task.spawn(hook, ctx, caster, spell, humanoid)
			end
		end
	end
	-- 0.47 G02: a hit that dealt damage is a meaningful use of the spell
	local meaningful = ctx.meaningful
	if meaningful and dealt > 0 then
		local root = Context.rootOf(humanoid)
		meaningful(caster, spell, "hit", root and root.Position)
	end
	if humanoid.Health <= 0 then
		return dealt
	end
	-- ...and so is controlling a living valid target (statuses, push, interrupt)
	if
		meaningful
		and dealt <= 0
		and ((not o.skipStatuses and spell.statuses ~= nil) or spell.knockback or spell.knockUp or spell.interrupt)
		and Context.canAffect(ctx, caster, humanoid)
	then
		local root = Context.rootOf(humanoid)
		meaningful(caster, spell, "control", root and root.Position)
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
			magnitude = CombatMath.healing(
				magnitude * ctx.Gear:Get(caster, "healPower", spell.element),
				ctx.Gear:Get(caster, "healBonus")
			)
		end
		ctx.Status:Apply(humanoid, status.id, {
			duration = status.duration,
			magnitude = magnitude,
			source = caster,
			element = spell.element,
			healTaken = status.healTaken,
		})
	end
end

-- 0.47 G02: report a valid effect (heal / shield / control) of `spell` on
-- `humanoid` (or at `at`). No-op when the mastery ledger isn't wired.
function Context.report(ctx: Ctx, caster: Player, spell: Spells.SpellDef, kind: string, target: Humanoid?, at: Vector3?)
	local meaningful = ctx.meaningful
	if not meaningful then
		return
	end
	local root = target and Context.rootOf(target)
	meaningful(caster, spell, kind, if root then root.Position else at)
end

-- A heal that restored real missing health is a meaningful use.
function Context.healed(ctx: Ctx, caster: Player, spell: Spells.SpellDef, target: Humanoid, amount: number): number
	if amount > 0 then
		Context.report(ctx, caster, spell, "heal", target)
	end
	return amount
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
		else
			Context.offerCrime(ctx, caster, humanoid) -- 0.49 F5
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
