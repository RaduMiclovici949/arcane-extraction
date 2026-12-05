--!strict
-- 0.47 Chapter C ECONOMY: C03 rarity / provenance (forced rare drop +
-- certificate, boss-pool eligibility, noncombat flex, appraisal, economic
-- source graph, announcement privacy), C04 vendors + quiet-server
-- affordability model, C05 commercial gating. Docs: docs/audits/0.47/C/ECONOMY.md.

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local ServerUtil = "ServerScriptService/Server/Util/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Jackpots = Runtime.require(Shared .. "Config/Jackpots")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Settings = Runtime.require(Shared .. "Config/Settings")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Products = Runtime.require(Shared .. "Config/Products")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local BossPools = Runtime.require(Shared .. "Config/BossPools")
	local EarningRoutes = Runtime.require(Shared .. "Config/EarningRoutes")
	local Provenance = Runtime.require(Shared .. "Util/Provenance")
	local RareFlex = Runtime.require(Shared .. "Util/RareFlex")
	local Appraisal = Runtime.require(Shared .. "Util/Appraisal")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local LootRoll = Runtime.require(ServerUtil .. "LootRoll")
	local BossJackpot = Runtime.require(ServerUtil .. "BossJackpot")
	local Announce = Runtime.require(ServerUtil .. "Announce")
	local EconomyModel = Runtime.require(ServerUtil .. "EconomyModel")

	-- a Random stand-in that returns `values` in order (then 0)
	local function fixed(values: { number }): any
		local i = 0
		return {
			NextNumber = function()
				i += 1
				return values[i] or 0
			end,
		}
	end

	local function jackpotIds(): { string }
		local out = {}
		for id, template in Items do
			if template.theme == "Jackpot" then
				table.insert(out, id)
			end
		end
		table.sort(out)
		return out
	end

	local function deepEqual(a: any, b: any): boolean
		if type(a) ~= "table" or type(b) ~= "table" then
			return a == b
		end
		for k, v in a do
			if not deepEqual(v, b[k]) then
				return false
			end
		end
		for k in b do
			if a[k] == nil then
				return false
			end
		end
		return true
	end

	local function deepCopy(t: any): any
		if type(t) ~= "table" then
			return t
		end
		local out = {}
		for k, v in t do
			out[k] = deepCopy(v)
		end
		return out
	end

	describe("C03 | forced rare drop and its certificate", function()
		it("a forced major draw yields the tier's Divine and one certificate from the uid", function()
			local won = LootRoll.rollJackpot(fixed({ 0.0019, 0 }), 2)
			expect(won).toBe("Val_TidecallerCrown")
			local item: any = { uid = "seed-uid-1", id = won, tier = 2 }
			expect(Provenance.stamp(item, "Finder", 1000, "Silverport")).toBe(true)
			expect(item.pv.n).toBe(Provenance.number("seed-uid-1"))
			expect(item.pv.o).toBe("Finder")
			-- a certificate is never re-issued or replaced
			expect(Provenance.stamp(item, "Other", 2000, "Elsewhere")).toBe(false)
			expect(item.pv.o).toBe("Finder")
			-- the flex reads the same number: no second serial authority
			local pick = RareFlex.best({ item })
			expect(pick and pick.number).toBe(item.pv.n)
		end)
		it("source risk rates are the 0.46 defaults (no per-item weight overrides them)", function()
			expect(Jackpots.Rates.legal.Mythical).toBe(0.001)
			expect(Jackpots.Rates.legal.Divine).toBe(0)
			expect(Jackpots.Rates.major.Mythical).toBe(1.8)
			expect(Jackpots.Rates.major.Divine).toBe(0.2)
			for _, id in jackpotIds() do
				expect(`{id} {Items[id].weight == nil and Items[id].dropWeight == nil}`).toBe(`{id} true`)
			end
		end)
	end)

	describe("C03 | boss pools (source interface for Chapter E)", function()
		it("one pool per region, major source, region tier, no own rates", function()
			expect(#BossPools.List).toBe(#Regions.List)
			for _, pool in BossPools.List do
				local region = Regions.ById[pool.region]
				expect(region ~= nil).toBe(true)
				expect(pool.tier).toBe(region.tier)
				expect(pool.source).toBe("major")
				expect(Jackpots.Rates[pool.source] ~= nil).toBe(true)
				expect((pool :: any).rates).toBeNil()
			end
		end)
		it("each eligible participant gets exactly one draw; others none", function()
			expect(BossJackpot.drawCount({ 1, 2, 2, 3, 1 })).toBe(3)
			-- every draw hits Divine: 3 unique eligible users -> 3 winners
			local always = fixed({ 0.0019, 0, 0.0019, 0, 0.0019, 0, 0.0019, 0, 0.0019, 0 })
			local bonus = BossJackpot.bonus("BossPool.H", { 1, 2, 2, 3 }, always)
			local count = 0
			for userId, won in bonus do
				count += 1
				expect(Items[won].theme).toBe("Jackpot")
				expect(userId ~= "4").toBe(true)
			end
			expect(count).toBe(3)
			-- a miss gives nothing
			expect(next(BossJackpot.bonus("BossPool.A", { 7 }, fixed({ 0.5 })))).toBeNil()
		end)
		it("the receipt key is the existing activity award key (no new receipt authority)", function()
			expect(BossJackpot.receiptKey("g-1")).toBe("activity:g-1")
			local source = fs.readFile("src/server/Services/Common/ActivityAwardService.luau")
			expect(string.find(source, '"activity:" .. guid', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("C03 | noncombat rare flex", function()
		local mythical, divine = nil, nil
		for _, id in jackpotIds() do
			local rarity = ItemRules.rarityOf({ id = id })
			if rarity == "Mythical" and not mythical then
				mythical = id
			elseif rarity == "Divine" and not divine then
				divine = id
			end
		end
		it("shows only in safe hubs, with the flag on and the owner's pref on", function()
			expect(RareFlex.allowed("Tavern", true, true)).toBe(true)
			expect(RareFlex.allowed("Neighborhood", true, nil)).toBe(true)
			expect(RareFlex.allowed("Map", true, true)).toBe(false)
			expect(RareFlex.allowed("Tavern", false, true)).toBe(false)
			expect(RareFlex.allowed("Tavern", true, false)).toBe(false)
		end)
		it("picks the rarest certified item; uncertified, bound and ordinary items never show", function()
			local m: any = { uid = "m1", id = mythical, tier = 1 }
			local d: any = { uid = "d1", id = divine, tier = 1 }
			local plain: any = { uid = "p1", id = "Armor_ApprenticeRobe", tier = 1 }
			Provenance.stamp(m, "A", 100, "X")
			expect(RareFlex.best({ plain, { uid = "d0", id = divine, tier = 1 } })).toBeNil() -- no certificate
			expect(RareFlex.best({ m, plain }).uid).toBe("m1")
			Provenance.stamp(d, "A", 200, "X")
			expect(RareFlex.best({ m, d }).uid).toBe("d1")
			d.bound = true
			expect(RareFlex.best({ m, d }).uid).toBe("m1")
			local line = RareFlex.label(RareFlex.best({ m }) :: any)
			expect(string.find(line, m.pv.n, 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("C03 | appraisal (gold sink, changes nothing)", function()
		it("the fee is bounded and bound items are refused", function()
			expect(Appraisal.fee({ id = "Armor_ApprenticeRobe" })).toBe(Appraisal.Base)
			for _, id in jackpotIds() do
				local fee = Appraisal.fee({ id = id, c = "P" })
				expect(fee >= Appraisal.Base and fee <= Appraisal.Max).toBe(true)
			end
			expect(Appraisal.refusal({ id = "Armor_ApprenticeRobe", bound = true })).toBe("Appraisal.Bound")
			expect(Appraisal.refusal({ id = "No_Such_Item" })).toBe("Appraisal.Unknown")
			expect(Appraisal.refusal({ id = "Armor_ApprenticeRobe" })).toBeNil()
		end)
		it("the report uses the open rules and leaves the item untouched", function()
			local id = jackpotIds()[1]
			local item: any = { uid = "a1", id = id, tier = Items[id].tier, c = "W" }
			Provenance.stamp(item, "A", 100, "X")
			local before = deepCopy(item)
			local report = Appraisal.report(item)
			expect(deepEqual(before, item)).toBe(true)
			expect(report.merchantValue).toBe(ItemRules.sellPrice(item))
			expect(report.condition).toBe("Worn")
			expect(report.tradable).toBe(ItemRules.tradeBlockReason(item) == nil)
			expect(#report.certificate).toBe(#Provenance.lines(item))
			expect(report.fee).toBe(Appraisal.fee(item))
		end)
	end)

	describe("C03 | announcement privacy", function()
		it("the finder's AnnounceFinds pref picks the name or silences the announcement", function()
			expect(Announce.who("Name", "Radu")).toBe("Radu")
			expect(Announce.who(nil, "Radu")).toBe("Radu")
			expect(Announce.who("Anonymous", "Radu")).toBe("A wizard")
			expect(Announce.who("Off", "Radu")).toBeNil()
			expect(Settings.Prefs.AnnounceFinds.default).toBe("Name")
			expect((SettingsRules.validate("AnnounceFinds", "Bogus", {}))).toBe(false)
			expect((SettingsRules.validate("AnnounceFinds", "Off", {}))).toBe(true)
		end)
		it("both announcement paths read the pref", function()
			for _, path in
				{
					"src/server/Services/Map/LootService.luau",
					"src/server/Services/Common/AnnounceService.luau",
				}
			do
				local source = fs.readFile(path)
				expect(`{path} {string.find(source, "Announce.who(", 1, true) ~= nil}`).toBe(`{path} true`)
				expect(`{path} {string.find(source, "AnnounceFinds", 1, true) ~= nil}`).toBe(`{path} true`)
			end
		end)
	end)

	describe("C03/C04 | economic source graph", function()
		it("every route is owned by an existing service", function()
			for _, route in EarningRoutes.List do
				local path = `src/server/Services/{route.folder}/{route.service}.luau`
				expect(`{route.id} {fs.isFile(path)}`).toBe(`{route.id} true`)
			end
		end)
		it("a quiet server has a legal source and a sink; Watch income needs real criminals", function()
			expect(#EconomyModel.routes("legal", true) > 0).toBe(true)
			expect(#EconomyModel.routes("sink", true) > 0).toBe(true)
			expect(#EconomyModel.routes("watch", true)).toBe(0)
		end)
		it("every Jackpot-theme valuable has a placed source, an exit, and no shop that sells it", function()
			local sold: { [string]: boolean } = {}
			for _, list in { Shops.listFor("Tavern", true), Shops.listFor("Home", true) } do
				for _, offer in list do
					sold[offer.templateId] = true
				end
			end
			local risky = 0
			for _, source in Jackpots.Sources do
				if Jackpots.Rates[source].Mythical > 0 then
					risky += 1
				end
			end
			expect(risky > 0).toBe(true)
			for _, id in jackpotIds() do
				expect(`{id} sold={sold[id] == true}`).toBe(`{id} sold=false`)
				expect(`{id} {(ItemRules.sellPrice({ id = id }) or 0) > 0}`).toBe(`{id} true`)
				if Provenance.Rarities[ItemRules.rarityOf({ id = id })] then
					-- certified collectibles may change hands (and carry their certificate)
					expect(`{id} {ItemRules.tradeBlockReason({ id = id })}`).toBe(`{id} nil`)
				end
			end
		end)
	end)

	describe("C04 | vendor stock (EconomyVendors)", function()
		it("uses existing items only, never valuables, never a buy-sell loop", function()
			for shop, list in Shops.Vendor047 do
				for _, offer in list do
					local template = Items[offer.templateId]
					expect(`{offer.templateId} {template ~= nil}`).toBe(`{offer.templateId} true`)
					expect(template.kind ~= "Valuable").toBe(true)
					expect(ItemRules.sellPrice({ id = offer.templateId })).toBeNil()
					local base = if shop == "Tavern" then Shops.TavernById else Shops.HomeById
					expect(`{offer.templateId} dup={base[offer.templateId] ~= nil}`).toBe(
						`{offer.templateId} dup=false`
					)
					for material, count in offer.materials or {} do
						expect(table.find(Crafting.Materials, material) ~= nil).toBe(true)
						expect(count > 0 and count % 1 == 0).toBe(true)
					end
				end
			end
		end)
		it("sidegrades cost more than crafting them (the craft route stays the cheap one)", function()
			local sidegrades = 0
			for _, offer in Shops.Vendor047.Tavern do
				if offer.kind == "Sidegrade" then
					sidegrades += 1
					local craft = EconomyModel.craftCost(offer.templateId)
					expect(`{offer.templateId} {craft ~= nil}`).toBe(`{offer.templateId} true`)
					expect(EconomyModel.offerCost(offer) > (craft :: number)).toBe(true)
				end
			end
			expect(sidegrades > 0).toBe(true)
		end)
		it("flag off = the 0.46 lists; on = base + vendor offers", function()
			expect(Shops.listFor("Tavern", false)).toBe(Shops.Tavern)
			expect(Shops.listFor("Home", false)).toBe(Shops.Home)
			expect(#Shops.listFor("Tavern", true)).toBe(#Shops.Tavern + #Shops.Vendor047.Tavern)
			expect(#Shops.listFor("Home", true)).toBe(#Shops.Home + #Shops.Vendor047.Home)
		end)
	end)

	describe("C04 | quiet-server loop and replacement affordability", function()
		it("the free starter kit is always there after a death", function()
			local kit = PlayerConfig.FreeClaims.StarterKit
			expect(kit.cooldown).toBe(0)
			for _, grant in kit.items do
				expect(Items[grant.templateId] ~= nil).toBe(true)
			end
		end)
		it("legal quiet-server earnings re-buy the starter-equivalent kit within the target runs", function()
			local cost = EconomyModel.starterKitCost()
			expect(cost ~= nil).toBe(true)
			local perRun = EconomyModel.legalGoldPerRun()
			expect(perRun > 0).toBe(true)
			local runs = EconomyModel.runsToAfford(cost :: number, perRun, 0)
			expect(runs).toBeAtMost(EconomyModel.TargetRuns)
			expect(EconomyModel.runsToAfford(100, 50, 100)).toBe(0)
			expect(EconomyModel.runsToAfford(100, 0, 0)).toBe(math.huge)
		end)
	end)

	describe("C05 | commercial gating stays closed", function()
		it("Monetization stays off by default and in the Gameplay profile; the new flags default off", function()
			expect(Features.Flags.Monetization.default).toBe(false)
			expect(Features.Profiles.Gameplay.Monetization).toBe(false)
			expect(Features.Flags.RareProvenance.default).toBe(false)
			expect(Features.Flags.EconomyVendors.default).toBe(false)
		end)
		it("no product id, SKU or product family was added", function()
			local pinned = {
				"ArcaneChronicle",
				"ArchiveSlot",
				"ArchmageClub",
				"BoostMastery",
				"BoostXP",
				"CosmeticAuroraDye",
				"CosmeticCometTrail",
				"CosmeticCrystalHat",
				"CosmeticMoonlitBroom",
				"CosmeticStarfallAura",
				"CosmeticStarlightCast",
				"CosmeticStarlightExit",
				"CosmeticStarlightImpact",
				"CosmeticStarlightWand",
				"DecorCrystalLamp",
				"DecorCrystalspire",
				"DecorMoonmarble",
				"DecorStoneFountain",
				"DualEarlyAccess", -- 0.47 G-dual: MOCK early access (OB-G-66)
				"ForgeRank",
				"FounderBundle",
				"GoldPack1000",
				"GoldPack5000",
				"IdentitySwitch",
				"KitT1",
				"KitT2",
				"KitT3",
				"KitT4",
				-- A08 guaranteed lineages (MOCK), approved by the founder 2026-12-05
				-- (0.3 v1.1 prices 49..1499; approved existing requirement, not new scope)
				"LineageCommon",
				"LineageDivine",
				"LineageEpic",
				"LineageLegendary",
				"LineageMythical",
				"LineageRare",
				"LineageRoll",
				"LineageUncommon",
				"MarketSlot",
				"PathRandom",
				"PathUnlock",
				"PouchSlot",
				"ResearchInstant",
				"ResearchQueue",
				"Shards100",
				"SigilBand1",
				"SigilBand2",
				"SigilBand3",
				"SigilBand4",
				"SigilPack3",
				"SpellSlot5",
				"SpellSlot6",
				"VaultExpansion",
				"VitalityHP",
				"VitalityI",
				"VitalityMP",
			}
			local skus = {}
			for _, product in Products.List do
				table.insert(skus, product.sku)
			end
			table.sort(skus)
			expect(table.concat(skus, ",")).toBe(table.concat(pinned, ","))
			local families = {
				Entitlement = true,
				Consumable = true,
				Random = true,
				Subscription = true,
				Pass = true,
				Gold = true,
				Kit = true,
				Boost = true,
				Service = true,
				Cosmetic = true,
				Decor = true,
				Bundle = true,
			}
			for _, product in Products.List do
				expect(`{product.sku} {families[product.kind] == true}`).toBe(`{product.sku} true`)
			end
		end)
		it("the 0.47 economy files touch no real purchase path", function()
			local files = {
				"src/shared/Config/BossPools.luau",
				"src/shared/Config/EarningRoutes.luau",
				"src/shared/Config/Shops.luau",
				"src/shared/Util/Appraisal.luau",
				"src/shared/Util/RareFlex.luau",
				"src/server/Util/BossJackpot.luau",
				"src/server/Util/EconomyModel.luau",
				"src/server/Services/Common/AppraisalService.luau",
				"src/server/Services/Common/RareFlexService.luau",
				"src/server/Services/Common/ShopService.luau",
				"src/client/Controllers/Tavern/AppraiserController.luau",
			}
			local forbidden =
				{ "MarketplaceService", "ProcessReceipt", "PromptProductPurchase", "ProductId", "productId", "Robux" }
			for _, path in files do
				local source = fs.readFile(path)
				for _, word in forbidden do
					expect(`{path} {word} {string.find(source, word, 1, true) ~= nil}`).toBe(`{path} {word} false`)
				end
			end
		end)
	end)
end
