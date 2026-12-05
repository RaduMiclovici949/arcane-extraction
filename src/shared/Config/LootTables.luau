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
-- `items` (0.47 C01, district pools): one weighted pick among these exact
-- items (region-specific: they do not move with the region tier).
-- `flag` (0.47 C seams): the extra rolls only while that Config/Features flag
-- is on; while it is off it is skipped without an RNG draw, so every other
-- roll is exactly what it was.
--
-- 0.47 C seams [DEFAULT] (0.47 autonomous design), docs/audits/0.47/C/SEAMS.md:
--   CursedGear: the 17 cursed wands / armors / trinkets (Config/CursedEquipment,
--     all tier 2-4) from crypt sarcophagi and witches' cauldrons, 2 % per
--     search, exactly the region's tier (minTier = maxTier = 1 moves with the
--     region), so Hollowmere never drops one and Silverport / Moonspire /
--     Astral Dominion drop their own. GearProgression flag (the C02 flag that
--     owns purification), so nobody finds a curse they could not lift.
--   Runestone: the 16 runestones (Config/Runestones) from safes and vault
--     safes, 2 % per search, the region's own tier (the tier a rune fits).
--     Crafting at the Workshop stays the reliable route. Same flag.
export type PoolItem = { id: string, weight: number }
export type Extra = {
	id: string?,
	pool: string?,
	items: { PoolItem }?,
	chance: number,
	minTier: number?,
	maxTier: number?,
	flag: string?,
}
-- 0.47 H release (FA-0.47-16 "Gate it"): the FA-0.47-01 research-tome drops
-- belong to the Chapter A learning change, so they roll only with
-- SpellLearning047 (off in Release = the 0.46 tables, no RNG draw).
local TOME_FLAG = "SpellLearning047"
local CURSED_GEAR: Extra = { pool = "CursedGear", chance = 0.02, minTier = 1, maxTier = 1, flag = "GearProgression" }
local RUNESTONE: Extra = { pool = "Runestone", chance = 0.02, minTier = 1, maxTier = 1, flag = "GearProgression" }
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
			{ pool = "ResearchTome", chance = 0.012, minTier = 1, maxTier = 1, flag = TOME_FLAG },
		},
	},
	StudyDesk = {
		displayName = "Study Desk",
		rolls = 2,
		searchSeconds = 2,
		themes = { "Study" },
		tiers = T1_T2,
		empty = 0.1,
		extras = { { pool = "ResearchTome", chance = 0.025, minTier = 1, maxTier = 1, flag = TOME_FLAG } },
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
			{ pool = "ResearchTome", chance = 0.04, minTier = 1, maxTier = 1, flag = TOME_FLAG },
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
			{ pool = "Tome", chance = 0.08, maxTier = 2 } :: Extra,
			{ pool = "SpellScroll", chance = 0.05, maxTier = 2 },
			{ pool = "Gear", chance = 0.04, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.015, minTier = 1, maxTier = 1, flag = TOME_FLAG },
			CURSED_GEAR,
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
			{ pool = "Gear", chance = 0.08, maxTier = 2 } :: Extra,
			{ pool = "Tome", chance = 0.05, maxTier = 2 },
			{ pool = "ResearchTome", chance = 0.02, minTier = 2, maxTier = 2, flag = TOME_FLAG },
			RUNESTONE,
		},
	},
	SmugglersLockbox = {
		displayName = "Smuggler's Lockbox",
		rolls = 2,
		searchSeconds = 2.5,
		themes = { "Bandit", "Cargo", "Treasure" },
		tiers = T1_T2,
		rarity = START_UNCOMMON,
		extras = { { pool = "ResearchTome", chance = 0.015, minTier = 2, maxTier = 2, flag = TOME_FLAG } },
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
			{ pool = "ResearchTome", chance = 0.06, minTier = 2, maxTier = 2, flag = TOME_FLAG },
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
			{ pool = "ResearchTome", chance = 0.03, minTier = 1, maxTier = 1, flag = TOME_FLAG },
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
			{ pool = "Gear", chance = 0.15, maxTier = 2 } :: Extra,
			{ pool = "ResearchTome", chance = 0.035, minTier = 2, maxTier = 2, flag = TOME_FLAG },
			RUNESTONE,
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
		extras = { { pool = "ResearchTome", chance = 0.03, minTier = 1, maxTier = 1, flag = TOME_FLAG } },
	},
	Cauldron = {
		displayName = "Cauldron",
		rolls = 1,
		searchSeconds = 2,
		themes = { "Witch" },
		tiers = { [2] = 1 },
		extras = { { id = "Val_CursedDoll", chance = 0.1 } :: Extra, CURSED_GEAR },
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
			{ pool = "ResearchTome", chance = 0.03, minTier = 2, maxTier = 2, flag = TOME_FLAG },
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

	-- 0.47 B02 district-site archetypes: the six container types of the
	-- 0.47 planning sockets (GDE.Socket.*, physical anchors owned by Chapter
	-- D). One roll each, 3 s (open) / 5 s (route, sealed) searches and the
	-- empty chance of their district pool kind (Trade 12 %, Work 15 %, Rare
	-- 22 %) are the candidate values; themes and extras are [DEFAULT] (0.47
	-- autonomous design). A socket's `DistrictLootPool` swaps in its
	-- district's themes (DistrictPools below).
	TradeChest = {
		displayName = "Trade Chest",
		rolls = 1,
		searchSeconds = 3,
		themes = { "Market", "Cargo", "Living" },
		tiers = T1,
		empty = 0.12,
		extras = { { pool = "Gear", chance = 0.03, maxTier = 1 } },
	},
	SampleCrate = {
		displayName = "Sample Crate",
		rolls = 1,
		searchSeconds = 3,
		themes = { "Market", "Cargo", "Study" },
		tiers = T1,
		empty = 0.12,
		extras = { { id = "Scroll_MinorHeal", chance = 0.08 } },
	},
	WorkDrawer = {
		displayName = "Work Drawer",
		rolls = 1,
		searchSeconds = 3,
		themes = { "Living", "Study" },
		tiers = T1,
		empty = 0.15,
		extras = { { id = "Tool_Lockpick", chance = 0.08 } :: Extra, { pool = "Blueprint", chance = 0.02 } },
	},
	ShelterCache = {
		displayName = "Shelter Cache",
		rolls = 1,
		searchSeconds = 3,
		themes = { "Living", "Kitchen", "Cargo" },
		tiers = T1,
		empty = 0.15,
		extras = { { id = "Scroll_MinorHeal", chance = 0.12 }, { id = "Draught_Mana", chance = 0.08 } },
	},
	RouteCache = {
		displayName = "Route Cache",
		rolls = 1,
		searchSeconds = 5,
		themes = { "Bandit", "Cargo", "Treasure" },
		tiers = T1,
		empty = 0.22,
		extras = { { pool = "TreasureMap", chance = 0.02 } },
	},
	SealedVault = {
		displayName = "Sealed Vault",
		rolls = 1,
		searchSeconds = 5,
		themes = { "Treasure", "Living", "Study" },
		tiers = T1,
		empty = 0.22,
		rarity = START_UNCOMMON,
		extras = { { pool = "Gear", chance = 0.05, maxTier = 1 } },
	},
}

-- 0.47 B02: the 120 district pools (GDE.Pool.<district>.<kind>), one Trade,
-- Work and Rare pool per district. The candidate entries are Chapter C
-- items that do not exist yet (open seam, docs/audits/0.47/B/LOOT.md), so a
-- pool rolls through the runtime model: its socket's archetype (rolls,
-- tiers, rarity, extras) with the district's themes plus one theme per
-- kind. Every list has a theme with valuables at its region's tier, so the
-- region tier shift reaches tiers 1-4 (tests/Loot047.spec). Themes are
-- [DEFAULT] (0.47 autonomous design), read from each district's name.
--
-- 0.47 C01: each pool also binds its candidate items (Config/DistrictPoolItems,
-- candidate weights) that have a runtime template and no condition: one
-- extra pick with chance ITEM_CHANCE, weighted among them. The themed
-- valuable roll above is unchanged. Unsupported candidates (Config/ItemSeams047)
-- and the conditional Rare-pool anomaly entries (C03 / E) are not bound; a
-- seam owner's new template joins its pools automatically.
export type DistrictPool = {
	district: string,
	region: string,
	kind: string, -- "Trade" | "Work" | "Rare"
	themes: { string },
	empty: number,
	items: { PoolItem }, -- bound candidate items (may be empty)
	itemChance: number,
}
local Items = require(script.Parent.Items)
local DistrictPoolItems = require(script.Parent.DistrictPoolItems)
local ITEM_CHANCE = 0.12 -- [DEFAULT] (0.47 autonomous design): <= the 15 % extras ceiling
local districtThemes: { [string]: { string } } = {
	["H.D01"] = { "Market", "Kitchen" }, -- Market Street
	["H.D02"] = { "Study", "Living" }, -- Town Hall
	["H.D03"] = { "Farm", "Kitchen" }, -- Barley Fields
	["H.D04"] = { "Farm", "Cargo" }, -- Reed Windmill
	["H.D05"] = { "Cargo", "Market" }, -- Salt Harbor
	["H.D06"] = { "Inn", "Bedroom" }, -- Lantern Inn
	["H.D07"] = { "Chapel" }, -- Oswin Chapel
	["H.D08"] = { "Crypt", "Chapel" }, -- Dusk Cemetery
	["H.D09"] = { "Witch", "Bandit" }, -- Bramblewood
	["H.D10"] = { "Living", "Treasure" }, -- Blackstone Manor
	["S.D01"] = { "Cargo", "Market" }, -- Exchange Quay
	["S.D02"] = { "Cargo", "Living" }, -- Canal Steps
	["S.D03"] = { "Cargo", "Treasure" }, -- Bonded Wharf
	["S.D04"] = { "Treasure", "Study" }, -- Salt Treasury
	["S.D05"] = { "Living", "Market" }, -- Lantern Bridge
	["S.D06"] = { "Living", "Treasure" }, -- Gilt Estates
	["S.D07"] = { "Bandit", "Cargo" }, -- Lowwater Tunnels
	["S.D08"] = { "Study", "Cargo" }, -- Watch Basin
	["S.D09"] = { "Cargo", "Mine" }, -- Dry Dock
	["S.D10"] = { "Cargo", "Cursed" }, -- Breakwater
	["M.D01"] = { "Study", "Living" }, -- Academy Court
	["M.D02"] = { "Study" }, -- Quiet Stacks
	["M.D03"] = { "Witch", "Study" }, -- Frost Laboratories
	["M.D04"] = { "Mine", "Living" }, -- Glacier Stair
	["M.D05"] = { "Study", "Treasure" }, -- Observatory
	["M.D06"] = { "Study", "Chapel" }, -- Scribe Cloister
	["M.D07"] = { "Study", "Cursed" }, -- Forbidden Archive
	["M.D08"] = { "Treasure", "Mine" }, -- North Vault
	["M.D09"] = { "Crypt", "Mine" }, -- Scree Ruins
	["M.D10"] = { "Mine", "Witch" }, -- Snowline Relay
	["A.D01"] = { "Living", "Cargo" }, -- Arrival Ring
	["A.D02"] = { "Study", "Living" }, -- Petition Court
	["A.D03"] = { "Witch", "Living" }, -- Suspended Gardens
	["A.D04"] = { "Cursed", "Treasure" }, -- Mirror Causeway
	["A.D05"] = { "Mine", "Cargo" }, -- Anchor Foundry
	["A.D06"] = { "Living", "Treasure" }, -- Palace Walk
	["A.D07"] = { "Study", "Treasure" }, -- Crown Archive
	["A.D08"] = { "Mine", "Cursed" }, -- Horizon Lock
	["A.D09"] = { "Crypt", "Treasure" }, -- Far Reliquary
	["A.D10"] = { "Cargo", "Cursed" }, -- Last Anchorage
}
-- Pool kind -> its empty chance (candidate) and the theme it adds [DEFAULT]
local POOL_KINDS: { [string]: { empty: number, theme: string } } = {
	Trade = { empty = 0.12, theme = "Market" },
	Work = { empty = 0.15, theme = "Living" },
	Rare = { empty = 0.22, theme = "Treasure" },
}
local districtPools: { [string]: DistrictPool } = {}
for district, themes in districtThemes do
	for kind, def in POOL_KINDS do
		local list = table.clone(themes)
		if not table.find(list, def.theme) then
			table.insert(list, def.theme)
		end
		local id = `GDE.Pool.{district}.{kind}`
		local bound: { PoolItem } = {}
		local entries: { DistrictPoolItems.Entry } = DistrictPoolItems[id] or {}
		for _, entry in entries do
			if Items[entry.id] and not entry.condition then
				table.insert(bound, table.freeze({ id = entry.id, weight = entry.weight }))
			end
		end
		districtPools[id] = table.freeze({
			district = district,
			region = string.sub(district, 1, 1),
			kind = kind,
			themes = table.freeze(list),
			empty = def.empty,
			items = table.freeze(bound),
			itemChance = ITEM_CHANCE,
		})
	end
end

-- 0.47 B02: how a planning socket's candidate container type becomes a
-- runtime socket (Chapter D places the anchor with these attributes):
-- ContainerType, AuthoredLootAccess (a LootService access value), the kind
-- of its DistrictLootPool and RefillSeconds (candidate cooldowns). A route
-- cache is public; its route / event condition belongs to the route.
export type SocketArchetype = { containerType: string, access: string, poolKind: string, refillSeconds: number }
local socketArchetypes: { [string]: SocketArchetype } = {
	["trade chest"] = { containerType = "TradeChest", access = "public", poolKind = "Trade", refillSeconds = 240 },
	["sample crate"] = {
		containerType = "SampleCrate",
		access = "permit or public commission",
		poolKind = "Trade",
		refillSeconds = 240,
	},
	["work drawer"] = { containerType = "WorkDrawer", access = "public", poolKind = "Work", refillSeconds = 240 },
	["shelter cache"] = { containerType = "ShelterCache", access = "public", poolKind = "Work", refillSeconds = 240 },
	["route cache"] = { containerType = "RouteCache", access = "public", poolKind = "Rare", refillSeconds = 600 },
	["sealed vault"] = { containerType = "SealedVault", access = "restricted", poolKind = "Rare", refillSeconds = 600 },
}
for _, archetype in socketArchetypes do
	table.freeze(archetype)
end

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

-- 0.49 F4 (docs/audits/0.49/LOOT_AUDIT.md) [DEFAULT] (0.49 autonomous design):
-- what a PLACED world container (LootService) holds. Only placed containers
-- use it: enemy drops, endgame ladders, deep-expedition and event caches roll
-- the tables above unchanged. Behind `Flag` (on in the Studio Gameplay
-- profile, off in Release, so Release keeps the 0.46 tables and RNG).
--   Classes  how many valuable rolls a container makes (uniform in
--            minRolls..rolls, so `rolls` stays the maximum) and the most its
--            per-roll `empty` chance can be. Small furniture 1-2, chests /
--            wardrobes / desks 2-3, strongboxes, safes and vaults 3-5.
--   ByType   container type -> class. A type with no class keeps its table
--            (the 0.47 district sockets: legal public salvage, one roll).
--   SiteRisk building type -> risk. Guarded = guards or hostile enemies at
--            the site; Secured = vault-grade locks (keys, long break-ins).
--   Sites    what a risk does to every roll there: the container's rarity
--            weights are multiplied (Mythical / Divine stay the source's
--            Config/Jackpots rates, FD46-02) and `empty` caps the per-roll
--            empty chance. Ordinary = every other building and outdoor
--            container: more finds than 0.46, but humbler ones, so the extra
--            count does not inflate an unguarded house's gold and the value
--            sits where the risk is.
-- A placed roll also never comes up dead: if the rolled rarity has nothing
-- at or below it in the container's themes, the nearest rarity above it (up
-- to Legendary) is used, so only `empty` empties a roll (0.46 market
-- counters, offering boxes and bandit chests lost ~60 % of their rolls).
export type CapacityClass = { minRolls: number, rolls: number, maxEmpty: number }
export type SiteProfile = { rarity: { [string]: number }, empty: number? }
local Capacity049 = {
	Flag = "Loot048",
	Classes = {
		Small = { minRolls = 1, rolls = 2, maxEmpty = 0.2 },
		Chest = { minRolls = 2, rolls = 3, maxEmpty = 0.1 },
		Secure = { minRolls = 3, rolls = 5, maxEmpty = 0 },
	} :: { [string]: CapacityClass },
	ByType = {
		-- small furniture: 1-2
		Cupboard = "Small",
		GrainSack = "Small",
		BarnCrate = "Small",
		SupplyCrate = "Small",
		MarketCounter = "Small",
		OfferingBox = "Small",
		BlacksmithRack = "Small",
		Bookshelf = "Small",
		Lectern = "Small",
		ApothecaryShelf = "Small",
		WarehouseCrate = "Small",
		HarborDesk = "Small",
		ForemansDesk = "Small",
		ManorGallery = "Small",
		WitchShelf = "Small",
		OreCart = "Small",
		SewerNook = "Small",
		-- chests, wardrobes, desks, reliquaries: 2-3
		HouseChest = "Chest",
		Wardrobe = "Chest",
		InnRoom = "Chest",
		StudyDesk = "Chest",
		MayorsDesk = "Chest",
		ManorStudy = "Chest",
		ChapelReliquary = "Chest",
		Sarcophagus = "Chest",
		BanditChest = "Chest",
		Cauldron = "Chest",
		Lockbox = "Chest",
		JewelCase = "Chest",
		SmugglersLockbox = "Chest",
		-- strongboxes, safes, vaults, buried treasure: 3-5
		Safe = "Secure",
		VaultSafe = "Secure",
		ChiefStrongbox = "Secure",
		BuriedTreasure = "Secure",
	} :: { [string]: string },
	SiteRisk = {
		Library = "Guarded", -- Warden
		Crypt = "Guarded", -- Restless Bones
		Manor = "Guarded", -- Manor Guards, hounds, Patrol Captain
		WitchHut = "Guarded", -- Swamp Witch + toads
		MineGate = "Guarded", -- Mine Golem
		BanditTent = "Guarded", -- the bandit camp (hostile zone)
		BanditStrongbox = "Guarded",
		Sewer = "Guarded", -- Giant Rats
		Strongroom = "Secured", -- Vault Keepers, 8 s break-in
		ManorVault = "Secured", -- key, 9 s break-in
		Jeweler = "Secured", -- secure building, 5 s break-in
	} :: { [string]: string },
	Sites = {
		Ordinary = {
			rarity = { Common = 1.3, Uncommon = 0.85, Rare = 0.7, Epic = 0.7, Legendary = 0.7 },
		},
		Guarded = {
			rarity = { Common = 0.5, Uncommon = 1.25, Rare = 1.75, Epic = 2, Legendary = 2 },
			empty = 0,
		},
		Secured = {
			rarity = { Common = 0.25, Uncommon = 1, Rare = 2, Epic = 2.5, Legendary = 2.5 },
			empty = 0,
		},
	} :: { [string]: SiteProfile },
}
for _, class in Capacity049.Classes do
	table.freeze(class)
end
for _, site in Capacity049.Sites do
	table.freeze(site.rarity)
	table.freeze(site)
end
table.freeze(Capacity049.Classes)
table.freeze(Capacity049.ByType)
table.freeze(Capacity049.SiteRisk)
table.freeze(Capacity049.Sites)
table.freeze(Capacity049)

return table.freeze({
	Capacity049 = Capacity049,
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
	DistrictPools = table.freeze(districtPools),
	SocketArchetypes = table.freeze(socketArchetypes),
})
