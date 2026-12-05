--!strict
-- Owner of the save's `Onboarding.Tutorial` (0.46 WP16; RB.3, MON.10, IP.6):
-- the staged, skippable first-session tutorial. Optional fields inside the
-- existing Onboarding record (no save version bump; SaveGuard.RECORDS checks
-- the shape). OnboardingService still owns Onboarding.Done / Skipped; one
-- Skip ends both. Steps: Config/Tutorial, rules: Shared/Util/TutorialSteps.
-- Inert while the Onboarding flag is off.
--
-- Started once, on the first load of a player who never played a run (and
-- hasn't skipped onboarding). Steps complete on real server facts wherever
-- they exist:
--   Cast    SpellService:OnCastAccepted        Sprint / Crouch  "MoveMode"
--   Dodge   "DodgeReadyAt" (a dodge happened)   Mana  "Mana" <= half of "MaxMana"
--   Attack  CombatService:OnDamaged on a non-player humanoid (training dummy)
--   Heal    CombatService:OnHealed on the player   Armor  armor equipped
--   Expedition  RaidService:OnRunStarted   Broom  "Flying"
--   Loot    LootService:OnFound while not Red (legal loot; Map only)
--   Extract RaidService:OnRunEnded "Extracted"
--   Banked  0.47 H01 Bell: required settlement step "Tutorial" of an 8 s
--           Waygate extraction (summary.gateId); pays one Flood Bell
--           (Config/Tutorial.FirstBank) through ReceiptService, once
--   CompareWand  0.47 H01: InventoryService:OnEquipPreviewed, a wand the
--           player owns compared through RequestEquipPreview (stash Compare)
--   School  0.47 H01: SpellbookService:OnSchoolChosen (the one-time School
--           Starter at the Tavern School Archive), or already chosen on load
--           FA-0.47-16: only while SpellLearning047 is on; off = passed, never shown
-- Move is reported by the client; "Got it" only after a step's ackAfter.
-- Death, arrest or a trip home without a Waygate leave Bell open, pay
-- nothing and say why (Notify).
--
-- Safety (RB.3 "no accidental crime or loss"): while the tutorial is active
-- and the Ghost-or-Red decision isn't made, :CrimeLocked refuses every crime
-- path (CrimeConsentService, merchant sales, the Veiled Exchange) and shows
-- the decision. A Ghost who dies loses nothing (DeathService), so no crime =
-- no loss. :InTutorial keeps the store closed (PurchaseService, MON.10).
-- Grants nothing else.
--
-- Remote: RequestTutorial(action: "Skip" | "Step" | "Decide", arg: string?)
-- -> TutorialSnapshot(snapshot) and the "TutorialStep" Player attribute.
-- The snapshot carries the MON.10 measurement (seconds from the tutorial
-- start to the first expedition, the whole duration and a step timeline).
--
-- 0.48 WP01 (Prologue048 flag; off = everything above, unchanged):
--   * Prologue (ED-0.48-03): a tutorial that STARTS in the Tavern also gets
--     Onboarding.Tutorial.Prologue = { Stage, StartedAt, Carried? }
--     (Shared/Util/PrologueRules; SaveGuard.RECORDS, no version bump). The
--     world is PrologueService (Tavern); it changes the state only through
--     :AdvancePrologue / :BankIntroBell here. The opening is no run and no
--     admission (decision 507). :BankIntroBell pays the SAME one-time bell
--     as the Map route (receipt tutorial:FloodBell + Steps.Bell), tagged
--     o = "intro" (ED-0.48-04; the Map route tags it too while the flag is on).
--   * Keepsake catch-up (ED-0.48-05): :KeepsakeEligible / :ClaimKeepsake,
--     same receipt, so a profile gets at most one bell ever.
--   * Optional extra steps Ward / Path (ED-0.48-07, Config/Prologue048.Extras,
--     saved in Onboarding.Tutorial.Extra): shown in the hub after the bell,
--     completed by their fact (:Signal "WardCaught", IdentityService Path
--     chosen) or "Got it" after ackAfter. Never part of Config/Tutorial.Steps.
--   * Measure points: :OnMilestone(callback(player, name, info)) for the
--     analytics lane (WP12); Join / Skipped here, the rest from PrologueService.
--
-- 0.48 founder amendment (Entry048, IdentityService:CreationPending): a
-- new character in the Tavern first goes through the Awakening Chamber and
-- school selection; the tutorial (and so the protected prologue) starts
-- only once its creation is "Done" (IdentityService:OnCreationDone), not at
-- load. Flag off: starts at load exactly as above.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Tutorial = require(Shared.Config.Tutorial)
local TutorialSteps = require(Shared.Util.TutorialSteps)
local Prologue = require(Shared.Config.Prologue048)
local PrologueRules = require(Shared.Util.PrologueRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local Clock = require(script.Parent.Parent.Parent.Util.Clock)

local TutorialService = {}
TutorialService.OptionalDependencies = { "LootService" }

local DataService: any
local OnboardingService: any
local SpellService: any
local CombatService: any
local InventoryService: any
local RaidService: any
local LootService: any -- Map only
local ReceiptService: any
local SpellbookService: any
local IdentityService: any -- 0.48 WP01 (the Path extra step)

local Snapshot = Net.get("TutorialSnapshot")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.25)

-- In memory: which step the player sees and since when (the server's own
-- ackAfter clock), a forced step (Crime after a blocked crime), toast throttle.
local shown: { [Player]: { id: string, at: number } } = {}
local focus: { [Player]: string } = {}
local lastCrimeNotice: { [Player]: number } = {}
local joinedAt: { [Player]: number } = {} -- 0.48 WP01 measure points
local milestoneCallbacks: { (Player, string, any) -> () } = {}
local decidedCallbacks: { (Player, string) -> () } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Onboarding")
end

-- 0.48 WP01: the prologue, keepsake, extras and intro tag (off = 0.47 exactly)
local function prologueOn(): boolean
	return enabled() and FeatureFlags.isEnabled("Prologue048")
end

local function place(): string
	return if PlaceInfo.kind() == "Map" then "Map" else "Hub"
end

-- (tutorial state, onboarding record) or nil.
local function stateOf(player: Player): (TutorialSteps.State?, any)
	if not enabled() then
		return nil, nil
	end
	local data = DataService:GetData(player)
	local onboarding = data and data.Onboarding
	local state = onboarding and onboarding.Tutorial
	if type(state) ~= "table" then
		return nil, nil
	end
	return state :: TutorialSteps.State, onboarding
end

local function isActive(state: TutorialSteps.State, onboarding: any): boolean
	return TutorialSteps.active(state, onboarding.Skipped == true)
end

-- The step shown now (also starts its ackAfter clock when it changes).
local function viewOf(player: Player, state: TutorialSteps.State, onboarding: any): string?
	if not isActive(state, onboarding) then
		shown[player] = nil
		return nil
	end
	local step = TutorialSteps.view(state, place(), focus[player])
	-- 0.48 WP01: an optional extra step (Ward / Path) comes first in the hub
	if prologueOn() and place() == "Hub" and focus[player] == nil then
		local prologue = (state :: any).Prologue
		if not PrologueRules.active(prologue, true) then
			step = PrologueRules.extraView(state, FeatureFlags.isEnabled) or step
		end
	end
	local current = shown[player]
	if step and (not current or current.id ~= step) then
		shown[player] = { id = step, at = os.clock() }
	elseif not step then
		shown[player] = nil
	end
	return step
end

local function shownFor(player: Player, id: string): number
	local current = shown[player]
	return if current and current.id == id then os.clock() - current.at else 0
end

-- What the client displays (and the MON.10 measurement). Nil = no tutorial.
function TutorialService:Snapshot(player: Player): any?
	local state, onboarding = stateOf(player)
	if not state then
		return nil
	end
	local step = viewOf(player, state, onboarding)
	local def = if step then Tutorial.ById[step] else nil
	local extra = if step and not def then Prologue.ExtraById[step] else nil
	local done, total = TutorialSteps.progress(state)
	local prologue = (state :: any).Prologue
	return {
		active = isActive(state, onboarding),
		step = step,
		index = if step then TutorialSteps.shownIndex(state) else 0,
		done = done,
		total = total,
		skipped = onboarding.Skipped == true or state.SkippedAt ~= nil,
		ackIn = if def
				and def.signal ~= "client"
				and def.ackAfter
			then math.max(0, math.ceil(def.ackAfter - shownFor(player, def.id)))
			elseif extra then math.max(0, math.ceil(extra.ackAfter - shownFor(player, extra.id)))
			else nil,
		-- 0.48 WP01 (nil while Prologue048 is off): the optional step flag and
		-- the prologue stage (the step panel hides while the opening runs)
		optional = if extra then true else nil,
		prologue = if prologueOn() and PrologueRules.active(prologue, isActive(state, onboarding))
			then prologue.Stage
			else nil,
		crime = state.Crime,
		firstExpeditionSeconds = TutorialSteps.firstExpeditionSeconds(state),
		durationSeconds = TutorialSteps.duration(state),
		timeline = TutorialSteps.timeline(state),
	}
end

local function refresh(player: Player)
	local snapshot = TutorialService:Snapshot(player)
	player:SetAttribute("TutorialStep", if snapshot then snapshot.step else nil)
	if snapshot then
		Snapshot:FireClient(player, snapshot)
	end
end

function TutorialService:InTutorial(player: Player): boolean
	local state, onboarding = stateOf(player)
	return state ~= nil and isActive(state, onboarding)
end

-- A server fact (see the header). Returns the completed step id.
function TutorialService:Signal(player: Player, signal: string): string?
	local state, onboarding = stateOf(player)
	if not state or not isActive(state, onboarding) then
		return nil
	end
	local id = TutorialSteps.signal(state, signal, place(), Clock.now())
	if not id and prologueOn() then
		id = PrologueRules.extraSignal(state, signal, Clock.now()) -- 0.48 WP01 extras
	end
	if id then
		if focus[player] == id then
			focus[player] = nil
		end
		refresh(player)
	end
	return id
end

-- True when a crime must not happen now (the Ghost-or-Red decision is still
-- open). Brings the decision up and reminds the player (throttled).
function TutorialService:CrimeLocked(player: Player): boolean
	local state, onboarding = stateOf(player)
	if not state or not TutorialSteps.crimeLocked(state, onboarding.Skipped == true) then
		return false
	end
	if focus[player] ~= "Crime" then
		focus[player] = "Crime"
		refresh(player)
	end
	local now = os.clock()
	if now - (lastCrimeNotice[player] or -math.huge) >= Tutorial.CrimeNoticeEvery then
		lastCrimeNotice[player] = now
		Notify:FireClient(player, Text.get("Tutorial.CrimeLocked"), "info")
	end
	return true
end

-- Starts the tutorial for a player who never played a run (the first run may
-- already be starting here: Studio map tests). Returns true if started.
function TutorialService:Begin(_player: Player, data: any): boolean
	if not enabled() or type(data.Onboarding) ~= "table" or data.Onboarding.Skipped then
		return false
	end
	if data.Onboarding.Tutorial ~= nil then
		return false
	end
	local runs = (type(data.Stats) == "table" and data.Stats.Raids or 0) - (if data.Run then 1 else 0)
	if runs > 0 then
		return false
	end
	local now = Clock.now()
	local state = TutorialSteps.newState(now)
	if data.Run then
		TutorialSteps.noteRun(state, now)
		TutorialSteps.signal(state, "JoinMap", place(), now)
	end
	-- 0.48 WP01: a tutorial that starts in the Tavern opens in the protected
	-- forecourt (a Studio map test or a map join keeps the 0.47 Map route)
	if prologueOn() and not data.Run and PlaceInfo.kind() == "Tavern" then
		(state :: any).Prologue = PrologueRules.new(now)
	end
	data.Onboarding.Tutorial = state
	return true
end

---------------------------------------------------------------------------
-- 0.48 WP01: measure points, the protected prologue, the intro keepsake

-- Measure points (bible 08 / FE "measure join, control, accepted cast,
-- confirmed hit and victory separately"): callback(player, name, info) with
-- info = { at, sinceJoin, replay? , ... }. Fire-and-forget (task.spawn);
-- nothing here depends on a subscriber (analytics is the WP12 lane).
-- 0.49 D49-13: callback(player, choice) after the Ghost-or-Red decision
-- ("Legal" or "Red"). CrimeConsentService resumes the crime attempt that
-- brought the decision up, so the player doesn't hold the prompt again.
function TutorialService:OnDecided(callback: (Player, string) -> ())
	table.insert(decidedCallbacks, callback)
end

function TutorialService:OnMilestone(callback: (Player, string, any) -> ())
	table.insert(milestoneCallbacks, callback)
end

function TutorialService:Milestone(player: Player, name: string, info: { [string]: any }?)
	if not table.find(Prologue.Milestones, name) then
		return
	end
	local fact: { [string]: any } = if info then table.clone(info) else {}
	fact.at = Clock.now()
	local joined = joinedAt[player]
	fact.sinceJoin = if joined then math.max(0, os.clock() - joined) else nil
	for _, callback in milestoneCallbacks do
		task.spawn(callback, player, name, fact)
	end
end

-- The live prologue record of an active tutorial, or nil.
local function prologueOf(player: Player): (any?, any?)
	if not prologueOn() then
		return nil, nil
	end
	local state, onboarding = stateOf(player)
	if not state then
		return nil, nil
	end
	local prologue = (state :: any).Prologue
	if PrologueRules.active(prologue, isActive(state, onboarding)) then
		return prologue, state
	end
	return nil, nil
end

-- The prologue stage ("Fight" | "Recess" | "Carry"), or nil when none runs.
function TutorialService:PrologueStage(player: Player): string?
	local prologue = prologueOf(player)
	return if prologue then prologue.Stage else nil
end

-- A durable stage change ("Yield", "Take", "Leave"; "Bank" only through
-- :BankIntroBell). Returns true when it changed.
function TutorialService:AdvancePrologue(player: Player, event: string): boolean
	if event == "Bank" then
		return false
	end
	local prologue = prologueOf(player)
	if not prologue or not PrologueRules.advance(prologue, event) then
		return false
	end
	refresh(player)
	return true
end

-- Creates the one intro Flood Bell inside a receipt claim (`d` = the save
-- being changed) and marks the Bell step there. Errors abort the claim.
local function payBell(player: Player, d: any, origin: string?): string
	local bank = Tutorial.FirstBank
	local item = InventoryService:CreateItem(bank.item, nil, nil, origin)
	if not item then
		error(`first-extraction keepsake {bank.item} has no template`)
	end
	local where = InventoryService:Deliver(player, item, Text.get("Tutorial.Bell.Source"))
	if where == "Failed" then
		error("first-extraction keepsake could not be delivered")
	end
	local tutorial = type(d.Onboarding) == "table" and d.Onboarding.Tutorial
	if type(tutorial) == "table" and type(tutorial.Steps) == "table" then
		TutorialSteps.signal(tutorial, "Banked", "Map", Clock.now())
	end
	return where
end

-- ED-0.48-03: the Town Hall Arch channel finished with the bell carried.
-- Pays the same one-time bell as the Map route (receipt + Steps.Bell) and
-- ends the prologue. "duplicate" ends it without a second bell; a refused
-- claim keeps the bell carried so the player can channel again.
-- Returns the receipt outcome and where the bell went.
function TutorialService:BankIntroBell(player: Player): (string, string?)
	local prologue, state = prologueOf(player)
	if not prologue or prologue.Stage ~= "Carry" or prologue.Carried ~= true then
		return "rejected", nil
	end
	local bank = Tutorial.FirstBank
	local where: string? = nil
	local outcome = ReceiptService:Claim(player, bank.receipt, bank.kind, function(d: any)
		where = payBell(player, d, "intro")
		local live = d.Onboarding.Tutorial.Prologue
		PrologueRules.advance(live, "Bank")
	end)
	if outcome == "duplicate" then
		TutorialSteps.signal(state :: any, "Banked", "Map", Clock.now()) -- paid before: no second bell
		PrologueRules.advance(prologue, "Bank")
	end
	refresh(player)
	return outcome, where
end

-- ED-0.48-05: may this profile claim the keepsake now (Tavern counter)?
-- The Adventure Guide / return recap (WP02 / WP11) read this; nothing pushes it.
function TutorialService:KeepsakeEligible(player: Player): boolean
	local data = DataService:GetData(player)
	if not data or type(data.Onboarding) ~= "table" then
		return false
	end
	return PrologueRules.keepsakeEligible({
		flagOn = prologueOn(),
		hasReceipt = ReceiptService:Has(player, Tutorial.FirstBank.receipt),
		tutorial = data.Onboarding.Tutorial,
		onboardingSkipped = data.Onboarding.Skipped == true,
		runs = type(data.Stats) == "table" and tonumber(data.Stats.Raids) or 0,
		inRun = data.Run ~= nil,
		hub = PlaceInfo.kind() == "Tavern",
	})
end

-- ED-0.48-05: the opt-in catch-up claim. Same receipt as the opening, so a
-- profile gets one bell ever. The durable second guard is Steps.Bell; a
-- profile that predates the tutorial gets a closed tutorial record holding
-- it (DoneAt + Keepsake: never an active tutorial). Returns the outcome.
function TutorialService:ClaimKeepsake(player: Player): (string, string?)
	if not TutorialService:KeepsakeEligible(player) then
		return "rejected", nil
	end
	local bank = Tutorial.FirstBank
	local where: string? = nil
	local outcome = ReceiptService:Claim(player, bank.receipt, bank.kind, function(d: any)
		local now = Clock.now()
		if type(d.Onboarding.Tutorial) ~= "table" then
			d.Onboarding.Tutorial = { StartedAt = now, Steps = {}, DoneAt = now }
		end
		local tutorial = d.Onboarding.Tutorial
		where = payBell(player, d, "intro")
		tutorial.Steps.Bell = tutorial.Steps.Bell or now
		tutorial.Keepsake = now
	end)
	if outcome == "committed" then
		Notify:FireClient(
			player,
			Text.get(if where == "Recovery" then "Prologue.Keepsake.ClaimedRecovery" else "Prologue.Keepsake.Claimed"),
			"good"
		)
	end
	return outcome, where
end

-- 0.47 H01: required settlement step "Tutorial" (synchronous, never yields).
-- The first 8 s Waygate extraction of an active tutorial banks one Flood
-- Bell and completes Bell in the same save write (receipt + step). A
-- duplicate receipt completes the step without a second bell; a refused
-- claim leaves the step open (the next Waygate extraction tries again) and
-- never fails the settlement, so travel is never held up by a keepsake.
function TutorialService:Settle(player: Player, data: any, summary: any)
	local onboarding = if enabled() then data.Onboarding else nil
	local state = if type(onboarding) == "table" then onboarding.Tutorial else nil
	if
		type(state) ~= "table"
		or not TutorialSteps.bankDue(state, onboarding.Skipped == true, summary.outcome, summary.gateId)
	then
		return
	end
	local bank = Tutorial.FirstBank
	local where: string? = nil
	local outcome = ReceiptService:Claim(player, bank.receipt, bank.kind, function(d: any)
		-- 0.48 WP01 (ED-0.48-04): the intro origin tag while Prologue048 is on
		where = payBell(player, d, if prologueOn() then "intro" else nil)
	end)
	if outcome == "duplicate" then
		TutorialSteps.signal(state, "Banked", "Map", Clock.now()) -- paid before: no second bell
	elseif outcome == "committed" then
		Notify:FireClient(
			player,
			Text.get(if where == "Recovery" then "Tutorial.Bell.BankedRecovery" else "Tutorial.Bell.Banked"),
			"good"
		)
	else
		Notify:FireClient(player, Text.get("Tutorial.Bell.Failed"), "bad")
	end
	refresh(player)
end

-- Why a run that ended did not bank the bell (Bell still open).
local function explainUnbanked(player: Player, summary: any)
	local state, onboarding = stateOf(player)
	if not state or not isActive(state, onboarding) or state.Steps.Bell ~= nil then
		return
	end
	if summary.outcome == "Died" or summary.outcome == "Arrested" then
		Notify:FireClient(player, Text.get("Tutorial.Bell.NotBanked"), "info")
	elseif summary.outcome ~= "Extracted" or type(summary.gateId) ~= "string" then
		Notify:FireClient(player, Text.get("Tutorial.Bell.NeedsWaygate"), "info")
	end
end

-- Validation order: types -> range -> rate limit -> state -> rules.
local function onRequest(player: Player, action: unknown, arg: unknown)
	if typeof(action) ~= "string" or (arg ~= nil and typeof(arg) ~= "string") then
		return
	end
	if #(action :: string) > 12 or (arg ~= nil and #(arg :: string) > 24) then
		return
	end
	if not canRequest(player) then
		return
	end
	local state, onboarding = stateOf(player)
	if not state or not isActive(state, onboarding) then
		return
	end
	local now = Clock.now()
	if action == "Skip" then
		local inPrologue = TutorialService:PrologueStage(player) ~= nil
		TutorialSteps.skip(state, now)
		focus[player] = nil
		OnboardingService:Skip(player) -- final; also ends the NextGoal banner
		if inPrologue then
			-- 0.48 WP01: skipping ends the opening; nothing is paid (the
			-- keepsake catch-up stays available, ED-0.48-05)
			PrologueRules.advance((state :: any).Prologue, "Leave")
			TutorialService:Milestone(player, "Skipped")
		end
		refresh(player)
	elseif action == "Step" and arg ~= nil then
		local id = arg :: string
		-- 0.48 WP01: or the optional extra shown now ("Got it" after ackAfter)
		local acknowledged = TutorialSteps.acknowledge(state, id, place(), shownFor(player, id), now)
			or (
				prologueOn()
				and Prologue.ExtraById[id] ~= nil
				and viewOf(player, state, onboarding) == id
				and PrologueRules.extraAcknowledge(state, id, shownFor(player, id), now, FeatureFlags.isEnabled)
			)
		if acknowledged then
			refresh(player)
		end
	elseif action == "Decide" and arg ~= nil then
		if TutorialSteps.decide(state, arg :: string, now) then
			focus[player] = nil
			Notify:FireClient(player, Text.get(`Tutorial.Crime.Chose{state.Crime}`), "info")
			refresh(player)
			for _, callback in decidedCallbacks do
				task.spawn(callback, player, state.Crime or "")
			end
		end
	end
end

local function checkMana(player: Player)
	local mana, max = player:GetAttribute("Mana"), player:GetAttribute("MaxMana")
	if typeof(mana) == "number" and typeof(max) == "number" and max > 0 and mana <= max * 0.5 then
		TutorialService:Signal(player, "Mana")
	end
end

local function watch(player: Player)
	player:GetAttributeChangedSignal("MoveMode"):Connect(function()
		local mode = player:GetAttribute("MoveMode")
		if mode == "Sprint" or mode == "Crouch" then
			TutorialService:Signal(player, mode)
		end
	end)
	player:GetAttributeChangedSignal("DodgeReadyAt"):Connect(function()
		TutorialService:Signal(player, "Dodge")
	end)
	player:GetAttributeChangedSignal("Flying"):Connect(function()
		if player:GetAttribute("Flying") == true then
			TutorialService:Signal(player, "Broom")
		end
	end)
	player:GetAttributeChangedSignal("Mana"):Connect(function()
		checkMana(player)
	end)
end

function TutorialService:Init(registry)
	DataService = registry.DataService
	OnboardingService = registry.OnboardingService
	SpellService = registry.SpellService
	CombatService = registry.CombatService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	LootService = registry.LootService
	ReceiptService = registry.ReceiptService
	SpellbookService = registry.SpellbookService
	IdentityService = registry.IdentityService
end

function TutorialService:Start()
	Net.get("RequestTutorial").OnServerEvent:Connect(onRequest)
	SpellService:OnCastAccepted(function(player: Player)
		TutorialService:Signal(player, "Cast")
		checkMana(player)
	end)
	CombatService:OnDamaged(function(humanoid: Humanoid, info: any)
		local source = info.source
		if
			source
			and (info.effective or info.amount or 0) > 0
			and not Players:GetPlayerFromCharacter(humanoid.Parent)
		then
			TutorialService:Signal(source, "Attack")
		end
	end)
	CombatService:OnHealed(function(humanoid: Humanoid, _healer: Player?, amount: number)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player and amount > 0 then
			TutorialService:Signal(player, "Heal")
		end
	end)
	InventoryService:OnEquippedChanged(function(player: Player)
		local equipped = InventoryService:GetEquipped(player)
		if equipped and type(equipped.Armor) == "table" then
			TutorialService:Signal(player, "Armor")
		end
	end)
	RaidService:OnRunStarted(function(player: Player)
		local state = stateOf(player)
		if state and TutorialSteps.noteRun(state, Clock.now()) then
			refresh(player)
		end
		TutorialService:Signal(player, "JoinMap")
	end)
	RaidService:OnRunEnded(function(player: Player, summary: any)
		explainUnbanked(player, summary)
		if summary.outcome == "Extracted" then
			TutorialService:Signal(player, "Extract")
		end
	end)
	-- 0.47 H01 facts. The owners always have these hooks in the game; the
	-- 0.46 spec harness mocks only the 0.46 owners, hence the checks.
	if RaidService.OnSettle then
		RaidService:OnSettle("Tutorial", function(player: Player, data: any, summary: any)
			TutorialService:Settle(player, data, summary)
		end)
	end
	if InventoryService.OnEquipPreviewed then
		InventoryService:OnEquipPreviewed(function(player: Player, preview: any)
			if preview.kind == "Wand" then
				TutorialService:Signal(player, "CompareWand")
			end
		end)
	end
	if SpellbookService then
		SpellbookService:OnSchoolChosen(function(player: Player)
			TutorialService:Signal(player, "School")
		end)
	end
	if LootService then
		LootService:OnFound(function(player: Player, found: { any })
			if #found > 0 and not RaidService:IsRed(player) then
				TutorialService:Signal(player, "Loot")
			end
		end)
	end
	OnboardingService:OnSkipped(function(player: Player)
		local state = stateOf(player)
		if state then
			local inPrologue = TutorialService:PrologueStage(player) ~= nil
			TutorialSteps.skip(state, Clock.now())
			focus[player] = nil
			if inPrologue then
				PrologueRules.advance((state :: any).Prologue, "Leave")
				TutorialService:Milestone(player, "Skipped")
			end
			refresh(player)
		end
	end)
	-- 0.48 WP01: the Path extra completes when the free first Path is chosen
	if IdentityService and IdentityService.OnChanged then
		IdentityService:OnChanged(function(player: Player)
			if player:GetAttribute("PathChosen") == true then
				TutorialService:Signal(player, "PathChosen")
			end
		end)
	end
	Players.PlayerAdded:Connect(function(player: Player)
		joinedAt[player] = os.clock()
	end)
	for _, player in Players:GetPlayers() do
		joinedAt[player] = joinedAt[player] or os.clock()
	end
	-- the load step below; under Entry048 it waits for a finished creation
	local waiting: { [Player]: boolean } = {}
	local function onReady(player: Player, data: any)
		TutorialService:Begin(player, data)
		local state, onboarding = stateOf(player)
		if state and isActive(state, onboarding) then
			-- FA-0.47-16: a step whose feature is off (School while
			-- SpellLearning047 is off) is passed, never shown
			TutorialSteps.passGated(state, FeatureFlags.isEnabled, Clock.now())
			watch(player)
			-- a school chosen before this step (or before 0.47) counts
			if SpellbookService and SpellbookService:GetStarter(player) ~= "" then
				TutorialSteps.signal(state, "School", place(), Clock.now())
			end
			if TutorialService:PrologueStage(player) then
				TutorialService:Milestone(player, "Join", { stage = TutorialService:PrologueStage(player) })
			end
		end
		refresh(player)
	end
	local function creationPending(player: Player): boolean
		return IdentityService ~= nil
			and IdentityService.CreationPending ~= nil
			and IdentityService:CreationPending(player)
	end
	DataService:OnLoaded(function(player: Player, data: any)
		if not enabled() then
			return
		end
		if creationPending(player) then
			waiting[player] = true
			return
		end
		onReady(player, data)
	end)
	-- 0.48 Entry048: the tutorial starts when the character's creation ends
	if IdentityService and IdentityService.OnCreationDone then
		IdentityService:OnCreationDone(function(player: Player)
			local data = DataService:GetData(player)
			if waiting[player] and enabled() and data and player.Parent == Players then
				waiting[player] = nil
				onReady(player, data)
			end
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		shown[player] = nil
		focus[player] = nil
		lastCrimeNotice[player] = nil
		joinedAt[player] = nil
		waiting[player] = nil
	end)
end

return TutorialService
