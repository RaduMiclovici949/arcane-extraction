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
-- Move is reported by the client; "Got it" only after a step's ackAfter.
--
-- Safety (RB.3 "no accidental crime or loss"): while the tutorial is active
-- and the Ghost-or-Red decision isn't made, :CrimeLocked refuses every crime
-- path (CrimeConsentService, merchant sales, the Veiled Exchange) and shows
-- the decision. A Ghost who dies loses nothing (DeathService), so no crime =
-- no loss. :InTutorial keeps the store closed (PurchaseService, MON.10).
-- Grants nothing.
--
-- Remote: RequestTutorial(action: "Skip" | "Step" | "Decide", arg: string?)
-- -> TutorialSnapshot(snapshot) and the "TutorialStep" Player attribute.
-- The snapshot carries the MON.10 measurement (seconds from the tutorial
-- start to the first expedition, the whole duration and a step timeline).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Tutorial = require(Shared.Config.Tutorial)
local TutorialSteps = require(Shared.Util.TutorialSteps)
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

local Snapshot = Net.get("TutorialSnapshot")
local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.25)

-- In memory: which step the player sees and since when (the server's own
-- ackAfter clock), a forced step (Crime after a blocked crime), toast throttle.
local shown: { [Player]: { id: string, at: number } } = {}
local focus: { [Player]: string } = {}
local lastCrimeNotice: { [Player]: number } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Onboarding")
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
	local done, total = TutorialSteps.progress(state)
	return {
		active = isActive(state, onboarding),
		step = step,
		index = if step then TutorialSteps.indexOf(step) else 0,
		done = done,
		total = total,
		skipped = onboarding.Skipped == true or state.SkippedAt ~= nil,
		ackIn = if def
				and def.signal ~= "client"
				and def.ackAfter
			then math.max(0, math.ceil(def.ackAfter - shownFor(player, def.id)))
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
	data.Onboarding.Tutorial = state
	return true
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
		TutorialSteps.skip(state, now)
		focus[player] = nil
		OnboardingService:Skip(player) -- final; also ends the NextGoal banner
		refresh(player)
	elseif action == "Step" and arg ~= nil then
		local id = arg :: string
		if TutorialSteps.acknowledge(state, id, place(), shownFor(player, id), now) then
			refresh(player)
		end
	elseif action == "Decide" and arg ~= nil then
		if TutorialSteps.decide(state, arg :: string, now) then
			focus[player] = nil
			Notify:FireClient(player, Text.get(`Tutorial.Crime.Chose{state.Crime}`), "info")
			refresh(player)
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
		if summary.outcome == "Extracted" then
			TutorialService:Signal(player, "Extract")
		end
	end)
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
			TutorialSteps.skip(state, Clock.now())
			focus[player] = nil
			refresh(player)
		end
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		if not enabled() then
			return
		end
		TutorialService:Begin(player, data)
		local state, onboarding = stateOf(player)
		if state and isActive(state, onboarding) then
			watch(player)
		end
		refresh(player)
	end)
	Players.PlayerRemoving:Connect(function(player)
		shown[player] = nil
		focus[player] = nil
		lastCrimeNotice[player] = nil
	end)
end

return TutorialService
