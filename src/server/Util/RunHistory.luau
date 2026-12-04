--!strict
-- 0.47 H (save v33, OB-G-46): the bounded recent run outcome history
-- (Expedition.Recent, owner ExpeditionService) and the loss streak of the
-- veteran recovery contract (Config/Endgame047.Recovery). Pure, unit-tested
-- (tests/Obligations047H).
--
--   entry(summary)            -> the history entry of one settled run
--   countedLoss(summary)      -> was this run a real, unintentional loss?
--   record(list, entry)       -> adds it once (by run id), keeps the newest N
--   lossStreak(list, runId, at) -> counted losses right before run `runId`
--
-- Intentional-death guard: only a death whose killing blow was hostile
-- (Util/DeathCause.lossClass "Hostile"), at least MinLossSeconds into the
-- run, that took at least one unbound item counts. Leaving or disconnecting
-- while Red has no cause class and never counts.

local Shared = game:GetService("ReplicatedStorage").Shared
local Endgame = require(Shared.Config.Endgame047)

local RunHistory = {}

export type Entry = { R: string, O: string, At: number, L: boolean? }

local Recovery = Endgame.Recovery

function RunHistory.countedLoss(summary: any): boolean
	if summary.outcome ~= "Died" or summary.role == "Police" then
		return false
	elseif summary.lossClass ~= "Hostile" then
		return false
	elseif type(summary.lostReal) ~= "number" or summary.lostReal < 1 then
		return false
	end
	local started, settled = summary.startedAt, summary.settledAt
	if type(started) ~= "number" or type(settled) ~= "number" then
		return false -- no proof of how long the run lasted: fail closed
	end
	return settled - started >= Recovery.MinLossSeconds
end

function RunHistory.entry(summary: any, now: number): Entry
	return {
		R = tostring(summary.runId),
		O = tostring(summary.outcome),
		At = if type(summary.settledAt) == "number" then summary.settledAt else now,
		L = if RunHistory.countedLoss(summary) then true else nil,
	}
end

-- Adds `entry` once (a retried settlement never records a run twice) and
-- drops the oldest beyond HistoryKept. Changes `list` in place.
function RunHistory.record(list: { Entry }, entry: Entry)
	for _, existing in list do
		if existing.R == entry.R then
			return
		end
	end
	table.insert(list, entry)
	while #list > Recovery.HistoryKept do
		table.remove(list, 1)
	end
end

-- Counted losses immediately before the run `runId` (which is skipped if
-- already recorded): walking from the newest entry back, an extraction ends
-- the streak, a counted loss adds one while it is within WindowSeconds of
-- `at`, anything else (a safe return, an arrest, an intentional or free-kit
-- death) neither adds nor ends it.
function RunHistory.lossStreak(list: { Entry }?, runId: string?, at: number): number
	local streak = 0
	if type(list) ~= "table" then
		return 0
	end
	for index = #list, 1, -1 do
		local entry = list[index]
		if type(entry) ~= "table" or entry.R == runId then
			continue
		end
		if entry.O == "Extracted" then
			break
		elseif entry.L == true then
			if type(entry.At) ~= "number" or at - entry.At > Recovery.WindowSeconds then
				break
			end
			streak += 1
		end
	end
	return streak
end

return table.freeze(RunHistory)
