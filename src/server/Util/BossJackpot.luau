--!strict
-- The boss jackpot draw (0.47 C03 source interface for Chapter E). Pure.
-- A boss calls `bonus(poolId, eligible, rng)` once when it is beaten and
-- passes the result to ActivityAwardService:Close(guid, attempt, id, kind,
-- eligible, item, gold, bonus): the same path EncounterService's major
-- encounters use (0.46 FD46-02). Rules (Config/BossPools header):
--   * one draw per eligible userId (duplicates in the list are drawn once),
--   * rates and items from Config/Jackpots "major" via LootRoll.rollJackpot,
--   * a userId outside `eligible` never gets a draw.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BossPools = require(ReplicatedStorage.Shared.Config.BossPools)
local LootRoll = require(script.Parent.LootRoll)

local BossJackpot = {}

-- The receipt key the award is claimed under (ActivityAwardService).
function BossJackpot.receiptKey(encounterGuid: string): string
	return "activity:" .. encounterGuid
end

-- userId (string) -> won template id, for the winners only.
function BossJackpot.bonus(poolId: string, eligible: { number }, rng: Random): { [string]: string }
	local pool = BossPools.ById[poolId]
	assert(pool, `Unknown boss pool {poolId}`)
	local out: { [string]: string } = {}
	local drawn: { [number]: boolean } = {}
	for _, userId in eligible do
		if not drawn[userId] then
			drawn[userId] = true
			local won = LootRoll.rollJackpot(rng, pool.tier)
			if won then
				out[tostring(userId)] = won
			end
		end
	end
	return out
end

-- How many draws a list of eligible participants gets (tests, audits).
function BossJackpot.drawCount(eligible: { number }): number
	local seen: { [number]: boolean } = {}
	local count = 0
	for _, userId in eligible do
		if not seen[userId] then
			seen[userId] = true
			count += 1
		end
	end
	return count
end

return BossJackpot
