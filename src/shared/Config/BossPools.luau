--!strict
-- Boss jackpot pools (0.47 C03): SOURCE INTERFACES ONLY. Chapter E owns
-- bosses; this file publishes the stable pool ids and the one draw rule its
-- bosses call (server Util/BossJackpot), so every boss reuses the existing
-- FD46-02 path instead of inventing a second one:
--   * rates: Config/Jackpots "major" (1.8 % Mythical / 0.2 % Divine). A pool
--     never carries its own rates or per-item weights (candidate 1:100000
--     item weights do not override the source risk defaults; calibration
--     of the aggregate is 0.65);
--   * items: the eight Jackpot collectibles of the pool's tier (Config/Items
--     theme "Jackpot", picked by LootRoll.rollJackpot);
--   * one independent draw per ELIGIBLE participant (EncounterRules), rolled
--     once when the boss is beaten and stored with the result;
--   * delivery and once-only: ActivityAwardService:Close(..., bonus) under the
--     existing receipt key "activity:<encounter guid>" (Util/BossJackpot
--     .receiptKey), family = the activity kind. No new receipt family.
--
-- `itemPool` (a boss's own non-jackpot drops): closed by Chapter E (0.47 E02)
-- with one SIGNATURE pool per boss instead of one per region (`Signature`
-- below, data in Config/BossSignaturePools): a region pool serves four
-- bosses, so `itemPool` stays nil and `Signature.ByBoss[bossId]` names the
-- boss's own pool. The signature roll is one personal roll per eligible
-- contributor, rolled at close and delivered in the SAME
-- "activity:<encounter guid>" claim as the jackpot draw (server
-- Util/BossJackpot.signature, ActivityAwardService:Close `signature`), behind
-- the Bosses047 flag. It never rolls Mythical / Divine (those stay this
-- file's jackpot draw).

export type Pool = {
	id: string,
	region: string, -- Config/Regions id
	tier: number, -- Jackpot collectible tier
	source: "major", -- Config/Jackpots source: bosses are always major
	owner: string, -- chapter that wires the bosses
	itemPool: string?, -- OPEN (E): the boss's own drop pool id
}

local list: { Pool } = {
	{ id = "BossPool.H", region = "H", tier = 1, source = "major", owner = "E" },
	{ id = "BossPool.S", region = "S", tier = 2, source = "major", owner = "E" },
	{ id = "BossPool.M", region = "M", tier = 3, source = "major", owner = "E" },
	{ id = "BossPool.A", region = "A", tier = 4, source = "major", owner = "E" },
}

local byId: { [string]: Pool } = {}
local byRegion: { [string]: Pool } = {}
for _, pool in list do
	assert(not byId[pool.id], `Duplicate boss pool {pool.id}`)
	byId[pool.id] = table.freeze(pool)
	byRegion[pool.region] = pool
end

-- 0.47 E02 signature pools (one per permanent boss)
export type SignatureEntry = {
	item: string, -- Config/Items id
	weight: number, -- out of the pool's denominator
	requiresChallenge: boolean?, -- empty weight unless the player passed the challenge
	excluded: string?, -- never rolled (empty weight): "jackpot" = a Mythical collectible
}
export type SignaturePool = {
	id: string,
	boss: string,
	denominator: number,
	entries: { SignatureEntry },
}
local readPools: (any) -> any = require
local signatures: { SignaturePool } = readPools(script.Parent.BossSignaturePools)
local signatureById: { [string]: SignaturePool } = {}
local signatureByBoss: { [string]: SignaturePool } = {}
for _, pool in signatures do
	assert(not signatureById[pool.id] and not signatureByBoss[pool.boss], `Duplicate signature pool {pool.id}`)
	local total = 0
	for _, entry in pool.entries do
		assert(entry.weight >= 0, `Signature pool {pool.id}: negative weight`)
		total += entry.weight
		table.freeze(entry)
	end
	assert(total <= pool.denominator, `Signature pool {pool.id}: weights exceed the denominator`)
	table.freeze(pool.entries)
	signatureById[pool.id] = table.freeze(pool)
	signatureByBoss[pool.boss] = pool
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	ByRegion = table.freeze(byRegion),
	Signature = table.freeze({
		List = table.freeze(signatures),
		ById = table.freeze(signatureById),
		ByBoss = table.freeze(signatureByBoss),
	}),
})
