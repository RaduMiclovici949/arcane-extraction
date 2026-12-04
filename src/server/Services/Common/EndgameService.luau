--!strict
-- 0.47 Chapter G04: contracts and endgame (Endgame047 flag). Owns no save
-- data: every reward goes through the owner of its record.
--   * Expedition ladders (Config/Endgame047, GDE.Ladder.<R>.<n>): after a
--     deep route settles (settlement step "EndgameLadder", 0.47 H), the
--     ladder of that route is verified (Util/EndgameRules.verifyLadder:
--     extracted, Ascension rank of the run, normal admission, modifier
--     window at route start, distinct stage receipts recorded by
--     ReceiptService) and paid once: ReceiptService "ladder:<id>" grants the
--     bible title (UnlockService) and one roll of the bible pool into the
--     stash (InventoryService:Deliver). Owning the title is the durable
--     second guard: a pruned receipt can never pay a ladder twice.
--   * Veteran contracts (Config/Contracts `veteran`): ContractService asks
--     this service's fact source for the qualified run facts
--     (Util/EndgameRules.runFacts) from this server's run tracker: the
--     highest gear tier worn or carried during the run (entry snapshot +
--     every equip change: no swap bypass), downs / deaths, and boss
--     successes contributed to before any down. A run settled on another
--     server has no tracker here and earns no qualified fact (fail closed).
--     0.47 G seams (OB-G-42..45): the tracker also keeps, as sets of distinct
--     proof keys, this run's accepted records from their owners' hooks:
--       event phase action   ActivityAwardService:OnTracked (world / district
--                            event sources only; attendance never tracks)
--       survey points        ExplorationService:OnSurveyPoint (trail step
--                            sites), QuestService:OnAuthoredRecorded
--                            survey.record anchors
--       dispatch             QuestService:OnAuthoredRecorded handoff.commit
--                            (provenance + exact recipient)
--       repair / commission  FixtureService:OnUsed (a Restore fixture made
--                            whole), committed MaterialSink / Restoration
--                            receipts (LedgerEvents), authored fixture.restore
--                            / craft.complete / job.claim steps
--     Only while the player is in a run on this server; read once at
--     settlement (Util/EndgameRules.runFacts), extracted runs only.
--   * Earned Aether Shards: a completed veteran contract pays
--     Endgame047.Shards.PerContract through ProgressionService:GrantShards,
--     at most ContractsPerWeek a week (receipt shards:vet:w<week>:<n>). Lineage
--     redemption itself stays IdentityService (deterministic, ShardCost).
--   * 0.47 H (save v33, OB-G-52): this server's run facts are kept in the
--     settlement record (RaidService:OnCapture "Endgame": the tracker as
--     counts; DeepExpeditionService captures "Deep": route + start), so the
--     Contracts step and the "EndgameLadder" settlement step read the SAME
--     facts on any server that retries the record. Missing or malformed
--     evidence fails closed (EndgameRules.readTracker / readDeep): no fact,
--     no ladder. The ladder step runs after the "DeepExpeditions" step (it
--     starts first: modules start in name order), so the stage receipts it
--     verifies are the ones that step committed.
--   * 0.47 H (save v33, OB-G-46): veteran candidate 7 (Recovery): the loss
--     streak comes from ExpeditionService:LossStreak (Expedition.Recent).
-- Remote: RequestEndgame("Status") -> EndgameSnapshot.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Endgame = require(Shared.Config.Endgame047)
local Contracts = require(Shared.Config.Contracts)
local Cosmetics = require(Shared.Config.Cosmetics)
local DeepExpeditions = require(Shared.Config.DeepExpeditions)
local ExpeditionModifiers = require(Shared.Config.ExpeditionModifiers)
local Identity = require(Shared.Config.Identity)
local Items = require(Shared.Config.Items)
local Regions = require(Shared.Config.Regions)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local ModifierRules = require(Shared.Util.ModifierRules)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Admission = require(Util.Admission)
local Clock = require(Util.Clock)
local DeepRoute = require(Util.DeepRoute)
local EndgameRules = require(Util.EndgameRules)
local LootRoll = require(Util.LootRoll)
local RateLimit = require(Util.RateLimit)
local LedgerEvents = require(Util.LedgerEvents)

local EndgameService = {}
-- Map-only services (nil elsewhere). Loader enforces it.
EndgameService.OptionalDependencies = { "EncounterService", "ExplorationService" }

local DataService: any
local ReceiptService: any
local UnlockService: any
local InventoryService: any
local RaidService: any
local ContractService: any
local ProgressionService: any
local ExpeditionService: any
local EncounterService: any
local ExplorationService: any -- Map
local QuestService: any
local ActivityAwardService: any
local FixtureService: any

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)
local rng = Random.new()
local GEAR_KINDS = { Wand = true, Armor = true, Trinket = true, Spell = true }

local trackers: { [Player]: EndgameRules.Tracker } = {}

local function enabled(): boolean
	return FeatureFlags.isEnabled("Endgame047")
end

-- The systems a ladder runs through (route, modifier window, rank).
local function ladderFlagsOn(): boolean
	return enabled()
		and FeatureFlags.isEnabled("DeepExpeditions")
		and FeatureFlags.isEnabled("AuthoredWorld")
		and FeatureFlags.isEnabled("ExpeditionModifiers")
		and FeatureFlags.isEnabled("Ascension")
end

local function regionOpen(region: any): boolean
	return region ~= nil and (not region.flag or FeatureFlags.isEnabled(region.flag))
end

local function tierOf(item: any): number
	return item.tier or (Items[item.id] and Items[item.id].tier) or 1
end

---------------------------------------------------------------------------
-- Run tracker (this server's own observations of the current run)
---------------------------------------------------------------------------

-- Highest gear tier the player could fight with right now: equipped
-- (admission facts) + gear brought in the bag (usable through in-run equip).
local function gearTierNow(player: Player, data: any): number
	local best = 0
	local member = ExpeditionService:AdmissionMember(player)
	for _, tier in member and member.equippedTiers or {} do
		best = math.max(best, tier)
	end
	local run = data.Run
	local brought: { [string]: boolean } = {}
	for _, uid in run and run.Brought or {} do
		brought[uid] = true
	end
	for _, item in run and run.Carried or {} do
		local template = Items[item.id]
		if brought[item.uid] and template and GEAR_KINDS[template.kind] then
			best = math.max(best, tierOf(item))
		end
	end
	return best
end

local function observe(player: Player)
	local data = DataService:GetData(player)
	local run = data and data.Run
	if not run or typeof(run.Id) ~= "string" then
		trackers[player] = nil
		return
	end
	local tracker: EndgameRules.Tracker? = trackers[player]
	if not tracker or tracker.runId ~= run.Id then
		local fresh: EndgameRules.Tracker =
			{ runId = run.Id, maxTier = 0, observed = true, cleanBoss = 0, downed = false }
		trackers[player] = fresh
		tracker = fresh
	end
	local current = tracker :: EndgameRules.Tracker
	current.maxTier = math.max(current.maxTier, gearTierNow(player, data))
end

-- 0.47 G seams: notes one accepted record of the current run (set `field`
-- of the tracker, distinct `key`). Nothing outside a run on this server.
local function noteRecord(player: Player, field: string, key: string)
	if not enabled() or not RaidService:IsInRun(player) then
		return
	end
	observe(player)
	local tracker: any = trackers[player]
	if not tracker then
		return
	end
	local set = tracker[field]
	if not set then
		set = {}
		tracker[field] = set
	end
	set[key] = true
end

-- Exposed for tests: the run tracker of `player` (read-only use).
function EndgameService:Tracker(player: Player): EndgameRules.Tracker?
	return trackers[player]
end

local function markDowned(player: Player)
	local tracker = trackers[player]
	if tracker then
		tracker.downed = true
	end
end

-- The tracker of the settled run: the settlement record's evidence when it
-- has an "Endgame" entry (validated; malformed = nil, fail closed), else
-- (a record from before v33) this server's live tracker.
local function settledTracker(player: Player, summary: any): EndgameRules.Tracker?
	local evidence = summary.evidence
	if type(evidence) == "table" and evidence.Endgame ~= nil then
		return EndgameRules.readTracker(evidence.Endgame, summary.runId)
	end
	return trackers[player]
end

-- ContractService fact source (inside the Contracts settlement step).
local function factSource(player: Player, _data: any, summary: any): { [string]: number }
	if not enabled() then
		return {}
	end
	local region = summary.mapId and Regions.ByMapId[summary.mapId]
	local at = if type(summary.settledAt) == "number" then summary.settledAt else os.time()
	local streak = ExpeditionService:LossStreak(player, summary.runId, at)
	return EndgameRules.runFacts(summary, settledTracker(player, summary), region and region.tier, streak)
end

---------------------------------------------------------------------------
-- Snapshot
---------------------------------------------------------------------------

local function ladderDone(data: any, ladder: Endgame.Ladder): boolean
	return data.Unlocks[`Cosmetic_{ladder.title}`] == true or (data.Receipts or {})[ladder.receipt] ~= nil
end

local function shardWeekUsed(data: any, now: number): number
	local week = EndgameRules.week(now)
	local used = 0
	for n = 1, Endgame.Shards.ContractsPerWeek do
		if (data.Receipts or {})[`shards:{EndgameRules.shardKey(week, n)}`] then
			used += 1
		end
	end
	return used
end

function EndgameService:Snapshot(player: Player): any?
	local data = DataService:GetData(player)
	if not data or not enabled() then
		return nil
	end
	local now = Clock.now() -- the modifier schedule's clock
	local rank = if type(data.Ascension) == "table" then data.Ascension.Rank or 0 else 0
	local flagsOn = ladderFlagsOn()
	local ladders = {}
	for _, ladder in Endgame.Ladders do
		local region = Regions.ById[ladder.region]
		local state, why = EndgameRules.ladderState(ladder, {
			done = ladderDone(data, ladder),
			rank = rank,
			level = data.Level or 1,
			regionOpen = regionOpen(region),
			regionMinLevel = region and region.minLevel or 1,
			flagsOn = flagsOn,
		})
		local modifier = ExpeditionModifiers.ById[ladder.modifier]
		local nextAt: number? = nil
		local active = EndgameRules.modifierActive(ladder, now)
		if not active then
			local window = ModifierRules.window(now)
			for step = 1, math.ceil(2 * 86400 / ExpeditionModifiers.WindowSeconds) do
				local at = (window + step) * ExpeditionModifiers.WindowSeconds
				if EndgameRules.modifierActive(ladder, at) then
					nextAt = at
					break
				end
			end
		end
		table.insert(ladders, {
			id = ladder.id,
			name = ladder.name,
			region = Endgame.RegionNames[ladder.region],
			ascensionMin = ladder.ascensionMin,
			route = DeepExpeditions.ById[ladder.route].name,
			stagesNeeded = ladder.stagesNeeded,
			modifier = modifier and modifier.name,
			modifierActive = active,
			modifierNextAt = nextAt,
			title = Cosmetics[ladder.title].displayName,
			state = state,
			why = why,
		})
	end
	local balances = data.Entitlements and data.Entitlements.Balances
	return {
		ladders = ladders,
		veteran = {
			eligible = EndgameRules.veteranEligible(data),
			minLevel = Endgame.Veteran.MinLevel,
			minAscension = Endgame.Veteran.MinAscension,
		},
		shards = {
			balance = balances and balances.AetherShards or 0,
			perContract = Endgame.Shards.PerContract,
			weekUsed = shardWeekUsed(data, os.time()),
			weekCap = Endgame.Shards.ContractsPerWeek,
			prices = Identity.ShardCost,
		},
		now = now,
	}
end

local function send(player: Player)
	local snapshot = EndgameService:Snapshot(player)
	if snapshot then
		Net.get("EndgameSnapshot"):FireClient(player, snapshot)
	end
end

---------------------------------------------------------------------------
-- Ladders
---------------------------------------------------------------------------

-- Verifies and pays the ladder of a settled deep route. Exposed for tests.
function EndgameService:EvaluateRoute(player: Player, info: any): string?
	if not ladderFlagsOn() then
		return "Endgame.WhySystemsOff"
	end
	local ladder = Endgame.ByRoute[info.routeId]
	local route = DeepExpeditions.ById[info.routeId]
	local data = DataService:GetData(player)
	if not ladder or not route or not data then
		return "Endgame.WhyRoute"
	end
	local region = Regions.ById[ladder.region]
	-- normal admission of the region (level + gear), with the highest gear
	-- tier seen during the run when this server tracked it (no swap bypass)
	local member = ExpeditionService:AdmissionMember(player)
	local admission: string? = "not loaded"
	if member then
		-- the settlement record's evidence (info.maxTier), else this server's tracker
		local tracker = trackers[player]
		if type(info.maxTier) == "number" then
			table.insert(member.equippedTiers, info.maxTier)
		elseif tracker and tracker.runId == info.runId then
			table.insert(member.equippedTiers, tracker.maxTier)
		end
		member.lastMapId = nil
		member.lastSettledAt = nil
		admission = Admission.check(member, {
			mapId = region and region.mapId or "",
			region = region,
			regionOpen = regionOpen(region),
			now = os.time(),
		})
	end
	local held: { [string]: boolean } = {}
	for _, stage in route.stages do
		held[stage.receipt] = ReceiptService:Has(player, DeepRoute.receiptKey(info.runId, stage.receipt))
	end
	local ok, why = EndgameRules.verifyLadder(ladder, route, {
		routeId = info.routeId,
		outcome = info.outcome,
		role = info.role,
		ascensionRank = info.ascensionRank,
		admission = admission,
		modifierOn = FeatureFlags.isEnabled("ExpeditionModifiers"),
		-- the modifier schedule runs on Clock.now (Studio DebugTimeOffset);
		-- the route start is os.time
		startedAt = info.startedAt + (Clock.now() - os.time()),
		stageReceipts = held,
	})
	if not ok then
		if info.outcome == "Extracted" and not ladderDone(data, ladder) then
			Notify:FireClient(
				player,
				Text.format("Endgame.LadderNotCounted", { name = ladder.name, why = Text.get(why :: string) }),
				"info"
			)
		end
		return why
	end
	local unlockId = `Cosmetic_{ladder.title}`
	local final = route.stages[#route.stages]
	local outcome = ReceiptService:Claim(player, ladder.receipt, Endgame.ReceiptKind, function(save: any)
		if save.Unlocks[unlockId] then
			error("ladder title already owned") -- durable second guard: never pays twice
		end
		assert(UnlockService:Grant(player, unlockId, nil), "ladder title refused")
		local ids = LootRoll.roll(final.container, rng, 0, ladder.additionalRolls, nil, region.tier, ladder.pool)
		for _, templateId in ids do
			local template = Items[templateId]
			local condition = if template and template.kind == "Valuable" then LootRoll.rollCondition(rng, 0) else nil
			local item = InventoryService:CreateLoot(templateId, condition)
			if item then
				InventoryService:Deliver(player, item, Text.get("Endgame.LadderSource"))
			end
		end
	end)
	if outcome == "committed" then
		Notify:FireClient(
			player,
			Text.format("Endgame.LadderComplete", { name = ladder.name, title = Cosmetics[ladder.title].displayName }),
			"good"
		)
		send(player)
		return nil
	end
	return "Endgame.WhyAlreadyDone"
end

-- 0.47 H (OB-G-52): settlement step "EndgameLadder". The route and its start
-- come from the record's "Deep" evidence, the gear tier from its "Endgame"
-- evidence; the stage receipts are durable (ReceiptService). Nothing is paid
-- without that evidence. Returns EvaluateRoute's why key (nil = paid).
function EndgameService:SettleLadder(player: Player, summary: any): string?
	local evidence = summary.evidence
	if not enabled() or type(evidence) ~= "table" then
		return "Endgame.WhyRoute"
	end
	local deep = EndgameRules.readDeep(evidence.Deep, summary.runId)
	if not deep then
		return "Endgame.WhyRoute"
	end
	local tracker = if evidence.Endgame ~= nil then EndgameRules.readTracker(evidence.Endgame, summary.runId) else nil
	if evidence.Endgame ~= nil and not tracker then
		return "Endgame.WhyRoute" -- malformed or another run's tracker: fail closed
	end
	return EndgameService:EvaluateRoute(player, {
		runId = summary.runId,
		routeId = deep.routeId,
		startedAt = deep.startedAt,
		outcome = summary.outcome,
		role = summary.role,
		ascensionRank = summary.ascensionRank,
		mapId = summary.mapId,
		maxTier = tracker and tracker.maxTier,
	})
end

---------------------------------------------------------------------------
-- Earned shards for veteran contracts
---------------------------------------------------------------------------

function EndgameService:OnContractCompleted(player: Player, templateId: string?): boolean
	local template = templateId and Contracts.ById[templateId]
	if not enabled() or not template or not template.veteran then
		return false
	end
	local data = DataService:GetData(player)
	if not data then
		return false
	end
	local week = EndgameRules.week(os.time())
	for n = 1, Endgame.Shards.ContractsPerWeek do
		local key = EndgameRules.shardKey(week, n)
		if not (data.Receipts or {})[`shards:{key}`] then
			return ProgressionService:GrantShards(player, key, Endgame.Shards.PerContract, Text.get("Endgame.ShardWhy"))
		end
	end
	return false
end

---------------------------------------------------------------------------

local function onRequest(player: Player, action: unknown)
	if typeof(action) ~= "string" or #(action :: string) > 16 then
		return
	end
	if not canRequest(player) or not enabled() then
		return
	end
	if action == "Status" then
		send(player)
	end
end

function EndgameService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	UnlockService = registry.UnlockService
	InventoryService = registry.InventoryService
	RaidService = registry.RaidService
	ContractService = registry.ContractService
	ProgressionService = registry.ProgressionService
	ExpeditionService = registry.ExpeditionService
	EncounterService = registry.EncounterService
	ExplorationService = registry.ExplorationService
	QuestService = registry.QuestService
	ActivityAwardService = registry.ActivityAwardService
	FixtureService = registry.FixtureService
end

-- 0.47 G seams (OB-G-42..45): the owners' hooks that feed the run tracker.
local function connectRecords()
	if ActivityAwardService then
		ActivityAwardService:OnTracked(function(player: Player, guid: string, sourceId: string)
			if EndgameRules.isEventSource(sourceId) then
				noteRecord(player, "phaseActions", guid)
			end
		end)
	end
	if ExplorationService then
		ExplorationService:OnSurveyPoint(function(player: Player, pointId: string)
			noteRecord(player, "survey", pointId)
		end)
	end
	if QuestService then
		QuestService:OnAuthoredRecorded(function(player: Player, questId: string, proof: any)
			local field, key = EndgameRules.questFact(questId, proof)
			if field == "survey" then
				noteRecord(player, "survey", key :: string)
			elseif field == "dispatch" then
				noteRecord(player, "dispatches", key :: string)
			elseif field == "repair" then
				noteRecord(player, "repairs", key :: string)
			end
		end)
	end
	if FixtureService then
		FixtureService:OnUsed(function(player: Player, kind: string, part: BasePart)
			-- a Restore fixture made whole (its last repair step)
			if kind == "Restore" and part:GetAttribute("Broken") == false then
				noteRecord(player, "repairs", `fixture:{part:GetFullName()}`)
			end
		end)
	end
	LedgerEvents.subscribe(function(player: Player?, event: LedgerEvents.Event)
		if player and event.kind == "ReceiptCommitted" and EndgameRules.isRepairReceipt(event.receiptKind) then
			noteRecord(player, "repairs", `receipt:{event.key}`)
		end
	end)
end

function EndgameService:Start()
	Net.get("RequestEndgame").OnServerEvent:Connect(onRequest)
	ContractService:AddFactSource(factSource)
	-- 0.47 H (OB-G-52): the run tracker goes into the settlement record
	RaidService:OnCapture("Endgame", function(player: Player, _data: any, summary: any): any
		local tracker = trackers[player]
		if tracker and tracker.runId == summary.runId then
			return EndgameRules.captureTracker(tracker)
		end
		return nil
	end)
	-- the ladder of a settled deep route, from the record's evidence (any server)
	RaidService:OnSettle("EndgameLadder", function(player: Player, _data: any, summary: any)
		EndgameService:SettleLadder(player, summary)
	end)
	ContractService:OnCompleted(function(player: Player, _category: string, templateId: string)
		EndgameService:OnContractCompleted(player, templateId)
	end)
	DataService:OnLoaded(function(player: Player)
		if enabled() then
			observe(player)
			send(player)
		end
	end)
	RaidService:OnRunStarted(function(player: Player)
		if enabled() then
			observe(player)
		end
	end)
	InventoryService:OnEquippedChanged(function(player: Player)
		if enabled() then
			observe(player)
		end
	end)
	connectRecords()
	if EncounterService then
		EncounterService:OnSucceeded(function(userIds: { number }, _encounterId: string)
			if not enabled() then
				return
			end
			for _, userId in userIds do
				local player = Players:GetPlayerByUserId(userId)
				local tracker = player and trackers[player]
				if tracker and not tracker.downed then
					tracker.cleanBoss += 1
				end
			end
		end)
	end
	-- downs (DownedService player attribute) and deaths end "clean" boss credit
	local function watchPlayer(player: Player)
		player:GetAttributeChangedSignal("Downed"):Connect(function()
			if player:GetAttribute("Downed") == true then
				markDowned(player)
			end
		end)
		local function watchCharacter(character: Model)
			local humanoid = character:WaitForChild("Humanoid", 10) :: Humanoid?
			if humanoid then
				humanoid.Died:Connect(function()
					markDowned(player)
				end)
			end
		end
		player.CharacterAdded:Connect(watchCharacter)
		if player.Character then
			task.spawn(watchCharacter, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watchPlayer)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		trackers[player] = nil
	end)
end

return EndgameService
