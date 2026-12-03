--!strict
-- Consumable scrolls carried in the bag (DESIGN §6). Field meanings: Config/Items (init).

local Types = require(script.Parent.Types)

local items: { Types.ItemTemplate } = {
	-- Consumable spells (single use, carried in the bag) [DEFAULT values]
	{
		id = "Scroll_MendPlate",
		kind = "Consumable",
		displayName = "Mend Plate Scroll",
		tier = 1,
		goldValue = 20,
		consumable = { effect = "Plate", amount = 1, castTime = 3 }, -- 0.46 M5.12 [DEFAULT] 3 s repair
	},
	{
		id = "Scroll_MinorHeal",
		kind = "Consumable",
		displayName = "Minor Heal Scroll",
		tier = 1,
		goldValue = 15,
		consumable = { effect = "Heal", amount = 35, castTime = 0.5, overTime = true }, -- 0.46 M5.13 [DEFAULT]
	},
	{
		id = "Scroll_GreaterHeal",
		kind = "Consumable",
		displayName = "Greater Heal Scroll",
		tier = 2,
		goldValue = 45,
		consumable = { effect = "Heal", amount = 75, castTime = 0.5, overTime = true }, -- 0.46 M5.13 [DEFAULT]
	},
}

return items
