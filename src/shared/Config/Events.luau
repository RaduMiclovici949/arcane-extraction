--!strict
-- The 14 world events (Update 0.3 WP4, GAMEPLAY_CONTRACTS D). Ids are stable
-- (0.4 content keys on them: EV01-EV14 order below). Only events with
-- `runtime` set have server behavior; the rest are scheduled only when
-- `enabled` (none are yet). Approved first slice: one legal minor (Fairy
-- Migration, runtime "Gather"); the contested major and the boss (Hollow
-- King, EV14 with regional variants such as EB.EV14.M, F06) are defined but
-- disabled until WP5 crime rules and the encounter runtime exist.
--
-- Fields: size, weight (within its size), minutes {min,max}, legal
-- (a Ghost may take part without turning Red), reward (gold per claim,
-- candidate), and runtime parameters.

export type EventDef = {
	id: string,
	code: string, -- EV01..EV14
	displayName: string,
	size: "Minor" | "Major",
	weight: number,
	minutes: { min: number, max: number },
	legal: boolean,
	enabled: boolean,
	runtime: string?, -- server behavior ("Gather"); nil = not built yet
	reward: { gold: number }?,
	gather: { count: number, radius: number }?,
	hunt: { enemy: string, count: number, radius: number }?, -- runtime "Hunt": kills are the actions
	variants: { string }?,
}

local list: { EventDef } = {
	-- Minor (equal weights)
	{
		id = "ArcaneStorm",
		code = "EV01",
		displayName = "Arcane Storm",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = true,
		enabled = false,
	},
	{
		id = "MerchantCaravan",
		code = "EV02",
		displayName = "Merchant Caravan",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = true,
		enabled = false,
	},
	{
		id = "Starfall",
		code = "EV03",
		displayName = "Starfall",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = false,
		enabled = false,
	},
	{
		id = "WanderingWitch",
		code = "EV04",
		displayName = "Wandering Witch",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = true,
		enabled = false,
	},
	{
		id = "LostExpedition",
		code = "EV05",
		displayName = "Lost Expedition",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = true,
		enabled = false,
	},
	{
		id = "FairyMigration",
		code = "EV06",
		displayName = "Fairy Migration",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = true,
		enabled = true,
		runtime = "Gather",
		reward = { gold = 40 },
		gather = { count = 8, radius = 120 },
	},
	{
		id = "SmugglerArrival",
		code = "EV07",
		displayName = "Smuggler Arrival",
		size = "Minor",
		weight = 1,
		minutes = { min = 4, max = 6 },
		legal = false,
		enabled = false,
	},
	-- Major (Hollow King weight 1 vs 3 for the others)
	{
		id = "CrimsonMoon",
		code = "EV08",
		displayName = "Crimson Moon",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = false,
	},
	{
		id = "TreasuryTransfer",
		code = "EV09",
		displayName = "Treasury Transfer",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = false,
		enabled = false,
	},
	{
		id = "GoblinInvasion",
		code = "EV10",
		displayName = "Goblin Invasion",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = true,
		runtime = "Hunt", -- 0.3 completion: the approved first contested-major prototype (legal hunt)
		reward = { gold = 80 },
		hunt = { enemy = "Bandit", count = 6, radius = 140 }, -- stand-in raiders until 0.4/0.5 goblins
	},
	{
		id = "RelicAwakening",
		code = "EV11",
		displayName = "Relic Awakening",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = false,
	},
	{
		id = "ArcaneRift",
		code = "EV12",
		displayName = "Arcane Rift",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = false,
	},
	{
		id = "RoyalVisit",
		code = "EV13",
		displayName = "Royal Visit",
		size = "Major",
		weight = 3,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = false,
	},
	{
		id = "HollowKing",
		code = "EV14",
		displayName = "The Hollow King",
		size = "Major",
		weight = 1,
		minutes = { min = 8, max = 12 },
		legal = true,
		enabled = true,
		runtime = "Boss", -- EncounterService; fails closed until the arena anchor is bound
		variants = { "EB.EV14.H", "EB.EV14.S", "EB.EV14.M", "EB.EV14.A" }, -- F06: one event, regional variants
	},
}

local byId: { [string]: EventDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate event {def.id}`)
	assert(def.minutes.min <= def.minutes.max, `Event {def.id}: bad duration`)
	assert(not def.enabled or def.runtime ~= nil, `Event {def.id}: enabled without a runtime`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	Version = 1,
	-- Escort carts (EV2 / EV9 / EV13; founder F05, Util/EscortControl).
	-- [DEFAULT] values: control range = the old 12-stud follow range.
	Escort = table.freeze({
		ControlRange = 12, -- studs: the driver must be this close for the cart to move
		AreaRadius = 60, -- studs from the cart: leaving releases control at once
		InactiveSeconds = 12, -- away from the cart (inside the area) this long releases control
	}),
	List = table.freeze(list),
	ById = table.freeze(byId),
})
