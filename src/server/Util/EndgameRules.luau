--!strict
-- 0.47 G04 endgame rules (Config/Endgame047). Pure, unit-tested
-- (tests/Endgame047G). EndgameService feeds it server facts only.
--
--   ladderState(ladder, facts)        -> "done" | "open" | "locked", why key
--   verifyLadder(ladder, evidence)    -> ok, why key (a verified completion)
--   veteranEligible(data)             -> boolean
--   runFacts(summary, tracker, tier)  -> qualified contract facts
--                                        ("<kind>:<condition>" = count)
--   shardWeeks / earnModel            -> earned Aether Shard pacing
--   shardKey(week, n)                 -> GrantShards key of a weekly slot
--   isEventSource / questFact /       -> classify the owners' accepted records
--   isRepairReceipt                      into run facts (0.47 G seams)
--   captureTracker / readTracker /    -> 0.47 H (save v33, OB-G-52): the run
--   readDeep                             evidence kept in the settlement record
--                                        (validated on read, fail closed)

local Shared = game:GetService("ReplicatedStorage").Shared
local Endgame = require(Shared.Config.Endgame047)
local Identity = require(Shared.Config.Identity)
local Progression = require(Shared.Config.Progression)
local ModifierRules = require(Shared.Util.ModifierRules)
local Events047 = require(Shared.Config.Events047)
local Restoration = require(Shared.Config.Restoration047)
local ServiceDeskRules = require(script.Parent.ServiceDeskRules)

local EndgameRules = {}

export type LadderFacts = {
	done: boolean, -- the ladder receipt / title is already owned
	rank: number, -- current Ascension rank
	level: number,
	regionOpen: boolean,
	regionMinLevel: number,
	flagsOn: boolean, -- the systems the ladder runs through are enabled
}

function EndgameRules.ladderState(ladder: Endgame.Ladder, facts: LadderFacts): (string, string?)
	if facts.done then
		return "done", nil
	elseif not facts.flagsOn then
		return "locked", "Endgame.WhySystemsOff"
	elseif not facts.regionOpen then
		return "locked", "Endgame.WhyRegionClosed"
	elseif facts.rank < ladder.ascensionMin then
		return "locked", "Endgame.WhyRank"
	elseif facts.level < facts.regionMinLevel then
		return "locked", "Endgame.WhyLevel"
	end
	return "open", nil
end

-- The modifier of the ladder was active in its region at `at` (route start).
function EndgameRules.modifierActive(ladder: Endgame.Ladder, at: number): boolean
	for _, active in ModifierRules.activeList(ladder.region, at) do
		if active.id == ladder.modifier then
			return true
		end
	end
	return false
end

export type Evidence = {
	routeId: string,
	outcome: string,
	role: string?, -- "Police" = Watch duty (deep routes are never on duty)
	ascensionRank: number?, -- the rank the run was admitted at (RaidService run record)
	admission: string?, -- Admission.check result for the region (nil = admitted)
	modifierOn: boolean, -- the modifier flag is on
	startedAt: number, -- deep route start (server clock)
	stageReceipts: { [string]: boolean }, -- stage receipt id -> its deep:<runId>:<id> receipt is recorded
}

-- A verified completion: the named route, extracted, admitted at the rank
-- and by normal admission, started inside the modifier window, with enough
-- distinct stage receipts that the deep settlement really recorded.
function EndgameRules.verifyLadder(ladder: Endgame.Ladder, route: any, evidence: Evidence): (boolean, string?)
	if not route or evidence.routeId ~= ladder.route or route.id ~= ladder.route then
		return false, "Endgame.WhyRoute"
	elseif evidence.outcome ~= "Extracted" then
		return false, "Endgame.WhyNotExtracted"
	elseif evidence.role == "Police" then
		return false, "Endgame.WhyDuty"
	elseif (evidence.ascensionRank or 0) < ladder.ascensionMin then
		return false, "Endgame.WhyRank"
	elseif evidence.admission ~= nil then
		return false, "Endgame.WhyAdmission"
	elseif not evidence.modifierOn or not EndgameRules.modifierActive(ladder, evidence.startedAt) then
		return false, "Endgame.WhyModifier"
	end
	local distinct = 0
	for _, stage in route.stages do
		if evidence.stageReceipts[stage.receipt] == true then
			distinct += 1
		end
	end
	if distinct < ladder.stagesNeeded then
		return false, "Endgame.WhyStages"
	end
	return true, nil
end

-- Veteran contracts are offered to high-level or Ascended wizards.
function EndgameRules.veteranEligible(data: any): boolean
	local rank = if type(data.Ascension) == "table" then data.Ascension.Rank or 0 else 0
	return (data.Level or 1) >= Endgame.Veteran.MinLevel or rank >= Endgame.Veteran.MinAscension
end

export type Tracker = {
	runId: string,
	maxTier: number, -- highest tier worn or carried (gear) seen during the run
	observed: boolean, -- the entry snapshot was taken on this server
	cleanBoss: number, -- boss successes contributed to before any down / death
	downed: boolean, -- downed or died during the run
	-- 0.47 G seams (OB-G-42..45): accepted records of this run, each a set of
	-- distinct proof keys so one record never counts twice
	phaseActions: { [string]: boolean }?, -- accepted event phase actions
	survey: { [string]: boolean }?, -- distinct authored survey points
	dispatches: { [string]: boolean }?, -- authored handoffs (provenance + recipient)
	repairs: { [string]: boolean }?, -- repairs / commissions with fixture or job proof
}

local function size(set: { [string]: boolean }?): number
	local n = 0
	if set then
		for _ in set do
			n += 1
		end
	end
	return n
end
EndgameRules.size = size

-- A world / district event id (the contribution sources that are events, not
-- boss encounters): GDE.Event.* (Config/Events047) or the authored EVn.
function EndgameRules.isEventSource(sourceId: string): boolean
	return Events047.ById[sourceId] ~= nil or string.match(sourceId, "^EV%d+$") ~= nil
end

-- Classifies a committed authored quest step proof (QuestService
-- OnAuthoredRecorded) into a run fact: "survey" | "dispatch" | "repair" and
-- its distinct key, or nil. Only the proof fields the authored runtime
-- verified count: a survey point anchor, a handoff with its provenance AND
-- its exact recipient, a fixture with its completed revision, a job id.
function EndgameRules.questFact(questId: string, proof: any): (string?, string?)
	local fields = type(proof) == "table" and proof.fields or nil
	if type(fields) ~= "table" then
		return nil, nil
	end
	local source = proof.source
	if source == "survey.record" and type(fields.surveyPointId) == "string" then
		return "survey", fields.surveyPointId
	elseif
		source == "handoff.commit"
		and type(fields.provenance) == "string"
		and type(fields.recipientId) == "string"
		and type(fields.itemUid) == "string"
	then
		return "dispatch", `{questId}:{fields.itemUid}`
	elseif source == "fixture.restore" and type(fields.fixtureId) == "string" and fields.completedRevision then
		return "repair", `fixture:{fields.fixtureId}:{fields.completedRevision}`
	elseif source == "craft.complete" and type(fields.jobId) == "string" then
		return "repair", `job:{fields.jobId}`
	elseif source == "job.claim" and type(fields.priorReceiptId) == "string" then
		return "repair", `job:{fields.priorReceiptId}`
	end
	return nil, nil
end

-- A committed receipt that proves a commission / repair at a site desk
-- (ServiceDeskService: material sink "sink:<id>:<day>", restoration
-- "<service>.receipt:<uid>:<grade>").
function EndgameRules.isRepairReceipt(receiptKind: string): boolean
	return receiptKind == ServiceDeskRules.ReceiptKind or receiptKind == Restoration.ReceiptKind
end

-- Qualified contract facts of one settled run (ContractService fact source).
-- Only server facts: the settlement summary and this server's run tracker.
-- No fact ever needs another real player (quiet-server rule).
-- `lossStreak` (0.47 H OB-G-46): counted losses right before this run
-- (Util/RunHistory over Expedition.Recent); nil = unknown, no Recovery fact.
function EndgameRules.runFacts(
	summary: any,
	tracker: Tracker?,
	regionTier: number?,
	lossStreak: number?
): { [string]: number }
	local facts: { [string]: number } = {}
	local extracted = summary.outcome == "Extracted"
	local mine = tracker ~= nil and tracker.runId == summary.runId
	if summary.role == "Police" then
		local duration = (summary.settledAt or 0) - (summary.startedAt or math.huge)
		if extracted and duration >= Endgame.Veteran.DutyMinSeconds then
			facts["ExtractRuns:Duty"] = 1
		end
	elseif
		extracted
		and not summary.wasRed
		and mine
		and (tracker :: Tracker).observed
		and regionTier ~= nil
		and regionTier >= Endgame.Veteran.LowGearMinTier
		and (tracker :: Tracker).maxTier <= regionTier - Endgame.Veteran.LowGearMargin
	then
		facts["ExtractRuns:LowGear"] = 1
	end
	if mine and (tracker :: Tracker).cleanBoss > 0 then
		facts["Kills:BossClean"] = (tracker :: Tracker).cleanBoss
	end
	-- 0.47 G seams: accepted records of this run, kept only by extracting
	if mine and extracted and summary.role ~= "Police" then
		local t = tracker :: Tracker
		if size(t.phaseActions) > 0 then
			facts["ExtractRuns:EventAction"] = 1
		end
		if size(t.survey) >= Endgame.Veteran.SurveyMinPoints then
			facts["ExtractRuns:Survey"] = 1
		end
		if size(t.dispatches) > 0 and not summary.wasRed then
			facts["ExtractRuns:Dispatch"] = 1
		end
		if size(t.repairs) > 0 then
			facts["ExtractRuns:Repair"] = 1
		end
		-- 0.47 H (OB-G-46): recovery on the ordinary kit after repeated
		-- counted losses (no gear above the region's tier, entry observed)
		if
			t.observed
			and regionTier ~= nil
			and t.maxTier <= regionTier
			and (lossStreak or 0) >= Endgame.Recovery.LossesNeeded
		then
			facts["ExtractRuns:Recovery"] = 1
		end
	end
	return facts
end

---------------------------------------------------------------------------
-- 0.47 H (save v33, OB-G-52): run evidence in the settlement record
---------------------------------------------------------------------------

-- Distinct-record counts are capped: they are facts, not lists.
EndgameRules.EvidenceCountCap = 64
local SET_FIELDS = { "phaseActions", "survey", "dispatches", "repairs" }

-- What the settlement record keeps of a run tracker (numbers and flags only).
function EndgameRules.captureTracker(tracker: Tracker): { [string]: any }
	local out: { [string]: any } = {
		RunId = tracker.runId,
		MaxTier = tracker.maxTier,
		Observed = tracker.observed == true,
		CleanBoss = tracker.cleanBoss,
		Downed = tracker.downed == true,
	}
	for _, field in SET_FIELDS do
		out[field] = math.min(size((tracker :: any)[field]), EndgameRules.EvidenceCountCap)
	end
	return out
end

local function count(value: any): number?
	if type(value) ~= "number" or value ~= value or value < 0 or value > 1e6 or value % 1 ~= 0 then
		return nil
	end
	return value
end

-- The tracker a settlement record proves for run `runId`, or nil (missing,
-- another run, or any malformed field: fail closed, never a partial guess).
function EndgameRules.readTracker(raw: any, runId: string?): Tracker?
	if type(raw) ~= "table" or type(runId) ~= "string" or raw.RunId ~= runId then
		return nil
	end
	local maxTier, cleanBoss = count(raw.MaxTier), count(raw.CleanBoss)
	if not maxTier or not cleanBoss or type(raw.Observed) ~= "boolean" or type(raw.Downed) ~= "boolean" then
		return nil
	end
	local tracker: any = {
		runId = runId,
		maxTier = maxTier,
		observed = raw.Observed,
		cleanBoss = cleanBoss,
		downed = raw.Downed,
	}
	for _, field in SET_FIELDS do
		local n = count(raw[field])
		if not n or n > EndgameRules.EvidenceCountCap then
			return nil
		end
		local set = {}
		for i = 1, n do
			set[`proof{i}`] = true -- distinct proofs were counted at capture
		end
		tracker[field] = set
	end
	return tracker
end

-- The deep route of run `runId` from its settlement record (DeepExpedition
-- capture): { routeId, startedAt } or nil (fail closed).
function EndgameRules.readDeep(raw: any, runId: string?): { routeId: string, startedAt: number }?
	if type(raw) ~= "table" or type(runId) ~= "string" or raw.RunId ~= runId then
		return nil
	end
	local startedAt = raw.StartedAt
	if type(raw.Route) ~= "string" or type(startedAt) ~= "number" or startedAt ~= startedAt then
		return nil
	end
	return { routeId = raw.Route, startedAt = startedAt }
end

function EndgameRules.shardKey(week: number, n: number): string
	return `vet:w{week}:{n}`
end

function EndgameRules.week(now: number): number
	return math.floor(now / (7 * 86400))
end

-- Earned shards a character collects once over a full career (level
-- milestones + every Ascension rank, and the whole Grimoire at 100 % when
-- `grimoire` is set: OB-G-51), from the real configs.
function EndgameRules.fixedEarned(maxRank: number, grimoire: boolean?): number
	local total = 0
	for _, amount in Progression.ShardLevels do
		total += amount
	end
	total += Progression.ShardsPerAscension * maxRank
	return if grimoire then total + Progression.ShardsGrimoireComplete else total
end

-- Weeks of veteran contracts needed to afford `price` after `fixed` shards.
function EndgameRules.shardWeeks(price: number, fixed: number): number
	local perWeek = Endgame.Shards.PerContract * Endgame.Shards.ContractsPerWeek
	return math.max(0, math.ceil((price - fixed) / perWeek))
end

-- The earned pacing per lineage rarity: { rarity, price, weeksFresh,
-- weeksAtX, weeksComplete } weeksFresh = no fixed source counted (a wizard
-- reaching level 60 with no Ascension), weeksAtX = after level 100 and
-- Ascension X, weeksComplete = the same plus the whole Grimoire (OB-G-51).
function EndgameRules.earnModel(maxRank: number): {
	{
		rarity: string,
		price: number,
		weeksFresh: number,
		weeksAtX: number,
		weeksComplete: number,
	}
}
	local rows = {}
	local fresh = Progression.ShardLevels[35] + Progression.ShardLevels[60]
	local atX = EndgameRules.fixedEarned(maxRank)
	local complete = EndgameRules.fixedEarned(maxRank, true)
	for rarity, price in Identity.ShardCost do
		table.insert(rows, {
			rarity = rarity,
			price = price,
			weeksFresh = EndgameRules.shardWeeks(price, fresh),
			weeksAtX = EndgameRules.shardWeeks(price, atX),
			weeksComplete = EndgameRules.shardWeeks(price, complete),
		})
	end
	table.sort(rows, function(a, b)
		return a.price < b.price
	end)
	return rows
end

return table.freeze(EndgameRules)
