--!strict
-- Contract board (Update 0.3 WP7, F05). Candidate numbers.
-- Daily: 3 offers per day; Weekly: 5 per week; at most 5 active contracts
-- across every category (daily, weekly, grand, permanent). One free reroll
-- per category per cycle (changes only unaccepted offers); later rerolls
-- cost RerollGoldPerTier x tier (candidate). Accepted contracts survive the
-- cycle change until their own expiry; no streaks, no penalties.
-- Templates use the run-settlement facts RaidService already records.

export type Template = {
	id: string,
	category: "Daily" | "Weekly",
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

local byId: { [string]: Template } = {}
for _, t in list do
	assert(not byId[t.id], `Duplicate contract template {t.id}`)
	byId[t.id] = table.freeze(t)
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	Offers = table.freeze({ Daily = 3, Weekly = 5 }),
	CycleSeconds = table.freeze({ Daily = 24 * 3600, Weekly = 7 * 24 * 3600 }),
	MaxActive = 5,
	FreeRerolls = 1,
	RerollGoldPerTier = 50,
})
