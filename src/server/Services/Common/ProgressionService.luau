--!strict
-- Owns Level, XP and Grimoire in the save (UPDATE_0.2 WP6, v6). Later also
-- prestige (DESIGN, ARCHITECTURE §2).
--
-- XP comes from events other services already publish (Config/Progression
-- `Xp`): extraction (+ value), break-ins, containers searched, guards and
-- players killed, arrests, fish caught, and each item you extract for the
-- first time ever (the Grimoire). Quests (WP7) call AddXP.
-- Level-ups pay gold (Util/Levels) and the level's rewards (cosmetics via
-- UnlockService, items into the stash).
--
-- Replicates Player attributes "Level", "XP" and "XPNext" (nameplates, HUD).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Progression = require(Shared.Config.Progression)
local Items = require(Shared.Config.Items)
local Cosmetics = require(Shared.Config.Cosmetics)
local Levels = require(Shared.Util.Levels)
local ItemRules = require(Shared.Util.ItemRules)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)

local ProgressionService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
ProgressionService.OptionalDependencies = { "BreakInService", "LootService", "PoliceService" }

local DataService: any
local InventoryService: any
local UnlockService: any
local RaidService: any
local CombatService: any
local BreakInService: any -- Map
local LootService: any -- Map
local ProgressExtrasService: any
local FishingService: any
local PoliceService: any -- Map

local Notify = Net.get("Notify")
local XP = Progression.Xp

local function replicate(player: Player, data: any)
	player:SetAttribute("Level", data.Level)
	player:SetAttribute("XP", data.XP)
	player:SetAttribute("XPNext", Levels.xpToNext(data.Level))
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
				InventoryService:AddToStash(player, item, true) -- a reward always fits
				table.insert(parts, Items[templateId].displayName)
			end
		end
	end
	Notify:FireClient(player, `Level {level}! Rewards: {table.concat(parts, ", ")}`, "good")
end

-- Adds XP (and handles level-ups). `reason` is only for messages/debugging.
function ProgressionService:AddXP(player: Player, amount: number, _reason: string?)
	local data = DataService:GetData(player)
	if not data or amount <= 0 then
		return
	end
	-- 0.3 Ascension (A18): +2 % additive wizard XP per rank
	local rank = data.Ascension and data.Ascension.Rank or 0
	if rank > 0 then
		amount = math.floor(amount * (1 + 0.02 * rank))
	end
	-- 0.3 rested XP (ProgressExtras flag; unchanged amount when off)
	if ProgressExtrasService then
		amount = ProgressExtrasService:TakeRested(player, amount)
	end
	local level, xp, reached = Levels.add(data.Level, data.XP, math.floor(amount))
	data.Level = level
	data.XP = xp
	for _, newLevel in reached do
		reward(player, newLevel)
	end
	replicate(player, data)
end

function ProgressionService:GetLevel(player: Player): number
	local data = DataService:GetData(player)
	return if data then data.Level else 1
end

local function onExtracted(player: Player, summary: any)
	if summary.outcome ~= "Extracted" then
		return
	end
	local data = DataService:GetData(player)
	if not data then
		return
	end
	local value = summary.gold
	local firsts = 0
	for _, item in summary.items do
		value += ItemRules.sellPrice(item) or 0
		if not data.Grimoire[item.id] then
			data.Grimoire[item.id] = true
			firsts += 1
		end
	end
	ProgressionService:AddXP(
		player,
		XP.extraction + math.floor(value / XP.extractPerGold) + firsts * XP.firstExtract,
		"Extraction"
	)
	if firsts > 0 then
		Notify:FireClient(player, `{firsts} new item(s) in your Grimoire!`, "good")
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
	FishingService = registry.FishingService
	PoliceService = registry.PoliceService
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
		if Players:GetPlayerFromCharacter(humanoid.Parent) then
			ProgressionService:AddXP(killer, XP.playerKilled, "Kill")
		elseif humanoid.Parent and CollectionService:HasTag(humanoid.Parent, MapTags.Guard) then
			ProgressionService:AddXP(killer, XP.guardKilled, "Guard")
		end
	end)
	if BreakInService then
		BreakInService:OnOpened(function(player: Player)
			ProgressionService:AddXP(player, XP.breakIn, "Break-in")
		end)
	end
	if LootService then
		LootService:OnFound(function(player: Player)
			ProgressionService:AddXP(player, XP.containerSearched, "Search")
		end)
	end
	if FishingService then
		FishingService:OnCaught(function(player: Player)
			ProgressionService:AddXP(player, XP.fishCaught, "Fish")
		end)
	end
	if PoliceService then
		PoliceService:OnArrest(function(officer: Player)
			ProgressionService:AddXP(officer, XP.arrest, "Arrest")
		end)
	end
end

return ProgressionService
