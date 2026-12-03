--!strict
-- 0.46 WP16 economy: two-sided trades and gifts (SwapLedger), buy orders
-- (OrderLedger), trade rules, gold Restoration Sigils, shop rotation, mock
-- monetization (gold cap, boosts, spend limit, kits, season), v24 save.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local SwapLedger = Runtime.require(Server .. "SwapLedger")
	local OrderLedger = Runtime.require(Server .. "OrderLedger")
	local TradeLedger = Runtime.require(Server .. "TradeLedger")
	local TradeRules = Runtime.require(Server .. "TradeRules")
	local SigilRules = Runtime.require(Server .. "SigilRules")
	local MonetizationRules = Runtime.require(Server .. "MonetizationRules")
	local Entitlements = Runtime.require(Server .. "Entitlements")
	local Ascension = Runtime.require(Server .. "Ascension")
	local SaveMigrations = Runtime.require(Server .. "SaveMigrations")
	local SaveGuard = Runtime.require(Server .. "SaveGuard")
	local ShopRotation = Runtime.require(Shared .. "Util/ShopRotation")
	local PresetQuote = Runtime.require(Shared .. "Util/PresetQuote")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Season = Runtime.require(Shared .. "Config/Season")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Saves = require("./fixtures/Saves")

	local function save(gold: number, stash: { any }?): any
		return {
			Gold = gold,
			Level = 10,
			Stash = stash or {},
			Trades = {
				Escrow = {},
				Applied = {},
				Open = {},
				Orders = {},
				Gifts = { Day = 0, Count = 0 },
				Searches = {},
			},
		}
	end
	local function wand(uid: string): any
		return { uid = uid, id = "Wand_Oak", tier = 1 }
	end
	local function count(list: { any }, uid: string): number
		local n = 0
		for _, item in list do
			if item.uid == uid then
				n += 1
			end
		end
		return n
	end

	describe("0.46 WP16 | GC.F.7 / M6.G6 two-sided direct trade (SwapLedger)", function()
		it("both sides move exactly once: items and gold change hands, nothing duplicates", function()
			local store = TradeLedger.memoryStore()
			local a, b = save(500, { wand("a1") }), save(100, { wand("b1"), wand("b2") })
			local offerA = SwapLedger.snapshot(a, { "a1" }, 200)
			local offerB = SwapLedger.snapshot(b, { "b1", "b2" }, 0)
			expect(SwapLedger.open(store, "s1", 1, 2, offerA, offerB, 1000) ~= nil).toBe(true)
			expect(SwapLedger.escrow(store, a, 1, "s1")).toBe(true)
			expect(SwapLedger.escrow(store, b, 2, "s1")).toBe(true)
			expect(a.Gold).toBe(300)
			expect(SwapLedger.commit(store, "s1")).toBe(true)
			for _ = 1, 3 do -- replays change nothing
				SwapLedger.sync(store, a, 1, "s1", 1001)
				SwapLedger.sync(store, b, 2, "s1", 1001)
			end
			expect(count(a.Stash, "b1") + count(a.Stash, "b2")).toBe(2)
			expect(count(a.Stash, "a1")).toBe(0)
			expect(count(b.Stash, "a1")).toBe(1)
			expect(#a.Trades.Escrow + #b.Trades.Escrow).toBe(0)
			expect(a.Gold).toBe(300)
			expect(b.Gold).toBe(300)
		end)
		it("a changed offer fails the escrow and a cancel returns everything", function()
			local store = TradeLedger.memoryStore()
			local a, b = save(0, { wand("a1") }), save(0, { wand("b1") })
			local offerA = SwapLedger.snapshot(a, { "a1" }, 0)
			local offerB = SwapLedger.snapshot(b, { "b1" }, 0)
			SwapLedger.open(store, "s2", 1, 2, offerA, offerB, 1000)
			expect(SwapLedger.escrow(store, a, 1, "s2")).toBe(true)
			b.Stash[1].tier = 2 -- not the instance the other player saw
			expect(SwapLedger.escrow(store, b, 2, "s2")).toBe(false)
			expect(SwapLedger.cancel(store, "s2")).toBe(true)
			SwapLedger.sync(store, a, 1, "s2", 1001)
			SwapLedger.sync(store, b, 2, "s2", 1001)
			expect(count(a.Stash, "a1")).toBe(1)
			expect(#a.Trades.Escrow).toBe(0)
			expect(count(b.Stash, "b1")).toBe(1)
		end)
		it("a crash before the commit: the stale pending swap is cancelled and escrow comes back", function()
			local store = TradeLedger.memoryStore()
			local a, b = save(50, { wand("a1") }), save(0, {})
			SwapLedger.open(
				store,
				"s3",
				1,
				2,
				SwapLedger.snapshot(a, { "a1" }, 50),
				SwapLedger.snapshot(b, {}, 0),
				1000
			)
			SwapLedger.escrow(store, a, 1, "s3")
			expect(SwapLedger.sync(store, a, 1, "s3", 1050)).toBe(false) -- still pending
			expect(SwapLedger.sync(store, a, 1, "s3", 1000 + SwapLedger.StaleSeconds + 1)).toBe(true)
			expect(count(a.Stash, "a1")).toBe(1)
			expect(a.Gold).toBe(50)
		end)
		it("a lost escrow (crash before saving) still gives up its side on commit, never twice", function()
			local store = TradeLedger.memoryStore()
			local a, b = save(0, { wand("a1") }), save(0, { wand("b1") })
			SwapLedger.open(
				store,
				"s4",
				1,
				2,
				SwapLedger.snapshot(a, { "a1" }, 0),
				SwapLedger.snapshot(b, { "b1" }, 0),
				1
			)
			SwapLedger.escrow(store, b, 2, "s4")
			-- a's escrow was applied in memory but lost; the record committed
			store.update("swap:s4", function(r)
				r.state = "Accepted"
				return r
			end)
			SwapLedger.sync(store, a, 1, "s4", 2)
			SwapLedger.sync(store, b, 2, "s4", 2)
			expect(count(a.Stash, "a1")).toBe(0)
			expect(count(a.Stash, "b1")).toBe(1)
			expect(count(b.Stash, "a1")).toBe(1)
		end)
		it("offers refuse bound, locked and ordinary items, too many items and missing gold", function()
			local s = save(10, { { uid = "k", id = "Wand_Oak", tier = 1, bound = true }, wand("w") })
			expect(SwapLedger.offerProblem(s, { "k" }, 0) ~= nil).toBe(true)
			expect(SwapLedger.offerProblem(s, { "w" }, 11) ~= nil).toBe(true)
			expect(SwapLedger.offerProblem(s, { "w", "w" }, 0) ~= nil).toBe(true)
			expect(SwapLedger.offerProblem(s, { "w" }, 10)).toBeNil()
		end)
	end)

	describe("0.46 WP16 | GC.F.5 buy orders (OrderLedger)", function()
		it("funds are held first; the oldest order fills with the exact item; the seller is paid minus tax", function()
			local store = TradeLedger.memoryStore()
			local buyer, seller = save(1000), save(0, { wand("w1") })
			local record = OrderLedger.place(store, buyer, 1, "o1", "Wand_Oak", nil, 300, 15, 100)
			expect(record ~= nil).toBe(true)
			expect(buyer.Gold).toBe(700)
			local ok = OrderLedger.fill(store, seller, 2, "o1", "w1", 200)
			expect(ok).toBe(true)
			expect(seller.Gold).toBe(285)
			expect(count(seller.Stash, "w1") + count(seller.Trades.Escrow, "w1")).toBe(0)
			for _ = 1, 2 do
				OrderLedger.sync(store, buyer, 1, "o1", 300)
			end
			expect(count(buyer.Stash, "w1")).toBe(1)
			expect(buyer.Gold).toBe(700) -- spent, never refunded
			expect(buyer.Trades.Orders.o1).toBeNil()
		end)
		it("cancel refunds unspent funds once; a filled order can't be cancelled", function()
			local store = TradeLedger.memoryStore()
			local buyer = save(500)
			OrderLedger.place(store, buyer, 1, "o2", "Wand_Oak", nil, 200, 10, 100)
			expect(OrderLedger.cancel(store, buyer, 1, "o2", 150)).toBe(true)
			OrderLedger.sync(store, buyer, 1, "o2", 160)
			expect(buyer.Gold).toBe(500)
			expect(OrderLedger.cancel(store, buyer, 1, "o2", 170)).toBe(false)
			expect(buyer.Gold).toBe(500)
		end)
		it("expired orders refund; wrong items, own orders and too little gold are refused", function()
			local store = TradeLedger.memoryStore()
			local buyer = save(100, { wand("mine") })
			expect((OrderLedger.place(store, buyer, 1, "x", "Wand_Oak", nil, 101, 5, 0))).toBeNil()
			OrderLedger.place(store, buyer, 1, "o3", "Wand_Oak", nil, 100, 5, 0)
			expect((OrderLedger.fill(store, buyer, 1, "o3", "mine", 10))).toBe(false)
			local seller = save(0, { { uid = "r", id = "Wand_Willow", tier = 1 } })
			expect((OrderLedger.fill(store, seller, 2, "o3", "r", 10))).toBe(false)
			OrderLedger.sync(store, buyer, 1, "o3", OrderLedger.Hours * 3600 + 1)
			expect(buyer.Gold).toBe(100)
		end)
		it("a refused fill returns the item to the seller at once", function()
			local store = TradeLedger.memoryStore()
			local buyer, seller = save(100), save(0, { wand("w") })
			OrderLedger.place(store, buyer, 1, "o4", "Wand_Oak", nil, 100, 5, 0)
			local ok = OrderLedger.fill(store, seller, 2, "o4", "w", 10, function()
				return false -- the save didn't confirm
			end)
			expect(ok).toBe(false)
			expect(count(seller.Stash, "w")).toBe(1)
			expect(#seller.Trades.Escrow).toBe(0)
		end)
		it("at most five open orders per buyer", function()
			local store = TradeLedger.memoryStore()
			local buyer = save(10000)
			for i = 1, OrderLedger.MaxOpen do
				expect(OrderLedger.place(store, buyer, 1, `m{i}`, "Wand_Oak", nil, 10, 1, 0) ~= nil).toBe(true)
			end
			expect((OrderLedger.place(store, buyer, 1, "m6", "Wand_Oak", nil, 10, 1, 0))).toBeNil()
		end)
	end)

	describe("0.46 WP16 | trade rules: listings, gifts, privacy, warnings (M6.G2, GC.F.8, FD42.55, GC.F.11)", function()
		it("M6.G2: 3 free, +1 at levels 20/40/60/80, paid slots, never above 10", function()
			expect(TradeRules.listingSlots(5, 0)).toBe(3)
			expect(TradeRules.listingSlots(45, 0)).toBe(5)
			expect(TradeRules.listingSlots(100, 3)).toBe(10)
			expect(TradeRules.listingSlots(100, 9)).toBe(10)
		end)
		it("GC.F.8: level 5+, three a day, low value, never paid or bound items", function()
			local gifts = { Day = 0, Count = 0 }
			local item = wand("g")
			expect(TradeRules.giftProblem(4, gifts, 86400 * 10, item, 100) ~= nil).toBe(true)
			expect(TradeRules.giftProblem(5, gifts, 86400 * 10, item, 100)).toBeNil()
			expect(TradeRules.giftProblem(5, gifts, 86400 * 10, item, 501) ~= nil).toBe(true)
			expect(TradeRules.giftProblem(5, gifts, 86400 * 10, { uid = "p", id = "Wand_Oak", paid = true }, 10) ~= nil).toBe(
				true
			)
			for _ = 1, 3 do
				TradeRules.countGift(gifts, 86400 * 10)
			end
			expect(TradeRules.giftProblem(5, gifts, 86400 * 10, item, 100) ~= nil).toBe(true)
			expect(TradeRules.giftProblem(5, gifts, 86400 * 11, item, 100)).toBeNil() -- a new day
		end)
		it("FD42.55: Everyone / Friends / Nobody", function()
			expect(TradeRules.allows("Everyone", false)).toBe(true)
			expect(TradeRules.allows("Friends", false)).toBe(false)
			expect(TradeRules.allows("Friends", true)).toBe(true)
			expect(TradeRules.allows("Nobody", true)).toBe(false)
		end)
		it("GC.F.11: warns about lopsided, empty and just-changed offers; flags (never punishes) collusion", function()
			local w = TradeRules.warnings(900, 100, 2, true)
			expect(#w).toBe(2)
			expect(#TradeRules.warnings(100, 0, nil, true)).toBe(1)
			expect(#TradeRules.warnings(100, 100, 30, false)).toBe(1) -- the stranger reminder
			expect(TradeRules.collusionFlag(5000, 0)).toBe(true)
			expect(TradeRules.collusionFlag(500, 0)).toBe(false)
		end)
	end)

	describe("0.46 WP16 | M6.S1 gold Restoration Sigils, FB.15", function()
		it("gold price = ceil(30 % of the covered appraisal); appraisal = max(replacement, valuation)", function()
			local appraisal = SigilRules.appraise(
				{ wand("a"), { uid = "b", id = "Wand_Oak", bound = true } },
				function()
					return 200
				end,
				function()
					return 50
				end
			)
			expect(appraisal).toBe(200)
			local cover, price = SigilRules.goldQuote(appraisal)
			expect(cover).toBe(200)
			expect(price).toBe(60)
			expect(select(2, SigilRules.goldQuote(1001))).toBe(301)
			expect(select(1, SigilRules.goldQuote(1e6))).toBe(SigilRules.MaxCover)
			expect(select(2, SigilRules.goldQuote(0))).toBe(0)
		end)
		it("each bought credit covers its own appraisal; Robux bands are worth 60/195/600/1800 gold", function()
			expect(SigilRules.nextCover({ { Cover = 300, Gold = true } }, 1000)).toBe(300)
			expect(SigilRules.nextCover({}, 1000)).toBe(1000)
			local worth = {}
			for _, band in SigilRules.Bands do
				table.insert(worth, select(2, SigilRules.goldQuote(band)))
			end
			expect(worth[1]).toBe(60)
			expect(worth[2]).toBe(195)
			expect(worth[3]).toBe(600)
			expect(worth[4]).toBe(1800)
			for i = 1, 4 do
				expect(Products.BySku[`SigilBand{i}`].cover).toBe(SigilRules.Bands[i])
			end
		end)
		it("FB.15: Ascension removes gold-bought credits and keeps paid / earned ones", function()
			local data = Saves.ByVersion[24]()
			data.Sigils.Credits = 3
			data.Sigils.Armed = true
			data.Sigils.Bought = { { Cover = 300, Gold = true }, { Cover = 650, Gold = false } }
			data.Ascension.Rank, data.Ascension.Lineage = 0, 0
			Ascension.apply(data, 1)
			expect(data.Sigils.Credits).toBe(2)
			expect(#data.Sigils.Bought).toBe(1)
			expect(data.Sigils.Bought[1].Gold).toBe(false)
		end)
	end)

	describe("0.46 WP16 | M6.7 shop rotation", function()
		local function tierOf(offer: any)
			local template = Items[offer.templateId]
			return offer.templateId, template and template.tier
		end
		it("essentials are always in stock; the rest rotates by window; client and server agree", function()
			local seenOut = false
			for window = 0, 30 do
				local now = window * ShopRotation.WindowSeconds + 60
				local stock = ShopRotation.list(Shops.Tavern, tierOf, now)
				local inStock = {}
				for _, offer in stock do
					inStock[offer.templateId] = true
				end
				for id in ShopRotation.Essentials do
					expect(inStock[id]).toBe(true)
				end
				for _, offer in Shops.Tavern do
					local id, tier = tierOf(offer)
					expect(ShopRotation.available(id, tier, now)).toBe(inStock[id] == true)
					if not inStock[id] then
						seenOut = true
					end
				end
			end
			expect(seenOut).toBe(true)
		end)
		it("tier-1 tomes never rotate out; a buy just after the change still counts", function()
			for _, offer in Shops.Tavern do
				local id, tier = tierOf(offer)
				if string.sub(id, 1, 6) == "Spell_" and tier == 1 then
					expect(ShopRotation.essential(id, tier)).toBe(true)
				end
			end
			for _, offer in Shops.Tavern do
				local id, tier = tierOf(offer)
				if ShopRotation.inWindow(id, tier, 4) and not ShopRotation.inWindow(id, tier, 5) then
					expect(ShopRotation.available(id, tier, 5 * ShopRotation.WindowSeconds + 5)).toBe(true)
					expect(ShopRotation.available(id, tier, 5 * ShopRotation.WindowSeconds + 60)).toBe(false)
					break
				end
			end
		end)
	end)

	describe("0.46 WP16 | FD42.30.b preset buy-missing quote", function()
		local function tierOf(id: string)
			return Items[id] and Items[id].tier
		end
		it("prices in-stock Tavern pieces, lists the rest, and the version changes with stock", function()
			local now = 3 * ShopRotation.WindowSeconds + 100
			local quote = PresetQuote.quote({ "Armor_ApprenticeRobe", "NoSuchItem" }, Shops.TavernById, tierOf, now)
			expect(#quote.lines).toBe(1)
			expect(quote.total).toBe(Shops.TavernById.Armor_ApprenticeRobe.price)
			expect(quote.unavailable[1]).toBe("NoSuchItem")
			local again = PresetQuote.quote({ "Armor_ApprenticeRobe", "NoSuchItem" }, Shops.TavernById, tierOf, now + 5)
			expect(again.version).toBe(quote.version)
			local later = PresetQuote.quote(
				{ "Armor_ApprenticeRobe" },
				Shops.TavernById,
				tierOf,
				now + ShopRotation.WindowSeconds
			)
			expect(later.version ~= quote.version).toBe(true)
		end)
	end)

	describe("0.46 WP16 | mock monetization (M6.3, M12.4-M12.13, A22, A23)", function()
		local policy = { purchasesAllowed = true, paidRandomItemsAllowed = true }
		it("M6.3: 10,000 paid gold per rolling 7 days across all packs", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "r1", "GoldPack5000", policy, 1000)).toBe("Granted")
			expect(Entitlements.fulfil(state, "r2", "GoldPack5000", policy, 2000)).toBe("Granted")
			expect(Entitlements.fulfil(state, "r3", "GoldPack1000", policy, 3000)).toBe("Rejected")
			expect(Entitlements.fulfil(state, "r4", "GoldPack1000", policy, 1000 + 7 * 86400)).toBe("Granted")
			expect(state.Balances.Gold).toBe(11000)
		end)
		it("M12.5: one boost of each kind, no stacking, time runs only while online, inside the caps", function()
			local state = Entitlements.newState()
			expect(Entitlements.fulfil(state, "b1", "BoostXP", policy, 1)).toBe("Granted")
			expect(Entitlements.fulfil(state, "b2", "BoostXP", policy, 2)).toBe("Rejected")
			local xp, mastery = MonetizationRules.extras(state, 10)
			expect(xp).toBe(0.25)
			expect(mastery).toBe(0)
			MonetizationRules.tickBoosts(state, 3600)
			expect(select(1, MonetizationRules.extras(state, 10))).toBe(0)
			expect(Entitlements.fulfil(state, "b3", "BoostXP", policy, 3)).toBe("Granted")
		end)
		it("A23: the club gives +10 % XP and +5 % mastery only while active", function()
			local state = Entitlements.newState()
			Entitlements.fulfil(state, "c1", "ArchmageClub", policy, 100)
			local xp, mastery = MonetizationRules.extras(state, 200)
			expect(xp).toBeNear(0.10, 1e-9)
			expect(mastery).toBeNear(0.05, 1e-9)
			expect(select(1, MonetizationRules.extras(state, 100 + 31 * 86400))).toBe(0)
		end)
		it("M12.13: the 30-day spending limit refuses what would pass it", function()
			local state = Entitlements.newState()
			Entitlements.fulfil(state, "s1", "KitT2", policy, 100)
			local spent = MonetizationRules.spentLast30(state.History, 200)
			expect(spent).toBe(Products.BySku.KitT2.displayPrice)
			expect(MonetizationRules.spendAllowed(250, spent, 99)).toBe(false)
			expect(MonetizationRules.spendAllowed(0, spent, 99)).toBe(true)
		end)
		it(
			"M12.4 / M12.9 / M12.10: kits list real items; cosmetics have no stats; the founder bundle isn't sold",
			function()
				for _, product in Products.List do
					for _, templateId in product.items or {} do
						expect(Items[templateId] ~= nil).toBe(true)
					end
					if product.kind == "Cosmetic" then
						local id = string.sub(product.grants, #"Cosmetic_" + 1)
						expect(Cosmetics[id] ~= nil and Cosmetics[id].paid).toBe(true)
					end
					for _, id in product.contents or {} do
						expect(Cosmetics[id] ~= nil).toBe(true)
					end
				end
				local state = Entitlements.newState()
				expect(Entitlements.fulfil(state, "f1", "FounderBundle", policy, 1)).toBe("Rejected")
				expect(Entitlements.fulfil(state, "k1", "CosmeticCometTrail", policy, 1)).toBe("Granted")
				expect(Entitlements.fulfil(state, "k2", "CosmeticCometTrail", policy, 2)).toBe("Rejected")
			end
		)
		it("A22: 30 levels x 100 XP, a 7-day claim grace, rewards are cosmetics / consumables / gold only", function()
			expect(Season.level(0)).toBe(0)
			expect(Season.level(250)).toBe(2)
			expect(Season.level(99999)).toBe(30)
			expect(Season.claimable(Season.endsAt() + 6 * 86400)).toBe(true)
			expect(Season.claimable(Season.endsAt() + 8 * 86400)).toBe(false)
			for _, track in { Season.Free, Season.Premium } do
				for _, reward in track do
					for key in reward do
						expect(key == "gold" or key == "items" or key == "cosmetic" or key == "essence").toBe(true)
					end
					if reward.cosmetic then
						expect(Cosmetics[reward.cosmetic] ~= nil).toBe(true)
					end
				end
			end
		end)
	end)

	describe("0.46 WP16 | save v24", function()
		it("v23 saves gain Sigils.Bought, buy orders, gift counter, searches and privacy (write-if-absent)", function()
			local save23 = Saves.ByVersion[23]()
			save23.Social.Privacy = { Invites = "Nobody" }
			SaveMigrations.run(save23)
			expect(save23.DataVersion).toBe(Data.Template.DataVersion)
			expect(#save23.Sigils.Bought).toBe(0)
			expect(save23.Trades.Gifts.Count).toBe(0)
			expect(save23.Social.Privacy.Invites).toBe("Nobody")
			expect(save23.Social.Privacy.Trades).toBe("Everyone")
			expect((SaveGuard.check(save23, Data.Template))).toBe("ok")
		end)
		it("malformed nested v24 records are refused", function()
			local bad = Saves.ByVersion[24]()
			bad.Sigils.Bought = { { Cover = "lots", Gold = true } }
			expect((SaveGuard.check(bad, Data.Template)) ~= "ok").toBe(true)
		end)
	end)
end
