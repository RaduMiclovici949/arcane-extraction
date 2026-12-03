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

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Research = require(Shared.Config.Research)
local Items = require(Shared.Config.Items)
local Relocation = require(Shared.Util.Relocation)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local Clock = require(Util.Clock)
local MonetizationRules = require(Util.MonetizationRules)
local Products = require(Shared.Config.Products)

local ResearchService = {}

local DataService
local InventoryService
local BuildingService
local HouseService

local Notify = Net.get("Notify")
local canRequest = RateLimit.new(0.5)

-- Moves finished research to Done. Returns the finished def, if any.
local function completeIfDone(data: any): Research.ResearchDef?
	local active = data.Research.Active
	if not active or Clock.now() < active.EndsAt then
		return nil
	end
	data.Research.Active = nil
	if not table.find(data.Research.Done, active.Id) then
		table.insert(data.Research.Done, active.Id)
	end
	return Research.ById[active.Id]
end

local function checkPlayer(player: Player)
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local finished = completeIfDone(data)
	if finished then
		if finished.unlocksSpellSlots then
			InventoryService:Refresh(player) -- new spell slot is usable right away
			Notify:FireClient(
				player,
				`Research complete: {finished.displayName}! You now have {finished.unlocksSpellSlots} spell slots.`,
				"good"
			)
		else
			Notify:FireClient(player, `Research complete: {finished.displayName}! It's now in the home shop.`, "good")
		end
		HouseService:PushSnapshot(player)
	end
end

function ResearchService:IsDone(player: Player, researchId: string): boolean
	local data = DataService:GetData(player)
	return data ~= nil and table.find(data.Research.Done, researchId) ~= nil
end

function ResearchService:Describe(player: Player): { done: { string }, active: { id: string, endsAt: number }? }
	local data = DataService:GetData(player)
	if not data then
		return { done = {} }
	end
	local active = data.Research.Active
	return {
		done = table.clone(data.Research.Done),
		active = if active then { id = active.Id, endsAt = active.EndsAt } else nil,
	}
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

	-- state -> rules
	if not BuildingService:HasKind(player, "Research") then
		Notify:FireClient(player, "Build an Arcane Library first.", "bad")
		return
	end
	if Relocation.facilityTier(data) < def.minHouseTier then
		Notify:FireClient(player, `Needs facility tier {def.minHouseTier} (house or neighborhood).`, "bad")
		return
	end
	if table.find(data.Research.Done, def.id) then
		Notify:FireClient(player, "Already researched.", "info")
		return
	end
	if data.Research.Active then
		Notify:FireClient(player, "Your library is already researching something.", "bad")
		return
	end
	for _, req in def.valuables do
		if InventoryService:CountInStash(player, req.templateId) < req.count then
			local template = Items[req.templateId]
			Notify:FireClient(
				player,
				`Needs {req.count}x {if template then template.displayName else req.templateId} in your stash.`,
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
			if failure == "not enough gold" then `Not enough gold ({def.gold} needed).` else "Missing research items.",
			"bad"
		)
		return
	end
	-- A23: Archmage Club research is 10 % faster while active
	local seconds = def.seconds
	if MonetizationRules.clubActive(data.Entitlements, os.time()) then
		seconds = math.ceil(seconds / (1 + Products.ClubResearch))
	end
	data.Research.Active = { Id = def.id, EndsAt = Clock.now() + seconds }
	Notify:FireClient(player, `Researching {def.displayName}...`, "good")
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
