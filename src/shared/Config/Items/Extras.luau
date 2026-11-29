--!strict
-- Tools, draughts, keys and other non-valuable loot (UPDATE_0.2 §3.6).
-- Field meanings: Config/Items/Types. Generated items (spell scrolls, lore
-- pages, cosmetics, blueprints) come from Config/Items (init).

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	-- Tools: used by entry methods (EntryService), taken from your bag
	{
		id = "Tool_Lockpick",
		kind = "Tool",
		displayName = "Lockpick",
		tier = 1,
		goldValue = 10,
		rarity = "Common",
		dropPool = "Tool",
	},
	{
		id = "Tool_BreachCharge",
		kind = "Tool",
		displayName = "Breach Charge",
		tier = 1,
		goldValue = 12,
		rarity = "Uncommon",
		dropPool = "Tool",
	},

	-- Draughts (use from the bag like scrolls)
	{
		id = "Draught_Mana",
		kind = "Consumable",
		displayName = "Mana Draught",
		tier = 1,
		goldValue = 12,
		rarity = "Common",
		dropPool = "Tool",
		consumable = { effect = "Mana", amount = 50, castTime = 0.8 },
	},
	{
		id = "Draught_Swiftness",
		kind = "Consumable",
		displayName = "Swiftness Draught",
		tier = 2,
		goldValue = 25,
		rarity = "Uncommon",
		consumable = { effect = "Haste", amount = 1.3, castTime = 0.5, duration = 8 },
	},

	-- Keys: map-specific, single use, silent entry to one building type
	{
		id = "Key_Strongroom",
		kind = "Key",
		displayName = "Strongroom Key",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		opens = "Strongroom",
	},
	{
		id = "Key_ManorVault",
		kind = "Key",
		displayName = "Manor Vault Key",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		opens = "ManorVault",
	},
	{
		id = "Key_BanditStrongbox",
		kind = "Key",
		displayName = "Bandit Strongbox Key",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		opens = "BanditStrongbox",
	},
	{
		id = "Key_Warehouse",
		kind = "Key",
		displayName = "Warehouse Key",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		opens = "Warehouse",
	},
	{
		id = "Key_MineGate",
		kind = "Key",
		displayName = "Mine Gate Key",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		opens = "MineGate",
	},

	-- Treasure map: while you carry it, a hidden stash is marked for you (TreasureMapService)
	{
		id = "Val_TreasureMap",
		kind = "Valuable",
		displayName = "Treasure Map",
		tier = 1,
		goldValue = 20,
		rarity = "Uncommon",
		treasureMap = true,
		dropPool = "TreasureMap",
	},

	-- Crafting material found as rare loot (the rest come from salvage, WP4)
	{
		id = "Material_Essence",
		kind = "Material",
		displayName = "Essence",
		tier = 1,
		goldValue = 0,
		rarity = "Rare",
		materialId = "Essence",
		dropPool = "Essence",
	},
}

return items
