--!strict
-- Leaderboards (0.3 completion WP7; 0.46 M9.20). Inert while the
-- Leaderboards flag is off. Categories and periods: Config/Leaderboards;
-- values / periods / eligibility: Util/LeaderboardRules.
--   Lifetime boards hold the current value; Weekly and Seasonal boards add
--   the gains since the last settlement on this server (baseline taken when
--   the profile loads, so nothing is counted twice across servers).
--   Written only from the committed run settlement step (never from
--   practice, duels or trials, which don't settle runs); Studio test players
--   (UserId <= 0) and excluded accounts are skipped. Studio uses in-memory
--   boards, so nothing touches real stores.
-- Live: one OrderedDataStore per category and period ("Lb2_<category>_<key>").
--   RequestLeaderboard(category, period?) -> LeaderboardSnapshot({ category,
--     period, top = { { userId, value } } })
-- Shows user ids + values only (privacy: names resolved by the client).

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Boards = require(Shared.Config.Leaderboards)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local RateLimit = require(Util.RateLimit)
local LeaderboardRules = require(Util.LeaderboardRules)

local LeaderboardService = {}
LeaderboardService.UseMemory = false -- tests: in-memory boards outside Studio too

local RaidService: any
local DataService: any
local Snapshot = Net.get("LeaderboardSnapshot")
local canRequest = RateLimit.new(2)
local baselines: { [Player]: { [string]: number } } = {}

export type Board = {
	set: (userId: number, value: number) -> (),
	increment: (userId: number, delta: number) -> (),
	top: (count: number) -> { { userId: number, value: number } },
}

-- In-memory board (Studio, tests).
function LeaderboardService.memoryBoard(): Board
	local values: { [number]: number } = {}
	return {
		set = function(userId, value)
			values[userId] = value
		end,
		increment = function(userId, delta)
			values[userId] = (values[userId] or 0) + delta
		end,
		top = function(count)
			local rows = {}
			for userId, value in values do
				table.insert(rows, { userId = userId, value = value })
			end
			table.sort(rows, function(a, b)
				if a.value ~= b.value then
					return a.value > b.value
				end
				return a.userId < b.userId
			end)
			local out = {}
			for i = 1, math.min(count, #rows) do
				out[i] = rows[i]
			end
			return out
		end,
	}
end

local function orderedBoard(name: string): Board
	local store = DataStoreService:GetOrderedDataStore(name)
	return {
		set = function(userId, value)
			pcall(function()
				store:SetAsync(tostring(userId), math.floor(value))
			end)
		end,
		increment = function(userId, delta)
			pcall(function()
				store:IncrementAsync(tostring(userId), math.floor(delta))
			end)
		end,
		top = function(count)
			local rows = {}
			pcall(function()
				local page = store:GetSortedAsync(false, count):GetCurrentPage()
				for _, entry in page do
					table.insert(rows, { userId = tonumber(entry.key) or 0, value = entry.value })
				end
			end)
			return rows
		end,
	}
end

local boards: { [string]: Board } = {}

local function boardFor(category: string, key: string): Board
	local name = `Lb2_{category}_{key}`
	local board = boards[name]
	if not board then
		board = if RunService:IsStudio() or LeaderboardService.UseMemory
			then LeaderboardService.memoryBoard()
			else orderedBoard(name)
		boards[name] = board
	end
	return board
end

-- Writes this settled save to every board (exposed for tests).
function LeaderboardService:Record(
	userId: number,
	values: { [string]: number },
	deltas: { [string]: number },
	now: number
)
	if not LeaderboardRules.eligible(userId) then
		return
	end
	for _, category in Boards.Categories do
		boardFor(category, "life").set(userId, values[category] or 0)
		local gain = deltas[category] or 0
		if gain > 0 then
			for _, period in { "Weekly", "Seasonal" } do
				local key = LeaderboardRules.periodKey(period, now)
				if key then
					boardFor(category, key).increment(userId, gain)
				end
			end
		end
	end
end

function LeaderboardService:Top(category: string, period: string, now: number): { { userId: number, value: number } }
	local key = LeaderboardRules.periodKey(period, now)
	if not key or not table.find(Boards.Categories, category) then
		return {}
	end
	return boardFor(category, key).top(Boards.Top)
end

function LeaderboardService:Init(registry)
	RaidService = registry.RaidService
	DataService = registry.DataService
end

function LeaderboardService:Start()
	Net.get("RequestLeaderboard").OnServerEvent:Connect(function(player: Player, category: unknown, period: unknown)
		if typeof(category) ~= "string" or not table.find(Boards.Categories, category :: string) then
			return
		end
		local chosen = if period == nil then "Lifetime" else period
		if typeof(chosen) ~= "string" or not table.find(Boards.Periods, chosen :: string) then
			return
		end
		if not canRequest(player) or not FeatureFlags.isEnabled("Leaderboards") then
			return
		end
		Snapshot:FireClient(player, {
			category = category,
			period = chosen,
			top = LeaderboardService:Top(category :: string, chosen :: string, os.time()),
		})
	end)
	DataService:OnLoaded(function(player: Player, data: any)
		baselines[player] = LeaderboardRules.values(data)
	end)
	Players.PlayerRemoving:Connect(function(player)
		baselines[player] = nil
	end)
	RaidService:OnSettle("Leaderboards", function(player: Player, data: any)
		if not FeatureFlags.isEnabled("Leaderboards") then
			return
		end
		local values = LeaderboardRules.values(data)
		local deltas = LeaderboardRules.deltas(baselines[player] or values, values)
		baselines[player] = values
		-- outside the settlement frame (DataStore calls yield)
		task.spawn(LeaderboardService.Record, LeaderboardService, player.UserId, values, deltas, os.time())
	end)
end

return LeaderboardService
