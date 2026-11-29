--!strict
-- Fish (UPDATE_0.2 §5.1): valuables with theme "Fish" (they sell and
-- salvage, but containers never drop them: only fishing, Config/Fishing).

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	{
		id = "Fish_Minnow",
		kind = "Valuable",
		displayName = "Minnow",
		tier = 1,
		goldValue = 4,
		rarity = "Common",
		theme = "Fish",
	},
	{
		id = "Fish_Perch",
		kind = "Valuable",
		displayName = "Perch",
		tier = 1,
		goldValue = 8,
		rarity = "Common",
		theme = "Fish",
	},
	{
		id = "Fish_Trout",
		kind = "Valuable",
		displayName = "Trout",
		tier = 1,
		goldValue = 14,
		rarity = "Uncommon",
		theme = "Fish",
	},
	{
		id = "Fish_GoldenCarp",
		kind = "Valuable",
		displayName = "Golden Carp",
		tier = 1,
		goldValue = 40,
		rarity = "Rare",
		theme = "Fish",
	},
	{
		id = "Fish_Moonfish",
		kind = "Valuable",
		displayName = "Moonfish",
		tier = 1,
		goldValue = 90,
		rarity = "Epic",
		theme = "Fish",
	},
	{
		id = "Fish_Pike",
		kind = "Valuable",
		displayName = "Pike",
		tier = 1,
		goldValue = 22,
		rarity = "Uncommon",
		theme = "Fish",
	},
	{
		id = "Fish_RiverEel",
		kind = "Valuable",
		displayName = "River Eel",
		tier = 1,
		goldValue = 30,
		rarity = "Uncommon",
		theme = "Fish",
	},
	{
		id = "Fish_GlowingSturgeon",
		kind = "Valuable",
		displayName = "Glowing Sturgeon",
		tier = 1,
		goldValue = 150,
		rarity = "Epic",
		theme = "Fish",
	},
	{
		id = "Fish_AncientKoi",
		kind = "Valuable",
		displayName = "Ancient Koi",
		tier = 1,
		goldValue = 300,
		rarity = "Legendary",
		theme = "Fish",
	},
}

return items
