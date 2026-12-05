--!strict
-- 0.48 WP12 player-experience analytics (Bible §32; docs/audits/0.48/
-- ANALYTICS.md). Flag Analytics048 (Release off = nothing is sent; no
-- listener does anything). Owns no save data and no gameplay state: per
-- session bookkeeping only (dedupe, funnel steps, rate cap).
--
-- Wraps Roblox AnalyticsService. Fire-and-forget: every handler runs in
-- pcall, every send runs in pcall, and no gameplay code reads anything here,
-- so an analytics failure can never change play. No remote: a client can
-- never report an analytics event (only server-verified owner facts).
--
-- Facts (owner hooks; schema Config/Analytics048, rules Shared/Util/
-- AnalyticsRules):
--   TutorialService:OnMilestone   opening funnel (join, control, accepted
--                                 cast, confirmed hit, victory, bell, gate)
--   SpellService:OnCastAccepted / CombatService:OnDamaged / LootService:
--                                 OnFound (Map)   first spell / hit / loot
--   RaidService:OnRunStarted / OnRunEnded (after the required settlement)
--                                 expedition start / outcome, recovery
--   RecoveryService:OnFriction    frustration classes, interface friction,
--                                 recovery offered
--   AdventureGuideService:OnGuideEvent   recommendation shown / accepted /
--                                 dismissed / refused (direction)
--   DiscoveryService:OnMarked     feature encountered / used, hints
--   ReturnService:OnRecap         recap shown / claimed / dismissed, resume
--   ContractService:OnCompleted, SpellbookService:OnSchoolChosen   branches
--   DataService:OnLoaded / OnReleasing   cohort, join, session end
--   a bounded first-move sampler (cohort New only) for the first movement
--
-- Studio: nothing is sent. With Workspace attribute AnalyticsDebug048 = true
-- each accepted event is printed to Output and kept in .recent instead.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local HttpService = game:GetService("HttpService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config.Analytics048)
local AnalyticsRules = require(Shared.Util.AnalyticsRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)

local ExperienceAnalyticsService = {}
-- Every owner is optional: a missing one only means fewer events.
ExperienceAnalyticsService.OptionalDependencies = {
	"TutorialService",
	"RecoveryService",
	"AdventureGuideService",
	"DiscoveryService",
	"ReturnService",
	"SpellService",
	"CombatService",
	"LootService",
	"ContractService",
	"SpellbookService",
	"ExpeditionService",
}

-- First-move sampler settings (tests shorten them).
ExperienceAnalyticsService.MoveSamples = Config.MoveSamples
ExperienceAnalyticsService.MoveSampleSeconds = Config.MoveSampleSeconds
ExperienceAnalyticsService.BufferSize = 200

export type Sent = { name: string, api: string, step: number?, value: number, fields: { AnalyticsRules.Field } }
-- Accepted events (live, or Studio with the debug attribute): tests and the
-- Studio benchmark read this. Never read by gameplay.
ExperienceAnalyticsService.recent = {} :: { Sent }

type Session = {
	joinAt: number,
	loadedAt: number, -- os.time at profile load
	controlAt: number?,
	cohort: string?,
	onboarding: boolean,
	seen: { [string]: boolean },
	logged: { [string]: boolean },
	rate: AnalyticsRules.RateState,
	counts: { [string]: number },
	guided: boolean,
	returnTier: string?,
	funnelId: string,
	stage: string?,
	reanchor: boolean,
}

local DataService: any
local RaidService: any
local registry: any = {}
local sessions: { [Player]: Session } = {}
local closing = false

local function enabled(): boolean
	return FeatureFlags.isEnabled(Config.Flag)
end

local function owner(name: string): any
	return registry[name]
end

-- A call into an owner's read API that can never throw into a handler.
local function ask(name: string, method: string, ...: any): any
	local target = owner(name)
	if not target or type(target[method]) ~= "function" then
		return nil
	end
	local ok, result = pcall(target[method], target, ...)
	return if ok then result else nil
end

local function session(player: Player): Session
	local s = sessions[player]
	if not s then
		s = {
			joinAt = os.clock(),
			loadedAt = os.time(),
			controlAt = nil,
			cohort = nil,
			onboarding = false,
			seen = {},
			logged = {},
			rate = AnalyticsRules.newRate(os.clock()),
			counts = {},
			guided = false,
			returnTier = nil,
			funnelId = HttpService:GenerateGUID(false), -- random; never a user id
			stage = nil,
			reanchor = false,
		}
		sessions[player] = s
	end
	return s
end

local function inTutorial(player: Player): boolean
	return ask("TutorialService", "InTutorial", player) == true
end

local function cohortOf(player: Player, data: any): string
	local stats = data and data.Stats
	local extractions = if type(stats) == "table" and type(stats.Extractions) == "number" then stats.Extractions else 0
	return AnalyticsRules.cohort({
		inTutorial = inTutorial(player),
		extractions = extractions,
		beginner = ask("ExpeditionService", "IsBeginner", player) == true,
	})
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local backendCache: any = nil
local function backend(): any
	if backendCache == nil then
		local ok, found = pcall(function()
			return game:GetService("AnalyticsService")
		end)
		backendCache = if ok and found then found else false
	end
	return backendCache or nil
end

local function isStudio(): boolean
	local ok, result = pcall(function()
		return RunService:IsStudio()
	end)
	return ok and result == true
end

local function studioDebug(): boolean
	local ok, result = pcall(function()
		return workspace:GetAttribute(Config.StudioDebugAttribute)
	end)
	return ok and result == true
end

local function remember(entry: Sent)
	local list = ExperienceAnalyticsService.recent
	table.insert(list, entry)
	while #list > ExperienceAnalyticsService.BufferSize do
		table.remove(list, 1)
	end
end

local function deliver(
	player: Player,
	name: string,
	event: Config.Event,
	payload: { AnalyticsRules.Field },
	value: number,
	s: Session
)
	local custom: { [string]: string }? = nil
	if #payload > 0 then
		local fields: { [string]: string } = {}
		for index, field in payload do
			fields[Config.CustomFieldNames[index]] = `{field.key}:{field.value}`
		end
		custom = fields
	end
	local entry: Sent = { name = name, api = event.api, step = event.step, value = value, fields = payload }
	if isStudio() then
		if studioDebug() then
			remember(entry)
			local parts = {}
			for _, field in payload do
				table.insert(parts, `{field.key}={field.value}`)
			end
			print(`[Analytics048] {name} step={event.step or "-"} value={value} {table.concat(parts, " ")}`)
		end
		return
	end
	remember(entry)
	local svc = backend()
	if not svc then
		return
	end
	pcall(function()
		if event.api == "Onboarding" then
			svc:LogOnboardingFunnelStepEvent(player, event.step, name, custom)
		elseif event.api == "Funnel" then
			svc:LogFunnelStepEvent(player, event.funnel, s.funnelId, event.step, name, custom)
		else
			svc:LogCustomEvent(player, name, value, custom)
		end
	end)
end

-- Emits one event for a verified fact. Returns true when it was accepted.
-- `key` = the dedupe key part for events with dedupe = "key".
function ExperienceAnalyticsService:Emit(
	player: Player,
	name: string,
	fields: { [string]: any }?,
	key: string?
): boolean
	if not enabled() then
		return false
	end
	local s = sessions[player]
	local event = Config.Events[name]
	if not s or not event then
		return false
	end
	if event.api == "Onboarding" and not s.onboarding then
		return false
	end
	local dedupe = AnalyticsRules.dedupeKey(name, key)
	if s.seen[dedupe] or not AnalyticsRules.stepAllowed(s.logged, name) then
		return false
	end
	local payload = AnalyticsRules.payload(name, fields)
	if not payload or not AnalyticsRules.allow(s.rate, os.clock()) then
		return false
	end
	s.seen[dedupe] = true
	if event.step then
		s.logged[name] = true
	end
	local value = if event.value == "elapsed" then AnalyticsRules.value(os.clock() - s.joinAt) else 1
	deliver(player, name, event, payload, value, s)
	return true
end

local function emit(player: Player, name: string, fields: { [string]: any }?, key: string?)
	ExperienceAnalyticsService:Emit(player, name, fields, key)
end

-- Runs a hook handler so that nothing can escape into the owner.
local function guarded(handler: (...any) -> ()): (...any) -> ()
	return function(...: any)
		if not enabled() then
			return
		end
		local ok, err = pcall(handler :: any, ...)
		if not ok and isStudio() and studioDebug() then
			warn(`[Analytics048] handler failed: {err}`)
		end
	end
end

local function elapsedOf(s: Session, sinceJoin: any?): string?
	local seconds = if type(sinceJoin) == "number" then sinceJoin else os.clock() - s.joinAt
	return AnalyticsRules.bucket(seconds)
end

local function sinceControlOf(s: Session): string?
	if not s.controlAt then
		return "NoControl"
	end
	return AnalyticsRules.bucket(os.clock() - s.controlAt)
end

local function timing(player: Player, name: string, info: any?)
	local s = sessions[player]
	if not s then
		return
	end
	emit(player, name, { elapsed = elapsedOf(s, info and info.sinceJoin), sinceControl = sinceControlOf(s) })
end

---------------------------------------------------------------------------
-- Funnels and classifications
---------------------------------------------------------------------------

local function resume(player: Player, branch: string)
	local s = sessions[player]
	if s and s.returnTier then
		emit(player, "ReturnResumed", { tier = s.returnTier, branch = branch })
	end
end

-- An activity started (expedition, study, a peaceful / social feature used).
local function activityStarted(player: Player, branch: string, nth: string?, onboarding: boolean)
	local s = sessions[player]
	if not s then
		return
	end
	local guided = if s.guided then "Guided" else "Independent"
	if onboarding then
		emit(player, "AdventureStarted", { branch = branch, result = guided })
	end
	if (s.cohort == "New" or s.cohort == "Early") and not inTutorial(player) then
		emit(player, "IndependentActivityStarted", { branch = branch, result = guided, nth = nth }, branch)
	end
	resume(player, branch)
end

local function activityCompleted(player: Player, branch: string)
	local s = sessions[player]
	if not s then
		return
	end
	if s.cohort == "New" or s.cohort == "Early" then
		emit(player, "IndependentActivityCompleted", { branch = branch, cohort = s.cohort }, branch)
	end
end

-- A friction fact: frustration class (PX08-07) + interface friction (PX08-09).
local function friction(player: Player, kind: string, category: string?)
	local s = sessions[player]
	if not s then
		return
	end
	local count = (s.counts[kind] or 0) + 1
	s.counts[kind] = count
	local class = AnalyticsRules.classify(kind, count)
	if class then
		emit(player, "FrustrationClassified", { result = class, reason = kind, cohort = s.cohort }, `{kind}:{class}`)
	end
	if category == "Rule" or Config.Classification.UnclearIfRepeated[kind] then
		if count == 1 then
			emit(player, "UIActionFailed", { reason = kind, result = "Single" }, `{kind}:Single`)
		elseif count == Config.RepeatAfter then
			emit(player, "UIActionFailed", { reason = kind, result = "Repeated" }, `{kind}:Repeated`)
		end
	end
	if kind == "Defeated" or kind == "Arrested" or kind == "LeftWhileRed" then
		local streak = ask("ExpeditionService", "LossStreak", player, nil, os.time())
		emit(player, "RecoveryOffered", { reason = kind, streak = AnalyticsRules.streak(streak) }, `{kind}#{count}`)
	end
end

---------------------------------------------------------------------------
-- Owner hooks
---------------------------------------------------------------------------

local function onMilestone(player: Player, name: string, info: any)
	local fact = if type(info) == "table" then info else {}
	if fact.replay then
		return -- lesson replays pay nothing and are never first-session facts
	end
	local s = sessions[player]
	if not s then
		return
	end
	s.stage = name
	if name == "Join" then
		local stage = if type(fact.stage) == "string" then fact.stage else "None"
		emit(player, "JoinReady", { stage = stage, cohort = s.cohort })
	elseif name == "Control" then
		s.controlAt = os.clock()
		s.reanchor = true
		emit(player, "ControlReady", { elapsed = elapsedOf(s, fact.sinceJoin) })
	elseif name == "CastAccepted" then
		timing(player, "FirstSpell", fact)
	elseif name == "Hit" then
		timing(player, "FirstHit", fact)
	elseif name == "Victory" then
		emit(player, "FirstCombatVictory", { elapsed = elapsedOf(s, fact.sinceJoin), branch = "Prologue" })
	elseif name == "BellTaken" then
		emit(player, "FirstLoot", { elapsed = elapsedOf(s, fact.sinceJoin), branch = "Prologue" })
	elseif name == "GateStart" then
		emit(player, "GateStart", { elapsed = elapsedOf(s, fact.sinceJoin), branch = "Prologue" })
	elseif name == "GateLeft" then
		friction(player, "GateLeft", nil)
	elseif name == "GateComplete" then
		-- authoritative: the bell's receipt committed (or was already held)
		if fact.outcome == "committed" or fact.outcome == "duplicate" then
			local elapsed = elapsedOf(s, fact.sinceJoin)
			emit(player, "FirstExtract", { elapsed = elapsed, branch = "Prologue" })
			emit(player, "OpeningEnded", { branch = "Prologue", elapsed = elapsed })
		end
	elseif name == "Skipped" then
		emit(player, "OpeningEnded", { branch = "Skipped", elapsed = elapsedOf(s, fact.sinceJoin) })
		friction(player, "TutorialSkipped", nil)
	end
end

local function onLoaded(player: Player, data: any)
	if not enabled() then
		return
	end
	local s = session(player)
	s.loadedAt = os.time()
	s.cohort = cohortOf(player, data)
	s.onboarding = s.cohort == "New"
	if s.onboarding then
		local stage = ask("TutorialService", "PrologueStage", player)
		if type(stage) ~= "string" then
			local step = player:GetAttribute("TutorialStep")
			stage = if type(step) == "string" and Config.Fields.stage[step] then step else "None"
		end
		emit(player, "JoinReady", { stage = stage, cohort = s.cohort })
		task.spawn(ExperienceAnalyticsService.SampleMoves, ExperienceAnalyticsService, player)
	end
	-- the first extraction's safe return to a hub (confirmed: settled, no run)
	local stats = data and data.Stats
	local expedition = data and data.Expedition
	if
		PlaceInfo.kind() ~= "Map"
		and type(stats) == "table"
		and stats.Extractions == 1
		and data.Run == nil
		and type(expedition) == "table"
		and type(expedition.LastSettledAt) == "number"
		and os.time() - expedition.LastSettledAt <= Config.TavernReturnWindow
		and ask("RaidService", "HasPendingSettlement", player) ~= true
	then
		s.onboarding = true -- the first-session funnel's last step
		emit(player, "TavernReturn", { branch = "Expedition" })
	end
end

local function onReleasing(player: Player, data: any)
	local s = sessions[player]
	if not s then
		return
	end
	local elapsed = elapsedOf(s, nil)
	local tutorial = inTutorial(player)
	local result = "Unknown"
	if closing then
		result = "ServerClose"
	elseif
		PlaceInfo.kind() ~= "Map"
		and type(data) == "table"
		and data.Run == nil
		and not tutorial
		and ask("RaidService", "HasPendingSettlement", player) ~= true
	then
		result = "SafeStop"
	end
	if tutorial then
		local stage = s.stage or ask("TutorialService", "PrologueStage", player) or player:GetAttribute("TutorialStep")
		if type(stage) ~= "string" or not Config.Fields.stage[stage] then
			stage = "Unknown"
		end
		emit(player, "TutorialStageLeft", {
			stage = stage,
			result = if result == "ServerClose" then "ServerClose" else "Unknown",
			elapsed = elapsed,
		})
	end
	emit(player, "SessionEnd", { result = result, cohort = s.cohort, elapsed = elapsed })
end

local function onRunStarted(player: Player)
	local data = DataService:GetData(player)
	local run = data and data.Run
	if type(run) ~= "table" then
		return
	end
	-- count the start where it happened (a map arrival re-fires the hook)
	local s = sessions[player]
	if not s or (type(run.StartedAt) == "number" and run.StartedAt < s.loadedAt) then
		return
	end
	local branch = if run.Role == "Police" then "Watch" else "Expedition"
	local raids = if type(data.Stats) == "table" then data.Stats.Raids else nil
	activityStarted(player, branch, AnalyticsRules.nth(raids), true)
end

local function onRunEnded(player: Player, summary: any)
	if type(summary) ~= "table" or summary.outcome ~= "Extracted" then
		return -- a failure is reported by RecoveryService:OnFriction
	end
	local branch = if summary.role == "Police" then "Watch" else "Expedition"
	local data = DataService:GetData(player)
	local stats = data and data.Stats
	if branch == "Expedition" and type(stats) == "table" and stats.Extractions == 1 then
		local s = sessions[player]
		local elapsed = if s then elapsedOf(s, nil) else nil
		emit(player, "FirstExtract", { elapsed = elapsed, branch = "Expedition" })
		emit(player, "AdventureCompleted", { branch = "Expedition", elapsed = elapsed })
	end
	activityCompleted(player, branch)
	local streak = ask("ExpeditionService", "LossStreak", player, summary.runId, os.time())
	if type(streak) == "number" and streak >= 1 then
		emit(player, "RecoverySucceeded", { streak = AnalyticsRules.streak(streak) }, tostring(summary.runId))
	end
end

local function onGuideEvent(player: Player, event: string, info: any)
	local s = sessions[player]
	if not s or type(info) ~= "table" then
		return
	end
	local category = info.category
	local branch = if type(category) == "string" and Config.Fields.branch[category] then category else "Other"
	local key = `{event}:{tostring(info.key)}`
	if event == "Shown" or event == "Accepted" or event == "Dismissed" then
		emit(player, "GuideEvent", { result = event, branch = branch, cohort = s.cohort }, key)
	end
	if event == "Accepted" then
		s.guided = true
		if not inTutorial(player) then
			emit(player, "GoalSelected", { branch = branch })
		end
		resume(player, branch)
	elseif event == "Refused" then
		emit(player, "GuideEvent", { result = "Refused", branch = branch, cohort = s.cohort }, key)
		friction(player, "GuideStale", nil)
	end
end

local function onMarked(player: Player, featureId: string, event: string)
	local s = sessions[player]
	if not s or type(featureId) ~= "string" then
		return
	end
	local family = AnalyticsRules.family(featureId)
	if event == "encounter" or event == "use" then
		local result = if event == "use" then "Used" else "Encountered"
		emit(player, "FeatureUse", { family = family, result = result, cohort = s.cohort }, `{featureId}:{event}`)
		local branch = Config.BranchByFamily[family]
		if event == "use" and branch then
			activityStarted(player, branch, nil, true)
		end
	elseif event == "hint" or event == "help" then
		local result = if event == "help" then "Help" else "Hint"
		emit(player, "HintShown", { family = family, result = result }, `{featureId}:{event}`)
		if event == "help" then
			friction(player, "DiscoveryStruggle", nil)
		end
	end
end

local function onRecap(player: Player, event: string, info: any)
	local s = sessions[player]
	if not s then
		return
	end
	local tier = if type(info) == "table" and type(info.tier) == "string" then info.tier else "Returning"
	if event == "Shown" then
		s.returnTier = tier
		s.cohort = "Returning"
		emit(player, "RecapShown", { tier = tier })
	elseif event == "Claimed" then
		emit(player, "RecapClaimed", { tier = s.returnTier or tier })
	elseif event == "Dismissed" then
		emit(player, "ReturnDismissed", { tier = s.returnTier or tier })
	end
end

-- Bounded first-move sampler (cohort New only): server-observed horizontal
-- displacement of the character, re-anchored at Control and after a jump
-- larger than MoveMax (a server teleport). Ends at the first move.
function ExperienceAnalyticsService:SampleMoves(player: Player)
	local anchor: any = nil
	for _ = 1, ExperienceAnalyticsService.MoveSamples do
		task.wait(ExperienceAnalyticsService.MoveSampleSeconds)
		local s = sessions[player]
		if not s or player.Parent ~= Players or s.seen.FirstMove or not enabled() then
			return
		end
		if s.reanchor then
			anchor = nil
			s.reanchor = false
		end
		local character: any = player.Character
		local root: any = character and character:FindFirstChild("HumanoidRootPart")
		if not root then
			anchor = nil
			continue
		end
		local position = root.Position
		if anchor == nil then
			anchor = position
			continue
		end
		local dx, dz = position.X - anchor.X, position.Z - anchor.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		if distance > Config.MoveMax then
			anchor = position
		elseif distance >= Config.MoveMin then
			pcall(timing, player, "FirstMove", nil)
			return
		end
	end
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function ExperienceAnalyticsService:Init(r)
	DataService = r.DataService
	RaidService = r.RaidService
	registry = { RaidService = RaidService }
	for _, name in ExperienceAnalyticsService.OptionalDependencies do
		registry[name] = r[name]
	end
end

local function hook(name: string, method: string, handler: (...any) -> ())
	local target = owner(name)
	if target and type(target[method]) == "function" then
		target[method](target, guarded(handler))
	end
end

function ExperienceAnalyticsService:Start()
	DataService:OnLoaded(guarded(onLoaded))
	DataService:OnReleasing(guarded(onReleasing))
	RaidService:OnRunStarted(guarded(onRunStarted))
	RaidService:OnRunEnded(guarded(onRunEnded))
	hook("TutorialService", "OnMilestone", onMilestone)
	hook("RecoveryService", "OnFriction", friction)
	hook("AdventureGuideService", "OnGuideEvent", onGuideEvent)
	hook("DiscoveryService", "OnMarked", onMarked)
	hook("ReturnService", "OnRecap", onRecap)
	hook("SpellService", "OnCastAccepted", function(player: Player)
		timing(player, "FirstSpell", nil)
	end)
	hook("CombatService", "OnDamaged", function(humanoid: any, info: any)
		local source = type(info) == "table" and info.source
		if not source or not sessions[source] then
			return
		end
		local target = humanoid and humanoid.Parent
		if target and Players:GetPlayerFromCharacter(target) then
			return -- the first hit on a creature or dummy, not on a player
		end
		timing(source, "FirstHit", nil)
	end)
	hook("LootService", "OnFound", function(player: Player)
		local s = sessions[player]
		if s and ask("RaidService", "IsRed", player) ~= true then
			emit(player, "FirstLoot", { elapsed = elapsedOf(s, nil), branch = "Expedition" })
		end
	end)
	hook("ContractService", "OnCompleted", function(player: Player)
		local s = sessions[player]
		if s then
			emit(player, "AdventureCompleted", { branch = "Contract", elapsed = elapsedOf(s, nil) })
			activityCompleted(player, "Contract")
		end
	end)
	hook("SpellbookService", "OnSchoolChosen", function(player: Player)
		activityStarted(player, "School", nil, false)
	end)
	Players.PlayerAdded:Connect(function(player: Player)
		session(player)
	end)
	for _, player in Players:GetPlayers() do
		session(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		task.defer(function()
			sessions[player] = nil
		end)
	end)
	pcall(function()
		game:BindToClose(function()
			closing = true
		end)
	end)
end

return ExperienceAnalyticsService
