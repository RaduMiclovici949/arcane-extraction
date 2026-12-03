--!strict
-- Containers (UPDATE_0.2 §3.1, §3.4) [DEFAULT] numbers. A container is a
-- BasePart tagged "Container" with attribute ContainerType = a key here.
--
-- Each roll (Util/LootRoll):
--   1. nothing with chance `empty`
--   2. pick a rarity: `rarity` weights (default Config/Rarity.Weights);
--      Lucky Clover raises Epic/Legendary
--   3. pick an item tier from `tiers` (weights), among tiers that have an
--      item of that rarity in the container's themes
--   4. pick a valuable of that rarity + tier whose theme is in `themes`
--      ("Jackpot" valuables count for every container)
-- Then each `extras` entry (and Common extras for all containers) adds an
-- item with its own chance: a specific `id`, or a random item from a
-- `pool` (items with that dropPool, up to `maxTier`).
-- Item instances are only created at pickup, so nothing here can be duped.
--
-- 0.47 FA-0.47-01 (dual spell acquisition) [DEFAULT] (0.47 autonomous design):
-- every Research spell's tome is also loot (pool "ResearchTome"). Scholarly
-- sources (lecterns, studies, bookshelves, witch shelves, crypts) drop tomes
-- of exactly the region's tier; secure high-risk sources (safes, vaults,
-- strongboxes, smugglers' boxes, buried treasure, and the elites that roll
-- them) rarely drop the NEXT tier. Chances stay low (<= 6 %, one random
-- spell of ~27 per tier) so research remains the reliable route.

-- `minTier` / `maxTier` bound a pool draw; both move up with the region tier.
export type Extra = { id: string?, pool: string?, chance: number, minTier: number?, maxTier: number? }
export type Container = {
	displayName: string,
	rolls: number,
	searchSeconds: number,
	themes: { string },
	tiers: { [number]: number }, -- item tier -> weight
	empty: number?, -- chance a roll gives nothing
	rarity: { [string]: number }?, -- overrides Config/Rarity.Weights
	extras: { Extra }?,
}

local START_UNCOMMON = { Uncommon = 60, Rare = 30, Epic = 8, Legendary = 2 }
local START_RARE = { Rare = 70, Epic = 25, Legendary = 5 }

local T1 = { [1] = 1 }
local T1_SOME_T2 = { [1] = 80, [2] = 20 }
local T1_T2 = { [1] = 55, [2] = 45 }
local UP_TO_T3 = { [1] = 50, [2] = 40, [3] = 10 }

-- Every container also rolls these (lore, cosmetics, blueprints, maps, Essence)
local Common: { Extra } = {
	{ pool = "Lore", chance = 0.03 },
	{ pool = "Blueprint", chance = 0.01 },
	{ pool = "Cosmetic", chance = 0.004 },
	{ pool = "TreasureMap", chance = 0.01 },
	{ pool = "Essence", chance = 0.01 },
}

local containers: { [string]: Container } = {
	-- Hollowmere houses
	Cupboard = {
		displayName = "Cupboard",
		rolls = 1,
		searchSeconds = 1,
		themes = { "Kitchen" },
		tiers = T1,
		empty = 0.25,
	},
	Wardrobe = {
		displayName = "Wardrobe",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Bedroom" },
		tiers = T1,
		empty = 0.15,
	},
	HouseChest = {
		displayName = "House Chest",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Living", "Bedroom" },
		tiers = T1,
		empty = 0.15,
		extras = { { id = "Scroll_MinorHeal", chance = 0.15 }, { id = "Scroll_MendPlate", chance = 0.1 } },
	},
	GrainSack = {
		displayName = "Grain Sack",
		rolls = 1,
		searchSeconds = 1,
		themes = { "Farm" },
		tiers = T1,
		empty = 0.3,
	},
	BarnCrate = {
		displayName = "Barn Crate",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Farm" },
		tiers = T1,
		empty = 0.2,
	},
	SupplyCrate = {
		displayName = "Supply Crate",
		rolls = 1,
		searchSeconds = 1,
		themes = { "Farm", "Cargo" },
		tiers = T1,
		empty = 0.5,
		extras = {
			{ id = "Scroll_MinorHeal", chance = 0.3 },
			{ id = "Scroll_MendPlate", chance = 0.2 },
			{ id = "Tool_Lockpick", chance = 0.15 },
			{ id = "Draught_Mana", chance = 0.1 },
		},
	},
	InnRoom = {
		displayName = "Inn Chest",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Inn", "Bedroom" },
		tiers = T1,
		empty = 0.15,
	},

	-- Study: library, mayor
	Bookshelf = {
		displayName = "Bookshelf",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Study" },
		tiers = T1_SOME_T2,
		empty = 0.2,
		extras = {
			{ pool = "Lore", chance = 0.06 },
			{ pool = "ResearchTome", chance = 0.012, minTier = 1, maxTier = 1 },
		},
	},
	StudyDesk = {
		displayName = "Study Desk",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Study" },
		tiers = T1_T2,
		empty = 0.1,
		extras = { { pool = "ResearchTome", chance = 0.025, minTier = 1, maxTier = 1 } },
	},
	MayorsDesk = {
		displayName = "Mayor's Desk",
		rolls = 2,
		searchSeconds = 2.5,
		themes = { "Study", "Treasure" },
		tiers = T1_T2,
		empty = 0.1,
		extras = { { id = "Key_Strongroom", chance = 0.25 } },
	},
	Lectern = {
		displayName = "Lectern",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Study" },
		tiers = UP_TO_T3,
		extras = {
			{ pool = "Tome", chance = 0.35, maxTier = 2 },
			{ pool = "SpellScroll", chance = 0.05, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.04, minTier = 1, maxTier = 1 },
		},
	},

	-- Chapel / crypt
	OfferingBox = {
		displayName = "Offering Box",
		rolls = 1,
		searchSeconds = 1,
		themes = { "Chapel" },
		tiers = T1,
		empty = 0.2,
	},
	ChapelReliquary = {
		displayName = "Reliquary",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Chapel" },
		tiers = T1_T2,
		empty = 0.1,
	},
	Sarcophagus = {
		displayName = "Sarcophagus",
		rolls = 2,
		searchSeconds = 2.5,
		themes = { "Crypt", "Treasure", "Cursed" },
		tiers = UP_TO_T3,
		empty = 0.1,
		extras = {
			{ pool = "Tome", chance = 0.08, maxTier = 2 },
			{ pool = "SpellScroll", chance = 0.05, maxTier = 2 },
			{ pool = "Gear", chance = 0.04, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.015, minTier = 1, maxTier = 1 },
		},
	},

	-- Treasure
	Lockbox = {
		displayName = "Lockbox",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Treasure", "Bedroom", "Living" },
		tiers = T1_T2,
		rarity = START_UNCOMMON,
		empty = 0.15,
	},
	Safe = {
		displayName = "Safe",
		rolls = 2,
		searchSeconds = 6,
		themes = { "Treasure", "Study" },
		tiers = UP_TO_T3,
		rarity = START_RARE,
		extras = {
			{ pool = "Gear", chance = 0.08, maxTier = 2 },
			{ pool = "Tome", chance = 0.05, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.02, minTier = 2, maxTier = 2 },
		},
	},
	SmugglersLockbox = {
		displayName = "Smuggler's Lockbox",
		rolls = 2,
		searchSeconds = 2.5,
		themes = { "Bandit", "Cargo", "Treasure" },
		tiers = T1_T2,
		rarity = START_UNCOMMON,
		extras = { { pool = "ResearchTome", chance = 0.015, minTier = 2, maxTier = 2 } },
	},
	BuriedTreasure = {
		displayName = "Buried Treasure",
		rolls = 2,
		searchSeconds = 3,
		themes = { "Treasure" },
		tiers = T1_T2,
		rarity = START_RARE,
		extras = {
			{ pool = "Gear", chance = 0.15, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.06, minTier = 2, maxTier = 2 },
		},
	},

	-- Market Street (WP8)
	MarketCounter = {
		displayName = "Shop Counter",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Market" },
		tiers = T1,
		empty = 0.15,
	},
	JewelCase = {
		displayName = "Display Case",
		rolls = 2,
		searchSeconds = 3,
		themes = { "Treasure", "Bedroom" },
		tiers = T1_SOME_T2,
		rarity = START_RARE,
	},
	ApothecaryShelf = {
		displayName = "Apothecary Shelf",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Market", "Witch" },
		tiers = T1_SOME_T2,
		empty = 0.15,
		extras = {
			{ id = "Scroll_MinorHeal", chance = 0.25 },
			{ id = "Scroll_GreaterHeal", chance = 0.08 },
			{ id = "Draught_Mana", chance = 0.15 },
			{ id = "Draught_Swiftness", chance = 0.05 },
		},
	},
	BlacksmithRack = {
		displayName = "Blacksmith's Rack",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Market" },
		tiers = T1,
		empty = 0.2,
		extras = { { id = "Tool_Lockpick", chance = 0.3 }, { id = "Tool_BreachCharge", chance = 0.12 } },
	},

	-- Docks & warehouses (WP8)
	WarehouseCrate = {
		displayName = "Warehouse Crate",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Cargo" },
		tiers = T1_T2,
		empty = 0.15,
	},
	HarborDesk = {
		displayName = "Harbor Office Desk",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Cargo", "Study" },
		tiers = T1_T2,
		extras = { { id = "Key_Warehouse", chance = 0.3 } },
	},

	-- Lord's Manor (WP8)
	ManorStudy = {
		displayName = "Manor Desk",
		rolls = 2,
		searchSeconds = 2.5,
		themes = { "Study", "Living" },
		tiers = T1_T2,
		extras = {
			{ id = "Key_ManorVault", chance = 0.2 } :: Extra,
			{ pool = "ResearchTome", chance = 0.03, minTier = 1, maxTier = 1 },
		},
	},
	ManorGallery = {
		displayName = "Gallery Wall",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Living" },
		tiers = T1_T2,
		rarity = START_UNCOMMON,
	},
	VaultSafe = {
		displayName = "Vault Safe",
		rolls = 3,
		searchSeconds = 6,
		themes = { "Treasure" },
		tiers = UP_TO_T3,
		rarity = START_RARE,
		extras = {
			{ pool = "Gear", chance = 0.15, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.035, minTier = 2, maxTier = 2 },
		},
	},

	-- Witch's hut (WP8)
	WitchShelf = {
		displayName = "Witch's Shelf",
		rolls = 1,
		searchSeconds = 1.5,
		themes = { "Witch" },
		tiers = T1_T2,
		empty = 0.1,
		extras = { { pool = "ResearchTome", chance = 0.03, minTier = 1, maxTier = 1 } },
	},
	Cauldron = {
		displayName = "Cauldron",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Witch" },
		tiers = { [2] = 1 },
		extras = { { id = "Val_CursedDoll", chance = 0.1 } },
	},

	-- Bandit camp (WP8)
	BanditChest = {
		displayName = "Bandit Chest",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Bandit", "Treasure" },
		tiers = T1_T2,
		empty = 0.1,
	},
	ChiefStrongbox = {
		displayName = "Chief's Strongbox",
		rolls = 3,
		searchSeconds = 3,
		themes = { "Bandit", "Treasure" },
		tiers = T1_T2,
		rarity = START_RARE,
		extras = {
			{ pool = "Gear", chance = 0.2, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.03, minTier = 2, maxTier = 2 },
		},
	},

	-- Old mine (WP8)
	OreCart = {
		displayName = "Ore Cart",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Mine" },
		tiers = { [2] = 1 },
		empty = 0.2,
	},
	ForemansDesk = {
		displayName = "Foreman's Desk",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Mine", "Study" },
		tiers = T1_T2,
		extras = { { id = "Key_MineGate", chance = 0.3 } },
	},

	-- Sewers (WP8)
	SewerNook = {
		displayName = "Smuggler's Nook",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Bandit", "Cargo" },
		tiers = T1_T2,
		empty = 0.2,
	},
}

-- Containers share tier / rarity tables, so freeze each table only once
local function freeze(t: any)
	if not table.isfrozen(t) then
		table.freeze(t)
	end
end
for _, container in containers do
	freeze(container.themes)
	freeze(container.tiers)
	if container.rarity then
		freeze(container.rarity)
	end
	if container.extras then
		for _, extra in container.extras do
			freeze(extra)
		end
		freeze(container.extras)
	end
	freeze(container)
end

return table.freeze({
	-- 0.46 FB.8: a depleted container refreshes on its own timer: public
	-- ("legal") 180 s, inside a home 300 s, inside a secure building 600 s.
	-- Never refilled by a building reset. [DEFAULT] secure list (0.46 autonomous design)
	RefreshSeconds = table.freeze({ Legal = 180, Residential = 300, Secure = 600 }),
	SecureBuildings = table.freeze({
		Strongroom = true,
		Manor = true,
		MayorsHouse = true,
		Jeweler = true,
		Library = true,
		Vault = true,
		Bank = true,
	}),
	Containers = table.freeze(containers),
	Common = table.freeze(Common),
})
