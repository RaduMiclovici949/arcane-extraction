--!strict
-- Handles cast requests. The client only says "I want to cast slot N toward
-- this point". The server decides everything else: which spell that is,
-- where it starts, whether it's allowed, what it hits, and how much damage.
--
-- Validation order (CLAUDE.md rule 5, cheapest first):
--   1. types & finite numbers   2. rate limit   3. alive + character
--   4. state (ghost, flying, silenced/frog/cat, busy channeling)
--   5. slot -> spell lookup     6. cooldown     7. mana
-- Then the spell's KIND handler (src/server/Spells/<Kind>) checks its own
-- rules (range, line of sight, target) and does the effect. Mana and
-- cooldown are only spent if the handler succeeded.
--
-- Channels (held Beams; timed Recall, Bind, Knock) live here: one per
-- player, replicated as Player attributes "ChannelSpell", "ChannelAim"
-- (Vector3, held beams) and "ChannelEndsAt"/"ChannelDuration" (timed).
-- Releasing (RequestChannelStop), interrupts (StatusService), heavy hits
-- (breakOnDamage + CombatRules.interrupts, 0.46 M5.8), death and leaving end them.
--
-- 0.46 M5.3 wind-up: powerful spells (CombatRules.windUp) land after a
-- short wind-up that slows the caster ("WindUpSpell"/"WindUpEndsAt"/
-- "WindUpDuration" attributes). Everything is re-checked when it lands; a heavy hit, hard CC
-- or interrupt cancels it and nothing is spent.

local Players = game:GetService("Players")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local SpellBalance = require(ReplicatedStorage.Shared.Config.SpellBalance)
local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local Projectile = require(Shared.Util.Projectile)
local BroomCast = require(Shared.Util.BroomCast)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local FixtureRules = require(Shared.Util.FixtureRules)
local CastZones = require(Shared.Util.CastZones)
local CastZoneConfig = require(Shared.Config.CastZones048)
local SpellsFolder = script.Parent.Parent.Parent.Spells
local Context = require(SpellsFolder.Context)
local Objects = require(SpellsFolder.Objects)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local CombatRules = require(script.Parent.Parent.Parent.Util.CombatRules)
local CombatFeel = require(Shared.Config.CombatFeel)
local MasteryRules = require(Shared.Util.MasteryRules)
local MasteryUse = require(script.Parent.Parent.Parent.Util.MasteryUse)

local SpellService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
SpellService.OptionalDependencies =
	{ "BreakInService", "LootService", "NoiseService", "PracticeService", "StateService" }

local PlayerStateService
local CombatService
local StatusService
local StateService -- Map only
local BroomService
local GearService: any
local InventoryService: any
local PracticeService: any -- Neighborhood only

local RequestCast = Net.get("RequestCast")
local RequestChannelAim = Net.get("RequestChannelAim")
local RequestChannelStop = Net.get("RequestChannelStop")
local CastRejected = Net.get("CastRejected")
local SpellFx = Net.get("SpellFx")
local ApplyImpulse = Net.get("ApplyImpulse")
local Notify = Net.get("Notify")

local canAim = RateLimit.new(0.05)
local canStop = RateLimit.new(0.05)

type Handler = {
	cast: (Context.Ctx, Context.Cast) -> (boolean, string?),
	start: ((Context.Ctx) -> ())?,
}

local HANDLERS: { [string]: Handler } = {
	Projectile = require(SpellsFolder.Projectile) :: any,
	Status = require(SpellsFolder.Projectile) :: any, -- a projectile that carries statuses
	Beam = require(SpellsFolder.Beam) :: any,
	Area = require(SpellsFolder.Area) :: any,
	Zone = require(SpellsFolder.Zone) :: any,
	Wall = require(SpellsFolder.Wall) :: any,
	Shield = require(SpellsFolder.Shield) :: any,
	Dash = require(SpellsFolder.Movement) :: any,
	Teleport = require(SpellsFolder.Movement) :: any,
	Self = require(SpellsFolder.Self) :: any,
	Summon = require(SpellsFolder.Summon) :: any,
	Utility = require(SpellsFolder.Utility) :: any,
	SingleUse = require(SpellsFolder.SingleUse) :: any,
	Police = require(SpellsFolder.Police) :: any,
}

type ActiveChannel = Context.Channel & { aim: Vector3?, startedAt: number }
local channels: { [Player]: ActiveChannel } = {}

local ctx: Context.Ctx

-- 0.46 M5.3: one pending wind-up per player (a token so a cancel wins)
local windUps: { [Player]: { token: number, spellId: string } } = {}
local windUpCounter = 0

---------------------------------------------------------------------------
-- Channels
---------------------------------------------------------------------------

local castAcceptedCallbacks: { (Player, string) -> () } = {}

-- 0.47 G02 mastery: the equipped choice's effective definition (set by
-- ProgressExtrasService, owner of the choice) and meaningful-use facts.
local masteryResolver: ((Player, Spells.SpellDef) -> Spells.SpellDef)? = nil
-- 0.47 H02: an Equal Focus Cup bout (GearService:IsNormalized) casts the base
-- spells: no mastery choice applies, like no gear stat does.
local function resolveSpell(player: Player, spell: Spells.SpellDef): Spells.SpellDef
	if not masteryResolver or (GearService and GearService.IsNormalized and GearService:IsNormalized(player)) then
		return spell
	end
	return masteryResolver(player, spell)
end
local meaningfulCallbacks: { (Player, string, string, Vector3?) -> () } = {}
local useLedger = MasteryUse.new()

local function masteryOn(): boolean
	return FeatureFlags.isEnabled("SpellMastery047")
end

-- A valid effect of `spell`'s current cast landed (hit / heal / shield /
-- control / evade): credited once per accepted cast.
local function meaningful(player: Player, spell: Spells.SpellDef, kind: string, at: Vector3?)
	if not masteryOn() then
		return
	end
	if kind == "hit" then
		MasteryUse.markThreat(useLedger, player, os.clock())
	end
	if not MasteryUse.credit(useLedger, player, spell.id, os.clock()) then
		return
	end
	for _, callback in meaningfulCallbacks do
		task.spawn(callback, player, spell.id, kind, at)
	end
end

local function clearChannelAttributes(player: Player)
	player:SetAttribute("ChannelSpell", nil)
	player:SetAttribute("ChannelAim", nil)
	player:SetAttribute("ChannelEndsAt", nil)
	player:SetAttribute("ChannelDuration", nil)
end

-- Ends the player's channel. completed = a timed channel ran its full time.
local function endChannel(player: Player, completed: boolean)
	local channel = channels[player]
	if not channel then
		return
	end
	channels[player] = nil
	clearChannelAttributes(player)
	if completed then
		if channel.finish then
			channel.finish()
		end
	elseif channel.cancel then
		channel.cancel()
	end
end

local function startChannel(player: Player, channel: Context.Channel)
	endChannel(player, false)
	local active = channel :: ActiveChannel
	active.startedAt = os.clock()
	channels[player] = active
	player:SetAttribute("ChannelSpell", channel.spell.id)
	if channel.seconds then
		player:SetAttribute("ChannelEndsAt", workspace:GetServerTimeNow() + channel.seconds)
		player:SetAttribute("ChannelDuration", channel.seconds)
	end
end

local function stepChannels(dt: number)
	for player, channel in channels do
		local keep = if channel.tick then channel.tick(dt) else true
		if not keep then
			endChannel(player, false)
		elseif channel.seconds and os.clock() - channel.startedAt >= channel.seconds then
			endChannel(player, true)
		end
	end
end

---------------------------------------------------------------------------
-- Casting
---------------------------------------------------------------------------

-- 0.48 final acceptance: one Tavern keeper line per KeeperEvery seconds.
local keeperSaid: { [Player]: number } = {}

local function reject(player: Player, seq: number, reason: string)
	CastRejected:FireClient(player, seq, reason)
	if reason == "Indoors" then
		local now = os.clock()
		if now - (keeperSaid[player] or -math.huge) >= CastZoneConfig.KeeperEvery then
			keeperSaid[player] = now
			Notify:FireClient(player, Text.get("SpellService.TavernNoCast"), "info")
		end
	end
end

-- Can this player cast anything right now? Returns a reason if not, else
-- their character parts. Shared by normal casts and spell scrolls.
-- `legalUtility`: a 0.47A noncombat fixture spell (Util/FixtureRules), which
-- a Ghost may cast: it never fights, steals or touches another player.
local function readyToCast(player: Player, legalUtility: boolean?): (string?, Model?, Humanoid?, BasePart?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not character or not humanoid or not root or humanoid.Health <= 0 then
		return "Dead", nil, nil, nil
	end
	-- 0.48 final acceptance (IndoorMagic048): no live casting inside the
	-- Tavern hall, training corner excepted. Refused before mana / cooldown.
	if CastZones.blockedInWorld(root.Position) then
		return "Indoors", nil, nil, nil
	end
	if StateService and not StateService:CanFight(player) and not (legalUtility and StateService:IsGhost(player)) then
		return "Ghost", nil, nil, nil -- ghosts can't fight (DESIGN §3)
	end
	if not MovementGuard.isConsistent(player) then
		return "Moving", nil, nil, nil -- position not accepted by the server yet (0.25 corrective H02)
	end
	if not StatusService:CanCast(humanoid) then
		return "CantCast", nil, nil, nil -- silenced, frog, cat, frozen tomb
	end
	if InventoryService:CarriesWhere(player, function(template)
		return template.hands == true
	end) then
		return "HandsFull", nil, nil, nil -- carrying something huge in your hands
	end
	if channels[player] or windUps[player] then
		return "Busy", nil, nil, nil
	end
	return nil, character, humanoid, root
end

local function cancelWindUp(player: Player, why: string?)
	local pending = windUps[player]
	if not pending then
		return
	end
	windUps[player] = nil
	player:SetAttribute("WindUpSpell", nil)
	player:SetAttribute("WindUpEndsAt", nil)
	player:SetAttribute("WindUpDuration", nil)
	local humanoid = player.Character and player.Character:FindFirstChildOfClass("Humanoid")
	if humanoid then
		StatusService:Remove(humanoid, "WindUp")
	end
	if why then
		local spell = Spells[pending.spellId]
		Notify:FireClient(
			player,
			Text.format("Spell.Interrupted", { value = spell and spell.displayName or "Spell", why = why }),
			"bad"
		)
	end
end

-- Runs the spell's kind handler. Casting breaks Vanish / Glamour; Static
-- Field punishes casting inside it.
local function perform(
	player: Player,
	character: Model,
	humanoid: Humanoid,
	root: BasePart,
	spell: Spells.SpellDef,
	aim: Vector3,
	seq: number
): (boolean, string?)
	local handler = HANDLERS[spell.kind]
	if not handler then
		return false, "UnknownKind"
	end
	StatusService:BreakOn(humanoid, "Cast")
	for _, zone in Objects.penaltyZonesAt(root.Position) do
		if zone.owner and zone.owner ~= player then
			CombatService:ApplyDamage(
				humanoid,
				{ amount = zone.castPenalty :: number, source = zone.owner, element = "Storm" }
			)
		end
	end
	if humanoid.Health <= 0 then
		return false, "Dead"
	end
	return handler.cast(ctx, {
		player = player,
		character = character,
		humanoid = humanoid,
		root = root,
		spell = spell,
		aim = aim,
		seq = seq,
	})
end

-- Spell scrolls (ConsumableService): cast a spell once at `aim`, free (no
-- mana, no cooldown), with all the normal state rules. Returns ok, reason.
local scrollSeq = 0
function SpellService:CastScroll(player: Player, spellId: string, aim: Vector3): (boolean, string?)
	local spell = Spells[spellId]
	if not spell or not Projectile.isFiniteVector(aim) then
		return false, "Unknown"
	end
	local notReady, character, humanoid, root = readyToCast(player)
	if notReady or not character or not humanoid or not root then
		return false, notReady
	end
	if BroomService and BroomService:IsFlying(player) and not BroomCast.allowed(spell) then
		return false, "Flying"
	end
	scrollSeq -= 1 -- negative: never collides with the client's own seq numbers
	return perform(player, character, humanoid, root, spell, aim, scrollSeq)
end

local function onRequestCast(player: Player, slot: unknown, aimPoint: unknown, seq: unknown)
	-- 1. Types. Everything from the client is untrusted input.
	if typeof(slot) ~= "number" or typeof(aimPoint) ~= "Vector3" or typeof(seq) ~= "number" then
		return
	end
	local slotN = slot :: number
	local aim = aimPoint :: Vector3
	local seqN = seq :: number
	if
		slotN ~= slotN
		or slotN % 1 ~= 0
		or seqN ~= seqN
		or math.abs(seqN) > 1e9
		or not Projectile.isFiniteVector(aim)
	then
		return
	end

	-- 2. Rate limit
	if not PlayerStateService:CheckRateLimit(player) then
		return reject(player, seqN, "RateLimited")
	end

	-- 3/4. Alive + state (a Ghost may still cast a noncombat fixture spell)
	local peek = PlayerStateService:GetSpellInSlot(player, slotN)
	local legalUtility = FixtureRules.isFixtureSpell(if peek then Spells[peek] else nil)
	local notReady, character, humanoid, root = readyToCast(player, legalUtility)
	if notReady or not character or not humanoid or not root then
		return reject(player, seqN, notReady or "Dead")
	end

	-- 5. Slot lookup (client can't choose an arbitrary spell id)
	local spellId = PlayerStateService:GetSpellInSlot(player, slotN)
	local baseSpell = spellId and Spells[spellId]
	local handler = baseSpell and HANDLERS[baseSpell.kind]
	if not baseSpell or not handler then
		return reject(player, seqN, "EmptySlot")
	end
	-- 0.47 G02: the equipped mastery choice runs through this same pipeline
	local spell: Spells.SpellDef = resolveSpell(player, baseSpell)
	-- 0.46 M5.6: only a limited set of spells works from a broom
	if BroomService and BroomService:IsFlying(player) and not BroomCast.allowed(spell) then
		return reject(player, seqN, "Flying")
	end

	-- 6/7. Cooldown & mana (a held beam needs a quarter second of mana to start)
	local function costs(): (string?, number)
		if PlayerStateService:IsOnCooldown(player, spell.id) then
			return "Cooldown", 0
		end
		-- Practice Yard loadout: casting is free at home
		local practice = PracticeService and PracticeService:IsPracticing(player)
		-- 0.3 combat model: v0.1 spell balance (Config/SpellBalance) when the flag is on
		local balance = if FeatureFlags.isEnabled("CombatModel") then SpellBalance.ById[spell.id] else nil
		local baseMana = if balance and balance.manaCost then balance.manaCost else spell.manaCost
		local manaGear = GearService:Get(player, "manaCost", spell.element)
		if spell.manaScale then -- mastery x gear, under the same StatCaps floor
			manaGear = MasteryRules.costMultiplier(manaGear, spell.manaScale, "manaCost")
		end
		local manaCost = if practice then 0 else baseMana * manaGear
		local upfront = if spell.kind == "Beam" then manaCost * 0.25 else manaCost
		if not PlayerStateService:HasMana(player, upfront) then
			return "NoMana", 0
		end
		return nil, manaCost
	end
	local blocked = costs()
	if blocked then
		return reject(player, seqN, blocked)
	end

	local function land(c: Model, h: Humanoid, r: BasePart)
		local why, manaCost = costs()
		if why then
			return reject(player, seqN, why)
		end
		local tracked = masteryOn()
		if tracked then
			MasteryUse.open(useLedger, player, spell.id, os.clock())
		end
		local ok, reason = perform(player, c, h, r, spell, aim, seqN)
		if not ok then
			if tracked then
				MasteryUse.cancel(useLedger, player, spell.id)
			end
			return reject(player, seqN, reason or "Failed")
		end
		local balance = if FeatureFlags.isEnabled("CombatModel") then SpellBalance.ById[spell.id] else nil
		local baseCooldown = if balance and balance.cooldown then balance.cooldown else spell.cooldown
		local cooldownGear = GearService:Get(player, "cooldown", spell.element)
		if spell.cooldownScale then
			cooldownGear = MasteryRules.costMultiplier(cooldownGear, spell.cooldownScale, "cooldown")
		end
		local cooldown = baseCooldown * cooldownGear
		PlayerStateService:CommitCast(player, spell.id, if spell.kind == "Beam" then 0 else manaCost, cooldown)
		-- 0.3 F07: an ACCEPTED cast (never a rejected request) breaks extraction
		for _, callback in castAcceptedCallbacks do
			task.spawn(callback, player, spell.id)
		end
		-- 0.47 G02: a self / movement spell with no target of its own is a
		-- meaningful use only under a real threat
		if
			tracked
			and MasteryUse.useClass(spell) == "threat"
			and MasteryUse.underThreat(useLedger, player, os.clock())
		then
			meaningful(player, spell, "evade", r.Position)
		end
	end

	-- 0.46 M5.3: powerful spells wind up first (slowed, interruptible)
	local windUp = CombatRules.windUp(spell)
	if windUp <= 0 then
		return land(character, humanoid, root)
	end
	windUpCounter += 1
	local token = windUpCounter
	windUps[player] = { token = token, spellId = spell.id }
	player:SetAttribute("WindUpSpell", spell.id)
	player:SetAttribute("WindUpEndsAt", workspace:GetServerTimeNow() + windUp)
	player:SetAttribute("WindUpDuration", windUp)
	StatusService:Apply(humanoid, "WindUp", { duration = windUp, magnitude = CombatFeel.WindUp.Slow })
	task.delay(windUp, function()
		local pending = windUps[player]
		if not pending or pending.token ~= token then
			return -- cancelled (or replaced) meanwhile
		end
		cancelWindUp(player, nil)
		local stillNot, c, h, r = readyToCast(player) -- fixture spells never wind up
		if stillNot or not c or not h or not r then
			return reject(player, seqN, stillNot or "Dead")
		end
		if PlayerStateService:GetSpellInSlot(player, slotN) ~= spell.id then
			return reject(player, seqN, "EmptySlot")
		end
		land(c, h, r)
	end)
end

-- 0.47 G02: the owner of the equipped mastery choice supplies the definition
-- an accepted cast runs (base definition when nothing applies).
function SpellService:SetMasteryResolver(resolver: (Player, Spells.SpellDef) -> Spells.SpellDef)
	masteryResolver = resolver
end

-- 0.47 G02: callback(player, spellId, kind, at) once per accepted cast whose
-- effect landed on a valid target (SpellMastery047 on). kind: hit / heal /
-- shield / control / evade; at = where (target or caster), may be nil.
function SpellService:OnMeaningfulUse(callback: (Player, string, string, Vector3?) -> ())
	table.insert(meaningfulCallbacks, callback)
end

-- Runs callback(player, spellId) after every accepted, committed cast.
function SpellService:OnCastAccepted(callback: (Player, string) -> ())
	table.insert(castAcceptedCallbacks, callback)
end

local function onRequestChannelAim(player: Player, aimPoint: unknown)
	if typeof(aimPoint) ~= "Vector3" or not Projectile.isFiniteVector(aimPoint :: Vector3) then
		return
	end
	if not canAim(player) then
		return
	end
	local channel = channels[player]
	if channel and not channel.seconds then
		channel.aim = aimPoint :: Vector3
		if not channel.spell.turnRate and not channel.spell.sweep then -- turn-limited / sweeping beams replicate their own swing
			player:SetAttribute("ChannelAim", aimPoint)
		end
	end
end

local function onRequestChannelStop(player: Player)
	if not canStop(player) then
		return
	end
	local channel = channels[player]
	if channel and not channel.seconds then
		endChannel(player, false) -- only held channels end on release
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

local function impulse(humanoid: Humanoid, velocity: Vector3)
	local player = Players:GetPlayerFromCharacter(humanoid.Parent)
	if player then
		MovementGuard.allow(player, 1.5, velocity.Magnitude + 16) -- the push is server-caused (0.25 WP5)
		ApplyImpulse:FireClient(player, velocity) -- characters are client-simulated
		return
	end
	local root = Context.rootOf(humanoid)
	if root and not root.Anchored then
		root.AssemblyLinearVelocity += velocity
	end
end

-- 0.47 E closure (FA-0.47-06): a server-caused push (boss piece traits).
function SpellService:Impulse(humanoid: Humanoid, velocity: Vector3)
	impulse(humanoid, velocity)
end

function SpellService:Init(registry)
	PlayerStateService = registry.PlayerStateService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	StateService = registry.StateService
	BroomService = registry.BroomService
	GearService = registry.GearService
	InventoryService = registry.InventoryService
	PracticeService = registry.PracticeService
	CollisionGroups.ensure()

	ctx = {
		Combat = registry.CombatService,
		Status = registry.StatusService,
		PlayerState = registry.PlayerStateService,
		State = registry.StateService,
		Broom = registry.BroomService,
		BreakIn = registry.BreakInService,
		Loot = registry.LootService,
		Noise = registry.NoiseService,
		Fixtures = registry.FixtureService,
		Inventory = registry.InventoryService,
		Raid = registry.RaidService,
		Squad = registry.SquadService,
		fx = function(spellId: string, fx: string, data: { [string]: any })
			SpellFx:FireAllClients(spellId, fx, data)
		end,
		impulse = impulse,
		notify = function(player: Player, text: string, kind: string)
			Notify:FireClient(player, text, kind)
		end,
		startChannel = startChannel,
		channelAim = function(player: Player): Vector3?
			local channel = channels[player]
			return channel and channel.aim
		end,
		objects = Objects,
		Gear = registry.GearService,
		BossGear = registry.BossGearService, -- 0.47 E closure: boss piece traits (FA-0.47-06)
		meaningful = meaningful, -- 0.47 G02 mastery: a valid effect landed
		-- FA-0.47-13 (OB-G-13 / OB-G-15): Phoenix Rebirth is never cast, so it
		-- resolves its owner's mastery choice here and opens its own credit
		resolve = function(player: Player, spell: Spells.SpellDef): Spells.SpellDef
			return resolveSpell(player, spell)
		end,
		triggered = function(player: Player, spell: Spells.SpellDef, kind: string, at: Vector3?)
			if masteryOn() then
				MasteryUse.open(useLedger, player, spell.id, os.clock())
				meaningful(player, spell, kind, at)
			end
		end,
		underThreat = function(player: Player): boolean
			return MasteryUse.underThreat(useLedger, player, os.clock())
		end,
	}
end

function SpellService:Start()
	RequestCast.OnServerEvent:Connect(onRequestCast)
	RequestChannelAim.OnServerEvent:Connect(onRequestChannelAim)
	RequestChannelStop.OnServerEvent:Connect(onRequestChannelStop)
	RunService.Heartbeat:Connect(stepChannels)

	-- 0.47A shared effects (relay nodes, wards, halos, exchanges)
	require(SpellsFolder.Effects).start(ctx)
	require(SpellsFolder.Reactive).start(ctx)
	local started: { [Handler]: boolean } = {}
	for _, handler in HANDLERS do
		if handler.start and not started[handler] then
			started[handler] = true
			handler.start(ctx)
		end
	end

	StatusService:OnInterrupted(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			endChannel(player, false)
			cancelWindUp(player, "interrupted")
		end
	end)
	StatusService:OnControlled(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			endChannel(player, false) -- 0.46 M5.8: hard CC breaks channels and wind-ups
			cancelWindUp(player, "crowd controlled")
		end
	end)
	CombatService:OnDamaged(function(humanoid, fact)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		-- 0.47 G02: real harm from someone else (not a fall) is a threat
		if
			player
			and (fact.healthLost or fact.effective or 0) > 0
			and fact.source ~= player
			and fact.cause ~= "a fall"
		then
			MasteryUse.markThreat(useLedger, player, os.clock())
		end
		-- 0.46 M5.8: chip damage no longer interrupts; heavy hits do
		if not player or not CombatRules.interrupts(fact.effective, humanoid.MaxHealth, fact) then
			return
		end
		cancelWindUp(player, "heavy hit")
		local channel = channels[player]
		if channel and channel.breakOnDamage and (channel.graceHits or 0) > 0 then
			-- FA-0.47-13 Recall Quiet Circle: the circle holds through this hit
			channel.graceHits = (channel.graceHits :: number) - 1
		elseif channel and channel.breakOnDamage then
			endChannel(player, false)
			Notify:FireClient(
				player,
				Text.format("Spell.InterruptedHeavyHit", { displayName = channel.spell.displayName }),
				"bad"
			)
		end
	end)
	local function onPlayer(player: Player)
		player.CharacterRemoving:Connect(function()
			endChannel(player, false)
			cancelWindUp(player, nil)
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		channels[player] = nil
		windUps[player] = nil
		keeperSaid[player] = nil
		MasteryUse.forget(useLedger, player)
	end)
end

return SpellService
