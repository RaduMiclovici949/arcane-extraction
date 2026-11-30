--!strict
-- Owner of the save's `Progress` (0.3 completion, WP7): achievements earned
-- and the Atlas (discovered secrets / landmarks). Inert while the
-- Achievements flag is off.
--   settlement step "Achievements": checks Config/Achievements against the
--   settled save (exactly once per run); each is earned once, its title is
--   granted as an unlock "Title_<title>".
--   :Discover(player, secretId) records an Atlas entry once (secret
--   runtime calls it; Config/Secrets ids only).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Achievements = require(Shared.Config.Achievements)
local Secrets = require(Shared.Config.Secrets)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)

local AchievementService = {}

local DataService: any
local RaidService: any
local UnlockService: any
local Notify = Net.get("Notify")

local function enabled(): boolean
	return FeatureFlags.isEnabled("Achievements")
end

local function valueOf(data: any, stat: string): number
	if stat == "Grimoire" then
		local n = 0
		for _ in data.Grimoire or {} do
			n += 1
		end
		return n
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

function AchievementService:Discover(player: Player, secretId: string): boolean
	if not enabled() or not Secrets.ById[secretId] then
		return false
	end
	local data = DataService:GetData(player)
	if not data or not data.Progress or data.Progress.Atlas[secretId] then
		return false
	end
	data.Progress.Atlas[secretId] = os.time()
	Notify:FireClient(player, `Atlas: {Secrets.ById[secretId].displayName} discovered.`, "good")
	return true
end

function AchievementService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	UnlockService = registry.UnlockService
end

function AchievementService:Start()
	RaidService:OnSettle("Achievements", function(player: Player, data: any)
		if not enabled() or not data.Progress then
			return
		end
		for _, id in AchievementService.check(data, os.time()) do
			local achievement = Achievements.ById[id]
			if achievement.title then
				UnlockService:Grant(player, `Title_{achievement.title}`)
			end
			Notify:FireClient(player, `Achievement: {achievement.displayName}!`, "good")
		end
	end)
end

return AchievementService
