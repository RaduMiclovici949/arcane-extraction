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
-- `itemPool` (a boss's own non-jackpot drops) is OPEN for Chapter E.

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
for _, pool in list do
	assert(not byId[pool.id], `Duplicate boss pool {pool.id}`)
	byId[pool.id] = table.freeze(pool)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
