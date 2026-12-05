--!strict
-- 0.48 WP10 PX03-100 player stories (Social048; docs/audits/0.48/SOCIAL.md).
-- Owns nothing: a read-only journal projected from facts the owners already
-- saved with their time (AchievementService Progress.Achievements / Atlas,
-- QuestService Quests.Done) plus lifetime totals (RaidService Stats). Only the
-- player sees their own journal; nothing is invented, re-granted or shared.
-- RequestStories() -> StoriesSnapshot({ totals, entries = { { at, text } } }).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Config = require(Shared.Config.Social048)
local SocialRules = require(Shared.Util.SocialRules048)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local PlayerStoryService = {}

local DataService: any
local Snapshot = Net.get("StoriesSnapshot")
local canRequest = RateLimit.new(1)

-- The journal view for a save (exposed for tests).
function PlayerStoryService.view(data: any): any
	local entries = {}
	for _, story in SocialRules.stories(data, Config.StoriesMax) do
		table.insert(entries, { at = story.at, text = Text.format(story.key, story.args) })
	end
	local totals = {}
	for _, line in SocialRules.storyTotals(data) do
		table.insert(totals, Text.format(line.key, line.args or {}))
	end
	return { totals = totals, entries = entries }
end

local function onRequest(player: Player)
	if not canRequest(player) or not FeatureFlags.isEnabled("Social048") then
		return
	end
	local data = DataService:GetData(player)
	if data then
		Snapshot:FireClient(player, PlayerStoryService.view(data))
	end
end

function PlayerStoryService:Init(registry)
	DataService = registry.DataService
end

function PlayerStoryService:Start()
	Net.get("RequestStories").OnServerEvent:Connect(onRequest)
end

return PlayerStoryService
