--!strict
-- Contract board (Update 0.3 WP7, F05). Candidate numbers.
-- Daily: 3 offers per day; Weekly: 5 per week; at most 5 active contracts
-- across every category (daily, weekly, grand, permanent). Rerolls apply to
-- the Daily and Weekly boards only (F05): one free per cycle (changes only
-- unaccepted offers); later rerolls cost RerollGoldPerTier x tier
-- (candidate). Grand and Career contracts are never rerolled. Accepted
-- contracts survive the cycle change until their own expiry; no streaks,
-- no penalties.
-- Templates use the run-settlement facts RaidService already records.

export type Template = {
	id: string,
	category: "Daily" | "Weekly" | "Grand" | "Career",
	-- 0.48: the readable title every board shows (Shared/Util/ContractText);
	-- required, so no template id ever reaches the screen (tests/Language048)
	title: string?,
	mapId: string?,
	unlock: string?,
	minAscension: number?, -- 0.46 FB.32: offered from this Ascension rank
	-- 0.47 G04 veteran variant (Endgame047 flag, Util/EndgameRules): offered on
	-- the authored Daily / Weekly boards only to a veteran wizard; progress
	-- counts the qualified fact "<kind>:<condition>" (never the plain kind)
	veteran: boolean?,
	condition: ("LowGear" | "BossClean" | "Duty" | "EventAction" | "Survey" | "Dispatch" | "Repair")?,
	kind: "ExtractItems" | "ExtractRuns" | "Kills",
	count: number,
	tier: number,
	reward: { gold: number, xp: number },
}

local list: { Template } = {
	{
		id = "D.ExtractItems.3",
		title = "Small haul",
		category = "Daily",
		kind = "ExtractItems",
		count = 3,
		tier = 1,
		reward = { gold = 60, xp = 40 },
	},
	{
		id = "D.ExtractRuns.1",
		title = "Safe return",
		category = "Daily",
		kind = "ExtractRuns",
		count = 1,
		tier = 1,
		reward = { gold = 50, xp = 30 },
	},
	{
		id = "D.Kills.5",
		title = "Clear the path",
		category = "Daily",
		kind = "Kills",
		count = 5,
		tier = 1,
		reward = { gold = 60, xp = 40 },
	},
	{
		id = "D.ExtractItems.6",
		title = "Full satchel",
		category = "Daily",
		kind = "ExtractItems",
		count = 6,
		tier = 1,
		reward = { gold = 100, xp = 60 },
	},
	{
		id = "W.ExtractRuns.5",
		title = "Seasoned traveller",
		category = "Weekly",
		kind = "ExtractRuns",
		count = 5,
		tier = 1,
		reward = { gold = 300, xp = 200 },
	},
	{
		id = "W.ExtractItems.20",
		title = "Treasure hauler",
		category = "Weekly",
		kind = "ExtractItems",
		count = 20,
		tier = 1,
		reward = { gold = 350, xp = 220 },
	},
	{
		id = "W.Kills.30",
		title = "Monster hunter",
		category = "Weekly",
		kind = "Kills",
		count = 30,
		tier = 1,
		reward = { gold = 350, xp = 220 },
	},
	{
		id = "W.ExtractRuns.10",
		title = "Waygate regular",
		category = "Weekly",
		kind = "ExtractRuns",
		count = 10,
		tier = 1,
		reward = { gold = 500, xp = 320 },
	},
	{
		id = "W.ExtractItems.40",
		title = "Master scavenger",
		category = "Weekly",
		kind = "ExtractItems",
		count = 40,
		tier = 1,
		reward = { gold = 600, xp = 400 },
	},
	{
		id = "W.Kills.60",
		title = "Scourge of the wilds",
		category = "Weekly",
		kind = "Kills",
		count = 60,
		tier = 1,
		reward = { gold = 600, xp = 400 },
	},
}

-- Provisional 30-day Grand cycle, 10–20 extractions, and permanent regional
-- Career milestones. Career pays a unique title once per character.
for tier, region in require(script.Parent.Regions).List do
	local mapId = region.mapId
	if not mapId then
		continue
	end
	table.insert(list, {
		id = "G." .. region.id,
		title = region.displayName .. " Grand expedition",
		category = "Grand",
		kind = "ExtractRuns",
		count = math.min(20, 7 + 3 * tier),
		tier = tier,
		mapId = mapId,
		reward = { gold = 450 * tier, xp = 650 * tier },
	})
	table.insert(list, {
		id = "C." .. region.id,
		title = region.displayName .. " expedition career",
		category = "Career",
		kind = "ExtractRuns",
		count = 25 * tier,
		tier = tier,
		mapId = mapId,
		reward = { gold = 0, xp = 0 },
		unlock = "Cosmetic_TitleCareer" .. region.id,
	})
end

-- 0.46 FB.32: one unique trial per Ascension rank (Career board, permanent,
-- once per character; pays the rank's "Trial" title). Region and goal grow
-- with the rank. [DEFAULT] (0.46 autonomous design)
local TRIAL_KINDS = { "ExtractRuns", "Kills", "ExtractItems" }
local TRIAL_NUMERALS = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
local regionsByTier = {}
for _, region in require(script.Parent.Regions).List do
	regionsByTier[region.tier] = region
end
for rank = 1, 10 do
	local tier = if rank <= 2 then 2 elseif rank <= 5 then 3 else 4
	local region = regionsByTier[tier]
	local kind = TRIAL_KINDS[(rank - 1) % 3 + 1]
	local count = if kind == "ExtractRuns" then 4 + rank elseif kind == "Kills" then 20 + 5 * rank else 12 + 3 * rank
	table.insert(list, {
		id = "A.Trial" .. rank,
		title = `Ascension trial {TRIAL_NUMERALS[rank]}: {region.displayName}`,
		category = "Career",
		kind = kind :: any,
		count = count,
		tier = tier,
		mapId = region.mapId,
		minAscension = rank,
		reward = { gold = 0, xp = 0 },
		unlock = "Cosmetic_TitleTrial" .. rank,
	})
end

-- 0.47 G04 veteran contracts (bible R18 / D05: optional high-skill
-- versions of existing activities; Config/Endgame047.VeteranCandidates).
-- Existing kinds, existing board slots (offer counts unchanged) and the
-- reward of the baseline template of the same kind and cycle (no extra
-- payout for the condition). Conditions are server facts
-- (Util/EndgameRules.runFacts):
--   LowGear   : legal extraction (never Red) in a tier >= 2 region with
--               every gear piece worn or carried at most region tier - 1
--   BossClean : an eligible boss / encounter success contributed to with
--               no down or death earlier in the run
--   Duty      : a Watch duty run ended by extraction after 5 minutes
--               (solo, quiet-server safe: no other player is needed)
-- 0.47 G seams (OB-G-42..45), each from the owner's own accepted record and
-- only for a run that ended by extraction (EndgameService run tracker):
--   EventAction : an accepted phase action in a world / district event
--                 (ActivityAwardService:OnTracked; attendance never counts)
--   Survey      : Endgame047.Veteran.SurveyMinPoints distinct authored points
--                 recorded in the run (ExplorationService:OnSurveyPoint trail
--                 steps, authored survey.record quest steps)
--   Dispatch    : an authored handoff.commit delivered with its provenance to
--                 its exact recipient, in a run that never turned Red
--   Repair      : an authored repair or commission with proof: a Restore
--                 fixture made whole (FixtureService:OnUsed), a site desk
--                 commission / restoration receipt (LedgerEvents), an
--                 authored fixture.restore / craft.complete / job.claim step
-- 0.47 H (save v33, OB-G-46):
--   Recovery    : an extraction on the ordinary kit right after repeated
--                 counted losses (Config/Endgame047.Recovery, Util/RunHistory;
--                 intentional deaths never count)
for _, row in
	{
		{
			id = "D.Vet.LowGear.1",
			title = "Veteran: low-gear extraction",
			category = "Daily",
			kind = "ExtractRuns",
			condition = "LowGear",
			count = 1,
			base = "D.ExtractRuns.1",
		},
		{
			id = "D.Vet.Duty.1",
			title = "Veteran: Watch duty",
			category = "Daily",
			kind = "ExtractRuns",
			condition = "Duty",
			count = 1,
			base = "D.ExtractRuns.1",
		},
		{
			id = "W.Vet.LowGear.3",
			title = "Veteran: low-gear extractions",
			category = "Weekly",
			kind = "ExtractRuns",
			condition = "LowGear",
			count = 3,
			base = "W.ExtractRuns.5",
		},
		{
			id = "W.Vet.BossClean.1",
			title = "Veteran: clean boss contribution",
			category = "Weekly",
			kind = "Kills",
			condition = "BossClean",
			count = 1,
			base = "W.Kills.30",
		},
		{
			id = "W.Vet.Duty.3",
			title = "Veteran: Watch duty shifts",
			category = "Weekly",
			kind = "ExtractRuns",
			condition = "Duty",
			count = 3,
			base = "W.ExtractRuns.5",
		},
		{
			id = "W.Vet.Event.1",
			title = "Veteran: event phase action",
			category = "Weekly",
			kind = "ExtractRuns",
			condition = "EventAction",
			count = 1,
			base = "W.ExtractRuns.5",
		},
		{
			id = "D.Vet.Survey.1",
			title = "Veteran: regional survey",
			category = "Daily",
			kind = "ExtractRuns",
			condition = "Survey",
			count = 1,
			base = "D.ExtractRuns.1",
		},
		{
			id = "D.Vet.Dispatch.1",
			title = "Veteran: legal dispatch",
			category = "Daily",
			kind = "ExtractRuns",
			condition = "Dispatch",
			count = 1,
			base = "D.ExtractRuns.1",
		},
		{
			id = "W.Vet.Repair.2",
			title = "Veteran: repair and commission",
			category = "Weekly",
			kind = "ExtractRuns",
			condition = "Repair",
			count = 2,
			base = "W.ExtractRuns.5",
		},
		{
			id = "W.Vet.Recovery.1",
			title = "Veteran: recovery after losses",
			category = "Weekly",
			kind = "ExtractRuns",
			condition = "Recovery",
			count = 1,
			base = "W.ExtractRuns.5",
		},
	} :: { any }
do
	local base: Template? = nil
	for _, t in list do
		if t.id == row.base then
			base = t
		end
	end
	assert(base, `veteran contract {row.id}: unknown base {row.base}`)
	table.insert(list, {
		id = row.id,
		title = row.title,
		category = row.category,
		kind = row.kind,
		condition = row.condition,
		count = row.count,
		tier = 2, -- [DEFAULT] (0.47 autonomous design): shown as Adept
		veteran = true,
		reward = { gold = base.reward.gold, xp = base.reward.xp },
	})
end

local byId: { [string]: Template } = {}
for _, t in list do
	assert(not byId[t.id], `Duplicate contract template {t.id}`)
	assert(t.title and t.title ~= "", `contract template {t.id} needs a title`)
	byId[t.id] = table.freeze(t)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	Offers = table.freeze({ Daily = 3, Weekly = 5, Grand = 1 }),
	CycleSeconds = table.freeze({ Daily = 24 * 3600, Weekly = 7 * 24 * 3600, Grand = 30 * 24 * 3600 }),
	MaxActive = 5,
	FreeRerolls = 1,
	RerollGoldPerTier = 50,
})
