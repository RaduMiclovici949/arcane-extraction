--!strict
-- 0.47 H02 community restorations GDE.Community.<R> (Social047 flag; data
-- Config/Social047, rules Util/CommunityRules, cross-server aggregate
-- Util/CommunityStore). Owns no save data: the payout is one receipt
-- (ReceiptService, comm:<R>:<cycle>), standing goes through
-- ProgressExtrasService:AddReputation, the item through InventoryService.
--   Contributions (only the owners' real, committed facts, in the region of
--   the place they happen in):
--     restoration  a committed Restoration receipt (LedgerEvents; the home
--                  Workshop restorations and the district service desks)
--     survey       ExplorationService:OnSurveyPoint (Map), and authored
--                  survey.record steps (QuestService:OnAuthoredRecorded)
--   Each counts once per character (distinct key), at most PerCharacter a
--   cycle; the goal scales with the contributors (solo: 3) up to 20.
--   Reward when the goal is reached: region standing 5 + one roll of the
--   linked chain event's work pool (GDE.Event.<R>.Chain.3 rewardPool, the
--   ordinary event work reward), contributors only, once per cycle. Checked
--   on load, after every counted contribution and every CheckSeconds.
--   Optional: nothing in progression needs it.
-- Remote: RequestCommunity047("Status") -> CommunityStatus047({ regions }).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Social = require(Shared.Config.Social047)
local Events047 = require(Shared.Config.Events047)
local Regions = require(Shared.Config.Regions)
local Restoration = require(Shared.Config.Restoration047)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Text = require(Shared.Util.Text)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Clock = require(Util.Clock)
local CommunityRules = require(Util.CommunityRules)
local CommunityStore = require(Util.CommunityStore)
local EndgameRules = require(Util.EndgameRules)
local EventReward = require(Util.EventReward047)
local FactionCredit = require(Util.FactionCredit)
local LedgerEvents = require(Util.LedgerEvents)
local RateLimit = require(Util.RateLimit)

local CommunityRestorationService = {}
CommunityRestorationService.OptionalDependencies = { "ExplorationService" }
CommunityRestorationService.Store = CommunityStore

local DataService: any
local ReceiptService: any
local InventoryService: any
local ProgressExtrasService: any
local QuestService: any
local ExplorationService: any -- Map

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(1)
local rng = Random.new()

local function enabled(): boolean
	return FeatureFlags.isEnabled("Social047")
end

local function hereRegion(): string?
	return CommunityRules.regionOf(PlaceInfo.kind(), PlaceInfo.mapId(), PlaceInfo.neighborhoodId())
end

-- Pays one reached cycle once: standing + the chain's work pool roll.
local function pay(player: Player, region: string, cycle: number): boolean
	local community = Social.CommunityByRegion[region]
	local def = community and Events047.ById[community.eventId]
	local regionDef = Regions.ById[region]
	if not community or not def or not regionDef then
		return false
	end
	local key = CommunityRules.receiptKey(region, cycle)
	local outcome = ReceiptService:Claim(player, key, Social.Community.ReceiptKind, function()
		local points = Social.Community.ReputationPoints
		if not ProgressExtrasService:AddReputation(player, FactionCredit.regionKey(region), points) then
			error("regional standing refused") -- all or nothing: retried later
		end
		local templateId = EventReward.roll(def.rewardPool, rng, regionDef.tier)
		if templateId then
			local item = InventoryService:CreateLoot(templateId)
			if item then
				InventoryService:Deliver(player, item, Text.get("Community047.Source"))
			end
		end
	end)
	if outcome == "committed" then
		Notify:FireClient(
			player,
			Text.format("Community047.Reached", { name = community.name, points = Social.Community.ReputationPoints }),
			"good"
		)
		return true
	end
	return false
end

-- The entries Settle reads (this cycle and the last, every region), or
-- nil for an entry the store could not read (fail closed: not paid).
local function readEntries(): { [string]: CommunityRules.Entry }
	local entries: { [string]: CommunityRules.Entry } = {}
	local now = CommunityRules.cycle(Clock.now())
	for _, community in Social.Communities do
		for _, cycle in { now, now - 1 } do
			local key = CommunityRules.storeKey(community.region, cycle)
			local ok, entry = CommunityStore.get(key)
			if ok and entry then
				entries[key] = entry
			end
		end
	end
	return entries
end

-- Pays every reached cycle (this one and the last) the player contributed
-- to and was not paid for yet. Returns how many were paid now.
function CommunityRestorationService:Settle(player: Player, entries: { [string]: CommunityRules.Entry }?): number
	if not enabled() then
		return 0
	end
	local data = DataService:GetData(player)
	if not data or type(data.Receipts) ~= "table" then
		return 0
	end
	local read = entries or readEntries()
	local paid = 0
	local now = CommunityRules.cycle(Clock.now())
	for _, community in Social.Communities do
		for _, cycle in { now, now - 1 } do
			local entry = read[CommunityRules.storeKey(community.region, cycle)]
			if
				entry
				and not data.Receipts[CommunityRules.receiptKey(community.region, cycle)]
				and CommunityRules.payable(entry, player.UserId)
				and pay(player, community.region, cycle)
			then
				paid += 1
			end
		end
	end
	return paid
end

-- Counts one verified contribution of `player` in `region` (default: the
-- region of this place). Returns (accepted, why?).
function CommunityRestorationService:Contribute(player: Player, key: string, region: string?): (boolean, string?)
	local where = region or hereRegion()
	if not enabled() or not where or not Social.CommunityByRegion[where] then
		return false, nil
	end
	local cycle = CommunityRules.cycle(Clock.now())
	local storeOk, accepted, entry = CommunityStore.update(
		CommunityRules.storeKey(where, cycle),
		function(e: CommunityRules.Entry): (boolean, any)
			local ok, why = CommunityRules.contribute(e, player.UserId, key)
			return ok, { ok = ok, why = why }
		end
	)
	if not storeOk then
		warn(`[CommunityRestorationService] store unavailable; {key} not counted`)
		return false, "Community047.Unavailable"
	end
	if not accepted.ok then
		return false, accepted.why
	end
	if entry and player.Parent == Players then
		Notify:FireClient(
			player,
			Text.format("Community047.Counted", {
				name = Social.CommunityByRegion[where].name,
				mine = CommunityRules.mine(entry, player.UserId),
				cap = Social.Community.PerCharacter,
				total = entry.total,
				required = CommunityRules.required(CommunityRules.contributors(entry)),
			}),
			"info"
		)
	end
	if entry and entry.reached then
		-- every contributor in this server is paid now; others when they return
		for _, other in Players:GetPlayers() do
			if CommunityRules.payable(entry, other.UserId) then
				task.spawn(CommunityRestorationService.Settle, CommunityRestorationService, other)
			end
		end
	end
	return true, nil
end

local function status(player: Player)
	local rows = {}
	local cycle = CommunityRules.cycle(Clock.now())
	for _, community in Social.Communities do
		local ok, entry = CommunityStore.get(CommunityRules.storeKey(community.region, cycle))
		local row: { [string]: any } = { id = community.id, name = community.name, region = community.region }
		if ok and entry then
			row.total = entry.total
			row.required = CommunityRules.required(CommunityRules.contributors(entry))
			row.mine = CommunityRules.mine(entry, player.UserId)
			row.cap = Social.Community.PerCharacter
			row.reached = entry.reached
		else
			row.unavailable = true
		end
		table.insert(rows, row)
	end
	Net.get("CommunityStatus047"):FireClient(player, { regions = rows, here = hereRegion() })
end

local function onRequest(player: Player, action: unknown)
	if action ~= "Status" or not canRequest(player) or not enabled() then
		return
	end
	status(player)
end

function CommunityRestorationService:Init(registry)
	DataService = registry.DataService
	ReceiptService = registry.ReceiptService
	InventoryService = registry.InventoryService
	ProgressExtrasService = registry.ProgressExtrasService
	QuestService = registry.QuestService
	ExplorationService = registry.ExplorationService
end

function CommunityRestorationService:Start()
	Net.get("RequestCommunity047").OnServerEvent:Connect(onRequest)
	if not enabled() then
		return -- inert: no hook, no store call
	end
	LedgerEvents.subscribe(function(player: Player?, event: LedgerEvents.Event)
		if player and event.kind == "ReceiptCommitted" and event.receiptKind == Restoration.ReceiptKind then
			task.spawn(
				CommunityRestorationService.Contribute,
				CommunityRestorationService,
				player,
				CommunityRules.restorationKey(event.key)
			)
		end
	end)
	if ExplorationService then
		ExplorationService:OnSurveyPoint(function(player: Player, pointId: string)
			CommunityRestorationService:Contribute(player, CommunityRules.surveyKey(pointId))
		end)
	end
	QuestService:OnAuthoredRecorded(function(player: Player, questId: string, proof: any)
		local field, key = EndgameRules.questFact(questId, proof)
		if field == "survey" and key then
			CommunityRestorationService:Contribute(player, CommunityRules.surveyKey(key))
		end
	end)
	DataService:OnLoaded(function(player: Player)
		CommunityRestorationService:Settle(player)
	end)
	task.spawn(function()
		while true do
			task.wait(Social.Community.CheckSeconds)
			local players = Players:GetPlayers()
			if #players > 0 then
				local entries = readEntries() -- one read per entry for the whole server
				for _, player in players do
					task.spawn(CommunityRestorationService.Settle, CommunityRestorationService, player, entries)
				end
			end
		end
	end)
end

return CommunityRestorationService
