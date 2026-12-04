--!strict
-- 0.47 Chapter G04 (contracts and endgame), Endgame047 flag. Data only; rules
-- in Server/Util/EndgameRules, service EndgameService (Common). Nothing here
-- adds a save field: ladders pay through ReceiptService ("ladder:<id>") and
-- UnlockService titles, veteran contracts are Config/Contracts templates on
-- the existing F05 boards, earned Aether Shards go through
-- ProgressionService:GrantShards (receipt "shards:vet:w<week>:<n>").
--
-- Expedition ladders (bible Data/Expedition_Ladders_12.json, GDE.Ladder.<R>.<n>):
--   * admission: the run was admitted at Ascension >= ascensionMin
--     (RaidService run record, F01 rule) plus the normal level and gear
--     admission of the region (Server/Util/Admission; gear = the highest
--     tier worn or carried during the run, no swap bypass);
--   * modifier: the deep route was started while the ladder's expedition
--     modifier (Config/ExpeditionModifiers, Util/ModifierRules schedule,
--     announced on the Tavern map board) was active in the region;
--   * objective: the named deep route (Config/DeepExpeditions) with at least
--     `stagesNeeded` distinct stage receipts (deep:<runId>:<stage receipt>,
--     paid by DeepExpeditionService only after a successful extraction);
--   * reward, once: the bible title + one roll of the bible pool
--     (Config/LootTables district pool) with `additionalRolls` bonus rolls,
--     in the route's final-stage container. Optional, never required.
-- Bible names / titles / pools are kept exactly (tests/Endgame047G against
-- tests/fixtures/Ladders047G.json).

export type Ladder = {
	id: string,
	name: string,
	region: string,
	rank: number, -- n of GDE.Ladder.<R>.<n>
	ascensionMin: number,
	modifier: string, -- Config/ExpeditionModifiers id
	route: string, -- Config/DeepExpeditions id
	stagesNeeded: number, -- distinct verified stage receipts
	title: string, -- Config/Cosmetics Title id
	titleName: string, -- bible title (= the cosmetic's displayName)
	pool: string, -- bible pool = Config/LootTables.DistrictPools id
	additionalRolls: number,
	receipt: string, -- ReceiptService key
}

local REGION_NAMES = { H = "Hollowmere", S = "Silverport", M = "Moonspire", A = "Astral Dominion" }

local list: { Ladder } = {}
for _, region in { "H", "S", "M", "A" } do
	for n = 1, 3 do
		local id = `GDE.Ladder.{region}.{n}`
		local name = `{REGION_NAMES[region]} Trial {n}`
		table.insert(
			list,
			table.freeze({
				id = id,
				name = name,
				region = region,
				rank = n,
				ascensionMin = n,
				modifier = `GDE.Modifier.{region}.{n}`,
				route = `GDE.DeepRoute.{region}.{n}`,
				stagesNeeded = n,
				title = `TitleLadder{region}{n}`,
				titleName = `{name} Witness`,
				pool = `GDE.Pool.{region}.D10.Rare`,
				additionalRolls = 1,
				receipt = `ladder:{id}`,
			})
		)
	end
end

local byId: { [string]: Ladder } = {}
local byRoute: { [string]: Ladder } = {}
for _, ladder in list do
	assert(byId[ladder.id] == nil, `duplicate ladder {ladder.id}`)
	byId[ladder.id] = ladder
	byRoute[ladder.route] = ladder
end

-- The eight bible R18 veteran contract candidates (D05) and how each ends:
-- `templates` = the Config/Contracts veteran templates that activate it;
-- `open` = the OBLIGATIONS row that owns the missing predicate. Candidate 8
-- (consensual practice) is deliberately never rewarded (bible: "no rewarded
-- practice or contract farming").
export type Candidate = { id: number, aspiration: string, templates: { string }?, open: string?, never: boolean? }
local candidates: { Candidate } = {
	{
		id = 1,
		aspiration = "legal extraction with a lower-value entry snapshot",
		templates = { "D.Vet.LowGear.1", "W.Vet.LowGear.3" },
	},
	{ id = 2, aspiration = "boss contribution without being downed", templates = { "W.Vet.BossClean.1" } },
	-- 0.47 G seams (OB-G-42..45): facts from the owners' accepted records
	{ id = 3, aspiration = "event participation with an accepted phase action", templates = { "W.Vet.Event.1" } },
	{ id = 4, aspiration = "regional survey of distinct authored points", templates = { "D.Vet.Survey.1" } },
	{ id = 5, aspiration = "legal dispatch with provenance and recipient", templates = { "D.Vet.Dispatch.1" } },
	{
		id = 6,
		aspiration = "authored repair / commission with fixture or job proof",
		templates = { "W.Vet.Repair.2" },
	},
	-- 0.47 H (save v33, OB-G-46): the loss streak is Expedition.Recent
	-- (Util/RunHistory); intentional deaths never count
	{
		id = 7,
		aspiration = "route completed after repeated-loss recovery on the ordinary kit",
		templates = { "W.Vet.Recovery.1" },
	},
	{ id = 8, aspiration = "consensual build / practice (personal, unrewarded)", never = true },
}
for _, row in candidates do
	table.freeze(row)
end

return table.freeze({
	Ladders = table.freeze(list),
	ById = table.freeze(byId),
	ByRoute = table.freeze(byRoute),
	RegionNames = table.freeze(REGION_NAMES),
	ReceiptKind = "Ladder",

	-- Veteran contracts (bible R18 / D05): offered on the existing Daily and
	-- Weekly boards (same offer counts) to a wizard of level >= MinLevel or
	-- of Ascension rank >= MinAscension. [DEFAULT] (0.47 autonomous design):
	-- the bible candidate gate "Ascension V+" is owner-reviewed; level 60
	-- (Astral Dominion admission) or any Ascension keeps the variety for
	-- high-level and Ascended players alike.
	Veteran = table.freeze({
		MinLevel = 60,
		MinAscension = 1,
		-- LowGear: every gear piece worn or carried in the run is at most
		-- region tier - LowGearMargin; only regions of tier >= LowGearMinTier
		-- (tier 1 has no lower tier). [DEFAULT]
		LowGearMargin = 1,
		LowGearMinTier = 2,
		-- Duty: a Watch duty run that ended by extraction after this many
		-- seconds (same floor as Config/Season.ExpeditionMinSeconds). [DEFAULT]
		DutyMinSeconds = 300,
		-- Survey: distinct authored points (trail step sites, survey.record
		-- anchors) recorded in one extracted run. [DEFAULT] (0.47 autonomous
		-- design): 3, a trail's worth of sites.
		SurveyMinPoints = 3,
	}),
	VeteranCandidates = table.freeze(candidates),

	-- 0.47 H (save v33, OB-G-46): veteran candidate 7, "complete eligible
	-- route after repeated-loss recovery using ordinary kit, no reward for
	-- intentional death" (bible R18). Util/RunHistory keeps the last
	-- HistoryKept run outcomes in Expedition.Recent (ExpeditionService). A
	-- death is a counted loss only when it was a real loss:
	--   * the killing blow was hostile (another player, an enemy or a hazard;
	--     never the player's own spell, a fall, a reset or an unknown cause,
	--     never leaving or disconnecting while Red: Util/DeathCause.lossClass);
	--   * at least MinLossSeconds after the run started (no suicide run);
	--   * it took at least one item that was not bound (losing only the free
	--     kit costs nothing, so it proves nothing).
	-- The recovery run: an extraction (not Watch duty) on the ordinary kit
	-- (no gear worn or carried above the region's tier, tracked like LowGear)
	-- right after at least LossesNeeded counted losses with no extraction in
	-- between, the newest within WindowSeconds. [DEFAULT] (0.47 autonomous
	-- design) for every number.
	Recovery = table.freeze({
		HistoryKept = 10,
		MinLossSeconds = 120,
		LossesNeeded = 2,
		WindowSeconds = 7 * 86400,
	}),

	-- 0.47 H (OB-G-50): the Arcane Chronicle pacing model of a regular free
	-- player, evaluated against the real Config/Season sources (no season
	-- change): per session 1 daily contract + 3 qualifying expeditions, and
	-- 2 weekly contracts a week, over SessionsInSeason sessions. The model
	-- must reach level 30 inside the bible target (TargetSessions). Numbers
	-- only, until alpha data (OB-H-51). [DEFAULT] (0.47 autonomous design)
	ChroniclePacing = table.freeze({
		SessionsInSeason = 20,
		DailyPerSession = 1,
		ExpeditionsPerSession = 3,
		WeekliesPerWeek = 2,
		TargetSessions = table.freeze({ 18, 22 }),
	}),

	-- Earned Aether Shards for veteran contracts (no forced premium for the
	-- provisional Config/Identity.ShardCost: docs/audits/0.47/G/ENDGAME.md).
	-- [DEFAULT] (0.47 autonomous design): 5 shards per completed veteran
	-- contract, at most 2 paid a week (10 / week).
	Shards = table.freeze({
		PerContract = 5,
		ContractsPerWeek = 2,
	}),
})
