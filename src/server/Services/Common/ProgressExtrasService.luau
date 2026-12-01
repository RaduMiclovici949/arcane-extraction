--!strict
-- Owner of the save's `Extras` (0.3 completion, WP7): rested XP pool,
-- login rewards, reputation, expedition history and spell mastery.
-- Inert while the ProgressExtras flag is off. Rules: Util/ProgressRules.
--   Rested: filled on load from time away; ProgressionService:AddXP asks
--     :TakeRested(player, amount) for the bonus.
--   RequestLoginReward(): one claim per UTC day via ReceiptService
--     ("login:<day>"), 7-day cycle, never reset on missed days.
--   Settlement step "Extras": reputation deltas + history entry (once).
--   Accepted casts (SpellService) count toward cosmetic spell mastery.
-- Attributes: "RestedXP", "Rep_<kind>", "Mastery_<spellId>" (rank).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Secrets = require(Shared.Config.Secrets)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local AuthoredJournal = require(Util.AuthoredJournal)
local ProgressRules = require(Util.ProgressRules)
local RateLimit = require(Util.RateLimit)

local ProgressExtrasService = {}
ProgressExtrasService.OptionalDependencies = { "SpellService" }

local DataService: any
local RaidService: any
local ReceiptService: any
local SpellService: any
local QuestService: any
local Notify = Net.get("Notify")
local HistorySnapshot = Net.get("HistorySnapshot")
local canClaim = RateLimit.new(1)

local function enabled(): boolean
	return FeatureFlags.isEnabled("ProgressExtras")
end

local function replicate(player: Player, extras: any)
	player:SetAttribute("RestedXP", extras.Rested.Pool)
	for kind, value in extras.Reputation do
		player:SetAttribute(`Rep_{kind}`, value)
	end
end

function ProgressExtrasService:AddReputation(player: Player, kind: string, points: number): boolean
	local data = DataService:GetData(player)
	local rep = data and data.Extras and data.Extras.Reputation
	if not enabled() or not rep or rep[kind] == nil or points <= 0 then
		return false
	end
	rep[kind] += points
	player:SetAttribute("Rep_" .. kind, rep[kind])
	return true
end

-- Bonus XP for `amount` from the rested pool (ProgressionService calls it).
function ProgressExtrasService:TakeRested(player: Player, amount: number): number
	if not enabled() then
		return amount
	end
	local data = DataService:GetData(player)
	if not data or not data.Extras then
		return amount
	end
	local total, left = ProgressRules.applyRested(amount, data.Extras.Rested.Pool)
	data.Extras.Rested.Pool = left
	player:SetAttribute("RestedXP", left)
	return total
end

-- Project titles from discovery state on the requesting player's save.
-- Keep unknown legacy ids readable if the corresponding template was retired.
local function journalTitles(data: any): ({ [string]: string }, { [string]: string })
	local grimoire: { [string]: string } = {}
	local atlas: { [string]: string } = {}
	for id, discovered in data.Grimoire or {} do
		if discovered then
			local item = Items[id]
			grimoire[id] = if item then item.displayName else (AuthoredJournal.Items :: { [string]: string })[id] or id
		end
	end
	for id, discovered in (data.Progress and data.Progress.Atlas) or {} do
		if discovered then
			local secret = Secrets.ById[id]
			atlas[id] = if secret
				then secret.displayName
				else AuthoredJournal.Sites[id] or AuthoredJournal.Secrets[id] or id
		end
	end
	return grimoire, atlas
end

local function onLogin(player: Player)
	if not canClaim(player) or not enabled() then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Extras then
		return
	end
	local login = data.Extras.Login
	local gold, day, index = ProgressRules.login(login.LastDay, login.Cycle, os.time())
	if not gold then
		Notify:FireClient(player, "Today's reward is already claimed.", "info")
		return
	end
	local outcome = ReceiptService:Claim(player, `login:{day}`, "Login", function(d: any)
		local ok = DataService:AddGold(player, gold)
		if not ok then
			error("gold refused")
		end
		d.Extras.Login.LastDay = day
		d.Extras.Login.Cycle = index
	end)
	if outcome == "committed" then
		Notify:FireClient(player, `Daily reward (day {index}): +{gold} gold.`, "good")
	end
end

-- Settlement step (exposed for tests).
function ProgressExtrasService:Settle(player: Player, data: any, summary: any)
	if not enabled() or not data.Extras then
		return
	end
	local extras = data.Extras
	local wasRed = summary.wasRed == true or summary.outcome == "Died" or summary.outcome == "Arrested"
	for kind, delta in ProgressRules.reputation(summary, wasRed) do
		extras.Reputation[kind] = math.max(0, (extras.Reputation[kind] or 0) + delta)
	end
	ProgressRules.pushHistory(extras.History, {
		RunId = summary.runId or "",
		MapId = summary.mapId,
		GateId = summary.gateId,
		Outcome = summary.outcome,
		Items = #(summary.items or {}),
		Gold = summary.gold or 0,
		At = os.time(),
	})
	replicate(player, extras)
end

function ProgressExtrasService:Init(registry)
	QuestService = registry.QuestService
	DataService = registry.DataService
	RaidService = registry.RaidService
	ReceiptService = registry.ReceiptService
	SpellService = registry.SpellService
end

function ProgressExtrasService:Start()
	Net.get("RequestLoginReward").OnServerEvent:Connect(onLogin)
	Net.get("RequestHistory").OnServerEvent:Connect(function(player: Player)
		local data = enabled() and canClaim(player) and DataService:GetData(player)
		if data and data.Extras then
			local grimoireTitles, atlasTitles = journalTitles(data)
			HistorySnapshot:FireClient(player, {
				history = data.Extras.History,
				reputation = data.Extras.Reputation,
				mastery = data.Extras.Mastery,
				grimoire = data.Grimoire,
				grimoireTitles = grimoireTitles,
				atlasTitles = atlasTitles,
				atlas = data.Progress and data.Progress.Atlas or {},
				achievements = data.Progress and data.Progress.Achievements or {},
			})
		end
	end)
	RaidService:OnSettle("Extras", function(player: Player, data: any, summary: any)
		ProgressExtrasService:Settle(player, data, summary)
	end)
	if SpellService then
		SpellService:OnCastAccepted(function(player: Player, spellId: string)
			if QuestService and QuestService:TrainingNearby(player) then
				return
			end
			local data = enabled() and DataService:GetData(player)
			if data and data.Extras then
				local casts = (data.Extras.Mastery[spellId] or 0) + 1
				data.Extras.Mastery[spellId] = casts
				player:SetAttribute(`Mastery_{spellId}`, ProgressRules.masteryRank(casts))
			end
		end)
	end
	DataService:OnLoaded(function(player: Player, data: any)
		if enabled() and data.Extras then
			local rested = data.Extras.Rested
			rested.Pool = ProgressRules.restedAfter(rested.Pool, rested.LastSeen, os.time())
			rested.LastSeen = os.time()
			replicate(player, data.Extras)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local data = enabled() and DataService:GetData(player)
		if data and data.Extras then
			data.Extras.Rested.LastSeen = os.time()
		end
	end)
end

return ProgressExtrasService
