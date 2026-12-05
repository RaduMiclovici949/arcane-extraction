--!strict
-- 0.48 WP12 player-experience analytics schema (Bible §32,
-- Registers/Analytics_events.csv; docs/audits/0.48/ANALYTICS.md). Data only:
-- Shared/Util/AnalyticsRules decides, ExperienceAnalyticsService (Common)
-- listens to the real owners and sends through Roblox AnalyticsService.
--
-- Every event is a REAL server fact (an owner hook), never a client report.
-- Fields are bounded vocabularies (no names, ids, chat, coordinates, ages,
-- dates or free text); at most three per event (Roblox custom-field limit).
--
--   api          "Onboarding" = LogOnboardingFunnelStepEvent (one funnel per
--                user, the first-session funnel), "Funnel" = LogFunnelStepEvent
--                (recurring funnel `funnel`, one funnel session per server
--                session), "Custom" = LogCustomEvent
--   step         funnel step number (fixed order; skipped steps are allowed:
--                legitimate alternative branches)
--   after        steps that must already be logged in THIS server session
--                (same-scene chains: a hit needs an accepted cast first)
--   fields       allowed field keys, in custom-field order
--   dedupe       "once" = once per player session; "key" = once per
--                (event, caller key) per player session
--   value        "elapsed" = seconds since join (clamped), "one" = 1
--   denominator  what the rate is measured against (PX08-13)
--   hook         the owner fact that emits it
--   req          requirement ids

local Activities = require(script.Parent.Activities)
local Discovery = require(script.Parent.Discovery)
local Prologue = require(script.Parent.Prologue048)
local Recovery = require(script.Parent.Recovery048)
local Return048 = require(script.Parent.Return048)
local Tutorial = require(script.Parent.Tutorial)

export type Event = {
	api: string,
	funnel: string?,
	step: number?,
	after: { string }?,
	fields: { string },
	dedupe: string,
	value: string,
	denominator: string,
	hook: string,
	req: { string },
}

local function set(list: { string }): { [string]: boolean }
	local out: { [string]: boolean } = {}
	for _, value in list do
		out[value] = true
	end
	return table.freeze(out)
end

local function union(...: { string }): { string }
	local out: { string } = {}
	local seen: { [string]: boolean } = {}
	for _, list in { ... } do
		for _, value in list do
			if not seen[value] then
				seen[value] = true
				table.insert(out, value)
			end
		end
	end
	return out
end

-- Elapsed buckets (seconds, upper edges). [DEFAULT] (0.48 autonomous design):
-- edges at the Bible §32 targets (first spell 30 s, satisfying 45 s, reward
-- 135 s, extraction 3-5 min) so a bucket answers "within target?" directly.
local BucketEdges = { 10, 30, 45, 60, 90, 135, 180, 300, 600, 1800, 3600 }
local BucketLabels =
	{ "0-10s", "10-30s", "30-45s", "45-60s", "60-90s", "90-135s", "135-180s", "3-5m", "5-10m", "10-30m", "30-60m" }
local OVER = "60m+"

local stepIds: { string } = {}
for _, step in Tutorial.Steps do
	table.insert(stepIds, step.id)
end

local families: { string } = {}
do
	local seen: { [string]: boolean } = {}
	for _, feature in Discovery.List do
		local family = string.match(feature.id, "^([^%.]+)") or feature.id
		if not seen[family] then
			seen[family] = true
			table.insert(families, family)
		end
	end
end

local frictionKinds: { string } = {}
for kind in Recovery.Friction :: { [string]: string } do
	table.insert(frictionKinds, kind)
end
table.sort(frictionKinds)

local tiers: { string } = { "Returning" }
for _, tier in Return048.Tiers do
	table.insert(tiers, tier.id)
end

-- Reasons this lane classifies besides the Recovery friction kinds.
local extraReasons = { "GuideStale", "GateLeft", "DiscoveryStruggle", "TutorialSkipped" }

local Fields = {
	-- where in the opening / tutorial (prologue stages, milestones, tutorial steps)
	stage = set(union(Prologue.Stages, Prologue.Milestones, stepIds, { "None", "Unknown" })),
	-- New = no extraction yet / in the tutorial; Early = beginner runs;
	-- Established = past them; Returning = a welcome-back recap was shown
	cohort = set({ "New", "Early", "Established", "Returning" }),
	-- the kind of activity (Config/Activities categories + opening branches)
	branch = set(union(Activities.Categories, { "Prologue", "Skipped", "Social", "Tutorial", "Other" })),
	result = set({
		"Shown",
		"Accepted",
		"Dismissed",
		"Refused",
		"Claimed",
		"Encountered",
		"Used",
		"Hint",
		"Help",
		"Single",
		"Repeated",
		"SafeStop",
		"Unknown",
		"ServerClose",
		"Guided",
		"Independent",
		"Technical",
		"Unclear",
		"IntendedDifficulty",
		"Choice",
	}),
	reason = set(union(frictionKinds, extraReasons)),
	elapsed = set(union(BucketLabels, { OVER })),
	sinceControl = set(union(BucketLabels, { OVER, "NoControl" })),
	family = set(families),
	tier = set(tiers),
	streak = set({ "1", "2", "3+" }),
	nth = set({ "First", "Second", "Later" }),
}

local function event(spec: Event): Event
	return table.freeze(spec)
end

local ONB = "Onboarding"
local FIRST = "fresh character: a profile with no extraction yet (cohort New) in this session"

local Events: { [string]: Event } = {
	-- First-session funnel (Onboarding API; PX08-02 / 03 / 04 / 05).
	JoinReady = event({
		api = ONB,
		step = 1,
		fields = { "stage", "cohort" },
		dedupe = "once",
		value = "one",
		denominator = "eligible new join attempts: profiles loaded with cohort New (loading is reported separately by Creator Hub)",
		hook = "DataService:OnLoaded (cohort New) / TutorialService:OnMilestone Join",
		req = { "PX08-01", "PX08-02", "PX08-13" },
	}),
	ControlReady = event({
		api = ONB,
		step = 2,
		fields = { "elapsed" },
		dedupe = "once",
		value = "elapsed",
		denominator = "JoinReady users in the protected opening",
		hook = "TutorialService:OnMilestone Control (PrologueService: the player is placed and has control)",
		req = { "PX08-02", "PX08-03" },
	}),
	FirstMove = event({
		api = ONB,
		step = 3,
		fields = { "elapsed", "sinceControl" },
		dedupe = "once",
		value = "elapsed",
		denominator = FIRST,
		hook = "server-observed displacement of the character (bounded sampler, cohort New only)",
		req = { "PX08-03" },
	}),
	FirstSpell = event({
		api = ONB,
		step = 4,
		fields = { "elapsed", "sinceControl" },
		dedupe = "once",
		value = "elapsed",
		denominator = FIRST,
		hook = "TutorialService:OnMilestone CastAccepted / SpellService:OnCastAccepted",
		req = { "PX08-03" },
	}),
	FirstHit = event({
		api = ONB,
		step = 5,
		after = { "FirstSpell" },
		fields = { "elapsed", "sinceControl" },
		dedupe = "once",
		value = "elapsed",
		denominator = "FirstSpell users (first hit measured separately from the cast)",
		hook = "TutorialService:OnMilestone Hit / CombatService:OnDamaged (a non-player target)",
		req = { "PX08-03" },
	}),
	FirstCombatVictory = event({
		api = ONB,
		step = 6,
		after = { "FirstHit" },
		fields = { "elapsed", "branch" },
		dedupe = "once",
		value = "elapsed",
		denominator = "FirstHit users in the opening (once per prologue attempt)",
		hook = "TutorialService:OnMilestone Victory (the sentry concedes)",
		req = { "PX08-03" },
	}),
	FirstLoot = event({
		api = ONB,
		step = 7,
		fields = { "elapsed", "branch" },
		dedupe = "once",
		value = "elapsed",
		denominator = FIRST,
		hook = "TutorialService:OnMilestone BellTaken / LootService:OnFound while not Red (no item or location logged)",
		req = { "PX08-03" },
	}),
	GateStart = event({
		api = ONB,
		step = 8,
		fields = { "elapsed", "branch" },
		dedupe = "once",
		value = "elapsed",
		denominator = "FirstLoot users in the opening",
		hook = "TutorialService:OnMilestone GateStart",
		req = { "PX08-03" },
	}),
	FirstExtract = event({
		api = ONB,
		step = 9,
		fields = { "elapsed", "branch" },
		dedupe = "once",
		value = "elapsed",
		denominator = FIRST,
		hook = "GateComplete committed / duplicate (the receipt) or RaidService:OnRunEnded Extracted with Stats.Extractions = 1 (authoritative settlement; pending is not success)",
		req = { "PX08-02", "PX08-03" },
	}),
	OpeningEnded = event({
		api = ONB,
		step = 10,
		fields = { "branch", "elapsed" },
		dedupe = "once",
		value = "elapsed",
		denominator = "JoinReady users; the protected opening ended (Prologue = banked, Skipped); post-tutorial measures use the Prologue branch as their denominator",
		hook = "TutorialService:OnMilestone GateComplete committed / duplicate (Prologue) / Skipped (Skipped)",
		req = { "PX08-02", "PX08-04" },
	}),
	GoalSelected = event({
		api = ONB,
		step = 11,
		fields = { "branch" },
		dedupe = "once",
		value = "one",
		denominator = "post-tutorial eligible players (cohort New, tutorial over)",
		hook = "AdventureGuideService:OnGuideEvent Accepted (Track / Pin of a real eligible activity)",
		req = { "PX08-05" },
	}),
	AdventureStarted = event({
		api = ONB,
		step = 12,
		fields = { "branch", "result" },
		dedupe = "once",
		value = "elapsed",
		denominator = "JoinReady users: the first ordinary activity started (cohort New); branch = expedition / peaceful / social alternatives",
		hook = "RaidService:OnRunStarted, SpellbookService:OnSchoolChosen, DiscoveryService:OnMarked use (Config BranchByFamily)",
		req = { "PX08-02", "PX08-05" },
	}),
	AdventureCompleted = event({
		api = ONB,
		step = 13,
		fields = { "branch", "elapsed" },
		dedupe = "once",
		value = "elapsed",
		denominator = "AdventureStarted users",
		hook = "RaidService:OnRunEnded Extracted (first, authoritative settlement) / ContractService:OnCompleted",
		req = { "PX08-02" },
	}),
	TavernReturn = event({
		api = ONB,
		step = 14,
		fields = { "branch" },
		dedupe = "once",
		value = "one",
		denominator = "AdventureCompleted (expedition) users",
		hook = "DataService:OnLoaded in a hub: first extraction settled recently, no run, no pending settlement",
		req = { "PX08-02" },
	}),

	-- Custom events
	TutorialStageLeft = event({
		api = "Custom",
		fields = { "stage", "result", "elapsed" },
		dedupe = "once",
		value = "elapsed",
		denominator = "JoinReady users who leave while the tutorial is active (abandonment stage)",
		hook = "DataService:OnReleasing while TutorialService:InTutorial",
		req = { "PX08-04" },
	}),
	SessionEnd = event({
		api = "Custom",
		fields = { "result", "cohort", "elapsed" },
		dedupe = "once",
		value = "elapsed",
		denominator = "sessions (a short SafeStop session is a positive voluntary stop, PX08-17)",
		hook = "DataService:OnReleasing: ServerClose (BindToClose) / SafeStop (hub, no run, nothing pending) / Unknown; never guessed",
		req = { "PX08-17" },
	}),
	HintShown = event({
		api = "Custom",
		fields = { "family", "result" },
		dedupe = "key",
		value = "one",
		denominator = "relevant trigger cohort: players whose owner fact encountered the feature",
		hook = "DiscoveryService:OnMarked hint / help (the server pushed it)",
		req = { "PX08-06" },
	}),
	FeatureUse = event({
		api = "Custom",
		fields = { "family", "result", "cohort" },
		dedupe = "key",
		value = "one",
		denominator = "eligible first encounter (Encountered) -> verified first use (Used)",
		hook = "DiscoveryService:OnMarked encounter / use",
		req = { "PX08-06" },
	}),
	GuideEvent = event({
		api = "Custom",
		fields = { "result", "branch", "cohort" },
		dedupe = "key",
		value = "one",
		denominator = "recommendations shown (Shown) -> accepted / dismissed",
		hook = "AdventureGuideService:OnGuideEvent",
		req = { "PX08-05" },
	}),
	IndependentActivityStarted = event({
		api = "Custom",
		fields = { "branch", "result", "nth" },
		dedupe = "key",
		value = "one",
		denominator = "completed-prologue cohort (cohort New / Early, tutorial over); Guided = a guide card was accepted first",
		hook = "RaidService:OnRunStarted, SpellbookService:OnSchoolChosen, DiscoveryService:OnMarked use",
		req = { "PX08-05" },
	}),
	IndependentActivityCompleted = event({
		api = "Custom",
		fields = { "branch", "cohort" },
		dedupe = "key",
		value = "one",
		denominator = "started-activity cohort; no duplicate reward (settlement / contract receipt)",
		hook = "RaidService:OnRunEnded Extracted, ContractService:OnCompleted",
		req = { "PX08-05" },
	}),
	FrustrationClassified = event({
		api = "Custom",
		fields = { "result", "reason", "cohort" },
		dedupe = "key",
		value = "one",
		denominator = "sessions; result = Technical / Unclear / IntendedDifficulty / Choice (kept distinct)",
		hook = "RecoveryService:OnFriction, DiscoveryService:OnMarked help, AdventureGuideService:OnGuideEvent, TutorialService Skipped",
		req = { "PX08-07" },
	}),
	UIActionFailed = event({
		api = "Custom",
		fields = { "reason", "result" },
		dedupe = "key",
		value = "one",
		denominator = "attempted eligible actions refused by a rule; Repeated = the same refusal RepeatAfter times in a session",
		hook = "RecoveryService:OnFriction (Rule kinds), AdventureGuideService:OnGuideEvent Refused, prologue GateLeft",
		req = { "PX08-09" },
	}),
	RecoveryOffered = event({
		api = "Custom",
		fields = { "reason", "streak" },
		dedupe = "key",
		value = "one",
		denominator = "failed expedition cohort (defeat / arrest / left while Red); no commercial segmentation",
		hook = "RecoveryService:OnFriction Defeated / Arrested / LeftWhileRed (the recap with recovery choices)",
		req = { "PX08-08" },
	}),
	RecoverySucceeded = event({
		api = "Custom",
		fields = { "streak" },
		dedupe = "key",
		value = "one",
		denominator = "eligible failed cohort: an extraction right after counted losses (ExpeditionService:LossStreak)",
		hook = "RaidService:OnRunEnded Extracted with a loss streak >= 1",
		req = { "PX08-08" },
	}),
	ReturnDismissed = event({
		api = "Custom",
		fields = { "tier" },
		dedupe = "once",
		value = "one",
		denominator = "RecapShown users",
		hook = "ReturnService:OnRecap Dismissed",
		req = { "PX08-10" },
	}),

	-- Return funnel (recurring; one funnel session per server session)
	RecapShown = event({
		api = "Funnel",
		funnel = "Return048",
		step = 1,
		fields = { "tier" },
		dedupe = "once",
		value = "one",
		denominator = "returning cohort: hub sessions after Config/Return048.MinAbsence (absence tier only, no dates)",
		hook = "ReturnService:OnRecap Shown",
		req = { "PX08-10" },
	}),
	RecapClaimed = event({
		api = "Funnel",
		funnel = "Return048",
		step = 2,
		after = { "RecapShown" },
		fields = { "tier" },
		dedupe = "once",
		value = "one",
		denominator = "RecapShown users with a pending claim",
		hook = "ReturnService:OnRecap Claimed (the owner committed the claim)",
		req = { "PX08-10" },
	}),
	ReturnResumed = event({
		api = "Funnel",
		funnel = "Return048",
		step = 3,
		after = { "RecapShown" },
		fields = { "tier", "branch" },
		dedupe = "once",
		value = "one",
		denominator = "RecapShown users: a valid activity started after the welcome-back",
		hook = "after RecapShown: RaidService:OnRunStarted, guide Accepted, a feature used",
		req = { "PX08-10" },
	}),
}

-- Frustration classification (PX08-07). [DEFAULT] (0.48 autonomous design).
-- A Rule refusal is only "Unclear" when repeated; once it is an ordinary
-- interface refusal (UIActionFailed Single), not frustration.
local Classification = {
	Technical = set({
		"Disconnected",
		"FoundAway",
		"ConnectionReturn",
		"MapClosed",
		"Cancelled",
		"SettlementPending",
		"AckUnknown",
	}),
	IntendedDifficulty = set({ "Defeated", "Arrested", "RepeatedLoss" }),
	Choice = set({ "LeftWhileRed", "TutorialSkipped" }),
	Unclear = set({ "DiscoveryStruggle" }),
	UnclearIfRepeated = set({ "ClaimRejected", "AdmissionRefused", "GuideStale", "GateLeft" }),
}

return table.freeze({
	Version = "0.48",
	Flag = "Analytics048",
	Fields = table.freeze(Fields),
	Events = table.freeze(Events),
	MaxFields = 3, -- Roblox AnalyticsService custom fields per event
	CustomFieldNames = table.freeze({ "CustomField01", "CustomField02", "CustomField03" }),
	BucketEdges = table.freeze(BucketEdges),
	BucketLabels = table.freeze(BucketLabels),
	BucketOver = OVER,
	MaxValueSeconds = 3600, -- elapsed values are clamped (no exact long durations)
	Classification = table.freeze(Classification),
	RepeatAfter = 3, -- [DEFAULT] same refusal this many times in a session = Repeated
	-- feature family used for the first time -> independent activity branch
	BranchByFamily = table.freeze({
		Craft = "Artisan",
		Research = "Artisan",
		Profession = "Artisan",
		Property = "Home",
		Squad = "Social",
		Site = "Exploration",
		Utility = "Exploration",
		Contract = "Contract",
	}),
	-- Rate caps per player. [DEFAULT] (0.48 autonomous design): far above the
	-- schema's natural volume; a cap only ever drops analytics, never play.
	RatePerMinute = 20,
	SessionCap = 250,
	-- First-move sampler (cohort New only). [DEFAULT]: one sample a second for
	-- two minutes; a move is 4-40 studs of horizontal displacement (more is a
	-- server teleport and re-anchors).
	MoveSampleSeconds = 1,
	MoveSamples = 120,
	MoveMin = 4,
	MoveMax = 40,
	TavernReturnWindow = 1800, -- [DEFAULT] seconds after the first settlement
	-- Studio: nothing is sent; with this Workspace attribute set, events are
	-- printed to Output (and kept in the service's recent buffer) instead.
	StudioDebugAttribute = "AnalyticsDebug048",
	-- Retention windows (Creator Hub definitions; PX08-11 / 14). A cohort is
	-- interpreted only once its window plus MatureBufferDays has passed.
	RetentionWindows = table.freeze({ D1 = 1, D7 = 7, D30 = 30 }),
	MatureBufferDays = 1, -- [DEFAULT] Creator Hub processing delay
	MinSample = 30, -- [DEFAULT] below this a rate is reported as descriptive only (PX08-18)
})
