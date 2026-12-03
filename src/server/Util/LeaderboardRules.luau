--!strict
-- Leaderboard values, periods and eligibility (0.46 M9.20; Config/Leaderboards).
-- Pure, unit-tested.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Boards = require(ReplicatedStorage.Shared.Config.Leaderboards)
local Season = require(ReplicatedStorage.Shared.Config.Season)

local LeaderboardRules = {}

local function count(t: any): number
	local n = 0
	for _ in (if type(t) == "table" then t else {}) do
		n += 1
	end
	return n
end

local function sum(t: any): number
	local n = 0
	for _, v in (if type(t) == "table" then t else {}) do
		if type(v) == "number" and v == v and v > 0 and v < math.huge then
			n += v
		end
	end
	return n
end

-- The current value of every category for this save.
function LeaderboardRules.values(data: any): { [string]: number }
	local stats = if type(data.Stats) == "table" then data.Stats else {}
	local identity = if type(data.Identity) == "table" then data.Identity else {}
	local extras = if type(data.Extras) == "table" then data.Extras else {}
	local progress = if type(data.Progress) == "table" then data.Progress else {}
	local rank = if type(data.Ascension) == "table" then data.Ascension.Rank or 0 else 0
	return {
		Wealth = stats.GoldEarned or 0,
		Discoveries = count(progress.Atlas) + count(data.Grimoire), -- 0.46: Discovered + Catalogued entries
		Mastery = sum(extras.Mastery) + (identity.PathXP or 0) + sum(identity.Paths),
		Prestige = rank * 100 + (data.Level or 1),
		Combat = (stats.Kills or 0) + 10 * (stats.Bosses or 0),
		Police = stats.Arrests or 0,
	}
end

-- Gains since `before` (never negative: an Ascension reset lowers Prestige).
function LeaderboardRules.deltas(before: { [string]: number }, after: { [string]: number }): { [string]: number }
	local out: { [string]: number } = {}
	for _, category in Boards.Categories do
		out[category] = math.max(0, (after[category] or 0) - (before[category] or 0))
	end
	return out
end

-- The board key for a period now ("life", "w<week>", "S1"); nil = no board
-- (no active season).
function LeaderboardRules.periodKey(period: string, now: number): string?
	if period == "Lifetime" then
		return "life"
	elseif period == "Weekly" then
		return `w{math.floor(now / 604800)}`
	elseif period == "Seasonal" then
		return if Season.active(now) then Season.Id else nil
	end
	return nil
end

-- Test, Studio and excluded accounts never appear.
function LeaderboardRules.eligible(userId: number): boolean
	return userId > 0 and not table.find(Boards.ExcludedUserIds, userId)
end

return table.freeze(LeaderboardRules)
