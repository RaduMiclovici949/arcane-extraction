--!strict
-- 0.47 E closure (founder FA-0.47-06, OB-E-16): runs the boss piece traits
-- (Config/BossGear047, pure rules in Shared/Util/BossGearRules) behind the
-- Bosses047 flag. It owns only the transient trait state of each wielder
-- (gauges, stacks, cooldowns, the once-per-run Spare Relay); nothing saved.
-- Every effect goes through the owner of its number:
--   damage / shields / healing -> CombatService, statuses -> StatusService,
--   mana / cooldowns -> PlayerStateService, pushes -> SpellService:Impulse.
-- Hooks:
--   Spells/Context.hit -> :Outgoing (before a direct hit) and :AfterHit
--   SpellService:OnCastAccepted   cast gauges (pressure, citation, tone)
--   CombatService incoming modifier  Wardcoat triggers on hits you take
--   CombatService:OnPlateBroken / :OnKilled / death preventer
-- Lawful by construction: trait damage, debuffs and pushes on someone else
-- land only where CombatService:CanDamage allows it AND a Ghost wielder
-- would commit no crime (CombatService:CrimeOf == nil), so a trait never
-- turns a Ghost Red. Police runs ignore their own gear (as GearService).
-- Telegraph: Player attributes "BossCharge" / "BossChargeMax" (Focus gauge)
-- and "BossWardCharge" / "BossWardChargeMax" (Wardcoat gauge), public, and "BossCooldownCut" (seconds of Return Current, read by
-- the client hotbar), plus status marks and the visible current.
-- 0.47 E OB-E-26 (FA-0.47-06 PvP counterplay): "BossChargeTrait" /
-- "BossWardChargeTrait" name the gauge's trait; gauges are re-published as
-- they decay or come off cooldown; every proc (and every gauge that becomes
-- primed) is published as a "BossTraitCue" fact to every client near it
-- (Config/BossTelegraph047, Shared/Util/BossTelegraph). Facts only: the
-- positions and sizes the server used; clients draw, they decide nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local BossGearRules = require(Shared.Util.BossGearRules)
local BossTelegraph = require(Shared.Util.BossTelegraph)
local Telegraph = require(Shared.Config.BossTelegraph047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlayerConfig = require(Shared.Config.Player)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Context = require(script.Parent.Parent.Parent.Spells.Context)

local BossGearService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
BossGearService.OptionalDependencies = { "StateService" }

local CombatService: any
local StatusService: any
local PlayerStateService: any
local InventoryService: any
local RaidService: any
local SpellService: any
local StateService: any -- Map only
local GearService: any

local Notify = Net.get("Notify")
local Cue = Net.get("BossTraitCue")
local states: { [Player]: BossGearRules.State } = {}
local pending: { [Player]: { target: Humanoid, riders: { BossGearRules.Action } }? } = {}
local cooldownCut: { [Player]: number } = {}
local primedNow: { [Player]: { [string]: string } } = {} -- gauge attribute -> primed trait id
local steadyAt: { [Player]: { [string]: number } } = {} -- trait id -> last steady fact

local ZONE_COLOR = Color3.fromRGB(70, 160, 230)
local SHIELD_COLOR = Color3.fromRGB(150, 200, 255)

local function now(): number
	return os.clock()
end

local function enabled(): boolean
	return FeatureFlags.isEnabled("Bosses047")
end

local function stateOf(player: Player): BossGearRules.State
	local state = states[player]
	if not state then
		state = BossGearRules.newState()
		states[player] = state
	end
	return state
end

-- The equipped boss trait in `slot` ("Wand" = Focus, "Armor" = Wardcoat).
function BossGearService:TraitOf(player: Player, slot: string): any?
	-- 0.47 H02: an Equal Focus Cup bout uses normalized practice gear
	if
		not enabled()
		or RaidService:IsPolice(player)
		or (GearService and GearService.IsNormalized and GearService:IsNormalized(player))
	then
		return nil
	end
	local equipped = InventoryService:GetEquipped(player)
	local def = BossGearRules.traitOf(equipped and equipped[slot])
	return if def and def.slot == slot then def else nil
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid") :: Humanoid?
end

-- May `source` hurt / debuff / push this humanoid without a new crime?
local function lawful(source: Player, humanoid: Humanoid?): boolean
	if not humanoid or humanoid.Health <= 0 then
		return false
	end
	if not CombatService:CanDamage(source, humanoid) then
		return false
	end
	if StateService and StateService:IsGhost(source) and CombatService:CrimeOf(source, humanoid) ~= nil then
		return false
	end
	return true
end

local function characterPosition(player: Player): Vector3?
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	return root and root.Position
end

local function rootPosition(humanoid: Humanoid?): Vector3?
	local root = humanoid and Context.rootOf(humanoid)
	return root and root.Position
end

-- OB-E-26: one trait fact to the source and every client within range of
-- it. `facts.at` is required (where it happened); the rest is optional
-- geometry the server used (from / to / radius / duration / count / target).
local function cue(source: Player, def: any, phase: string, facts: { [string]: any })
	local at: Vector3? = facts.at
	if not at then
		return
	end
	local data = table.clone(facts)
	data.trait = def.id
	data.phase = phase
	data.source = source
	for _, player in Players:GetPlayers() do
		local position = characterPosition(player)
		if player == source or (position and (position - at).Magnitude <= Telegraph.Range) then
			Cue:FireClient(player, data)
		end
	end
end

-- A steady reduction (no action of its own) reads once per SteadyInterval.
local function steadyCue(wearer: Player, def: any, humanoid: Humanoid)
	local seen = steadyAt[wearer] or {}
	steadyAt[wearer] = seen
	local t = now()
	if (seen[def.id] or -math.huge) + Telegraph.SteadyInterval > t then
		return
	end
	seen[def.id] = t
	cue(wearer, def, "fire", { at = rootPosition(humanoid), target = humanoid.Parent })
end

-- The trait gauge of one piece: Focus -> "BossCharge", Wardcoat ->
-- "BossWardCharge" (+ "...Max", "...Trait"); nil when that slot has no
-- gauge. A gauge that becomes primed sends a "prime" fact (OB-E-26).
local function publish(player: Player, def: any, lastDamagedAt: number?)
	local value, max = BossGearRules.charge(stateOf(player), def, now(), {
		lastDamagedAt = lastDamagedAt or CombatService:GetLastDamagedAt(player),
	})
	local name = if def.slot == "Wand" then "BossCharge" else "BossWardCharge"
	player:SetAttribute(name, value)
	player:SetAttribute(name .. "Max", max)
	player:SetAttribute(name .. "Trait", if value ~= nil then def.id else nil)
	local style = BossTelegraph.style(def.id)
	if style and style.primeOn == "gauge" then
		local marks = primedNow[player] or {}
		primedNow[player] = marks
		local primed = BossTelegraph.primed(def.id, value, max)
		local was = marks[name]
		marks[name] = if primed then def.id else nil
		if primed and was ~= def.id then
			cue(player, def, "prime", { at = characterPosition(player), target = player.Character })
		end
	end
end

local function publishAll(player: Player)
	local gauges: { [string]: string } = { Wand = "BossCharge", Armor = "BossWardCharge" }
	for slot, name in gauges do
		local def = BossGearService:TraitOf(player, slot)
		if def then
			publish(player, def)
		else
			player:SetAttribute(name, nil)
			player:SetAttribute(name .. "Max", nil)
			player:SetAttribute(name .. "Trait", nil)
			if primedNow[player] then
				primedNow[player][name] = nil
			end
		end
	end
end

local function damage(target: Humanoid, amount: number, source: Player?, element: string?, def: any)
	if amount <= 0 then
		return
	end
	CombatService:ApplyDamage(target, {
		amount = amount,
		source = source,
		element = element,
		trait = def.id,
		cause = def.displayName,
	})
end

local function push(target: Humanoid, from: Vector3, speed: number, toward: boolean)
	local root = Context.rootOf(target)
	if not root then
		return
	end
	local flat = Vector3.new(root.Position.X - from.X, 0, root.Position.Z - from.Z)
	if flat.Magnitude < 0.01 then
		return
	end
	local direction = if toward then -flat.Unit else flat.Unit
	SpellService:Impulse(target, direction * speed + Vector3.new(0, 12, 0))
end

local function zone(caster: Player, def: any, center: Vector3, action: any, element: string?)
	local part = Context.visualPart(
		"BossCurrent",
		Vector3.new(0.4, action.radius * 2, action.radius * 2),
		CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90)),
		ZONE_COLOR,
		0.55
	)
	part.Shape = Enum.PartType.Cylinder
	task.spawn(function()
		for _ = 1, math.floor(action.duration) do
			task.wait(1)
			for _, humanoid in Context.inRadius(center, action.radius) do
				if lawful(caster, humanoid) then
					damage(humanoid, action.dps, caster, element, def)
				end
			end
		end
		part:Destroy()
	end)
end

-- Runs a Focus action list for `caster` against `target`.
-- The cue facts (OB-E-26) collect what actually happened; one fact per run.
local function runFocus(caster: Player, def: any, target: Humanoid, actions: { any }, spell: any?)
	local element = spell and spell.element
	local casterRoot = caster.Character and caster.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local targetRoot = Context.rootOf(target)
	local facts: { [string]: any } = {
		at = targetRoot and targetRoot.Position,
		from = casterRoot and casterRoot.Position,
		target = target.Parent,
	}
	local landed, omen = false, false
	for _, action in actions do
		local kind = action.kind
		if kind == "burst" then
			if lawful(caster, target) then
				damage(target, action.amount, caster, action.element or element, def)
				landed = true
			end
		elseif kind == "status" or kind == "omen" then
			if lawful(caster, target) then
				StatusService:Apply(target, if kind == "omen" then "Omen" else action.id, {
					duration = action.duration,
					magnitude = action.magnitude,
					source = caster,
					element = element,
				})
				if kind == "omen" then
					omen = true
				else
					landed = true
				end
				facts.duration = action.duration
				facts.count = action.weights
			end
		elseif kind == "zone" then
			if targetRoot then
				zone(caster, def, targetRoot.Position, action, element)
				landed = true
				facts.radius, facts.duration = action.radius, action.duration
			end
		elseif kind == "heal" then
			local own = humanoidOf(caster)
			if own and action.amount > 0 then
				CombatService:Heal(own, action.amount, caster)
				landed = true
				facts.to = facts.from
			end
		elseif kind == "arc" then
			if targetRoot then
				local best: Humanoid? = nil
				local bestDistance = math.huge
				for _, other in Context.inRadius(targetRoot.Position, action.radius) do
					local root = Context.rootOf(other)
					if other ~= target and other ~= humanoidOf(caster) and root and lawful(caster, other) then
						local distance = (root.Position - targetRoot.Position).Magnitude
						if distance < bestDistance then
							best, bestDistance = other, distance
						end
					end
				end
				if best then
					damage(best, action.amount, caster, element, def)
					landed = true
					facts.to, facts.radius = rootPosition(best), action.radius
				end
			end
		elseif kind == "cooldowns" then
			PlayerStateService:ReduceCooldowns(caster, action.seconds, spell and spell.id)
			cooldownCut[caster] = (cooldownCut[caster] or 0) + action.seconds
			caster:SetAttribute("BossCooldownCut", cooldownCut[caster])
			landed = true
			facts.at, facts.target = facts.from, caster.Character
		elseif kind == "drain" then
			local victim = Players:GetPlayerFromCharacter(target.Parent)
			if victim then
				if lawful(caster, target) then
					local taken = PlayerStateService:DrainMana(victim, action.amount)
					PlayerStateService:GiveMana(caster, taken * action.give)
					landed = true
				end
			else
				PlayerStateService:GiveMana(caster, action.npcMana)
				landed = true
			end
			facts.to = facts.from
		elseif kind == "strip" then
			if lawful(caster, target) then
				CombatService:ClearShields(target)
				landed = true
			end
		elseif kind == "knockback" or kind == "pull" then
			if casterRoot and lawful(caster, target) then
				push(target, casterRoot.Position, action.speed, kind == "pull")
				landed = true
				facts.to = facts.from
			end
		elseif kind == "interrupt" then
			if lawful(caster, target) then
				StatusService:Interrupt(target)
				landed = true
			end
		elseif kind == "nova" then
			if targetRoot then
				for _, other in Context.inRadius(targetRoot.Position, action.radius) do
					if other ~= humanoidOf(caster) and lawful(caster, other) then
						damage(other, action.amount, caster, action.element, def)
					end
				end
				landed = true -- the burst is visible even when it catches no one
				facts.radius = action.radius
			end
		end
	end
	if landed then
		cue(caster, def, "fire", facts)
	elseif omen then
		cue(caster, def, "prime", facts)
	end
end

-- Runs a Wardcoat action list for the wearer (`attacker` = who hit them).
-- (OB-E-26: one cue fact per run, at the wearer, with what happened.)
local function runWardcoat(wearer: Player, def: any, humanoid: Humanoid, actions: { any }, info: any)
	local facts: { [string]: any } = { at = rootPosition(humanoid), target = humanoid.Parent }
	local landed = false
	for _, action in actions do
		local kind = action.kind
		if kind == "haste" then
			StatusService:Apply(humanoid, "Haste", { duration = action.duration, magnitude = action.magnitude })
			landed = true
			facts.duration = action.duration
		elseif kind == "shield" then
			if action.amount > 0 then
				CombatService:AddShield(humanoid, action.amount, action.duration, SHIELD_COLOR)
				landed = true
				facts.duration = action.duration
			end
		elseif kind == "mana" then
			PlayerStateService:GiveMana(wearer, action.amount)
			landed = true
		elseif kind == "echo" then
			StatusService:Apply(humanoid, "Echo", { duration = action.delay })
			-- the pending echo is a prime fact; its landing is the fire fact
			cue(wearer, def, "prime", { at = facts.at, target = humanoid.Parent, duration = action.delay })
			local attacker: Player? = info.source
			task.delay(action.delay, function()
				if humanoid.Parent and humanoid.Health > 0 then
					local source = if attacker and attacker.Parent == Players then attacker else nil
					damage(humanoid, action.amount, source, info.element, def)
					cue(wearer, def, "fire", { at = rootPosition(humanoid), target = humanoid.Parent })
				end
			end)
		elseif kind == "reflect" then
			local attacker: Player? = info.source
			local target = attacker and humanoidOf(attacker)
			if target and lawful(wearer, target) then
				damage(target, action.amount, wearer, action.element, def)
				landed = true
				facts.to = rootPosition(target)
			end
		elseif kind == "repel" then
			local root = Context.rootOf(humanoid)
			if root then
				for _, other in Context.inRadius(root.Position, action.radius) do
					if other ~= humanoid and lawful(wearer, other) then
						push(other, root.Position, action.speed, false)
					end
				end
				landed = true
				facts.radius = action.radius
			end
		elseif kind == "survive" then
			PlayerStateService:DrainMana(wearer, action.mana)
			StatusService:Apply(humanoid, "Invulnerable", { duration = action.invulnerable })
			Notify:FireClient(wearer, Text.format("BossGear.SpareRelay", { trait = def.displayName }), "good")
			landed = true
			facts.duration = action.invulnerable
		elseif kind == "calm" then
			landed = true -- Storm Eye opens
			facts.duration = math.max(0, action.untilTime - now())
		elseif kind == "negate" or kind == "clamp" then
			landed = true -- Stamped Seal voids the hit / Neutral Tension holds the line
		end
	end
	if landed then
		cue(wearer, def, "fire", facts)
	end
end

---------------------------------------------------------------------------
-- Public API (Spells/Context)
---------------------------------------------------------------------------

-- Before a direct spell hit lands: its damage multiplier (1 = none) from the
-- caster's Focus; arms the riders AfterHit runs.
function BossGearService:Outgoing(caster: Player, spell: any, humanoid: Humanoid): number
	pending[caster] = nil
	local def = self:TraitOf(caster, "Wand")
	if not def then
		return 1
	end
	local casterRoot = caster.Character and caster.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local root = Context.rootOf(humanoid)
	local amp, riders = BossGearRules.outgoing(stateOf(caster), def, {
		target = humanoid,
		element = spell.element,
		distance = if casterRoot and root then (root.Position - casterRoot.Position).Magnitude else 0,
		targetFraction = humanoid.Health / math.max(1, humanoid.MaxHealth),
		shielded = CombatService:HasShield(humanoid),
	}, now())
	if #riders > 0 then
		pending[caster] = { target = humanoid, riders = riders }
	elseif amp > 0 then
		-- a pure damage bonus has no rider to report it (OB-E-26)
		cue(caster, def, "fire", {
			at = root and root.Position,
			from = casterRoot and casterRoot.Position,
			target = humanoid.Parent,
		})
	end
	publish(caster, def)
	return 1 + amp
end

-- After a direct spell hit (dealt = what it took): the Focus's on-hit actions.
function BossGearService:AfterHit(caster: Player, spell: any, humanoid: Humanoid, dealt: number)
	local armed = pending[caster]
	pending[caster] = nil
	local def = self:TraitOf(caster, "Wand")
	if not def then
		return
	end
	local riders = if armed and armed.target == humanoid then armed.riders else nil
	local actions = BossGearRules.afterHit(stateOf(caster), def, {
		target = humanoid,
		element = spell.element,
		dealt = dealt,
		slowed = StatusService:Has(humanoid, "Slow") or StatusService:Has(humanoid, "Root"),
		isPlayer = Players:GetPlayerFromCharacter(humanoid.Parent) ~= nil,
		riders = riders,
	}, now())
	if #actions > 0 then
		task.spawn(runFocus, caster, def, humanoid, actions, spell)
	end
	publish(caster, def)
end

-- The wearer's incoming multiplier for one hit (CombatService modifier).
function BossGearService:Incoming(humanoid: Humanoid, info: any): number
	if info.trait ~= nil then
		return 1 -- trait damage never re-triggers a trait (no loops)
	end
	local wearer = Players:GetPlayerFromCharacter(humanoid.Parent)
	local def = wearer and self:TraitOf(wearer, "Armor")
	if not wearer or not def then
		return 1
	end
	local plateHp = CombatService:GetPlates(wearer)
	local multiplier, actions = BossGearRules.incoming(stateOf(wearer), def, {
		amount = info.amount,
		maxHealth = humanoid.MaxHealth,
		health = humanoid.Health,
		plateHp = plateHp,
		plates = math.ceil(plateHp / PlayerConfig.PlateHealth),
		element = info.element,
		direct = info.direct,
		isTick = info.isTick,
		channeling = wearer:GetAttribute("ChannelSpell") ~= nil or wearer:GetAttribute("ExtractEndsAt") ~= nil,
		lastDamagedAt = CombatService:GetLastDamagedAt(wearer),
	}, now())
	if #actions > 0 then
		-- after this hit resolves: a shield it grants must not absorb the
		-- hit that granted it, a reflect lands after the hit
		task.defer(runWardcoat, wearer, def, humanoid, actions, info)
	elseif multiplier < 1 then
		steadyCue(wearer, def, humanoid) -- OB-E-26
	end
	publish(wearer, def, if (info.amount or 0) > 0 then now() else nil)
	return multiplier
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function BossGearService:Init(registry)
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	PlayerStateService = registry.PlayerStateService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	SpellService = registry.SpellService
	StateService = registry.StateService
	GearService = registry.GearService
end

function BossGearService:Start()
	CombatService:AddIncomingModifier(function(humanoid: Humanoid, info: any): number
		return BossGearService:Incoming(humanoid, info)
	end)
	SpellService:OnCastAccepted(function(player: Player, spellId: string)
		local def = BossGearService:TraitOf(player, "Wand")
		if def then
			BossGearRules.onCast(stateOf(player), def, spellId, now())
			publish(player, def)
		end
	end)
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local def = killer and BossGearService:TraitOf(killer, "Wand")
		if killer and def then
			local actions = BossGearRules.onKill(stateOf(killer), def, now())
			if #actions > 0 then
				task.spawn(runFocus, killer, def, humanoid, actions, nil)
			end
			publish(killer, def)
		end
	end)
	CombatService:OnPlateBroken(function(player: Player)
		local def = BossGearService:TraitOf(player, "Armor")
		local humanoid = humanoidOf(player)
		if def and humanoid then
			local actions = BossGearRules.onPlateBroken(stateOf(player), def, now())
			if #actions > 0 then
				task.spawn(runWardcoat, player, def, humanoid, actions, {})
			end
		end
	end)
	CombatService:AddDeathPreventer(function(humanoid: Humanoid, info: any): number?
		local wearer = Players:GetPlayerFromCharacter(humanoid.Parent)
		local def = wearer and BossGearService:TraitOf(wearer, "Armor")
		if not wearer or not def or info.unpreventable then
			return nil
		end
		local mana = (wearer:GetAttribute("Mana") :: number?) or 0
		local keep, actions = BossGearRules.lethal(stateOf(wearer), def, mana)
		if keep then
			task.spawn(runWardcoat, wearer, def, humanoid, actions, info)
			publish(wearer, def)
		end
		return keep
	end)
	InventoryService:OnEquippedChanged(publishAll)
	-- OB-E-26: gauges that decay (pressure, citations, the bell count) or
	-- come off cooldown are re-published, so every client reads them live
	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt: number)
		elapsed += dt
		if elapsed < Telegraph.RefreshSeconds then
			return
		end
		elapsed = 0
		for player in states do
			if player.Parent == Players then
				publishAll(player)
			end
		end
	end)
	RaidService:OnRunStarted(function(player: Player)
		BossGearRules.resetRun(stateOf(player))
		publishAll(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		pending[player] = nil
		cooldownCut[player] = nil
		primedNow[player] = nil
		steadyAt[player] = nil
	end)
end

return BossGearService
