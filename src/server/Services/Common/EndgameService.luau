--!strict
-- 0.47 Chapter G04: contracts and endgame (Endgame047 flag). Owns no save
-- data: every reward goes through the owner of its record.
--   * Expedition ladders (Config/Endgame047, GDE.Ladder.<R>.<n>): after a
--     deep route settles (DeepExpeditionService:OnRouteSettled, Map), the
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
--   * Earned Aether Shards: a completed veteran contract pays
--     Endgame047.Shards.PerContract through ProgressionService:GrantShards,
--     at most ContractsPerWeek a week (receipt shards:vet:w<week>:<n>). Lineage
--     redemption itself stays IdentityService (deterministic, ShardCost).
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

local EndgameService = {}
-- Map-only services (nil elsewhere). Loader enforces it.
EndgameService.OptionalDependencies = { "DeepExpeditionService", "EncounterService" }

local DataService: any
local ReceiptService: any
local UnlockService: any
local InventoryService: any
local RaidService: any
local ContractService: any
local ProgressionService: any
local ExpeditionService: any
local DeepExpeditionService: any
local EncounterService: any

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

local function markDowned(player: Player)
	local tracker = trackers[player]
	if tracker then
		tracker.downed = true
	end
end

-- ContractService fact source (inside the Contracts settlement step).
local function factSource(_player: Player, _data: any, summary: any): { [string]: number }
	if not enabled() then
		return {}
	end
	local region = summary.mapId and Regions.ByMapId[summary.mapId]
	return EndgameRules.runFacts(summary, trackers[_player], region and region.tier)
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
		local tracker = trackers[player]
		if tracker and tracker.runId == info.runId then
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
	DeepExpeditionService = registry.DeepExpeditionService
	EncounterService = registry.EncounterService
end

function EndgameService:Start()
	Net.get("RequestEndgame").OnServerEvent:Connect(onRequest)
	ContractService:AddFactSource(factSource)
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
	if DeepExpeditionService then
		DeepExpeditionService:OnRouteSettled(function(player: Player, info: any)
			EndgameService:EvaluateRoute(player, info)
		end)
	end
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
