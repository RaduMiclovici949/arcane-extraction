--!strict
-- Contract board (Update 0.3 WP7, F05). Candidate numbers.
-- Daily: 3 offers per day; Weekly: 5 per week; at most 5 active contracts
-- across every category (daily, weekly, grand, permanent). Rerolls apply to
-- the Daily and Weekly boards only (F05): one free per cycle (changes only
-- unaccepted offers); later rerolls cost RerollGoldPerTier x tier
-- (candidate). Grand and Career contracts are never rerolled. Accepted
-- contracts survive the cycle change until their own expiry; no streaks,
-- no penalties.
-- Templates use the run-settlement facts RaidService already records.

export type Template = {
	id: string,
	category: "Daily" | "Weekly" | "Grand" | "Career",
	title: string?,
	mapId: string?,
	unlock: string?,
	minAscension: number?, -- 0.46 FB.32: offered from this Ascension rank
	kind: "ExtractItems" | "ExtractRuns" | "Kills",
	count: number,
	tier: number,
	reward: { gold: number, xp: number },
}

local list: { Template } = {
	{
		id = "D.ExtractItems.3",
		category = "Daily",
		kind = "ExtractItems",
		count = 3,
		tier = 1,
		reward = { gold = 60, xp = 40 },
	},
	{
		id = "D.ExtractRuns.1",
		category = "Daily",
		kind = "ExtractRuns",
		count = 1,
		tier = 1,
		reward = { gold = 50, xp = 30 },
	},
	{ id = "D.Kills.5", category = "Daily", kind = "Kills", count = 5, tier = 1, reward = { gold = 60, xp = 40 } },
	{
		id = "D.ExtractItems.6",
		category = "Daily",
		kind = "ExtractItems",
		count = 6,
		tier = 1,
		reward = { gold = 100, xp = 60 },
	},
	{
		id = "W.ExtractRuns.5",
		category = "Weekly",
		kind = "ExtractRuns",
		count = 5,
		tier = 1,
		reward = { gold = 300, xp = 200 },
	},
	{
		id = "W.ExtractItems.20",
		category = "Weekly",
		kind = "ExtractItems",
		count = 20,
		tier = 1,
		reward = { gold = 350, xp = 220 },
	},
	{ id = "W.Kills.30", category = "Weekly", kind = "Kills", count = 30, tier = 1, reward = { gold = 350, xp = 220 } },
	{
		id = "W.ExtractRuns.10",
		category = "Weekly",
		kind = "ExtractRuns",
		count = 10,
		tier = 1,
		reward = { gold = 500, xp = 320 },
	},
	{
		id = "W.ExtractItems.40",
		category = "Weekly",
		kind = "ExtractItems",
		count = 40,
		tier = 1,
		reward = { gold = 600, xp = 400 },
	},
	{ id = "W.Kills.60", category = "Weekly", kind = "Kills", count = 60, tier = 1, reward = { gold = 600, xp = 400 } },
}

-- Provisional 30-day Grand cycle, 10–20 extractions, and permanent regional
-- Career milestones. Career pays a unique title once per character.
for tier, region in require(script.Parent.Regions).List do
	local mapId = region.mapId
	if not mapId then
		continue
	end
	table.insert(list, {
		id = "G." .. region.id,
		title = region.displayName .. " Grand expedition",
		category = "Grand",
		kind = "ExtractRuns",
		count = math.min(20, 7 + 3 * tier),
		tier = tier,
		mapId = mapId,
		reward = { gold = 450 * tier, xp = 650 * tier },
	})
	table.insert(list, {
		id = "C." .. region.id,
		title = region.displayName .. " expedition career",
		category = "Career",
		kind = "ExtractRuns",
		count = 25 * tier,
		tier = tier,
		mapId = mapId,
		reward = { gold = 0, xp = 0 },
		unlock = "Cosmetic_TitleCareer" .. region.id,
	})
end

-- 0.46 FB.32: one unique trial per Ascension rank (Career board, permanent,
-- once per character; pays the rank's "Trial" title). Region and goal grow
-- with the rank. [DEFAULT] (0.46 autonomous design)
local TRIAL_KINDS = { "ExtractRuns", "Kills", "ExtractItems" }
local TRIAL_NUMERALS = { "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X" }
local regionsByTier = {}
for _, region in require(script.Parent.Regions).List do
	regionsByTier[region.tier] = region
end
for rank = 1, 10 do
	local tier = if rank <= 2 then 2 elseif rank <= 5 then 3 else 4
	local region = regionsByTier[tier]
	local kind = TRIAL_KINDS[(rank - 1) % 3 + 1]
	local count = if kind == "ExtractRuns" then 4 + rank elseif kind == "Kills" then 20 + 5 * rank else 12 + 3 * rank
	table.insert(list, {
		id = "A.Trial" .. rank,
		title = `Ascension trial {TRIAL_NUMERALS[rank]}: {region.displayName}`,
		category = "Career",
		kind = kind :: any,
		count = count,
		tier = tier,
		mapId = region.mapId,
		minAscension = rank,
		reward = { gold = 0, xp = 0 },
		unlock = "Cosmetic_TitleTrial" .. rank,
	})
end

local byId: { [string]: Template } = {}
for _, t in list do
	assert(not byId[t.id], `Duplicate contract template {t.id}`)
	byId[t.id] = table.freeze(t)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	Offers = table.freeze({ Daily = 3, Weekly = 5, Grand = 1 }),
	CycleSeconds = table.freeze({ Daily = 24 * 3600, Weekly = 7 * 24 * 3600, Grand = 30 * 24 * 3600 }),
	MaxActive = 5,
	FreeRerolls = 1,
	RerollGoldPerTier = 50,
})
