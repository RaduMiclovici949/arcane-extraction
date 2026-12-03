--!strict
-- Passive businesses (0.46 WP11: M8.28, FB.24, FB.25). They replace the
-- Alchemy Lab as the home's gold income. Each unlocks at a wizard level,
-- has three tiers (tier n costs `cost` x TierCost[n], earns `goldPerHour` x
-- TierRate[n]) and earns while you're away up to the production cap
-- (Config/Buildings OfflineCapHours, Treasury TreasuryCapHours).
-- All businesses together earn at most IncomeCap[neighborhood tier] gold
-- per hour (shown before every purchase: Util/BusinessRules.preview).
-- FB.25: a save that owned an Alchemy Lab gets the Potion Distillery at the
-- same tier for free (v26 migration, Util/SaveMigrations).
-- Approved: unlock levels 5/10/20/35/50/60, tiers 2x/4x cost and 1.5x/2x
-- rate, caps 30/75/150/300 g/h (FB.24). [DEFAULT] (0.46 autonomous design):
-- base costs and base rates.

export type Business = {
	id: string,
	displayName: string,
	description: string,
	level: number, -- wizard level that unlocks it
	cost: number, -- tier 1 price
	goldPerHour: number, -- tier 1 rate
}

local list: { Business } = {
	{
		id = "HerbGarden",
		displayName = "Herb Garden",
		description = "Sells fresh herbs to the apothecaries.",
		level = 5,
		cost = 1000,
		goldPerHour = 8,
	},
	{
		id = "MoonlightBakery",
		displayName = "Moonlight Bakery",
		description = "Night bread for the Watch and travellers.",
		level = 10,
		cost = 2500,
		goldPerHour = 14,
	},
	{
		id = "PotionDistillery",
		displayName = "Potion Distillery",
		description = "Brews tonics for the Tavern (the old Alchemy Lab).",
		level = 20,
		cost = 6000,
		goldPerHour = 24,
	},
	{
		id = "EnchantedLoom",
		displayName = "Enchanted Loom",
		description = "Weaves warded cloth for robe makers.",
		level = 35,
		cost = 15000,
		goldPerHour = 40,
	},
	{
		id = "CrystalRefinery",
		displayName = "Crystal Refinery",
		description = "Cuts raw crystal for wandwrights.",
		level = 50,
		cost = 30000,
		goldPerHour = 60,
	},
	{
		id = "ScrollPress",
		displayName = "Scroll Press",
		description = "Prints spell scrolls for the guilds.",
		level = 60,
		cost = 50000,
		goldPerHour = 80,
	},
}

local byId: { [string]: Business } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate business {def.id}`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	TierCost = table.freeze({ 1, 2, 4 }),
	TierRate = table.freeze({ 1, 1.5, 2 }),
	MaxTier = 3,
	IncomeCap = table.freeze({ 30, 75, 150, 300 }), -- gold/hour, by neighborhood tier 1-4
	LegacyBuilding = "AlchemyLab", -- FB.25: migrates to LegacyBusiness
	LegacyBusiness = "PotionDistillery",
})
