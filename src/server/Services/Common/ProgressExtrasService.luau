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
--   0.47 G02 (SpellMastery047 flag): mastery XP only from MEANINGFUL use
--     (SpellService:OnMeaningfulUse: a valid hit / heal / shield / control,
--     or a self / movement spell under real threat), same caps and rates;
--     verified trials (Shared/Util/MasteryRules.trialCounts) unlock a spell's
--     choices once (UnlockService "MasteryTrial_<spellId>"); owner of
--     Extras.MasteryChoice (v31): RequestMasteryChoice(spellId, choiceId | "")
--     at safe preparation only; the equipped choice's effective definition
--     runs through SpellService (SetMasteryResolver). MasterySnapshot to the owner.
--   FA-0.47-13: a single-event spell's meaningful use counts Config/Mastery047
--     useWeight uses (same caps); Watch choices need Watch reputation > 0 to
--     equip and resolve only on a police run (OB-G-15 / OB-G-16).
-- Attributes: "RestedXP", "Rep_<kind>", "Mastery_<spellId>" (rank),
--   "MasteryEquip" (equipped choice ids, MasteryRules.encode).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Items = require(Shared.Config.Items)
local Spells = require(Shared.Config.Spells)
local Text = require(Shared.Util.Text)
local DisplayNames = require(Shared.Util.DisplayNames)
local ItemRules = require(Shared.Util.ItemRules)
local Factions = require(Shared.Config.Factions)
local Secrets = require(Shared.Config.Secrets)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Mastery047 = require(Shared.Config.Mastery047)
local Exploration047 = require(Shared.Config.Exploration047)
local MasteryRules = require(Shared.Util.MasteryRules)
local CollectionRules = require(Shared.Util.CollectionRules)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local Util = script.Parent.Parent.Parent.Util
local MasteryUse = require(Util.MasteryUse)
local AuthoredJournal = require(Util.AuthoredJournal)
local ProgressRules = require(Util.ProgressRules)
local MonetizationRules = require(Util.MonetizationRules)
local RateLimit = require(Util.RateLimit)

local ProgressExtrasService = {}
ProgressExtrasService.OptionalDependencies = { "SpellService" }

local DataService: any
local UnlockService: any
local RaidService: any
local ReceiptService: any
local SpellService: any
local QuestService: any
local Notify = Net.get("Notify")
local HistorySnapshot = Net.get("HistorySnapshot")
local MasterySnapshot = Net.get("MasterySnapshot")
local canClaim = RateLimit.new(1)
local canChoose = RateLimit.new(0.5)
local masteryLogs: { [Player]: { any } } = {}
local trialProgress: { [Player]: { [string]: number } } = {} -- this run's counted trial uses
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
				else AuthoredJournal.Sites[id] or AuthoredJournal.Secrets[id] or DisplayNames.safe(id)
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

---------------------------------------------------------------------------
-- 0.47 G02 spell mastery choices
---------------------------------------------------------------------------

local function masteryOn(): boolean
	return FeatureFlags.isEnabled("SpellMastery047")
end

-- Safe preparation: a hub (Tavern / Neighborhood) and not in a run.
local function safePrep(player: Player): boolean
	return PlaceInfo.kind() ~= "Map" and not RaidService:IsInRun(player)
end

local function trialDone(player: Player, spellId: string): boolean
	return UnlockService:Has(player, MasteryRules.TrialUnlockPrefix .. spellId)
end

-- OB-G-16: a player who has served the Watch (lifetime Watch reputation, owned
-- here in Extras.Reputation) may equip Watch mastery choices.
local function watchServed(data: any): boolean
	local rep = data.Extras.Reputation and data.Extras.Reputation.Watch
	return type(rep) == "number" and rep > 0
end

local function equipState(player: Player, data: any, spellId: string): MasteryRules.EquipState
	return {
		flag = masteryOn(),
		safe = safePrep(player),
		rank = ProgressRules.masteryRank(data.Extras.Mastery[spellId] or 0),
		trialDone = trialDone(player, spellId),
		watchServed = watchServed(data),
	}
end

local function replicateMastery(player: Player, data: any)
	local choices = data.Extras.MasteryChoice
	player:SetAttribute(MasteryRules.AttributeName, if choices then MasteryRules.encode(choices) else "")
	local trials: { [string]: boolean } = {}
	for _, record in Mastery047.Records do
		if trialDone(player, record.spell) then
			trials[record.spell] = true
		end
	end
	MasterySnapshot:FireClient(player, {
		enabled = masteryOn(),
		safe = safePrep(player),
		xp = data.Extras.Mastery,
		trials = trials,
		equipped = choices or {},
	})
end

-- Validation: types -> range -> rate limit -> state -> rules (CLAUDE.md rule 5).
local function onRequestMasteryChoice(player: Player, spellId: unknown, choiceId: unknown)
	if type(spellId) ~= "string" or type(choiceId) ~= "string" then
		return
	end
	if #spellId > 64 or #choiceId > 96 then
		return
	end
	local record = Mastery047.BySpell[spellId]
	if not record or (choiceId ~= "" and Mastery047.RecordOfChoice[choiceId] ~= record) then
		return
	end
	if not canChoose(player) then
		return
	end
	local data = DataService:GetData(player)
	if not data or not data.Extras or type(data.Extras.MasteryChoice) ~= "table" then
		return
	end
	local state = equipState(player, data, spellId)
	local ok, why
	if choiceId == "" then
		ok, why = MasteryRules.canClear(state)
	else
		ok, why = MasteryRules.canEquip(choiceId, state)
	end
	if not ok then
		Notify:FireClient(player, Text.get(`ProgressExtras.Mastery.{why}`), "bad")
		replicateMastery(player, data)
		return
	end
	-- at most one choice per spell: the map holds one id per spell; "" = base
	data.Extras.MasteryChoice[spellId] = if choiceId == "" then nil else choiceId
	local spellName = (Spells[spellId] and Spells[spellId].displayName) or spellId
	if choiceId == "" then
		Notify:FireClient(player, Text.format("ProgressExtras.Mastery.Cleared", { spell = spellName }), "info")
	else
		local choice = Mastery047.ChoiceById[choiceId]
		Notify:FireClient(
			player,
			Text.format("ProgressExtras.Mastery.Equipped", { spell = spellName, choice = choice.name }),
			"good"
		)
	end
	replicateMastery(player, data)
end

-- The definition an accepted cast runs: the equipped choice's (flag on) or base.
local function resolveSpell(player: Player, spell: any): any
	if not masteryOn() then
		return spell
	end
	local data = DataService:GetData(player)
	local choices = data and data.Extras and data.Extras.MasteryChoice
	local choiceId = choices and choices[spell.id]
	if type(choiceId) ~= "string" then
		return spell
	end
	-- OB-G-16: a Watch choice runs only on a police run (never for anyone else)
	local record = Mastery047.RecordOfChoice[choiceId]
	if record and record.watch and not RaidService:IsPolice(player) then
		return spell
	end
	return MasteryRules.effective(spell, choiceId, FeatureFlags.isEnabled("CombatModel"))
end

-- Mastery XP for one counted use (same rolling caps, rates and boosts as 0.46).
local function grantMasteryXp(player: Player, data: any, spellId: string, weight: number?)
	local log = masteryLogs[player] or {}
	masteryLogs[player] = log
	local gain = ProgressRules.masteryGain(log, spellId, os.clock(), weight)
	-- M12.5 / A23: mastery boost and club (mock), added once per gain
	local _, masteryExtra = MonetizationRules.extras(data.Entitlements, os.time())
	gain = math.floor(gain * (1 + masteryExtra))
	if gain <= 0 then
		return
	end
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
				{ spellId = DisplayNames.spell(spellId), masteryName = ProgressRules.masteryName(rank) }
			),
			"good"
		)
	end
end

-- A verified trial: a counted meaningful use at the record's site / region.
local function trialUse(player: Player, data: any, spellId: string, at: Vector3?)
	local record = Mastery047.BySpell[spellId]
	if not record or trialDone(player, spellId) then
		return
	end
	if ProgressRules.masteryRank(data.Extras.Mastery[spellId] or 0) < record.minRank then
		return
	end
	local site = record.site and Exploration047.SiteById[record.site]
	local place: MasteryRules.TrialPlace = {
		region = StableIds.region(PlaceInfo.mapId() or "Map1"),
		position = at,
		sites = FeatureFlags.isEnabled("Exploration047") and FeatureFlags.isEnabled("AuthoredWorld"),
		site = if site then { at = site.at, size = site.size, region = site.region } else nil,
	}
	if not MasteryRules.trialCounts(record, place) then
		return
	end
	local progress = trialProgress[player] or {}
	trialProgress[player] = progress
	if MasteryUse.trialStep(progress, spellId, record.count) then
		local spellName = (Spells[spellId] and Spells[spellId].displayName) or spellId
		UnlockService:Grant(
			player,
			MasteryRules.TrialUnlockPrefix .. spellId,
			Text.format("ProgressExtras.Mastery.TrialDone", { spell = spellName })
		)
	end
end

-- 0.47 G02: a meaningful use (valid target) inside an expedition.
local function onMeaningfulUse(player: Player, spellId: string, _kind: string, at: Vector3?)
	if not masteryOn() or not enabled() then
		return
	end
	if QuestService and QuestService:TrainingNearby(player) or not RaidService:IsInRun(player) then
		return -- never training targets or practice (M5.B5)
	end
	local data = DataService:GetData(player)
	if not data or not data.Extras then
		return
	end
	-- FA-0.47-13 (OB-G-15 / OB-G-16): a single-event spell's use counts `useWeight` times
	local record = Mastery047.BySpell[spellId]
	grantMasteryXp(player, data, spellId, if record then record.useWeight else nil)
	trialUse(player, data, spellId, at)
end

function ProgressExtrasService:Init(registry)
	QuestService = registry.QuestService
	UnlockService = registry.UnlockService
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
				-- 0.47 G seams (OB-G-27): earned collection completion achievements
				collectionAchievements = if FeatureFlags.isEnabled("Collections047")
					then CollectionRules.earnedAchievements(data)
					else {},
			})
		end
	end)
	RaidService:OnSettle("Extras", function(player: Player, data: any, summary: any)
		ProgressExtrasService:Settle(player, data, summary)
	end)
	if SpellService then
		SpellService:OnCastAccepted(function(player: Player, spellId: string)
			-- 0.47 G02: with SpellMastery047 an accepted cast alone earns nothing
			-- (the meaningful-use predicate below replaces it)
			if masteryOn() then
				return
			end
			if QuestService and QuestService:TrainingNearby(player) or not RaidService:IsInRun(player) then
				return
			end
			local data = enabled() and DataService:GetData(player)
			if data and data.Extras then
				grantMasteryXp(player, data, spellId)
			end
		end)
		SpellService:OnMeaningfulUse(onMeaningfulUse)
		SpellService:SetMasteryResolver(resolveSpell)
	end
	Net.get("RequestMasteryChoice").OnServerEvent:Connect(onRequestMasteryChoice)
	Net.get("RequestMasterySnapshot").OnServerEvent:Connect(function(player: Player)
		local data = canClaim(player) and DataService:GetData(player)
		if data and data.Extras then
			replicateMastery(player, data)
		end
	end)
	RaidService:OnRunStarted(function(player: Player)
		trialProgress[player] = nil -- trial counts are per run
	end)
	-- Studio only (mock saves): ServerStorage.DebugMastery:Fire(player, spellId,
	-- xp, trialDone, choiceId?) sets a spell's mastery XP and its trial, so the
	-- equip gates can be checked without hours of casting; a live choiceId is
	-- written directly (a Studio map run cannot carry a Tavern equip: mock
	-- saves never persist between Studio sessions). An optional sixth argument
	-- adds that much Watch reputation (Watch mastery choices, OB-G-16 bench).
	if game:GetService("RunService"):IsStudio() then
		local debugHook = Instance.new("BindableEvent")
		debugHook.Name = "DebugMastery"
		debugHook.Event:Connect(
			function(player: Player, spellId: string, xp: number, done: boolean?, choiceId: string?, watchRep: number?)
				local data = DataService:GetData(player)
				if not data or not data.Extras or not Spells[spellId] then
					return
				end
				data.Extras.Mastery[spellId] = math.max(0, xp)
				player:SetAttribute(`Mastery_{spellId}`, ProgressRules.masteryRank(data.Extras.Mastery[spellId]))
				if done then
					UnlockService:Grant(player, MasteryRules.TrialUnlockPrefix .. spellId)
				end
				if choiceId and Mastery047.RecordOfChoice[choiceId] == Mastery047.BySpell[spellId] then
					data.Extras.MasteryChoice[spellId] = if MasteryRules.isLive(choiceId) then choiceId else nil
				end
				if type(watchRep) == "number" and watchRep > 0 then
					ProgressExtrasService:AddReputation(player, "Watch", watchRep)
				end
				replicateMastery(player, data)
			end
		)
		debugHook.Parent = game:GetService("ServerStorage")
	end
	DataService:OnLoaded(function(player: Player, data: any)
		if data.Extras and type(data.Extras.MasteryChoice) == "table" then
			replicateMastery(player, data)
		end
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
		trialProgress[player] = nil
		local data = enabled() and DataService:GetData(player)
		if data and data.Extras then
			data.Extras.Rested.LastSeen = os.time()
		end
	end)
end

return ProgressExtrasService
