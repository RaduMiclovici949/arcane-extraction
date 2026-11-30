--!strict
-- Pure rules for 0.3 progression extras (rested XP, login rewards,
-- reputation, history, spell mastery). Unit-tested.

local P = require(game:GetService("ReplicatedStorage").Shared.Config.Progression03)

local ProgressRules = {}

-- Rested pool after being away (never negative time, capped).
function ProgressRules.restedAfter(pool: number, lastSeen: number, now: number): number
	if lastSeen <= 0 then
		return pool
	end
	local hours = math.max(0, now - lastSeen) / 3600
	return math.min(P.RestedCap, pool + math.floor(hours * P.RestedPerHour))
end

-- XP to add for `amount` earned, and the pool left (bonus up to amount).
function ProgressRules.applyRested(amount: number, pool: number): (number, number)
	local bonus = math.min(math.max(0, amount), math.max(0, pool))
	return amount + bonus, pool - bonus
end

-- Login claim: (gold, newLastDay, newCycleIndex) or nil if already claimed today.
function ProgressRules.login(lastDay: number, cycleIndex: number, now: number): (number?, number, number)
	local day = math.floor(now / 86400)
	if day <= lastDay then
		return nil, lastDay, cycleIndex
	end
	local index = cycleIndex % #P.LoginCycle + 1
	return P.LoginCycle[index], day, index
end

-- Reputation deltas for a settled run.
function ProgressRules.reputation(summary: any, wasRed: boolean): { [string]: number }
	local delta: { [string]: number } = {}
	if summary.role == "Police" then
		if summary.outcome == "Extracted" then
			delta.Watch = 1
		end
	elseif summary.outcome == "Extracted" then
		if wasRed then
			delta.Criminal = 1
		end
		if (summary.gold or 0) > 0 then
			delta.Merchant = 1
		end
	elseif summary.outcome == "Arrested" then
		delta.Criminal = -1
	end
	return delta
end

function ProgressRules.pushHistory(history: { any }, entry: any)
	table.insert(history, 1, entry)
	while #history > P.HistoryLimit do
		table.remove(history)
	end
end

function ProgressRules.masteryRank(casts: number): number
	local rank = 0
	for i, need in P.MasteryRanks do
		if casts >= need then
			rank = i
		end
	end
	return rank
end

return ProgressRules
