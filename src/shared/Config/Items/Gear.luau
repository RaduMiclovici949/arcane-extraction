--!strict
-- Armor and bags (DESIGN §6). Field meanings: Config/Items (init).

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	-- Armor: one 25 HP plate per tier (DESIGN §6)
	{
		id = "Armor_ApprenticeRobe",
		kind = "Armor",
		displayName = "Apprentice Robe",
		tier = 1,
		goldValue = 30,
		plates = 1,
	},
	{
		id = "Armor_BattlemageCoat",
		kind = "Armor",
		displayName = "Battlemage Coat",
		tier = 2,
		goldValue = 120,
		plates = 2,
	},
	{
		id = "Armor_ArchmageMantle",
		kind = "Armor",
		displayName = "Archmage Mantle",
		tier = 3,
		goldValue = 400,
		plates = 3,
	},
	{ id = "Armor_VoidAegis", kind = "Armor", displayName = "Void Aegis", tier = 4, goldValue = 1200, plates = 4 },

	-- Bags: extra slots on top of the base carry slots [DEFAULT sizes]
	{ id = "Bag_Pouch", kind = "Bag", displayName = "Small Pouch", tier = 1, goldValue = 10, bagSlots = 4 },
	{ id = "Bag_Satchel", kind = "Bag", displayName = "Satchel", tier = 1, goldValue = 25, bagSlots = 8 },
	{ id = "Bag_Rucksack", kind = "Bag", displayName = "Enchanted Rucksack", tier = 2, goldValue = 100, bagSlots = 12 },

	-- Armor with traits (UPDATE_0.2 §2.3). Source: B = shop, C = craft (WP4), L = loot
	{
		id = "Armor_ShadowCloak",
		kind = "Armor",
		displayName = "Shadow Cloak",
		tier = 1,
		goldValue = 30,
		plates = 1,
		trait = "ShadowCloak",
	}, -- B
	{
		id = "Armor_RunnersGarb",
		kind = "Armor",
		displayName = "Runner's Garb",
		tier = 1,
		goldValue = 30,
		plates = 1,
		trait = "RunnersGarb",
	}, -- B
	{
		id = "Armor_PaddedVest",
		kind = "Armor",
		displayName = "Padded Vest",
		tier = 1,
		goldValue = 30,
		plates = 2,
		trait = "PaddedVest",
	}, -- C
	{
		id = "Armor_FirewovenRobe",
		kind = "Armor",
		displayName = "Firewoven Robe",
		tier = 2,
		goldValue = 120,
		plates = 2,
		trait = "Firewoven",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Armor_FrostweaveRobe",
		kind = "Armor",
		displayName = "Frostweave Robe",
		tier = 2,
		goldValue = 120,
		plates = 2,
		trait = "Frostweave",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Armor_ThiefsLeathers",
		kind = "Armor",
		displayName = "Thief's Leathers",
		tier = 2,
		goldValue = 120,
		plates = 2,
		trait = "ThiefsLeathers",
	}, -- C
	{
		id = "Armor_StormguardRobe",
		kind = "Armor",
		displayName = "Stormguard Robe",
		tier = 3,
		goldValue = 400,
		plates = 3,
		trait = "Stormguard",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Armor_NightshadeCloak",
		kind = "Armor",
		displayName = "Nightshade Cloak",
		tier = 3,
		goldValue = 400,
		plates = 3,
		trait = "Nightshade",
		dropPool = "Gear",
	}, -- L
	{
		id = "Armor_WardensPlate",
		kind = "Armor",
		displayName = "Warden's Plate",
		tier = 3,
		goldValue = 400,
		plates = 4,
		trait = "WardensPlate",
	}, -- C
	{
		id = "Armor_CelestialRobe",
		kind = "Armor",
		displayName = "Celestial Robe",
		tier = 4,
		goldValue = 1200,
		plates = 4,
		trait = "Celestial",
		dropPool = "Gear",
	}, -- L
	{
		id = "Armor_PhoenixRaiment",
		kind = "Armor",
		displayName = "Phoenix Raiment",
		tier = 4,
		goldValue = 1200,
		plates = 4,
		trait = "PhoenixRaiment",
		dropPool = "Gear",
	}, -- L
	{
		id = "Armor_ShadowmasterGarb",
		kind = "Armor",
		displayName = "Shadowmaster Garb",
		tier = 4,
		goldValue = 1200,
		plates = 4,
		trait = "Shadowmaster",
		dropPool = "Gear",
	}, -- L

	-- More bags (§2.3)
	{ id = "Bag_Bottomless", kind = "Bag", displayName = "Bottomless Bag", tier = 3, goldValue = 400, bagSlots = 16 }, -- B
	{
		id = "Bag_DimensionalSatchel",
		kind = "Bag",
		displayName = "Dimensional Satchel",
		tier = 4,
		goldValue = 1200,
		bagSlots = 20,
		dropPool = "Gear",
	}, -- L

	-- Wands (§2.1)
	{ id = "Wand_Oak", kind = "Wand", displayName = "Oak Wand", tier = 1, goldValue = 30, trait = "OakWand" }, -- B
	{ id = "Wand_Willow", kind = "Wand", displayName = "Willow Wand", tier = 1, goldValue = 30, trait = "WillowWand" }, -- C
	{
		id = "Wand_ApprenticeFocus",
		kind = "Wand",
		displayName = "Apprentice's Focus",
		tier = 1,
		goldValue = 30,
		trait = "ApprenticeFocus",
	}, -- B
	{
		id = "Wand_EmberStaff",
		kind = "Wand",
		displayName = "Ember Staff",
		tier = 2,
		goldValue = 120,
		trait = "EmberStaff",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Wand_Frostbite",
		kind = "Wand",
		displayName = "Frostbite Wand",
		tier = 2,
		goldValue = 120,
		trait = "FrostbiteWand",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Wand_Quickwood",
		kind = "Wand",
		displayName = "Quickwood Wand",
		tier = 2,
		goldValue = 120,
		trait = "QuickwoodWand",
	}, -- C
	{
		id = "Wand_HealersBranch",
		kind = "Wand",
		displayName = "Healer's Branch",
		tier = 2,
		goldValue = 120,
		trait = "HealersBranch",
	}, -- C
	{
		id = "Wand_Stormcaller",
		kind = "Wand",
		displayName = "Stormcaller Rod",
		tier = 3,
		goldValue = 400,
		trait = "StormcallerRod",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Wand_Shadowthorn",
		kind = "Wand",
		displayName = "Shadowthorn Wand",
		tier = 3,
		goldValue = 400,
		trait = "ShadowthornWand",
		dropPool = "Gear",
	}, -- L
	{
		id = "Wand_Bone",
		kind = "Wand",
		displayName = "Bonewand",
		tier = 3,
		goldValue = 400,
		trait = "Bonewand",
		dropPool = "Gear",
	}, -- L
	{
		id = "Wand_ArchmagesStaff",
		kind = "Wand",
		displayName = "Archmage's Staff",
		tier = 4,
		goldValue = 1200,
		trait = "ArchmagesStaff",
		dropPool = "Gear",
	}, -- L
	{
		id = "Wand_VoidScepter",
		kind = "Wand",
		displayName = "Void Scepter",
		tier = 4,
		goldValue = 1200,
		trait = "VoidScepter",
		dropPool = "Gear",
	}, -- L

	-- Trinkets (§2.2)
	{
		id = "Trinket_ThiefsRing",
		kind = "Trinket",
		displayName = "Thief's Ring",
		tier = 1,
		goldValue = 30,
		trait = "ThiefsRing",
	}, -- B
	{
		id = "Trinket_CatsEyeRing",
		kind = "Trinket",
		displayName = "Cat's Eye Ring",
		tier = 1,
		goldValue = 30,
		trait = "CatsEyeRing",
	}, -- C
	{
		id = "Trinket_RabbitsFoot",
		kind = "Trinket",
		displayName = "Rabbit's Foot Amulet",
		tier = 1,
		goldValue = 30,
		trait = "RabbitsFoot",
		dropPool = "Gear",
	}, -- L
	{
		id = "Trinket_FeatherCharm",
		kind = "Trinket",
		displayName = "Feather Charm",
		tier = 1,
		goldValue = 30,
		trait = "FeatherCharm",
	}, -- B
	{
		id = "Trinket_QuickFingers",
		kind = "Trinket",
		displayName = "Quick Fingers Ring",
		tier = 2,
		goldValue = 120,
		trait = "QuickFingersRing",
	}, -- C
	{
		id = "Trinket_ManaPearl",
		kind = "Trinket",
		displayName = "Mana Pearl",
		tier = 2,
		goldValue = 120,
		trait = "ManaPearl",
		dropPool = "Gear",
	}, -- C/L
	{
		id = "Trinket_WardStone",
		kind = "Trinket",
		displayName = "Ward Stone",
		tier = 2,
		goldValue = 120,
		trait = "WardStone",
	}, -- C
	{
		id = "Trinket_MerchantsCoin",
		kind = "Trinket",
		displayName = "Merchant's Coin",
		tier = 2,
		goldValue = 120,
		trait = "MerchantsCoin",
		dropPool = "Gear",
	}, -- L
	{
		id = "Trinket_RunnersAnklet",
		kind = "Trinket",
		displayName = "Runner's Anklet",
		tier = 2,
		goldValue = 120,
		trait = "RunnersAnklet",
	}, -- C
	{
		id = "Trinket_GhostLantern",
		kind = "Trinket",
		displayName = "Ghost Lantern",
		tier = 3,
		goldValue = 400,
		trait = "GhostLantern",
		dropPool = "Gear",
	}, -- L
	{
		id = "Trinket_LuckyClover",
		kind = "Trinket",
		displayName = "Lucky Clover",
		tier = 3,
		goldValue = 400,
		trait = "LuckyClover",
		dropPool = "Gear",
	}, -- L
	{
		id = "Trinket_StormBottle",
		kind = "Trinket",
		displayName = "Storm Bottle Charm",
		tier = 3,
		goldValue = 400,
		trait = "StormBottleCharm",
	}, -- C
	{
		id = "Trinket_PhoenixCharm",
		kind = "Trinket",
		displayName = "Phoenix Charm",
		tier = 4,
		goldValue = 1200,
		trait = "PhoenixCharm",
		dropPool = "Gear",
	}, -- L
	{
		id = "Trinket_CollectorsMonocle",
		kind = "Trinket",
		displayName = "Collector's Monocle",
		tier = 4,
		goldValue = 1200,
		trait = "CollectorsMonocle",
		dropPool = "Gear",
	}, -- L
}

return items
