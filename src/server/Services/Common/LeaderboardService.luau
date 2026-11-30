--!strict
-- Leaderboards (0.3 completion, WP7). Inert while the Leaderboards flag is
-- off. Categories: Config/Progression03.Leaderboards (Stats fields + Level).
-- Written after each settled run (never from practice or police-free test
-- data; Studio uses an in-memory board so nothing touches real stores).
-- Live: one OrderedDataStore per category ("Lb_<category>_v1").
--   RequestLeaderboard(category) -> LeaderboardSnapshot({ category, top = { {userId, value} } })
-- Shows user ids + values only (privacy: names resolved by the client).

local RunService = game:GetService("RunService")
local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Progression03 = require(Shared.Config.Progression03)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)

local LeaderboardService = {}

local RaidService: any
local Snapshot = Net.get("LeaderboardSnapshot")
local canRequest = RateLimit.new(2)

export type Board = {
	set: (userId: number, value: number) -> (),
	top: (count: number) -> { { userId: number, value: number } },
}

-- In-memory board (Studio, tests).
function LeaderboardService.memoryBoard(): Board
	local values: { [number]: number } = {}
	return {
		set = function(userId, value)
			values[userId] = value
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

local function orderedBoard(category: string): Board
	local store = DataStoreService:GetOrderedDataStore(`Lb_{category}_v1`)
	return {
		set = function(userId, value)
			pcall(function()
				store:SetAsync(tostring(userId), math.floor(value))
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

function LeaderboardService:Init(registry)
	RaidService = registry.RaidService
	for category: string in Progression03.Leaderboards :: { [string]: string } do
		boards[category] = if RunService:IsStudio() then LeaderboardService.memoryBoard() else orderedBoard(category)
	end
end

function LeaderboardService:Start()
	Net.get("RequestLeaderboard").OnServerEvent:Connect(function(player: Player, category: unknown)
		if typeof(category) ~= "string" or not boards[category] or not canRequest(player) then
			return
		end
		if not FeatureFlags.isEnabled("Leaderboards") then
			return
		end
		Snapshot:FireClient(player, { category = category, top = boards[category].top(10) })
	end)
	RaidService:OnSettle("Leaderboards", function(player: Player, data: any)
		if not FeatureFlags.isEnabled("Leaderboards") then
			return
		end
		for category: string, field: string in Progression03.Leaderboards :: { [string]: string } do
			local value = if field == "Level" then data.Level else (data.Stats and data.Stats[field])
			if type(value) == "number" then
				task.spawn(boards[category].set, player.UserId, value) -- outside the settlement frame
			end
		end
	end)
end

return LeaderboardService
