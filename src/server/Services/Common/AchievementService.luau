--!strict
-- Owner of the save's `Progress` (0.3 completion, WP7): achievements earned
-- and the Atlas (discovered secrets / landmarks). Inert while the
-- Achievements flag is off.
--   settlement step "Achievements": checks Config/Achievements against the
--   settled save (exactly once per run); each is earned once, its title is
--   granted as the wearable cosmetic "Cosmetic_<title>" (0.46; was an
--   unwearable "Title_<x>" unlock). 0.46: also re-checked whenever a stat
--   changes outside a run (crafting, trades: RaidService:OnStatChanged).
--   :Discover(player, secretId) records an Atlas entry once (secret
--   runtime calls it; Config/Secrets ids only).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage.Shared
local Achievements = require(Shared.Config.Achievements)
local Text = require(Shared.Util.Text)
local Secrets = require(Shared.Config.Secrets)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local MapTags = require(Shared.Util.MapTags)
local Util = script.Parent.Parent.Parent.Util
local Journal = require(Util.AuthoredJournal)
local Prompts = require(Util.Prompts)

local AchievementService = {}

local DataService: any
local RaidService: any
local UnlockService: any
local Notify = Net.get("Notify")

local function enabled(): boolean
	return FeatureFlags.isEnabled("Achievements")
end

local function valueOf(data: any, stat: string): number
	if stat == "Grimoire" or stat == "Atlas" then
		-- 0.46 M9.7: Grimoire counts Catalogued entries (true), not Discovered (false)
		local n = 0
		for _, value in (if stat == "Grimoire" then data.Grimoire else data.Progress and data.Progress.Atlas) or {} do
			if stat ~= "Grimoire" or value == true then
				n += 1
			end
		end
		return n
	elseif stat == "Ascension" then
		return data.Ascension and data.Ascension.Rank or 0
	end
	return data.Stats and data.Stats[stat] or 0
end

-- Newly earned achievement ids for this save (pure on `data`; exposed for tests).
function AchievementService.check(data: any, now: number): { string }
	local earned = {}
	local progress = data.Progress
	for _, achievement in Achievements.List do
		if not progress.Achievements[achievement.id] and valueOf(data, achievement.stat) >= achievement.count then
			progress.Achievements[achievement.id] = now
			table.insert(earned, achievement.id)
		end
	end
	return earned
end

-- 0.46: OnDiscovered(fn(player, id)) after a new Atlas discovery (action XP "landmark").
local discoveredCallbacks: { (player: Player, id: string) -> () } = {}

function AchievementService:OnDiscovered(callback: (player: Player, id: string) -> ())
	table.insert(discoveredCallbacks, callback)
end

function AchievementService:Discover(player: Player, secretId: string): boolean
	local legacy = Secrets.ById[secretId]
	local title = if legacy
		then legacy.displayName
		elseif FeatureFlags.isEnabled("AuthoredWorld") then Journal.Sites[secretId] or Journal.Secrets[secretId]
		else nil
	if not enabled() or not title then
		return false
	end
	local data = DataService:GetData(player)
	if not data or not data.Progress or data.Progress.Atlas[secretId] then
		return false
	end
	data.Progress.Atlas[secretId] = os.time()
	Notify:FireClient(player, Text.format("Achievement.AtlasDiscovered", { title = title }), "good")
	for _, callback in discoveredCallbacks do
		task.spawn(callback, player, secretId)
	end
	return true
end

-- Grants every achievement this save has newly reached (title = cosmetic).
function AchievementService:Evaluate(player: Player, data: any)
	if not enabled() or not data or not data.Progress then
		return
	end
	for _, id in AchievementService.check(data, os.time()) do
		local achievement = Achievements.ById[id]
		if achievement.title then
			UnlockService:Grant(player, `Cosmetic_{achievement.title}`)
		end
		if achievement.furniture then -- 0.46 FDL.R7.41: furniture from achievements
			UnlockService:Grant(player, `Furniture_{achievement.furniture}`)
		end
		Notify:FireClient(
			player,
			Text.format("Achievement.Achievement", { displayName = achievement.displayName }),
			"good"
		)
	end
end

-- Earned achievement ids (oldest first) and the count, for inspect badges.
function AchievementService.badges(data: any): { string }
	local list = {}
	for _, achievement in Achievements.List do
		if data and data.Progress and data.Progress.Achievements[achievement.id] then
			table.insert(list, achievement.id)
		end
	end
	return list
end

function AchievementService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	UnlockService = registry.UnlockService
end

function AchievementService:Start()
	-- 0.47 F research, Studio only (mock saves): ServerStorage.DebugAtlasRecord
	-- :Fire(player, atlasId) records an Atlas entry through Discover (same flags
	-- and checks), e.g. a district's field observation for a research test in
	-- the Neighborhood, where the district record stone is not reachable.
	if game:GetService("RunService"):IsStudio() then
		local record = Instance.new("BindableEvent")
		record.Name = "DebugAtlasRecord"
		record.Event:Connect(function(player: Player, atlasId: string)
			AchievementService:Discover(player, atlasId)
		end)
		record.Parent = game:GetService("ServerStorage")
	end
	if enabled() and FeatureFlags.isEnabled("AuthoredWorld") then
		local registered: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
		local function register(instance: Instance)
			local id = instance:GetAttribute("AtlasId")
			local title = if typeof(id) == "string" then Journal.Sites[id] else nil
			if not instance:IsA("BasePart") or not title or typeof(id) ~= "string" or registered[instance] then
				return
			end
			registered[instance] = true
			local prompt =
				Prompts.create(instance, { actionText = "Record in Atlas", objectText = title, maxDistance = 10 })
			Prompts.onTriggered(prompt, function(player)
				AchievementService:Discover(player, id)
			end)
		end
		CollectionService:GetInstanceAddedSignal(MapTags.AtlasSite):Connect(register)
		for _, instance in CollectionService:GetTagged(MapTags.AtlasSite) do
			register(instance)
		end
	end
	RaidService:OnSettle("Achievements", function(player: Player, data: any)
		AchievementService:Evaluate(player, data)
	end)
	RaidService:OnStatChanged(function(player: Player)
		if not RaidService:IsInRun(player) then
			AchievementService:Evaluate(player, DataService:GetData(player))
		end
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		AchievementService:Evaluate(player, data) -- catches up (e.g. Ascension rank, Atlas)
	end)
end

return AchievementService
