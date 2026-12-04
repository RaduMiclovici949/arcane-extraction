--!strict
-- 0.47 E03: the personal reward of a successful district event or chain.
-- Pure. One roll per eligible contributor through the EXISTING district pool
-- path: Util/LootRoll with the event's reward_pool (Config/LootTables
-- DistrictPools: the district's themes + its bound candidate items) on
-- World.DistrictEvents.RewardContainer at the region's tier. Up to
-- RewardAttempts rolls until one gives an item; a bound pool item wins over
-- a themed valuable. nil = nothing this time (the claim still settles).

local Shared = game:GetService("ReplicatedStorage").Shared
local World = require(Shared.Config.World)
local LootTables = require(Shared.Config.LootTables)
local LootRoll = require(script.Parent.LootRoll)

local EventReward = {}

function EventReward.roll(pool: string, rng: Random, tier: number): string?
	local districtPool = LootTables.DistrictPools[pool]
	if not districtPool then
		return nil
	end
	local bound: { [string]: boolean } = {}
	for _, entry in districtPool.items do
		bound[entry.id] = true
	end
	local tuning = World.DistrictEvents
	for _ = 1, tuning.RewardAttempts do
		local ids = LootRoll.roll(tuning.RewardContainer, rng, 0, 0, nil, tier, pool)
		for _, id in ids do
			if bound[id] then
				return id
			end
		end
		-- else the first thing the roll gave (its themed valuable when there is one)
		if ids[1] then
			return ids[1]
		end
	end
	return nil
end

-- userId (string) -> item, for ActivityAwardService:Close's per-player bonus.
function EventReward.forAll(pool: string, userIds: { number }, rng: Random, tier: number): { [string]: string }
	local out: { [string]: string } = {}
	for _, userId in userIds do
		local id = EventReward.roll(pool, rng, tier)
		if id then
			out[tostring(userId)] = id
		end
	end
	return out
end

return table.freeze(EventReward)
