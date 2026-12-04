--!strict
-- Owns Research (DESIGN §8): starting research in your Arcane Library and
-- finishing it in real time (also while offline). Finished research unlocks
-- items in the home shop (Config/Shops `research`) or more spell slots
-- (Third / Fourth Circle, read by InventoryService through Util/SpellSlots).
--
-- Starting costs gold AND valuables from the stash (Config/Research). Both
-- are checked first; gold is spent, then the valuables are taken in one
-- all-or-nothing step (gold is refunded if that somehow fails).
-- One research at a time.
-- 0.46 M8.27: research queues (Util/JobRules.researchQueues: 1 free, +1 at
-- Config/Research.QueueLevel, +1 MOCK entitlement "ResearchQueue"). Starting
-- research while one runs queues it (paid now, Research.Queue); it starts
-- the moment the one before it ends, also offline (JobRules.advanceResearch).
--
-- 0.47 F research (docs/audits/0.47/F/RESEARCH.md; Config/Research047 rows,
-- rules in Shared/Util/ResearchKnowledge):
--   experiment  a knowledge project also needs its field observation (its
--               district recorded in the Atlas), a clue study an unsolved
--               secret, and a tier 3-4 one the home Laboratory room
--               (PropertyRooms.laboratoryAllows). Inherited research: unchanged.
--   public      founder FA-0.47-10: when the home Library can't run it, a
--               project tagged access "public" may start at its reading room
--               (SP.Public.<R>.Research, Util/PublicStations: in that hub, at
--               its level gate, within reach). One slot and no queue there:
--               it starts only when no research is running.
--   settlement  finishing it records the knowledge under the receipt
--               "research:<id>" (ReceiptService:Claim, kind Research) through
--               the owners: ProgressionService (Grimoire entry), UnlockService
--               (readable lore page). Idempotent: a refused claim is retried
--               while the effect is missing; a duplicate changes nothing.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Research = require(Shared.Config.Research)
local Text = require(Shared.Util.Text)
local Items = require(Shared.Config.Items)
local Relocation = require(Shared.Util.Relocation)
local JobRules = require(Shared.Util.JobRules)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local MonetizationRules = require(Util.MonetizationRules)
local Entitlements = require(Util.Entitlements)
local Products = require(Shared.Config.Products)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local PublicStations = require(Shared.Util.PublicStations)
local ResearchKnowledge = require(Shared.Util.ResearchKnowledge)
local PublicStationReach = require(Util.PublicStationReach)

local ResearchService = {}

local DataService
local InventoryService
local BuildingService
local HouseService
local ReceiptService
local ProgressionService
local UnlockService

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

-- Moves finished research to Done and starts queued research. Returns the
-- finished defs in order.
local function completeIfDone(data: any): { Research.ResearchDef }
	if type(data.Research.Queue) ~= "table" then
		data.Research.Queue = {}
	end
	local finished: { Research.ResearchDef } = {}
	for _, id in JobRules.advanceResearch(data.Research, Clock.now()) do
		local def = Research.ById[id]
		if def then
			table.insert(finished, def)
		end
	end
	return finished
end

-- Research queues this player has right now (M8.27).
function ResearchService:Queues(player: Player): number
	local data = DataService:GetData(player)
	if not data then
		return 1
	end
	local owned = if data.Entitlements then Entitlements.count(data.Entitlements, Research.QueueEntitlement) else 0
	return JobRules.researchQueues(data.Level or 1, owned)
end

-- Records a finished knowledge project's effect once (receipt research:<id>).
local function settle(player: Player, def: Research.ResearchDef): string
	local effect = ResearchKnowledge.effect(def)
	local outcome = ReceiptService:Claim(
		player,
		ResearchKnowledge.receiptKey(def.id),
		ResearchKnowledge.ReceiptKind,
		function(_data: any)
			if effect.discover then
				ProgressionService:DiscoverEntry(player, effect.discover)
			end
			if effect.catalogue then
				ProgressionService:CatalogueEntries(player, { effect.catalogue })
			end
			if effect.unlock then
				UnlockService:Grant(player, effect.unlock)
			end
		end
	)
	return outcome
end

-- Retries knowledge whose effect is not in the save yet (a refused claim).
local function settleMissing(player: Player, data: any)
	for _, id in data.Research.Done do
		local def = Research.ById[id]
		if def and ResearchKnowledge.isKnowledge(def) and not ResearchKnowledge.applied(data, def) then
			settle(player, def)
		end
	end
end

local function checkPlayer(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local list = completeIfDone(data)
	for _, finished in list do
		if ResearchKnowledge.isKnowledge(finished) then
			settle(player, finished)
			local lore = ResearchKnowledge.loreOf(finished)
			Notify:FireClient(
				player,
				Text.format(
					ResearchKnowledge.completeKey(finished),
					{ displayName = finished.displayName, title = if lore then lore.title else "" }
				),
				"good"
			)
		elseif finished.unlocksSpellSlots then
			InventoryService:Refresh(player) -- new spell slot is usable right away
			Notify:FireClient(
				player,
				Text.format(
					"Research.ResearchCompleteYouNow",
					{ displayName = finished.displayName, unlocksSpellSlots = finished.unlocksSpellSlots }
				),
				"good"
			)
		else
			Notify:FireClient(
				player,
				Text.format("Research.ResearchCompleteItsNow", { displayName = finished.displayName }),
				"good"
			)
		end
	end
	settleMissing(player, data)
	if #list > 0 then
		HouseService:PushSnapshot(player)
	end
end

function ResearchService:IsDone(player: Player, researchId: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and table.find(data.Research.Done, researchId) ~= nil
end

export type View = {
	done: { string },
	active: { id: string, endsAt: number }?,
	queue: { { id: string, seconds: number } },
	queues: number,
	-- 0.47 F: why a knowledge project can't start yet (experiment / Laboratory), id -> text
	waiting: { [string]: string }?,
}

-- Why each knowledge project not done yet waits (server facts for the windows).
local function waitingOf(data: any): { [string]: string }
	local out: { [string]: string } = {}
	for _, def in Research.List do
		if ResearchKnowledge.isKnowledge(def) and not table.find(data.Research.Done, def.id) then
			local why, args = ResearchKnowledge.prerequisite(data, def)
			if not why then
				why, args = ResearchKnowledge.laboratory(data, def) -- tier 3-4 only: never public
			end
			if why then
				out[def.id] = Text.format(why, args)
			end
		end
	end
	return out
end

function ResearchService:Describe(player: Player): View
	local data = DataService:GetData(player)
	if not data then
		return { done = {}, queue = {}, queues = 1 }
	end
	local active = data.Research.Active
	local queue = {}
	for _, queued in (data.Research.Queue or {}) :: { JobRules.QueuedResearch } do
		table.insert(queue, { id = queued.Id, seconds = queued.Seconds })
	end
	return {
		done = table.clone(data.Research.Done),
		active = if active then { id = active.Id, endsAt = active.EndsAt } else nil,
		queue = queue,
		queues = ResearchService:Queues(player),
		waiting = waitingOf(data),
	}
end

-- Research running or queued (the library can't be demolished then).
function ResearchService:IsBusy(player: Player): boolean
	local data = DataService:GetData(player)
	return data ~= nil and JobRules.researchLined(data.Research) > 0
end

-- Why the player's own Arcane Library can't run `def` (Strings key + args), or nil.
local function homeBlocked(player: Player, data: any, def: Research.ResearchDef): (string?, { [string]: any }?)
	if not BuildingService:HasKind(player, "Research") then
		return "Research.BuildAnArcaneLibrary", nil
	end
	if Relocation.facilityTier(data) < def.minHouseTier then
		return "Research.NeedsFacilityTierHouse", { minHouseTier = def.minHouseTier }
	end
	return ResearchKnowledge.laboratory(data, def)
end

-- Why the project's public reading room can't run it for this player (key,
-- args), or nil. `useful` = false when the home refusal is the better answer
-- (the project has no public route, or the player is in another hub).
local function publicBlocked(
	player: Player,
	data: any,
	def: Research.ResearchDef
): (string?, { [string]: any }?, boolean)
	local stationId = def.publicStation
	if not stationId then
		return "PublicStations.HomeOnly", nil, false
	end
	local here = if PlaceInfo.kind() == "Neighborhood" then PlaceInfo.neighborhoodId() or "H.HOME" else nil
	local why, args = PublicStations.blocked(stationId, ResearchKnowledge.entry(def), def.minHouseTier, {
		here = here,
		level = data.Level or 1,
		distance = PublicStationReach.distance(player, stationId),
	})
	if not why then
		return nil, nil, true
	end
	return why, args, why ~= "PublicStations.NotHere"
end

local function onRequestStart(player: Player, researchId: unknown)
	if typeof(researchId) ~= "string" or #(researchId :: string) > 32 then
		return
	end
	local def = Research.ById[researchId :: string]
	if not def or not canRequest(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	completeIfDone(data)

	-- state -> rules: the home Library first, else its public reading room
	local home, homeArgs = homeBlocked(player, data, def)
	local queues = ResearchService:Queues(player)
	if home then
		local public, publicArgs, useful = publicBlocked(player, data, def)
		if public then
			Notify:FireClient(
				player,
				if useful then Text.format(public, publicArgs) else Text.format(home, homeArgs),
				"bad"
			)
			return
		end
		queues = 1 -- FA-0.47-10: one public slot, no research queue
	end
	local blocked = JobRules.researchBlocked(data.Research, def.id, queues)
	if blocked then
		-- at a reading room the only full "queue" is the one running research
		local slotBusy = home ~= nil and JobRules.researchBlocked(data.Research, def.id, math.huge) == nil
		Notify:FireClient(player, if slotBusy then Text.get("Research.PublicSlotBusy") else blocked, "bad")
		return
	end
	local why, args = ResearchKnowledge.prerequisite(data, def)
	if why then
		Notify:FireClient(player, Text.format(why, args), "bad")
		return
	end
	for _, req in def.valuables do
		if InventoryService:CountInStash(player, req.templateId) < req.count then
			local template = Items[req.templateId]
			Notify:FireClient(
				player,
				Text.format(
					"Research.NeedsXInYour",
					{ count = req.count, displayName = if template then template.displayName else req.templateId }
				),
				"bad"
			)
			return
		end
	end
	-- Pay gold + valuables in one all-or-nothing step (0.25 WP3)
	local ok, failure = InventoryService:Transact(player, {
		reason = `Research:{def.id}`,
		spendGold = if def.gold > 0 then def.gold else nil,
		takeFromStash = if #def.valuables > 0 then def.valuables else nil,
	})
	if not ok then
		Notify:FireClient(
			player,
			if failure == "not enough gold"
				then Text.format("Research.NotEnoughGoldNeeded", { gold = def.gold })
				else Text.get("Research.MissingResearchItems"),
			"bad"
		)
		return
	end
	-- A23: Archmage Club research is 10 % faster while active
	local seconds = def.seconds
	if MonetizationRules.clubActive(data.Entitlements, os.time()) then
		seconds = math.ceil(seconds / (1 + Products.ClubResearch))
	end
	if data.Research.Active then
		local queue = data.Research.Queue or {}
		data.Research.Queue = queue
		table.insert(queue, { Id = def.id, Seconds = seconds })
		Notify:FireClient(player, Text.format("Research.QueuedItStartsWhen", { displayName = def.displayName }), "good")
	else
		data.Research.Active = { Id = def.id, EndsAt = Clock.now() + seconds }
		Notify:FireClient(player, Text.format("Research.Researching", { displayName = def.displayName }), "good")
	end
	HouseService:PushSnapshot(player)
end

-- 0.46 M12.6 (mock purchase): finishes the research already started and
-- paid for. False when nothing is running (nothing to complete, no double claim).
function ResearchService:CanFinishNow(player: Player): boolean
	local data = DataService:GetData(player)
	local active = data and data.Research.Active
	return active ~= nil and active.EndsAt > Clock.now()
end

function ResearchService:FinishNow(player: Player): boolean
	local data = DataService:GetData(player)
	local active = data and data.Research.Active
	if not active or active.EndsAt <= Clock.now() then
		return false
	end
	active.EndsAt = Clock.now()
	task.defer(checkPlayer, player)
	return true
end

function ResearchService:Init(registry)
	-- Catch typos in the research config early
	for _, def in Research.List do
		for _, req in def.valuables do
			if not Items[req.templateId] then
				warn(`[ResearchService] Research.{def.id} needs unknown item {req.templateId}`)
			end
		end
		if def.unlocksItem and not Items[def.unlocksItem] then
			warn(`[ResearchService] Research.{def.id} unlocks unknown item {def.unlocksItem}`)
		end
	end
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	BuildingService = registry.BuildingService
	HouseService = registry.HouseService
	ReceiptService = registry.ReceiptService
	ProgressionService = registry.ProgressionService
	UnlockService = registry.UnlockService
end

function ResearchService:Start()
	Net.get("RequestStartResearch").OnServerEvent:Connect(onRequestStart)
	DataService:OnLoaded(checkPlayer) -- research that finished while offline

	task.spawn(function()
		while true do
			task.wait(5)
			for _, player in Players:GetPlayers() do
				checkPlayer(player)
			end
		end
	end)
end

return ResearchService
