--!strict
-- Shop price lists (DESIGN §7 "Buying"). Prices are in banked gold.
--
-- Tavern: every tier, expensive. (The home shop in the Neighborhood will be
-- cheaper and gated by house tier; it gets its own list here later.)
--
-- Shops never sell Valuables, and merchants only buy Valuables, so there is
-- no buy-here-sell-there loop. Bought items are normal (not bound) and count
-- toward gear score.

export type Offer = { templateId: string, price: number }

local tavern: { Offer } = {
	-- [DEFAULT] all prices
	-- Spells
	{ templateId = "Spell_Fireball", price = 150 },
	{ templateId = "Spell_FrostBolt", price = 150 },
	-- Armor (1 plate per tier)
	{ templateId = "Armor_ApprenticeRobe", price = 120 },
	{ templateId = "Armor_BattlemageCoat", price = 450 },
	{ templateId = "Armor_ArchmageMantle", price = 1500 },
	{ templateId = "Armor_VoidAegis", price = 4500 },
	-- Bags
	{ templateId = "Bag_Pouch", price = 60 },
	{ templateId = "Bag_Satchel", price = 150 },
	{ templateId = "Bag_Rucksack", price = 500 },
	-- Consumable spells
	{ templateId = "Scroll_MinorHeal", price = 45 },
	{ templateId = "Scroll_GreaterHeal", price = 130 },
	{ templateId = "Scroll_MendPlate", price = 60 },
}

-- offerId = templateId (one offer per item per shop)
local tavernById: { [string]: Offer } = {}
for _, offer in tavern do
	assert(not tavernById[offer.templateId], `Duplicate Tavern offer {offer.templateId}`)
	assert(offer.price > 0 and offer.price % 1 == 0, `Bad price on {offer.templateId}`)
	tavernById[offer.templateId] = table.freeze(offer)
end

return table.freeze({
	Tavern = table.freeze(tavern),
	TavernById = table.freeze(tavernById),
})
