--!strict
-- Inspect-card achievement badges (0.46 M9.9), one rule for every reader
-- (AchievementService.badges, SocialService inspect card). Pure.
--   * the 23 baseline achievements earned (Progress.Achievements), in
--     Config/Achievements order;
--   * 0.47 G seams (OB-G-27): then the earned collection completion
--     achievements (Collections047 flag), read from their permanent markers
--     by Shared/Util/CollectionRules.earnedAchievements. Their ids never
--     overlap Config/Achievements, so nothing is listed twice.

local Shared = game:GetService("ReplicatedStorage").Shared
local Achievements = require(Shared.Config.Achievements)
local CollectionRules = require(Shared.Util.CollectionRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)

local AchievementBadges = {}

function AchievementBadges.list(data: any): { string }
	local list = {}
	local earned = data and data.Progress and data.Progress.Achievements
	for _, achievement in Achievements.List do
		if earned and earned[achievement.id] then
			table.insert(list, achievement.id)
		end
	end
	if data and FeatureFlags.isEnabled("Collections047") then
		for _, feat in CollectionRules.earnedAchievements(data) do
			table.insert(list, feat.id)
		end
	end
	return list
end

return table.freeze(AchievementBadges)
