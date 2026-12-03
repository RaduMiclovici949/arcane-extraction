--!strict
-- Quests (UPDATE_0.2 §7.3) [DEFAULT] numbers. QuestService runs them.
-- Max `MaxActive` at once. A finished quest comes back to the pool after
-- `CooldownHours`. Givers stand at parts tagged "QuestGiver" (attribute
-- Giver); the Tavern quest board offers every quest.
--
-- Task kinds:
--   ExtractItem   : extract with `item` (a quest item that only appears in
--                   containers of type `lootIn` while the quest is active)
--   ExtractFrom   : extract with `count` items found in `container`
--   Survive       : open a `building`, then stay alive in the run `seconds`
--   ExtractCondition: extract with a valuable in `condition`
--   TurnIn        : hand in `count` x `item` from your stash (at the giver)
--   Kill          : kill `count` enemies of Config/Guards type `enemy`
--   FindInRun     : find `count` items of drop pool `pool` in one run
--   GhostTour     : visit `count` landmarks and extract without turning Red
--   Fish          : catch `count` fish in a map river
--   Arrest        : arrest `count` Red players (police)
--   Alarm         : answer `count` alarms (police)

export type QuestTask = {
	kind: string,
	count: number?,
	item: string?,
	lootIn: string?,
	container: string?,
	building: string?,
	seconds: number?,
	condition: string?,
	enemy: string?,
	pool: string?,
}

export type QuestDef = {
	id: string,
	giver: string,
	displayName: string,
	description: string,
	task: QuestTask,
	reward: { gold: number?, xp: number, items: { string }? },
	police: boolean?, -- shown as a police quest
	retiredBy: string?, -- Config/Features flag: while on, not offered (history and active entries kept)
	remediation: boolean?, -- 0.46 GC.B.20: offered only while Watch qualification is suspended; completing it restores it
}

local list: { QuestDef } = {
	{
		id = "MayorsLedger",
		giver = "Pip",
		displayName = "The Mayor's Ledger",
		description = "Steal the Ledger from the Mayor's desk and extract with it.",
		task = { kind = "ExtractItem", item = "Quest_MayorsLedger", lootIn = "MayorsDesk" },
		reward = { gold = 150, xp = 75 },
	},
	{
		id = "ChiefsStrongbox",
		giver = "Pip",
		displayName = "Chief's Strongbox",
		description = "Open the Bandit Chief's Strongbox and extract with 2 items from it.",
		task = { kind = "ExtractFrom", container = "ChiefStrongbox", count = 2 },
		reward = { gold = 300, xp = 150 },
	},
	{
		id = "RingTheBell",
		giver = "Pip",
		displayName = "Ring the Bell",
		description = "Break into the Chapel and survive 60 seconds.",
		task = { kind = "Survive", building = "Chapel", seconds = 60 },
		reward = { gold = 100, xp = 75 },
	},
	{
		id = "PristineTaste",
		giver = "Pip",
		displayName = "Pristine Taste",
		description = "Extract with any Pristine valuable.",
		task = { kind = "ExtractCondition", condition = "Pristine" },
		reward = { gold = 200, xp = 100 },
	},
	{
		id = "MandrakeHarvest",
		giver = "Marta",
		displayName = "Mandrake Harvest",
		description = "Bring Old Marta 3 Dried Mandrakes from your stash.",
		task = { kind = "TurnIn", item = "Val_DriedMandrake", count = 3 },
		reward = { xp = 100, items = { "Draught_Mana", "Draught_Mana" } },
	},
	{
		id = "ToadTrouble",
		giver = "Marta",
		displayName = "Toad Trouble",
		description = "Kill the 5 toads the Swamp Witch summons.",
		task = { kind = "Kill", enemy = "Toad", count = 5 },
		reward = { xp = 100, items = { "Val_HexBag" } },
	},
	{
		id = "LostLetters",
		giver = "Mayor",
		displayName = "Lost Letters",
		description = "Find 3 Lore Pages in one run.",
		task = { kind = "FindInRun", pool = "Lore", count = 3 },
		reward = { gold = 120, xp = 75 },
	},
	{
		id = "VillageWatch",
		giver = "Mayor",
		displayName = "Village Watch",
		description = "Visit 3 landmarks as a Ghost and extract without turning Red.",
		task = { kind = "GhostTour", count = 3 },
		reward = { gold = 80, xp = 50 },
	},
	{
		id = "FishingForDinner",
		giver = "Mayor",
		displayName = "Fishing for Dinner",
		description = "Catch 5 fish in the river.",
		task = { kind = "Fish", count = 5 },
		reward = { gold = 100, xp = 60 },
		retiredBy = "RetireFishing", -- 0.3: fishing removed
	},
	{
		id = "BookEm",
		giver = "Brann",
		displayName = "Book 'em",
		description = "As police, arrest 2 Red players.",
		task = { kind = "Arrest", count = 2 },
		reward = { gold = 250, xp = 150 },
		police = true,
	},
	{
		id = "HotPursuit",
		giver = "Brann",
		displayName = "Hot Pursuit",
		description = "As police, answer 3 alarms.",
		task = { kind = "Alarm", count = 3 },
		reward = { gold = 150, xp = 100 },
		police = true,
	},
	{
		-- 0.46 WP16 GC.B.20 [DEFAULT]: the remediation duty after corruption (no paid clean slate)
		id = "WatchRemediation",
		giver = "Brann",
		displayName = "Remediation Duty",
		description = "Walk 3 landmarks as a Ghost and extract without turning Red to restore your Watch qualification.",
		task = { kind = "GhostTour", count = 3 },
		reward = { xp = 25 },
		remediation = true,
	},
	{
		id = "RatPatrol",
		giver = "Brann",
		displayName = "Rat Patrol",
		description = "Clear 8 Giant Rats in the sewers.",
		task = { kind = "Kill", enemy = "GiantRat", count = 8 },
		reward = { gold = 100, xp = 75 },
	},
}

local byId: { [string]: QuestDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate quest {def.id}`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	MaxActive = 3,
	CooldownHours = 20,
	GiverRange = 16, -- studs: accept / turn in near the giver (anywhere in the Tavern)
	Givers = table.freeze({
		Pip = { displayName = "Pip the Fence", color = Color3.fromRGB(120, 90, 60) },
		Marta = { displayName = "Old Marta", color = Color3.fromRGB(80, 110, 70) },
		Brann = { displayName = "Captain Brann", color = Color3.fromRGB(50, 70, 150) },
		Mayor = { displayName = "Mayor Aldous", color = Color3.fromRGB(150, 110, 170) },
	} :: { [string]: { displayName: string, color: Color3 } }),
})
