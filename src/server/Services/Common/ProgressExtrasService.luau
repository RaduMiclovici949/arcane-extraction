--!strict
-- Owner of the save's `Extras` (0.3 completion, WP7): rested XP pool,
-- login rewards, reputation, expedition history and spell mastery.
-- Inert while the ProgressExtras flag is off. Rules: Util/ProgressRules.
--   Rested (M9.18): a login after 72 h away grants one hour of played time
--     at +25 % action XP; :RestedActive(player) tells ProgressionService.
--   RequestLoginReward(): one claim per UTC day via ReceiptService
--     ("login:<day>"), 7-day cycle, never reset on missed days.
--   Settlement step "Extras": reputation deltas + history entry (once).
--   Accepted casts inside an expedition (never training targets) give
--     cosmetic spell mastery XP inside rolling caps (M5.B5, 6 ranks).
--   Settlement also updates personal records + lifetime totals (M9.21).
-- Attributes: "RestedXP", "Rep_<kind>", "Mastery_<spellId>" (rank).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Text = require(Shared.Util.Text)
local ItemRules = require(Shared.Util.ItemRules)
local Factions = require(Shared.Config.Factions)
local Secrets = require(Shared.Config.Secrets)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local AuthoredJournal = require(Util.AuthoredJournal)
local ProgressRules = require(Util.ProgressRules)
local MonetizationRules = require(Util.MonetizationRules)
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
local masteryLogs: { [Player]: { any } } = {}
local REST_TICK = 30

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
	if not enabled() or not rep or points ~= points or points <= 0 then
		return false
	end
	if rep[kind] == nil then
		-- 0.47 D04: new identities / regional standing start on first credit
		if not Factions.LazyKeys[kind] then
			return false
		end
		rep[kind] = 0
	end
	rep[kind] += points
	player:SetAttribute("Rep_" .. kind, rep[kind])
	return true
end

-- 0.46 GC.B.20: lifetime reputation loss (corruption), floored at 0.
function ProgressExtrasService:LoseReputation(player: Player, kind: string, points: number): boolean
	local data = DataService:GetData(player)
	local rep = data and data.Extras and data.Extras.Reputation
	if not enabled() or not rep or rep[kind] == nil or points ~= points or points <= 0 then
		return false
	end
	rep[kind] = math.max(0, rep[kind] - points)
	player:SetAttribute("Rep_" .. kind, rep[kind])
	return true
end

-- True while the player still has rested time (M9.18).
function ProgressExtrasService:RestedActive(player: Player): boolean
	if not enabled() then
		return false
	end
	local data = DataService:GetData(player)
	return data ~= nil and data.Extras ~= nil and data.Extras.Rested.Pool > 0
end

-- Project titles from discovery state on the requesting player's save.
-- Keep unknown legacy ids readable if the corresponding template was retired.
local function journalTitles(data: any): ({ [string]: string }, { [string]: string })
	local grimoire: { [string]: string } = {}
	local atlas: { [string]: string } = {}
	-- 0.46 M9.7: false = Discovered, true = Catalogued; prefixed keys ("Enemy:..")
	-- are the other Grimoire chapters (GrimoireSnapshot), not item titles
	for id, discovered in data.Grimoire or {} do
		if discovered ~= nil and not string.find(id, ":", 1, true) then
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
		Notify:FireClient(player, Text.get("ProgressExtras.TodaysRewardIsAlready"), "info")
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
		Notify:FireClient(
			player,
			Text.format("ProgressExtras.DailyRewardDayGold", { index = index, gold = gold }),
			"good"
		)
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
	local value = summary.gold or 0
	for _, item in summary.items or {} do
		value += ItemRules.sellPrice(item) or 0
	end
	if extras.Records then
		ProgressRules.record(extras.Records, summary.outcome, value, #(summary.items or {}))
	end
	ProgressRules.pushHistory(extras.History, {
		RunId = summary.runId or "",
		MapId = summary.mapId,
		GateId = summary.gateId,
		Outcome = summary.outcome,
		Items = #(summary.items or {}),
		Gold = summary.gold or 0,
		Value = value,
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
				records = data.Extras.Records,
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
			if QuestService and QuestService:TrainingNearby(player) or not RaidService:IsInRun(player) then
				return
			end
			local data = enabled() and DataService:GetData(player)
			if data and data.Extras then
				local log = masteryLogs[player] or {}
				masteryLogs[player] = log
				local gain = ProgressRules.masteryGain(log, spellId, os.clock())
				-- M12.5 / A23: mastery boost and club (mock), added once per gain
				local _, masteryExtra = MonetizationRules.extras(data.Entitlements, os.time())
				gain = math.floor(gain * (1 + masteryExtra))
				if gain > 0 then
					local before = ProgressRules.masteryRank(data.Extras.Mastery[spellId] or 0)
					local xp = (data.Extras.Mastery[spellId] or 0) + gain
					data.Extras.Mastery[spellId] = xp
					local rank = ProgressRules.masteryRank(xp)
					player:SetAttribute(`Mastery_{spellId}`, rank)
					if rank > before then
						Notify:FireClient(
							player,
							Text.format(
								"ProgressExtras.SpellMasteryIsNow",
								{ spellId = spellId, masteryName = ProgressRules.masteryName(rank) }
							),
							"good"
						)
					end
				end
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
	task.spawn(function()
		while true do
			task.wait(REST_TICK)
			if enabled() then
				for _, player in Players:GetPlayers() do
					local data = DataService:GetData(player)
					if data and data.Extras and data.Extras.Rested.Pool > 0 then
						data.Extras.Rested.Pool = ProgressRules.restedTick(data.Extras.Rested.Pool, REST_TICK)
						player:SetAttribute("RestedXP", data.Extras.Rested.Pool)
					end
				end
			end
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		masteryLogs[player] = nil
		local data = enabled() and DataService:GetData(player)
		if data and data.Extras then
			data.Extras.Rested.LastSeen = os.time()
		end
	end)
end

return ProgressExtrasService
