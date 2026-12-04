--!strict
-- 0.47 E closure (OB-E-20): the authored site counters that sell the three
-- D field kit items (bible Chapters/0.47C Vendors.json bindings, the same rows
-- as Special_Acquisition_80 "vendor" sources). Data only; SiteCounterService
-- builds a counter only where its authored site is built (the "<site>.work"
-- anchor from Util/ExploreWorld), in the site's `room`; no other place sells
-- these items (the Tavern Vendor047 stand-in is gone, FA-0.47-02).
--   site  : bible site_id (Config/Exploration047)
--   npc   : bible npc_id (server Config/NpcRoster047): the counter's keeper.
--           While that NPC is in the map and not resting, you may also buy
--           from them in person (like a D quest giver).
--   stock : bible item_id at price_gold_candidate, quantity_per_purchase 1.
-- Bible conditions legal_vendor / stock_available / atomic_payment: buying
-- is legal (no crime, Ghosts may buy), stock follows the existing approved
-- vendor policy (ShopService: never runs out; the bible leaves restock
-- open), and gold + item settle together or not at all.
-- Behind the FieldKit047 flag (the items' own flag).
-- [DEFAULT] (0.47 autonomous design): the room (each site's service gallery),
-- Reach and the Watch rule (officers carry their issued kit, as at caravans).

export type Offer = { item: string, price: number }
export type Counter = {
	id: string, -- bible GDE.VendorBinding.*
	source: string, -- bible GDE.SpecialSource.* (Config/AcquisitionSources)
	site: string,
	room: string,
	npc: string,
	stock: { Offer },
}

local counters: { Counter } = {
	{
		-- "Buy from harbor supply counter" (Saltwake Net Shop, Salt Harbor)
		id = "GDE.VendorBinding.HarborSignalChalk",
		source = "GDE.SpecialSource.GdeItemHarborsignalchalk",
		site = "GDE.Site.H.D05.2",
		room = "service_gallery",
		npc = "GDE.NPC.H.D05.1",
		stock = { { item = "GDE.Item.HarborSignalChalk", price = 22 } },
	},
	{
		-- "Purchase from inspection supplies" (Bondwake Seal Office, Bonded Wharf)
		id = "GDE.VendorBinding.CargoInspectionLens",
		source = "GDE.SpecialSource.GdeItemCargoinspectionlens",
		site = "GDE.Site.S.D03.2",
		room = "service_gallery",
		npc = "GDE.NPC.S.D03.1",
		stock = { { item = "GDE.Item.CargoInspectionLens", price = 153 } },
	},
	{
		-- "Purchase from authorized lock maintenance supplier" (Horizonward Test Bench, Horizon Lock)
		id = "GDE.VendorBinding.AnchorAlignmentPlumb",
		source = "GDE.SpecialSource.GdeItemAnchoralignmentplumb",
		site = "GDE.Site.A.D08.2",
		room = "service_gallery",
		npc = "GDE.NPC.A.D08.1",
		stock = { { item = "GDE.Item.AnchorAlignmentPlumb", price = 1350 } },
	},
	{
		-- 0.47 F closure (OB-F-60): the M.D03 laboratory supply counter's research
		-- specimen record (bible Vendors.json; input of GDE.Research.008 / 057).
		-- Its Tavern Vendor047 stand-in is gone (FA-0.47-02).
		id = "GDE.VendorBinding.ThermalWitnessStrip",
		source = "GDE.SpecialSource.GdeItemThermalwitnessstrip",
		site = "GDE.Site.M.D03.2",
		room = "service_gallery",
		npc = "GDE.NPC.M.D03.1",
		stock = { { item = "GDE.Item.ThermalWitnessStrip", price = 252 } },
	},
}

local byId: { [string]: Counter } = {}
local bySite: { [string]: Counter } = {}
local byItem: { [string]: Counter } = {}
for _, counter in counters do
	assert(not byId[counter.id] and not bySite[counter.site], `Duplicate site counter {counter.id}`)
	for _, offer in counter.stock do
		assert(offer.price > 0 and offer.price % 1 == 0, `Bad price on {offer.item}`)
		byItem[offer.item] = counter
		table.freeze(offer)
	end
	table.freeze(counter.stock)
	byId[counter.id] = table.freeze(counter) :: Counter
	bySite[counter.site] = counter
end

return table.freeze({
	Flag = "FieldKit047",
	List = table.freeze(counters),
	ById = table.freeze(byId),
	BySite = table.freeze(bySite),
	ByItem = table.freeze(byItem), -- item -> the counter that sells it
	Reach = 10, -- studs from the counter (or its keeper) [DEFAULT]
	MaxStock = 8, -- remote range check on the offer index
})
