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

local Shared = game:GetService("ReplicatedStorage").Shared
local Endgame = require(Shared.Config.Endgame047)
local Identity = require(Shared.Config.Identity)
local Progression = require(Shared.Config.Progression)
local ModifierRules = require(Shared.Util.ModifierRules)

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
}

-- Qualified contract facts of one settled run (ContractService fact source).
-- Only server facts: the settlement summary and this server's run tracker.
-- No fact ever needs another real player (quiet-server rule).
function EndgameRules.runFacts(summary: any, tracker: Tracker?, regionTier: number?): { [string]: number }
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
	return facts
end

function EndgameRules.shardKey(week: number, n: number): string
	return `vet:w{week}:{n}`
end

function EndgameRules.week(now: number): number
	return math.floor(now / (7 * 86400))
end

-- Earned shards a character collects once over a full career (level
-- milestones + every Ascension rank), from the real configs.
function EndgameRules.fixedEarned(maxRank: number): number
	local total = 0
	for _, amount in Progression.ShardLevels do
		total += amount
	end
	return total + Progression.ShardsPerAscension * maxRank
end

-- Weeks of veteran contracts needed to afford `price` after `fixed` shards.
function EndgameRules.shardWeeks(price: number, fixed: number): number
	local perWeek = Endgame.Shards.PerContract * Endgame.Shards.ContractsPerWeek
	return math.max(0, math.ceil((price - fixed) / perWeek))
end

-- The earned pacing per lineage rarity: { rarity, price, weeksFresh, weeksAtX }
-- weeksFresh = no fixed source counted (a wizard reaching level 60 with no
-- Ascension), weeksAtX = after level 100 and Ascension X.
function EndgameRules.earnModel(
	maxRank: number
): { { rarity: string, price: number, weeksFresh: number, weeksAtX: number } }
	local rows = {}
	local fresh = Progression.ShardLevels[35] + Progression.ShardLevels[60]
	local atX = EndgameRules.fixedEarned(maxRank)
	for rarity, price in Identity.ShardCost do
		table.insert(rows, {
			rarity = rarity,
			price = price,
			weeksFresh = EndgameRules.shardWeeks(price, fresh),
			weeksAtX = EndgameRules.shardWeeks(price, atX),
		})
	end
	table.sort(rows, function(a, b)
		return a.price < b.price
	end)
	return rows
end

return table.freeze(EndgameRules)
