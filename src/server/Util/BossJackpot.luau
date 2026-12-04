--!strict
-- The boss jackpot draw (0.47 C03 source interface for Chapter E) and the
-- per-boss signature roll (0.47 E02). Pure.
-- A boss calls `bonus(poolId, eligible, rng)` once when it is beaten and
-- passes the result to ActivityAwardService:Close(guid, attempt, id, kind,
-- eligible, item, gold, bonus): the same path EncounterService's major
-- encounters use (0.46 FD46-02). Rules (Config/BossPools header):
--   * one draw per eligible userId (duplicates in the list are drawn once),
--   * rates and items from Config/Jackpots "major" via LootRoll.rollJackpot,
--   * a userId outside `eligible` never gets a draw.
-- 0.47 E closure (FA-0.47-05): with `special` (the SpecialLoot047 flag), an
-- outcome of the boss's special item's rarity may become that item (Perfect
-- Echo; the Wyrm's Skull for GDE.Boss.07 challengers): Util/SpecialLoot047
-- .jackpotOutcome. Same draw, same rates: the aggregate never rises.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local BossPools = require(ReplicatedStorage.Shared.Config.BossPools)
local LootRoll = require(script.Parent.LootRoll)
local SpecialLoot = require(script.Parent.SpecialLoot047)

local BossJackpot = {}

-- The receipt key the award is claimed under (ActivityAwardService).
function BossJackpot.receiptKey(encounterGuid: string): string
	return "activity:" .. encounterGuid
end

export type Special = { boss: string, challengers: { [number]: boolean } }

-- userId (string) -> won template id, for the winners only.
function BossJackpot.bonus(poolId: string, eligible: { number }, rng: Random, special: Special?): { [string]: string }
	local pool = BossPools.ById[poolId]
	assert(pool, `Unknown boss pool {poolId}`)
	local out: { [string]: string } = {}
	local drawn: { [number]: boolean } = {}
	for _, userId in eligible do
		if not drawn[userId] then
			drawn[userId] = true
			local won = LootRoll.rollJackpot(rng, pool.tier)
			if special then
				won = SpecialLoot.jackpotOutcome(special.boss, won, special.challengers[userId] == true, rng)
			end
			if won then
				out[tostring(userId)] = won
			end
		end
	end
	return out
end

-- 0.47 E02: the region's jackpot pool id (nil for an unknown region).
function BossJackpot.poolForRegion(regionId: string?): string?
	local pool = regionId and BossPools.ByRegion[regionId]
	return pool and pool.id
end

-- 0.47 E02: the weights one player rolls in a boss's signature pool: an entry
-- that needs the challenge is empty for a player who did not pass it, an
-- excluded entry (Mythical collectible) is always empty. Returns the live
-- entries and the denominator (the remainder is "nothing").
function BossJackpot.signatureWeights(bossId: string, challenged: boolean): ({ BossPools.SignatureEntry }, number)
	local pool = BossPools.Signature.ByBoss[bossId]
	if not pool then
		return {}, 1
	end
	local live: { BossPools.SignatureEntry } = {}
	for _, entry in pool.entries do
		if not entry.excluded and (challenged or not entry.requiresChallenge) then
			table.insert(live, entry)
		end
	end
	return live, pool.denominator
end

-- 0.47 E02: one personal signature roll per eligible userId (duplicates once),
-- userId (string) -> template id for the winners. `challengers[userId]` =
-- passed the boss challenge (its challenge-only entry becomes live). Rolled
-- once at close and passed to ActivityAwardService:Close as `signature`: the
-- same receipt ("activity:<guid>") as the jackpot draw, never a second claim.
function BossJackpot.signature(
	bossId: string,
	eligible: { number },
	challengers: { [number]: boolean },
	rng: Random
): { [string]: string }
	local out: { [string]: string } = {}
	if not BossPools.Signature.ByBoss[bossId] then
		return out
	end
	local drawn: { [number]: boolean } = {}
	for _, userId in eligible do
		if not drawn[userId] then
			drawn[userId] = true
			local entries, denominator = BossJackpot.signatureWeights(bossId, challengers[userId] == true)
			local pick = rng:NextNumber() * denominator
			for _, entry in entries do
				if pick < entry.weight then
					out[tostring(userId)] = entry.item
					break
				end
				pick -= entry.weight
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
