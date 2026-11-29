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
}

return items
