--!strict
-- Pure rules for 0.3 progression extras (rested XP, login rewards,
-- reputation, history, spell mastery). Unit-tested.

local P = require(game:GetService("ReplicatedStorage").Shared.Config.Progression03)
local Factions = require(game:GetService("ReplicatedStorage").Shared.Config.Factions)

local ProgressRules = {}

-- Rested (M9.18): `pool` = rested seconds left. A login after
-- RestedAwayHours away (never from a clock going back) grants one fresh
-- RestedActiveSeconds; otherwise the pool is unchanged.
function ProgressRules.restedAfter(pool: number, lastSeen: number, now: number): number
	if lastSeen <= 0 or now - lastSeen < P.RestedAwayHours * 3600 then
		return pool
	end
	return math.max(pool, P.RestedActiveSeconds)
end

-- Rested seconds left after playing `seconds` more.
function ProgressRules.restedTick(pool: number, seconds: number): number
	return math.max(0, pool - math.max(0, seconds))
end

-- XP multiplier from every bonus together (capped at +XpBonusCap).
function ProgressRules.bonusMultiplier(ascensionRank: number, rested: boolean, extra: number?): number
	local bonus = 0.02 * math.max(0, ascensionRank) + (if rested then P.RestedBonus else 0) + math.max(0, extra or 0)
	return 1 + math.min(P.XpBonusCap, bonus)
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

-- Reputation deltas for a settled run (0.46 M9.10: Config/Factions.Gain,
-- scaled for the 0/100/400/1000/2500/5000 standings).
function ProgressRules.reputation(summary: any, wasRed: boolean): { [string]: number }
	local gain = Factions.Gain
	local delta: { [string]: number } = {}
	if summary.role == "Police" then
		if summary.outcome == "Extracted" then
			delta.Watch = gain.PoliceExtract
		end
	elseif summary.outcome == "Extracted" then
		if wasRed then
			delta.Criminal = gain.RedExtract
		end
		if (summary.gold or 0) > 0 then
			delta.Merchant = gain.ProfitExtract
		end
	elseif summary.outcome == "Arrested" then
		delta.Criminal = gain.Arrested
	end
	return delta
end

function ProgressRules.pushHistory(history: { any }, entry: any)
	table.insert(history, 1, entry)
	while #history > P.HistoryLimit do
		table.remove(history)
	end
end

-- Spell mastery rank 1-6 (Initiate..Grandmaster) for mastery XP.
function ProgressRules.masteryRank(xp: number): number
	local rank = 1
	for i, need in P.MasteryRanks do
		if xp >= need then
			rank = i
		end
	end
	return rank
end

function ProgressRules.masteryName(rank: number): string
	return P.MasteryNames[math.clamp(rank, 1, #P.MasteryNames)]
end

-- Mastery XP for one meaningful use of `spellId` at `now`, inside the per
-- spell and shared rolling caps. `log` = { {at, spell, amount} } (mutated).
-- weight (FA-0.47-13, OB-G-15): one meaningful use of a single-event spell
-- (Config/Mastery047 useWeight: a Phoenix save, a Recall escape, an arrest)
-- counts as that many uses; the same rolling caps still bind.
function ProgressRules.masteryGain(log: { any }, spellId: string, now: number, weight: number?): number
	local spellUsed, shared = 0, 0
	local i = 1
	while i <= #log do
		local entry = log[i]
		if now - entry.at >= P.MasteryWindowSeconds then
			table.remove(log, i)
		else
			shared += entry.amount
			if entry.spell == spellId then
				spellUsed += entry.amount
			end
			i += 1
		end
	end
	local perUse = P.MasteryPerUse * math.max(1, math.floor(weight or 1))
	local gain = math.max(0, math.min(perUse, P.MasterySpellCap - spellUsed, P.MasterySharedCap - shared))
	if gain > 0 then
		table.insert(log, { at = now, spell = spellId, amount = gain })
	end
	return gain
end

-- Personal records + lifetime totals (M9.21) from one settled run.
function ProgressRules.record(records: any, outcome: string, value: number, items: number)
	local totals = records.Totals
	totals.Runs += 1
	if totals[outcome] ~= nil then
		totals[outcome] += 1
	end
	if outcome == "Extracted" then
		totals.Gold += math.max(0, value)
		records.BestValue = math.max(records.BestValue, value)
		records.MostItems = math.max(records.MostItems, items)
	end
end

return ProgressRules
