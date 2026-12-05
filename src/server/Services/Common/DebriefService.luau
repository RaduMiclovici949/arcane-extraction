--!strict
-- Run debrief (0.46 WP16, RB.4 / GC.C.6). Measures where a run's XP came
-- from and adds `summary.xp = { action, extraction, discoveries,
-- discoveryXp }` to the run summary the result screen shows
-- (RunResultController). Reads only; owns nothing saved.
--   run start            -> start total XP
--   settlement step      -> end total (before ProgressionService's step:
--                           "Debrief" < "Progression", the Loader starts
--                           services by name) + new Grimoire entries
--   run-ended observer   -> settled total; split (Util/Debrief). Runs before
--                           MapSessionService's observer (same name order),
--                           so the summary it sends home carries the split.
-- 0.48 WP07 (Recovery048): the split is also attached to the saved recap
-- (RecoveryService:AttachDebrief), in the same frame, before
-- MapSessionService's observer saves and sends the player home.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Levels = require(Shared.Util.Levels)
local Progression = require(Shared.Config.Progression)
local Debrief = require(script.Parent.Parent.Parent.Util.Debrief)

local DebriefService = {}

local DataService: any
local RaidService: any
local RecoveryService: any

local startTotals: { [Player]: number } = {}
local pending: { [Player]: { runId: string?, endTotal: number, discoveries: number } } = {}

local function totalOf(data: any): number
	return Levels.totalTo(data.Level or 1) + (data.XP or 0)
end

function DebriefService:Init(registry)
	DataService = registry.DataService
	RaidService = registry.RaidService
	RecoveryService = registry.RecoveryService
end

function DebriefService:Start()
	RaidService:OnRunStarted(function(player: Player)
		local data = DataService:GetData(player)
		if data then
			startTotals[player] = totalOf(data)
		end
	end)
	RaidService:OnSettle("Debrief", function(player: Player, data: any, summary: any)
		pending[player] = {
			runId = summary.runId,
			endTotal = totalOf(data),
			discoveries = if summary.outcome == "Extracted"
				then Debrief.discoveries(summary.items or {}, data.Grimoire or {})
				else 0,
		}
	end)
	RaidService:OnRunEnded(function(player: Player, summary: any)
		local before = pending[player]
		local data = DataService:GetData(player)
		pending[player] = nil
		if not before or not data or before.runId ~= summary.runId then
			return
		end
		local startTotal = startTotals[player] or before.endTotal
		startTotals[player] = nil
		summary.xp =
			Debrief.split(startTotal, before.endTotal, totalOf(data), before.discoveries, Progression.Xp.firstExtract)
		if RecoveryService then
			RecoveryService:AttachDebrief(player, summary.runId, summary.xp)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		startTotals[player] = nil
		pending[player] = nil
	end)
end

return DebriefService
