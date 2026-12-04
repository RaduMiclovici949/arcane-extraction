--!strict
-- Shop price lists (DESIGN §7 "Buying"). Prices are in banked gold.
--
--   Tavern: every tier, expensive.
--   Home  : in the Neighborhood, cheaper, but only offers with
--           houseTier <= your house tier. Offers with `research` also need
--           that research finished (Config/Research).
--
-- Shops never sell Valuables, and merchants pay only a share
-- (MerchantSpellShare) of a tome's goldValue, far below any shop price, so
-- there is no buy-here-sell-there loop. Bought items are normal (not bound) and count
-- toward gear score.

local Spells = require(script.Parent.Spells)
local Research = require(script.Parent.Research)

export type Offer = {
	templateId: string,
	price: number,
	houseTier: number?, -- Home shop only: minimum house tier
	research: string?, -- Home shop only: research id that must be finished
	materials: { [string]: number }?, -- 0.47 C04: crafting materials also taken (a material sink)
	kind: string?, -- 0.47 C04: "Sidegrade" | "MaterialSink" | "Vendor" (economy graph, Util/EconomyModel)
	binding: string?, -- 0.47 C seams: the bible vendor binding it implements (GDE.VendorBinding.*)
}

local tavern: { Offer } = {
	-- [DEFAULT] all prices
	-- Armor (1 plate per tier)
	{ templateId = "Armor_ApprenticeRobe", price = 120 },
	{ templateId = "Armor_BattlemageCoat", price = 450 },
	{ templateId = "Armor_ArchmageMantle", price = 1500 },
	{ templateId = "Armor_VoidAegis", price = 4500 },
	-- Bags
	{ templateId = "Bag_Pouch", price = 60 },
	{ templateId = "Bag_Satchel", price = 150 },
	{ templateId = "Bag_Rucksack", price = 500 },
	{ templateId = "Bag_Bottomless", price = 3000 },
	-- Tools and draughts (UPDATE_0.2 §3.6)
	{ templateId = "Tool_Lockpick", price = 40 },
	{ templateId = "Tool_BreachCharge", price = 50 },
	{ templateId = "Draught_Mana", price = 50 },
	-- Gear with traits (UPDATE_0.2 WP2, source B) [DEFAULT]
	{ templateId = "Armor_ShadowCloak", price = 160 },
	{ templateId = "Armor_RunnersGarb", price = 160 },
	{ templateId = "Wand_Oak", price = 200 },
	{ templateId = "Wand_ApprenticeFocus", price = 200 },
	{ templateId = "Trinket_ThiefsRing", price = 180 },
	{ templateId = "Trinket_FeatherCharm", price = 180 },
	-- Consumable spells
	{ templateId = "Scroll_MinorHeal", price = 45 },
	{ templateId = "Scroll_GreaterHeal", price = 130 },
	{ templateId = "Scroll_MendPlate", price = 60 },
}

local home: { Offer } = {
	-- [DEFAULT] roughly 30% below Tavern prices
	{ templateId = "Armor_ApprenticeRobe", price = 80, houseTier = 1 },
	{ templateId = "Bag_Pouch", price = 40, houseTier = 1 },
	{ templateId = "Bag_Satchel", price = 100, houseTier = 1 },
	{ templateId = "Scroll_MinorHeal", price = 30, houseTier = 1 },
	{ templateId = "Scroll_MendPlate", price = 40, houseTier = 1 },
	{ templateId = "Armor_BattlemageCoat", price = 320, houseTier = 2 },
	{ templateId = "Bag_Rucksack", price = 350, houseTier = 2 },
	{ templateId = "Bag_Bottomless", price = 2100, houseTier = 3 },
	{ templateId = "Tool_Lockpick", price = 30, houseTier = 1 },
	{ templateId = "Tool_BreachCharge", price = 35, houseTier = 1 },
	{ templateId = "Draught_Mana", price = 35, houseTier = 1 },
	{ templateId = "Armor_ShadowCloak", price = 110, houseTier = 1 },
	{ templateId = "Armor_RunnersGarb", price = 110, houseTier = 1 },
	{ templateId = "Wand_Oak", price = 140, houseTier = 1 },
	{ templateId = "Wand_ApprenticeFocus", price = 140, houseTier = 1 },
	{ templateId = "Trinket_ThiefsRing", price = 120, houseTier = 1 },
	{ templateId = "Trinket_FeatherCharm", price = 120, houseTier = 1 },
	{ templateId = "Scroll_GreaterHeal", price = 90, houseTier = 2 },
	{ templateId = "Armor_ArchmageMantle", price = 1050, houseTier = 3 },
	{ templateId = "Armor_VoidAegis", price = 3150, houseTier = 4 },
}

-- Spell tomes are generated from Config/Spells (CONTENT_T1 §1 prices by tier):
--   Buy      : Tavern (full price) + home shop (cheaper, needs house tier = spell tier)
--   Research : home shop only, after that spell's research (Config/Research)
--   Loot / Issued : never sold
local SPELL_PRICE = { 150, 450, 1400, 4000 }
local SPELL_HOME_PRICE = { 100, 300, 950, 2800 }

local spellOffers: { Offer } = {}
local homeSpellOffers: { Offer } = {}
for spellId, spell in Spells do
	local templateId = `Spell_{spellId}`
	if spell.source == "Buy" then
		table.insert(spellOffers, { templateId = templateId, price = SPELL_PRICE[spell.tier] })
		table.insert(
			homeSpellOffers,
			{ templateId = templateId, price = SPELL_HOME_PRICE[spell.tier], houseTier = spell.tier }
		)
	elseif spell.source == "Research" then
		local research = Research.ById[spellId]
		assert(research, `Research spell {spellId} has no recipe in Config/Research`)
		table.insert(homeSpellOffers, {
			templateId = templateId,
			price = SPELL_HOME_PRICE[spell.tier],
			houseTier = research.minHouseTier,
			research = spellId,
		})
	end
end
-- Cheapest first, then by name, so shop windows list them in a stable order
local function byPrice(a: Offer, b: Offer): boolean
	if a.price ~= b.price then
		return a.price < b.price
	end
	return a.templateId < b.templateId
end
table.sort(spellOffers, byPrice)
table.sort(homeSpellOffers, byPrice)
for i, offer in spellOffers do
	table.insert(tavern, i, offer)
end
for i, offer in homeSpellOffers do
	table.insert(home, i, offer)
end

-- 0.47 C04 vendor stock (EconomyVendors flag; ShopService and the shop
-- windows add these to the lists above only while it is on). Existing item
-- ids only.
--   Sidegrade   : a trait item of a tier that until now came only from the
--                 workshop or loot, sold for MORE than crafting it costs
--                 (gold + materials at Crafting.goldPerMaterial), so the shop
--                 never undercuts the craft route and is no buy-sell loop
--                 (gear never sells to merchants).
--   MaterialSink: gold + crafting materials for a consumable not sold before.
--   Vendor      : a bible vendor binding (Vendors.json) whose GDE item is a
--                 runtime template, at its candidate price. Sold in the Tavern
--                 until Chapter D/G places the binding's site NPC; never a
--                 Valuable (shops never sell them). docs/audits/0.47/C/SEAMS.md
--                 lists the bindings that are still missing and why.
-- Every number is [DEFAULT] (0.47 autonomous design), final in 0.65.
local vendorTavern: { Offer } = {
	{
		templateId = "Armor_FirewovenRobe",
		price = 1100,
		materials = { Cloth = 4, Essence = 2 },
		kind = "Sidegrade",
	},
	{
		templateId = "Armor_FrostweaveRobe",
		price = 1100,
		materials = { Cloth = 4, Essence = 2 },
		kind = "Sidegrade",
	},
	{ templateId = "Wand_EmberStaff", price = 850, materials = { Wood = 4, Essence = 2 }, kind = "Sidegrade" },
	{ templateId = "Wand_Frostbite", price = 850, materials = { Wood = 4, Essence = 2 }, kind = "Sidegrade" },
	{ templateId = "Trinket_ManaPearl", price = 900, materials = { Metal = 2, Essence = 2 }, kind = "Sidegrade" },
	{ templateId = "Draught_Swiftness", price = 45, materials = { Glass = 1, Essence = 1 }, kind = "MaterialSink" },
	-- bible price 44 g; a tier-2 material that becomes 1 Wood at home (materials never sell)
	{
		templateId = "GDE.Item.BondingLacquer",
		price = 44,
		kind = "Vendor",
		binding = "GDE.VendorBinding.BondingLacquer",
	},
	-- 0.47 E closure (OB-D-02): the three D vendor bindings at their bible
	-- prices, sold in the Tavern until the S.D03 / A.D08 / H.D05 counters
	-- (GDE.NPC.*.1) are placed. Tools and chalk never sell to merchants.
	{
		templateId = "GDE.Item.HarborSignalChalk",
		price = 22,
		kind = "Vendor",
		binding = "GDE.VendorBinding.HarborSignalChalk",
	},
	{
		templateId = "GDE.Item.CargoInspectionLens",
		price = 153,
		kind = "Vendor",
		binding = "GDE.VendorBinding.CargoInspectionLens",
	},
	{
		templateId = "GDE.Item.AnchorAlignmentPlumb",
		price = 1350,
		kind = "Vendor",
		binding = "GDE.VendorBinding.AnchorAlignmentPlumb",
	},
	-- 0.47 E closure (OB-E-15 / OB-D-02): the three crafted field kit items
	-- (bible GDE.Recipe.003 / 005 / 006, Chapter F) as material sinks: the
	-- recipe's named inputs as their base materials, plus gold. [DEFAULT]
	-- (0.47 autonomous design); F's recipes may add a workshop route later.
	{
		templateId = "GDE.Utility.0014", -- Courtscribe Warmth Elixir: Cryostatic Salt, Frostglass Felt, Essence
		price = 60,
		materials = { Glass = 1, Cloth = 1, Essence = 1 },
		kind = "MaterialSink",
	},
	{
		templateId = "GDE.Utility.0016", -- Aldermark Clarity Tea: Lamplark Soap Root, Glass
		price = 15,
		materials = { Wood = 1, Glass = 1 },
		kind = "MaterialSink",
	},
	{
		templateId = "GDE.Utility.0017", -- Canalweft Survey Chalk: Canal Pearl Silt, Green Copper, Cloth
		price = 30,
		materials = { Gem = 1, Metal = 1, Cloth = 1 },
		kind = "MaterialSink",
	},
	-- 0.47 E special loot (FA-0.47-05): the Ringward Appraisal Lens (bible
	-- craft GDE.Recipe.004, its recipe is F) sold for gold + Glass (the
	-- recipe's base material) until F adds the recipe. A Tool: never sold back.
	{ templateId = "GDE.Utility.0015", price = 120, materials = { Glass = 2 }, kind = "MaterialSink" },
}
local vendorHome: { Offer } = {
	{
		templateId = "Draught_Swiftness",
		price = 30,
		materials = { Glass = 1, Essence = 1 },
		houseTier = 1,
		kind = "MaterialSink",
	},
}

-- offerId = templateId (one offer per item per shop)
local function index(list: { Offer }, name: string): { [string]: Offer }
	local byId: { [string]: Offer } = {}
	for _, offer in list do
		assert(not byId[offer.templateId], `Duplicate {name} offer {offer.templateId}`)
		assert(offer.price > 0 and offer.price % 1 == 0, `Bad price on {offer.templateId}`)
		byId[offer.templateId] = table.freeze(offer)
	end
	return table.freeze(byId)
end

return table.freeze({
	-- Merchants in maps buy unbound spell tomes at this share of their
	-- goldValue (CONTENT_T1 §0). Valuables pay their full goldValue.
	MerchantSpellShare = 0.3,

	Tavern = table.freeze(tavern),
	TavernById = index(tavern, "Tavern"),
	Home = table.freeze(home),
	HomeById = index(home, "Home"),

	-- 0.47 C04 (EconomyVendors flag): extra offers per shop
	VendorFlag = "EconomyVendors",
	Vendor047 = table.freeze({ Tavern = table.freeze(vendorTavern), Home = table.freeze(vendorHome) }),
	Vendor047ById = table.freeze({
		Tavern = index(vendorTavern, "Tavern 0.47"),
		Home = index(vendorHome, "Home 0.47"),
	}),
	-- The full list a shop shows: the base list, plus the 0.47 offers when on.
	listFor = function(shop: "Tavern" | "Home", vendorsOn: boolean): { Offer }
		local base = if shop == "Tavern" then tavern else home
		if not vendorsOn then
			return base
		end
		local out = table.clone(base)
		local extra: { Offer } = if shop == "Tavern" then vendorTavern else vendorHome
		for _, offer in extra do
			table.insert(out, offer)
		end
		return out
	end,
})
