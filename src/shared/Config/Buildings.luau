--!strict
-- Buildings placed at your house in the Neighborhood (DESIGN §8, UPDATE_0.2
-- WP5). Not to be confused with Config/MapBuildings (lootable buildings in maps).
-- One of each type per house. Demolishing refunds DemolishRefund of what you
-- paid for it (all levels).
--
--   kind = "Production": passive gold every hour, also while offline, capped
--          at OfflineCapHours of production (Treasury: TreasuryCapHours)
--   kind = "Research"  : lets you run research (Config/Research)
--   kind = "Garden"    : grows `item` every `hours`, holds up to `holds`
--   kind = "Storage"   : +stashSlots stash slots
--   kind = "Station"   : unlocks a station at home (crafting, enchanting,
--          broom shed, teleport circle, observatory, practice yard, pond)
-- Levels: levels[1].cost is the build price, levels[n].cost the upgrade to n.

export type Grow = { item: string, hours: number, holds: number }
export type Level = {
	cost: number,
	goldPerHour: number?, -- Production
	grows: { Grow }?, -- Garden
	stashSlots: number?, -- Storage
}
export type BuildingDef = {
	id: string,
	displayName: string,
	kind: "Production" | "Research" | "Garden" | "Storage" | "Station",
	minHouseTier: number,
	levels: { Level },
	description: string,
	disabled: boolean?, -- reserved for a later update (can't be built yet)
	retiredBy: string?, -- Config/Features flag: while on, can't be built (existing ones stay)
	minHouseTierPerLevel: { number }?, -- house tier needed for each level
}

local list: { BuildingDef } = {
	-- [DEFAULT] all numbers (UPDATE_0.2 §5 table, CONTENT_T1 §3)
	{
		id = "AlchemyLab",
		displayName = "Alchemy Lab",
		kind = "Production",
		minHouseTier = 1,
		-- 0.46 FB.25: replaced by the Potion Distillery business (Config/Businesses);
		-- the v26 migration moved every owned lab there for free.
		description = "Became the Potion Distillery business (Community Hall business desk).",
		disabled = true,
		levels = {
			{ cost = 1500, goldPerHour = 60 },
			{ cost = 4000, goldPerHour = 130 },
			{ cost = 10000, goldPerHour = 250 },
		},
		minHouseTierPerLevel = { 1, 1, 2 }, -- L3 needs a Townhouse
	},
	{
		id = "ArcaneLibrary",
		displayName = "Arcane Library",
		kind = "Research",
		minHouseTier = 1,
		description = "Research new spells and spell slots.",
		levels = { { cost = 3000 } },
	},
	{
		id = "HerbGarden",
		displayName = "Healing Herb Bed", -- 0.46: renamed; "Herb Garden" is now the gold business
		kind = "Garden",
		minHouseTier = 1,
		description = "Grows Minor Heal scrolls (L2: Greater Heal too).",
		levels = {
			{ cost = 800, grows = { { item = "Scroll_MinorHeal", hours = 2, holds = 4 } } },
			{
				cost = 2500,
				grows = {
					{ item = "Scroll_MinorHeal", hours = 2, holds = 4 },
					{ item = "Scroll_GreaterHeal", hours = 4, holds = 2 },
				},
			},
		},
	},
	{
		id = "StorageCellar",
		displayName = "Storage Cellar",
		kind = "Storage",
		minHouseTier = 1,
		description = "More stash slots.",
		levels = {
			{ cost = 1000, stashSlots = 10 },
			{ cost = 3000, stashSlots = 20 },
			{ cost = 8000, stashSlots = 35 },
		},
	},
	{
		id = "PracticeYard",
		displayName = "Practice Yard",
		kind = "Station",
		minHouseTier = 1,
		description = "Training dummies with a damage readout; cast any spell you own, free.",
		levels = { { cost = 500 } },
	},
	{
		id = "WandWorkshop",
		displayName = "Wand Workshop",
		kind = "Station",
		minHouseTier = 1,
		description = "Salvage (+25% materials) and craft gear. L2: tier-3 recipes.",
		levels = { { cost = 2500 }, { cost = 7000 } },
	},
	{
		id = "FishingPond",
		displayName = "Fishing Pond",
		kind = "Station",
		minHouseTier = 1,
		description = "Fish at home, safely.",
		retiredBy = "RetireFishing", -- 0.3: fishing removed
		levels = { { cost = 600 } },
	},
	{
		id = "CauldronHut",
		displayName = "Cauldron Hut",
		kind = "Station",
		-- founder FA-0.47-12 overrides the 0.46 baseline (2): it opens at the
		-- Cottage, so the tier-1 Cauldron recipes need no Townhouse (FA-0.47-11)
		minHouseTier = 1,
		description = "Brew scrolls and draughts.",
		levels = { { cost = 3500 } },
	},
	{
		id = "EnchantingTable",
		displayName = "Enchanting Table",
		kind = "Station",
		minHouseTier = 2,
		description = "Reroll an armor's or trinket's trait.",
		levels = { { cost = 5000 } },
	},
	{
		id = "BroomShed",
		displayName = "Broom Shed",
		kind = "Station",
		minHouseTier = 2,
		description = "Equip broom skins and trails.",
		levels = { { cost = 2000 } },
	},
	{
		id = "TeleportCircle",
		displayName = "Teleport Circle",
		kind = "Station",
		minHouseTier = 3,
		description = "Join a map straight from your house.",
		levels = { { cost = 12000 } },
	},
	{
		id = "Observatory",
		displayName = "Observatory",
		kind = "Station",
		minHouseTier = 3,
		description = "Daily prophecy: which building has +1 loot roll today.",
		levels = { { cost = 15000 } },
	},
	{
		id = "Treasury",
		displayName = "Treasury",
		kind = "Station",
		minHouseTier = 4,
		description = "Alchemy Lab holds 16h of gold instead of 8h.",
		levels = { { cost = 30000 } },
	},
	{
		id = "FamiliarDen",
		displayName = "Familiar Den",
		kind = "Station",
		minHouseTier = 1,
		description = "Coming with the familiars update.",
		levels = { { cost = 1200 } },
		disabled = true,
	},
}

local byId: { [string]: BuildingDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate building id {def.id}`)
	assert(#def.levels >= 1, `{def.id} needs at least one level`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
	OfflineCapHours = 8, -- DESIGN §8: production stops piling up after this
	TreasuryCapHours = 16,
	DemolishRefund = 0.5,
})
