--!strict
-- Owns Level, XP and Grimoire in the save (UPDATE_0.2 WP6, v6). Later also
-- prestige (DESIGN, ARCHITECTURE §2).
--
-- 0.46 M9.7 Grimoire states (Shared/Util/GrimoireRules, no save change):
-- key absent = Unknown, false = Discovered, true = Catalogued; upgrades only.
-- :DiscoverEntry / :CatalogueEntries / :MergeGrimoire are the only writers
-- (GrimoireService calls them from its hooks); :OnGrimoireChanged tells it.
--
-- 0.46 WP16 (FB.27/FB.28, Util/ActionXp): action XP per canonical event
-- (container, burglary, creature, down, arrest, boss, landmark) x region tier
-- factor, capped per rolling 15 min; an extraction bonus = tier target x the
-- run's action XP share; each item extracted for the first time ever (the
-- Grimoire) adds a little. Every bonus together is capped at +55 %
-- (Ascension, rested on action XP). Matching-school action XP also feeds the
-- Path mastery (IdentityService:AddPathXP). Quests and contracts call AddXP.
-- Level-ups pay gold (Util/Levels) and the level's rewards (cosmetics via
-- UnlockService, items into the stash).
--
-- Replicates Player attributes "Level", "XP" and "XPNext" (nameplates, HUD).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Progression = require(Shared.Config.Progression)
local Text = require(Shared.Util.Text)
local IdentityConfig = require(Shared.Config.Identity)
local Factions = require(Shared.Config.Factions)
local Items = require(Shared.Config.Items)
local Cosmetics = require(Shared.Config.Cosmetics)
local Levels = require(Shared.Util.Levels)
local Net = require(Shared.Net)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local Spells = require(Shared.Config.Spells)
local StableIds = require(Shared.Util.StableIds)
local Util = script.Parent.Parent.Parent.Util
local GrimoireRules = require(Shared.Util.GrimoireRules)
local ActionXp = require(Util.ActionXp)
local ProgressRules = require(Util.ProgressRules)
local MonetizationRules = require(Util.MonetizationRules)

local ProgressionService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
ProgressionService.OptionalDependencies = {
	"BreakInService",
	"LootService",
	"PoliceService",
	"EncounterService",
	"SpellService",
	"IdentityService",
	"AchievementService",
}

local DataService: any
local InventoryService: any
local UnlockService: any
local RaidService: any
local CombatService: any
local BreakInService: any -- Map
local LootService: any -- Map
local ProgressExtrasService: any
local EncounterService: any -- Map
local SpellService: any
local IdentityService: any
local AchievementService: any

-- Per session (Util/ActionXp): rolling caps, the run's action XP, last cast, recent downs.
local actionLogs: { [Player]: ActionXp.Log } = {}
local runXp: { [Player]: number } = {}
local lastCast: { [Player]: ActionXp.Cast } = {}
local downs: { [string]: number } = {}
local PoliceService: any -- Map
local ReceiptService: any
local PurchaseService: any

local Notify = Net.get("Notify")
local XP = Progression.Xp
local grimoireCallbacks: { (Player) -> () } = {}

local function grimoireChanged(player: Player)
	for _, callback in grimoireCallbacks do
		callback(player)
	end
end

-- 0.46 M9.7: fires (synchronously, must not yield) after any Grimoire change.
function ProgressionService:OnGrimoireChanged(callback: (Player) -> ())
	table.insert(grimoireCallbacks, callback)
end

-- Unknown -> Discovered. True when the entry changed.
function ProgressionService:DiscoverEntry(player: Player, key: string): boolean
	local data = DataService:GetData(player)
	if data and GrimoireRules.discover(data.Grimoire, key) then
		grimoireChanged(player)
		return true
	end
	return false
end

-- -> Catalogued (never downgrades). Returns how many entries changed.
function ProgressionService:CatalogueEntries(player: Player, keys: { string }): number
	local data = DataService:GetData(player)
	if not data then
		return 0
	end
	local changed = 0
	for _, key in keys do
		if GrimoireRules.catalogue(data.Grimoire, key) then
			changed += 1
		end
	end
	if changed > 0 then
		grimoireChanged(player)
	end
	return changed
end

-- Applies states other owners' records prove (GrimoireRules.derive). Upgrades only.
function ProgressionService:MergeGrimoire(player: Player, derived: GrimoireRules.Entries): number
	local data = DataService:GetData(player)
	local changed = if data then GrimoireRules.merge(data.Grimoire, derived) else 0
	if changed > 0 then
		grimoireChanged(player)
	end
	return changed
end

local function replicate(player: Player, data: any)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("XP", data.XP)
	player:SetAttribute("XPNext", Levels.xpToNext(data.Level, data.Ascension and data.Ascension.Rank or 0))
end

-- 0.46 M6.2: earned Aether Shards, once per character per key.
-- `marker` (0.47 G seams, optional): a permanent unlock granted in the same
-- claim and refused when already owned, so a pruned receipt can never pay
-- the same once-ever grant twice.
function ProgressionService:GrantShards(
	player: Player,
	key: string,
	amount: number,
	why: string,
	marker: string?
): boolean
	local outcome = ReceiptService:Claim(player, `shards:{key}`, "Reward", function(d: any)
		if marker then
			if type(d.Unlocks) ~= "table" or d.Unlocks[marker] then
				error("shards already granted")
			end
			assert(UnlockService:Grant(player, marker), "shard marker refused")
		end
		PurchaseService.AddEarnedShards(d, amount)
	end)
	if outcome == "committed" then
		Notify:FireClient(player, Text.format("Progression.AetherShards", { amount = amount, why = why }), "good")
		return true
	end
	return false
end

local function reward(player: Player, level: number)
	local gold = Levels.goldFor(level)
	DataService:AddGold(player, gold)
	local parts: { string } = { `{gold} gold` }
	local extra = Progression.Rewards[level]
	if extra then
		for _, cosmeticId in (extra.cosmetics or {}) :: { string } do
			UnlockService:Grant(player, `Cosmetic_{cosmeticId}`, nil)
			table.insert(parts, Cosmetics[cosmeticId].displayName)
		end
		for _, templateId in (extra.items or {}) :: { string } do
			local item = InventoryService:CreateItem(templateId)
			if item then
				InventoryService:Deliver(player, item, "Level reward") -- FB.14: a reward always arrives
				table.insert(parts, Items[templateId].displayName)
			end
		end
	end
	Notify:FireClient(
		player,
		Text.format("Progression.LevelRewards", { level = level, concat = table.concat(parts, ", ") }),
		"good"
	)
	local shards = Progression.ShardLevels[level]
	if shards then
		ProgressionService:GrantShards(player, `L{level}`, shards, `first time reaching level {level}`)
	end
	-- A07: milestone lineage tickets (once per character)
	if IdentityService and table.find(IdentityConfig.TicketLevels, level) then
		IdentityService:GrantTicket(player, `L{level}`, `reaching level {level}`)
	end
end

-- Adds XP (and handles level-ups). `reason` is only for messages/debugging.
function ProgressionService:AddXP(player: Player, amount: number, _reason: string?)
	local data = DataService:GetData(player)
	if not data or amount <= 0 then
		return
	end
	-- Bonuses (A18 Ascension +2 % per rank, M9.18 rested on action XP) capped together
	local rank = data.Ascension and data.Ascension.Rank or 0
	local rested = _reason == "Action" and ProgressExtrasService ~= nil and ProgressExtrasService:RestedActive(player)
	-- M12.5 XP boost and A23 club (mock) join the same +55 % cap
	local extraXp = MonetizationRules.extras(data.Entitlements, os.time())
	amount = math.floor(amount * ProgressRules.bonusMultiplier(rank, rested, extraXp))
	local level, xp, reached = Levels.add(data.Level, data.XP, math.floor(amount), rank)
	data.Level = level
	data.XP = xp
	for _, newLevel in reached do
		reward(player, newLevel)
	end
	replicate(player, data)
end

local function regionTier(): number
	local mapId = PlaceInfo.mapId()
	local region = mapId and Regions.ById[StableIds.region(mapId) or ""]
	return if region then region.tier else 1
end

-- Action XP for a canonical event (FB.27): tier factor, rolling cap, run
-- share for the extraction bonus, matching-school Path mastery. Returns XP granted.
function ProgressionService:AddActionXP(player: Player, event: string): number
	-- only inside an expedition: hub practice / training targets give nothing
	if not RaidService:IsInRun(player) then
		return 0
	end
	local tier = regionTier()
	local log = actionLogs[player] or {}
	actionLogs[player] = log
	local granted =
		ActionXp.take(log, os.clock(), ActionXp.amount(event, tier), ActionXp.windowCap(tier), ActionXp.WindowSeconds)
	if granted <= 0 then
		return 0
	end
	runXp[player] = (runXp[player] or 0) + granted
	ProgressionService:AddXP(player, granted, "Action")
	if IdentityService then
		IdentityService:AddPathXP(player, granted, event, lastCast[player], os.clock())
	end
	return granted
end

-- Re-sends Level / XP after an owner reset them (Ascension).
function ProgressionService:Refresh(player: Player)
	local data = DataService:GetData(player)
	if data then
		replicate(player, data)
	end
end

function ProgressionService:GetLevel(player: Player): number
	local data = DataService:GetData(player)
	return if data then data.Level else 1
end

local function onExtracted(player: Player, summary: any)
	local earned = runXp[player] or 0
	runXp[player] = nil
	if summary.outcome ~= "Extracted" then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	-- first catalogue of an item (Unknown or Discovered -> Catalogued) pays a little XP
	local firsts = 0
	for _, item in summary.items do
		-- 0.47 E OB-E-22: an unidentified find is catalogued when appraised
		if not item.u and GrimoireRules.catalogue(data.Grimoire, item.id) then
			firsts += 1
		end
	end
	if firsts > 0 then
		grimoireChanged(player)
	end
	local tier = regionTier()
	local region = summary.mapId and Regions.ById[StableIds.region(summary.mapId) or ""]
	if region then
		tier = region.tier
	end
	local bonus = ActionXp.extractionBonus(summary.outcome, tier, earned)
	ProgressionService:AddXP(player, bonus + firsts * XP.firstExtract, "Extraction")
	if firsts > 0 then
		Notify:FireClient(player, Text.format("Progression.NewItemSIn", { firsts = firsts }), "good")
	end
end

function ProgressionService:Init(registry)
	ProgressExtrasService = registry.ProgressExtrasService
	DataService = registry.DataService
	InventoryService = registry.InventoryService
	UnlockService = registry.UnlockService
	RaidService = registry.RaidService
	CombatService = registry.CombatService
	BreakInService = registry.BreakInService
	LootService = registry.LootService
	PoliceService = registry.PoliceService
	EncounterService = registry.EncounterService
	SpellService = registry.SpellService
	IdentityService = registry.IdentityService
	AchievementService = registry.AchievementService
	ReceiptService = registry.ReceiptService
	PurchaseService = registry.PurchaseService
end

function ProgressionService:Start()
	DataService:OnLoaded(function(player, data)
		replicate(player, data)
	end)
	-- Required settlement step (0.25 WP4): runs inside the run end, never lost to observer timing
	RaidService:OnSettle("Progression", function(player: Player, _data: any, summary: any)
		onExtracted(player, summary)
	end, function(player: Player)
		local data = DataService:GetData(player)
		if data then
			replicate(player, data)
		end
	end)
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		if not killer then
			return
		end
		local victim = Players:GetPlayerFromCharacter(humanoid.Parent)
		if victim then
			-- no XP for PvP farming: the same victim pays nothing again for 10 min
			local key = `{killer.UserId}:{victim.UserId}`
			local now = os.clock()
			if victim ~= killer and (downs[key] == nil or now - downs[key] >= ActionXp.DownRepeatSeconds) then
				downs[key] = now
				ProgressionService:AddActionXP(killer, "down")
			end
		else
			ProgressionService:AddActionXP(killer, "creature")
			if RaidService:IsInRun(killer) then
				RaidService:CountStat(killer, "Kills") -- M9.9 (training dummies don't count)
			end
		end
	end)
	if BreakInService then
		BreakInService:OnOpened(function(player: Player)
			ProgressionService:AddActionXP(player, "burglary")
			RaidService:CountStat(player, "Burglaries")
		end)
	end
	if LootService then
		LootService:OnFound(function(player: Player)
			ProgressionService:AddActionXP(player, "container")
		end)
	end
	if PoliceService then
		PoliceService:OnArrest(function(officer: Player)
			ProgressionService:AddActionXP(officer, "arrest")
			if ProgressExtrasService then
				ProgressExtrasService:AddReputation(officer, "Watch", Factions.Gain.ArrestMade)
			end
		end)
	end
	if EncounterService then
		EncounterService:OnSucceeded(function(userIds: { number })
			for _, userId in userIds do
				local player = Players:GetPlayerByUserId(userId)
				if player then
					ProgressionService:AddActionXP(player, "boss")
					RaidService:CountStat(player, "Bosses")
				end
			end
		end)
	end
	if AchievementService then
		AchievementService:OnDiscovered(function(player: Player)
			ProgressionService:AddActionXP(player, "landmark")
		end)
	end
	if SpellService then
		SpellService:OnCastAccepted(function(player: Player, spellId: string)
			local def = (Spells :: any)[spellId]
			if not def then
				return
			end
			local heal = def.reviveHealth ~= nil
			for _, status in def.statuses or {} do
				if status.id == "Regen" then
					heal = true
				end
			end
			lastCast[player] = {
				element = def.element,
				heal = heal,
				ward = def.kind == "Shield" or def.kind == "Wall",
				at = os.clock(),
			}
		end)
	end
	Players.PlayerRemoving:Connect(function(player)
		actionLogs[player], runXp[player], lastCast[player] = nil, nil, nil
	end)
end

return ProgressionService
