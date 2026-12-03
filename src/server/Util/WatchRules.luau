--!strict
-- 0.46 WP16 Arcane Watch rules (pure, unit-tested in CombatLaw046). Data:
-- Config/Watch.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Watch = require(ReplicatedStorage.Shared.Config.Watch)

local WatchRules = {}

-- GC.B.23: the rank for a Watch reputation (index into Watch.Ranks).
function WatchRules.rank(reputation: number): (number, Watch.Rank)
	local index = 1
	local value = if type(reputation) == "number" and reputation == reputation then reputation else 0
	for i, rank in Watch.Ranks do
		if value >= rank.threshold then
			index = i
		end
	end
	return index, Watch.Ranks[index]
end

-- A16: the bribe the server offers for a briber carrying `carried` coins
-- (Watch.BribeShare, whole coins); nil when there is nothing to offer.
function WatchRules.bribeAmount(carried: number): number?
	if type(carried) ~= "number" or carried ~= carried or carried < 1 then
		return nil
	end
	local amount = math.floor(carried * Watch.BribeShare)
	return if amount >= 1 then amount else nil
end

-- A16: may this officer be corrupted? Needs personal equipment to fall back
-- on (issued gear is reclaimed); "denied if none".
function WatchRules.canCorrupt(hasPersonalWand: boolean, suspended: boolean): (boolean, string?)
	if suspended then
		return false, "already suspended"
	end
	if not hasPersonalWand then
		return false, "no personal equipment to fall back on"
	end
	return true, nil
end

-- GC.B.22: does a surrender channel complete? (seconds held, metres moved,
-- an eligible officer still in range, not hit since it began)
function WatchRules.surrenderHolds(elapsed: number, moved: number, officerInRange: boolean, hit: boolean): boolean
	return not hit
		and officerInRange
		and moved <= Watch.SurrenderMoveTolerance
		and elapsed >= Watch.SurrenderHoldSeconds - 0.05
end

-- GC.B.25: may `finisher` (state) finish a downed `target` (state)?
-- Only Red wizards finish; never your own squad; never a Ghost.
function WatchRules.canFinish(finisherState: string, targetState: string, sameSquad: boolean): boolean
	return finisherState == "Red" and not sameSquad and (targetState == "Red" or targetState == "Police")
end

return WatchRules
