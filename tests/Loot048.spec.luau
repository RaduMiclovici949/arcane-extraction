--!strict
-- 0.48 WP06 Loot, collections, museum and identity (PX02-47..56, PX03-051..060,
-- PX04-01..60; ED-0.48-02; docs/audits/0.48/LOOT.md). Pure rules (ItemCard,
-- LootPresentation, FavoriteRules, CollectionLog, MuseumRules) and the real
-- FavoriteService / BulkService / ShopService under the Lune service harness.

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
	local Shops = Runtime.require("ReplicatedStorage/Shared/Config/Shops")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local Collections = Runtime.require("ReplicatedStorage/Shared/Config/Collections047")
	local LootConfig = Runtime.require("ReplicatedStorage/Shared/Config/LootPresentation")
	local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
	local ItemCard = Runtime.require("ReplicatedStorage/Shared/Util/ItemCard")
	local LootPresentation = Runtime.require("ReplicatedStorage/Shared/Util/LootPresentation")
	local FavoriteRules = Runtime.require("ReplicatedStorage/Shared/Util/FavoriteRules")
	local CollectionLog = Runtime.require("ReplicatedStorage/Shared/Util/CollectionLog")
	local MuseumRules = Runtime.require("ReplicatedStorage/Shared/Util/MuseumRules")
	local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
	local PresetQuote = Runtime.require("ReplicatedStorage/Shared/Util/PresetQuote")
	local Spellbook = Runtime.require("ServerScriptService/Server/Util/Spellbook")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")

	local en = Strings.en
	local SECRET = "GDE.Item.TheUnbrokenTownSeal" -- an unidentified-capable 0.47 find

	local function profile(): any
		local save = Saves.ByVersion[Data.Template.DataVersion]()
		SaveMigrations.run(save)
		return save
	end

	local function flagsModule(flags: { [string]: boolean }): any
		return {
			isEnabled = function(name: string): boolean
				assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
				return flags[name] == true
			end,
			retired = function()
				return false
			end,
		}
	end

	local function load(path: string, flags: { [string]: boolean }, registry: any?): (any, any, any, any)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(4806, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local Service = Services.load(Runtime, path, env, {
			Net = net,
			FeatureFlags = flagsModule(flags),
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
		})
		if registry then
			Service:Init(registry)
		end
		return Service, player, net, fakes
	end

	describe("0.48 WP06 | item cards (PX02-47..56)", function()
		it("an unidentified item reveals nothing beyond its teaser in either layer", function()
			local item = { uid = "x1", id = SECRET, tier = 1, u = true }
			local basic = ItemCard.basic(item, { location = "Stash" })
			expect(basic.unknown).toBe(true)
			expect(basic.purpose).toBe("Unknown")
			expect(basic.name ~= Items[SECRET].displayName).toBe(true)
			local advanced = ItemCard.advanced(item, {})
			expect(advanced.hidden).toBe(true)
			expect(#advanced.stats + #advanced.modifiers + #advanced.uses + #advanced.collections).toBe(0)
			expect(advanced.origin).toBe(nil)
			expect(#ItemCard.compare(nil, item)).toBe(0)
			expect(ItemCard.matches(item, { purpose = "Collectible" }, {})).toBe(false)
			-- once identified the same item has a real purpose
			local known = { uid = "x1", id = SECRET, tier = 1 }
			expect(ItemCard.basic(known, {}).purpose ~= "Unknown").toBe(true)
			expect(ItemCard.advanced(known, {}).hidden).toBe(false)
		end)

		it("every item kind and every template has a purpose with a label", function()
			for kind, purpose in ItemCard.KindPurpose do
				expect(table.find(ItemCard.Purposes, purpose) ~= nil).toBe(true)
				expect(kind ~= nil).toBe(true)
			end
			for id, template in Items do
				if type(template) == "table" and template.kind then
					local purpose = ItemCard.purposeOf(id)
					expect(purpose ~= "Unknown").toBe(true)
				end
			end
			for _, purpose in ItemCard.Purposes do
				expect(en[`Loot.Purpose.{purpose}`] ~= nil).toBe(true)
			end
			-- the intro keepsake keeps its own purpose
			expect(ItemCard.purposeOf({ uid = "k", id = "Wand_Oak", o = "intro" })).toBe("Keepsake")
		end)

		it("every dynamic card key exists in the text tables", function()
			for _, location in { "Equipped", "Carried", "Packed", "Stash", "Storage", "Displayed", "Recovery" } do
				expect(en[`Loot.Where.{location}`] ~= nil).toBe(true)
			end
			for _, risk in { "Secure", "AtRisk", "AtRiskFree", "NextRun", "Pending" } do
				expect(en[`Loot.Risk.{risk}`] ~= nil).toBe(true)
			end
			for action in ItemCard.Irreversible do
				expect(en[`Loot.Action.{action}`] ~= nil).toBe(true)
			end
			for _, key in { "Tier", "Rarity", "Plates", "Slots", "Enhancement" } do
				expect(en[`Loot.Compare.{key}Up`] ~= nil).toBe(true)
				expect(en[`Loot.Compare.{key}Down`] ~= nil).toBe(true)
			end
			for _, reason in { "Malformed", "NotHeld", "Limit" } do
				expect(en[`Favorite.Refused{reason}`] ~= nil).toBe(true)
			end
			for name, family in LootConfig.Families do
				expect(en[family.verb] ~= nil).toBe(true)
				expect(en[family.opened] ~= nil).toBe(true)
				expect(name ~= nil).toBe(true)
			end
			for _, row in CollectionLog.guideRows() do
				expect(en[`Guide.Act.{row.key}.Title`] ~= nil).toBe(true)
			end
		end)

		it("custody and risk: carried is at risk, the stash is safe, packed risks the next run", function()
			local item = { uid = "w", id = "Wand_Oak", tier = 1 }
			expect(ItemCard.basic(item, { location = "Carried", inRun = true }).risk).toBe("AtRisk")
			expect(ItemCard.basic(item, { location = "Stash" }).risk).toBe("Secure")
			expect(ItemCard.basic(item, { location = "Packed" }).risk).toBe("NextRun")
			expect(ItemCard.basic(item, { location = "Stash", displayed = { w = true } }).location).toBe("Displayed")
		end)

		it("protected items warn before an irreversible action; a plain one does not", function()
			local plain = { uid = "p", id = "Wand_Oak", tier = 1 }
			expect(#ItemCard.warnings(plain, "Sell", {})).toBe(0)
			local fav = { uid = "f", id = "Wand_Oak", tier = 1 }
			expect(#ItemCard.warnings(fav, "Sell", { favorites = { f = true } }) > 0).toBe(true)
			expect(#ItemCard.warnings(fav, "Equip", { favorites = { f = true } })).toBe(0)
			local keepsake = { uid = "k", id = "Wand_Oak", tier = 1, o = "intro" }
			expect(ItemCard.bulkProtected(keepsake, {})).toBe("irreplaceable")
		end)
	end)

	describe("0.48 WP06 | ED-0.48-02 replacement copies", function()
		it("the shop price of every learned spell's tome equals the Spellbook quote", function()
			local Shop = load("ServerScriptService/Server/Services/Common/ShopService", {})
			local data = profile()
			for spellId in Spells do
				data.Spellbook.Learned[spellId] = true
			end
			data.Stash = {}
			data.Packed = {}
			local checked = 0
			for _, list in { Shops.Tavern, Shops.Home } do
				for _, offer in list do
					local spellId = Spellbook.spellOf(offer.templateId)
					if spellId then
						local quote = Spellbook.quote(data, spellId)
						local price = Shop.priceFor(data, offer.templateId, offer.price)
						if quote then
							expect(price).toBe(quote.price)
							-- and the same offer the Spellbook's own remote charges
							local found = false
							for _, candidate in Spellbook.offers(data) do
								if candidate.spellId == spellId then
									found = candidate.price == price
								end
							end
							expect(found).toBe(true)
							checked += 1
						else
							expect(price).toBe(offer.price)
						end
					end
				end
			end
			expect(checked > 0).toBe(true)
		end)

		it("first learning and a held copy keep the ordinary shop price", function()
			local Shop = load("ServerScriptService/Server/Services/Common/ShopService", {})
			local data = profile()
			for _, offer in Shops.Tavern do
				local spellId = Spellbook.spellOf(offer.templateId)
				if spellId and Spellbook.price(spellId) then
					data.Spellbook.Learned = {}
					data.Research.Done = {}
					expect(Shop.priceFor(data, offer.templateId, offer.price)).toBe(offer.price)
					data.Spellbook.Learned[spellId] = true
					data.Stash = { { uid = "copy", id = offer.templateId, tier = 1 } }
					expect(Shop.priceFor(data, offer.templateId, offer.price)).toBe(offer.price)
					data.Stash = {}
					break
				end
			end
		end)

		it("preset buy-missing reprices through the same hook; no hook = offer price", function()
			local offers = { O1 = { templateId = "Wand_Oak", price = 100 } }
			local tierOf = function()
				return 1
			end
			local plain = PresetQuote.quote({ "Wand_Oak" }, offers, tierOf, 0)
			local repriced = PresetQuote.quote({ "Wand_Oak" }, offers, tierOf, 0, function(_id: string, _price: number)
				return 25
			end)
			if #plain.lines == 1 then -- the offer is in rotation at t = 0
				expect(plain.total).toBe(100)
				expect(repriced.total).toBe(25)
				expect(plain.version ~= repriced.version).toBe(true) -- a stale quote is refused
			else
				expect(#repriced.lines).toBe(0)
			end
		end)

		it("no buy-and-sell loop: the merchant pays less than any replacement price", function()
			for spellId in Spells do
				local price = Spellbook.price(spellId)
				local template = Items[`Spell_{spellId}`]
				if price and template then
					expect(template.goldValue * Shops.MerchantSpellShare <= price).toBe(true)
				end
			end
		end)
	end)

	describe("0.48 WP06 | bulk safeguards (PX04-52)", function()
		local function setup(flags: { [string]: boolean })
			local Bulk = load("ServerScriptService/Server/Services/Common/BulkService", flags)
			local data = profile()
			data.Stash = {
				{ uid = "plain", id = "Wand_Oak", tier = 1 },
				{ uid = "fav", id = "Wand_Oak", tier = 1 },
				{ uid = "keep", id = "Wand_Willow", tier = 1, o = "intro" },
				{ uid = "old", id = "Wand_Willow", tier = 1, fav = true },
			}
			return Bulk, data
		end

		it("flag on: favorites, keepsakes and 0.46 marks are skipped with a reason", function()
			local Bulk, data = setup({ Loot048 = true })
			local keep, skipped = Bulk.safeguard(data, "Sell", { "plain", "fav", "keep", "old" }, { fav = true })
			expect(#keep).toBe(1)
			expect(keep[1]).toBe("plain")
			expect(#skipped).toBe(3)
			for _, row in skipped do
				expect(type(row.reason)).toBe("string")
			end
			-- moving is never blocked
			local moved = Bulk.safeguard(data, "Move", { "plain", "fav" }, { fav = true })
			expect(#moved).toBe(2)
		end)

		it("flag off: exactly the selection (0.47 behaviour)", function()
			local Bulk, data = setup({})
			local keep, skipped = Bulk.safeguard(data, "Sell", { "plain", "fav", "keep" }, { fav = true })
			expect(#keep).toBe(3)
			expect(#skipped).toBe(0)
		end)
	end)

	describe("0.48 WP06 | favorites are marks only", function()
		it("set / clear / limit / not held / prune", function()
			local favorites = {}
			local held = { a = true, b = true }
			expect((FavoriteRules.set(favorites, "a", true, held, {}))).toBe(true)
			expect(favorites.a).toBe(true)
			local ok, why = FavoriteRules.set(favorites, "zzz", true, held, {})
			expect(ok).toBe(false)
			expect(why).toBe("NotHeld")
			expect((FavoriteRules.set(favorites, "a", false, held, {}))).toBe(true)
			expect(favorites.a).toBe(nil)
			favorites.gone = true
			FavoriteRules.prune(favorites, held, {})
			expect(favorites.gone).toBe(nil)
			expect(FavoriteRules.wellFormed(string.rep("x", 81))).toBe(false)
		end)

		it("no loss path reads favorites (death, arrest, settlement keep their rules)", function()
			local files = {
				"src/server/Services/Map/DeathService.luau",
				"src/server/Services/Common/RaidService.luau",
				"src/server/Util/Settlement.luau",
				"src/server/Services/Common/InventoryService.luau",
			}
			for _, path in files do
				if fs.isFile(path) then
					local source = fs.readFile(path)
					expect(string.find(source, "Favorites", 1, true) == nil).toBe(true)
				end
			end
		end)

		it("FavoriteService: marks a held uid, refuses a foreign one, never moves an item", function()
			local data = profile()
			data.Stash = { { uid = "mine", id = "Wand_Oak", tier = 1 } }
			local before = #ItemLedger.locations(data)
			local loaded = {}
			local registry = {
				DataService = {
					GetData = function()
						return data
					end,
					OnLoaded = function(_, callback)
						table.insert(loaded, callback)
					end,
				},
				InventoryService = { SetMark = function() end },
			}
			local Service, player, net =
				load("ServerScriptService/Server/Services/Common/FavoriteService", { Loot048 = true }, registry)
			Service:Start()
			net.get("RequestFavorite").OnServerEvent:Fire(player, "mine", true)
			expect(data.Experience.Favorites.mine).toBe(true)
			net.get("RequestFavorite").OnServerEvent:Fire(player, "someone-elses", true)
			expect(data.Experience.Favorites["someone-elses"]).toBe(nil)
			net.get("RequestFavorite").OnServerEvent:Fire(player, 42, true)
			expect(#ItemLedger.locations(data)).toBe(before)
			expect(data.Stash[1].uid).toBe("mine")
		end)

		it("FavoriteService flag off: inert, nothing sent, nothing saved", function()
			local data = profile()
			data.Stash = { { uid = "mine", id = "Wand_Oak", tier = 1 } }
			local registry = {
				DataService = {
					GetData = function()
						return data
					end,
					OnLoaded = function(_, callback)
						callback(nil, data)
					end,
				},
				InventoryService = { SetMark = function() end },
			}
			local Service, player, net =
				load("ServerScriptService/Server/Services/Common/FavoriteService", {}, registry)
			Service:Start()
			net.get("RequestFavorite").OnServerEvent:Fire(player, "mine", true)
			expect(next(data.Experience.Favorites)).toBe(nil)
			expect(#net.sent).toBe(0)
			expect(next(Service:Get(player))).toBe(nil)
		end)
	end)

	describe("0.48 WP06 | loot reveal and the settlement ceremony", function()
		local stash = {
			{ uid = "L", id = "Wand_Oak", tier = 1, r = "Legendary" },
			{ uid = "E", id = "Wand_Oak", tier = 1, r = "Epic" },
			{ uid = "U", id = SECRET, tier = 1, u = true, r = "Mythical" },
		}

		it("the ceremony runs only after an extraction, only for items now in the stash", function()
			local items = { { uid = "L" }, { uid = "E" }, { uid = "U" }, { uid = "lost" } }
			for _, outcome in { "Died", "Arrested", "Abandoned" } do
				expect(#LootPresentation.ceremonies({ outcome = outcome, items = items }, stash)).toBe(0)
			end
			local list = LootPresentation.ceremonies({ outcome = "Extracted", items = items }, stash)
			expect(#list).toBe(1)
			expect(list[1].uid).toBe("L")
			-- a summary (teleport data is untrusted) naming an item not in the stash shows nothing
			expect(#LootPresentation.ceremonies({ outcome = "Extracted", items = { { uid = "fake" } } }, stash)).toBe(0)
		end)

		it("the find-time plan is honest: one step per real card, rarity unchanged, overflow counted", function()
			local found = {}
			for i = 1, LootConfig.MaxCards + 3 do
				table.insert(
					found,
					{ uid = `c{i}`, id = "Wand_Oak", tier = 1, rarity = if i == 1 then "Legendary" else "Common" }
				)
			end
			local plan = LootPresentation.plan(found, {})
			expect(#plan.steps + plan.more).toBe(#found)
			expect(#plan.steps).toBe(LootConfig.MaxCards)
			local legendary = 0
			for _, step in plan.steps do
				if step.rarity == "Legendary" then
					legendary += 1
				end
			end
			expect(legendary).toBe(1)
			-- an unidentified find shows its teaser rarity, never a first-discovery claim
			local secret = LootPresentation.plan({ { uid = "s", id = SECRET, tier = 1, u = true } }, {})
			expect(secret.steps[1].first).toBe(false)
		end)

		it("first discovery only when the Grimoire has no entry yet; repeats are faster", function()
			local card = { uid = "a", id = "Wand_Oak", tier = 1 }
			expect(LootPresentation.isFirst({}, card)).toBe(true)
			expect(LootPresentation.isFirst({ Wand_Oak = true }, card)).toBe(false)
			expect(LootPresentation.isFirst(nil, card)).toBe(false)
			for _, profileRow in LootConfig.Reveal do
				expect(profileRow.repeatSeconds <= profileRow.seconds).toBe(true)
			end
		end)

		it("every container type has a presentation family", function()
			expect(#LootPresentation.unmappedContainers()).toBe(0)
			expect(LootTables ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP06 | collections, museum, guide rows", function()
		it("only active collections are listed; unknown entries never show a name", function()
			local views = {}
			for index, collection in Collections.Collections do
				views[index] =
					{ live = if collection.blocked then 3 else (if index % 2 == 0 then 0 else 2), states = {} }
			end
			local active = CollectionLog.active({ collections = views })
			expect(#active > 0).toBe(true)
			for _, row in active do
				expect(row.collection.blocked == nil).toBe(true)
				expect((row.view.live or 0) > 0).toBe(true)
			end
			local collection = active[1].collection
			local entryId = collection.entries[1]
			expect(CollectionLog.entry(entryId, 0, collection.region)).toBe(nil)
			local unknown = CollectionLog.entry(entryId, 1, collection.region)
			for _, value in unknown.args do
				expect(string.find(tostring(value), entryId, 1, true) == nil).toBe(true)
			end
			expect(string.find(unknown.key, "Clue", 1, true) ~= nil).toBe(true)
		end)

		it("collection guide rows are valid guide rows, never for fishing", function()
			for _, row in CollectionLog.guideRows() do
				expect(GuideRules.validate(row)).toBe(nil)
				expect(string.find(row.key, "Fish", 1, true) == nil).toBe(true)
			end
		end)

		it("a plaque tells verified facts only; NameOnly hides the certificate", function()
			local item = { uid = "d1", id = "Wand_Oak", tier = 1, pv = { n = 7, o = "Ada", at = 0 } }
			local full = MuseumRules.plaque(item, "Full")
			local private = MuseumRules.plaque(item, "NameOnly")
			expect(string.find(full, "7", 1, true) ~= nil).toBe(true)
			expect(string.find(private, "Ada", 1, true) == nil).toBe(true)
			local hidden = MuseumRules.plaque({ uid = "d2", id = SECRET, tier = 1, u = true }, "Full")
			expect(string.find(hidden, Items[SECRET].displayName, 1, true) == nil).toBe(true)
		end)

		it("organizing displays never duplicates or invents an item (custody no-dup)", function()
			local items = { a = { uid = "a", id = "Wand_Oak" }, b = { uid = "b", id = "Wand_Willow" } }
			local shows = { { index = 1, uid = "a" }, { index = 2, uid = "b" }, { index = 3, uid = "gone" } }
			for _, order in MuseumRules.Orders do
				local ordered = MuseumRules.organize(shows, items, order)
				expect(#ordered).toBe(2)
				local seen = {}
				for _, show in ordered do
					expect(seen[show.uid]).toBe(nil)
					seen[show.uid] = true
				end
			end
			local cap = MuseumRules.capacity(12, 12, true)
			expect(cap.key).toBe("Loot.Museum.Full")
			expect(en[cap.key] ~= nil).toBe(true)
		end)

		it("no familiar or sanctuary collection or UI exists (PX04-47 excluded)", function()
			for _, collection in Collections.Collections do
				expect(string.find(collection.id, "Familiar", 1, true) == nil).toBe(true)
			end
			for key in en do
				if string.sub(key, 1, 5) == "Loot." then
					expect(string.find(key, "Familiar", 1, true) == nil).toBe(true)
				end
			end
		end)
	end)
end
