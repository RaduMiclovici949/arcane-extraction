--!strict
-- 0.46 WP16 inventory: bulk quotes (sell / salvage / move), protected items,
-- versions that change with prices / room, cancel = no change, all-or-nothing
-- bulk salvage (ItemLedger takeUids), sale pricing shared by the sale and its
-- quote (SaleRules), quest-item protection.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local BulkQuote = Runtime.require("ReplicatedStorage/Shared/Util/BulkQuote")
	local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
	local SaleRules = Runtime.require("ServerScriptService/Server/Util/SaleRules")
	local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Sets = Runtime.require("ReplicatedStorage/Shared/Config/Sets")
	local Rarity = Runtime.require("ReplicatedStorage/Shared/Config/Rarity")
	local Quests = Runtime.require("ReplicatedStorage/Shared/Config/Quests")
	local Services = require("./lib/Services")

	local function item(uid: string, id: string, extra: any?): any
		local it = { uid = uid, id = id, tier = 1 }
		for k, v in extra or {} do
			it[k] = v
		end
		return it
	end
	local function price(x: any): number?
		return ItemRules.sellPrice(x)
	end

	describe("0.46 WP16 | bulk quotes (FD42.27, QOL.8-QOL.11)", function()
		it("lines, protected items with reasons and stale selections", function()
			local source = {
				item("a", "Val_SilverChalice"),
				item("b", "Val_SilverChalice", { lk = true }),
				item("c", "Val_SilverChalice", { bound = true }),
				item("d", "Scroll_MinorHeal"),
			}
			local q = BulkQuote.build("Sell", source, { "a", "b", "c", "d", "gone", "a" }, {
				value = price,
				reason = "merchants don't buy it",
			})
			expect(#q.lines).toBe(1)
			expect(q.lines[1].uid).toBe("a")
			expect(q.total).toBe(ItemRules.sellPrice(source[1]))
			expect(q.missing).toBe(1)
			local reasons: { [string]: string } = {}
			for _, skipped in q.protected do
				reasons[skipped.uid] = skipped.reason
			end
			expect(reasons.b).toBe("locked")
			expect(reasons.c).toBe("bound")
			expect(reasons.d).toBe("merchants don't buy it")
		end)
		it("quest items are protected", function()
			local q = BulkQuote.build("Move", { item("a", "Val_SilverChalice") }, { "a" }, {
				questItems = { Val_SilverChalice = true },
			})
			expect(#q.lines).toBe(0)
			expect(q.protected[1].reason).toBe("quest item")
			expect(q.blocked ~= nil).toBe(true)
		end)
		it("the version changes when prices, room or the selection change (QOL.9)", function()
			local source = { item("a", "Val_SilverChalice"), item("b", "Val_SilverChalice") }
			local base = BulkQuote.build("Sell", source, { "a" }, { value = price }, { gold = 10 })
			local same = BulkQuote.build("Sell", source, { "a" }, { value = price }, { gold = 10 })
			local priced = BulkQuote.build("Sell", source, { "a" }, { value = price }, { gold = 12 })
			local more = BulkQuote.build("Sell", source, { "a", "b" }, { value = price }, { gold = 10 })
			local room = BulkQuote.build("Move", source, { "a" }, {}, { toCapacity = 5 })
			local roomLess = BulkQuote.build("Move", source, { "a" }, {}, { toCapacity = 4 })
			expect(base.version).toBe(same.version)
			expect(base.version ~= priced.version).toBe(true)
			expect(base.version ~= more.version).toBe(true)
			expect(room.version ~= roomLess.version).toBe(true)
			-- confirming only the quoted lines (skipped / stale ones left out) matches
			local mixed = BulkQuote.build("Sell", source, { "a", "gone" }, { value = price }, { gold = 10 })
			expect(mixed.version).toBe(base.version)
		end)
		it("a quote changes nothing, so cancelling leaves the source as it was (QOL.11)", function()
			local source = { item("a", "Val_SilverChalice"), item("b", "Val_SilverChalice") }
			local before = #source
			BulkQuote.build("Move", source, { "a", "b" }, {})
			expect(#source).toBe(before)
			expect(source[1].uid).toBe("a")
		end)
		it("capacity projection blocks a move that doesn't fit (QOL.4.c)", function()
			local after, full = BulkQuote.projection(10, 48, 50, 3)
			expect(after.to).toBe(51)
			expect(after.from).toBe(7)
			expect(full ~= nil).toBe(true)
			local _, ok = BulkQuote.projection(10, 47, 50, 3)
			expect(ok).toBeNil()
		end)
		it("a destination rule skips what it doesn't take", function()
			local q = BulkQuote.build(
				"Move",
				{ item("a", "Val_SilverChalice"), item("b", "Scroll_MinorHeal") },
				{ "a", "b" },
				{
					accepts = function(x: any)
						return x.id ~= "Scroll_MinorHeal", "that can't go in the Eternal Vault"
					end,
				}
			)
			expect(#q.lines).toBe(1)
			expect(q.protected[1].reason).toBe("that can't go in the Eternal Vault")
		end)
	end)

	describe("0.46 WP16 | bulk salvage is all or nothing (ItemLedger takeUids)", function()
		local function save(): any
			return {
				Stash = {
					item("a", "Val_SilverChalice"),
					item("b", "Val_SilverChalice"),
					item("c", "Val_SilverChalice"),
				},
				Materials = { Metal = 0 },
			}
		end
		it("takes exactly the listed items and grants the materials", function()
			local data = save()
			local tx = { reason = "BulkSalvage", takeUids = { "a", "c" }, grantMaterials = { Metal = 4 } }
			local plan = ItemLedger.check(data, tx :: any, 50, Items)
			expect(plan ~= nil).toBe(true)
			ItemLedger.apply(data, tx :: any, plan :: any, function()
				return nil
			end)
			expect(#data.Stash).toBe(1)
			expect(data.Stash[1].uid).toBe("b")
			expect(data.Materials.Metal).toBe(4)
		end)
		it("one missing or repeated uid refuses the whole transaction", function()
			local data = save()
			local _, err = ItemLedger.check(data, { reason = "x", takeUids = { "a", "zz" } } :: any, 50, Items)
			expect(err).toBe("item not in stash")
			local _, twice = ItemLedger.check(data, { reason = "x", takeUids = { "a", "a" } } :: any, 50, Items)
			expect(twice).toBe("item used twice")
			expect(#data.Stash).toBe(3)
		end)
	end)

	describe("0.46 WP16 | sale pricing (SaleRules) matches the merchant rules", function()
		it("sum of sell prices, set bonus on a complete set, seller multiplier", function()
			local single = { item("a", "Val_SilverChalice") }
			local total = SaleRules.total(single, 1)
			expect(total).toBe(ItemRules.sellPrice(single[1]))
			expect(SaleRules.total(single, 1.5)).toBe(math.floor(total * 1.5))
			for _, set in Sets do
				local items = {}
				local base, bonus = 0, 0
				for i, id in set.items do
					local x = item(`s{i}`, id)
					table.insert(items, x)
					base += ItemRules.sellPrice(x) or 0
					bonus += math.floor((ItemRules.sellPrice(x) or 0) * Rarity.SetBonus)
				end
				local withSet, names = SaleRules.total(items, 1)
				expect(withSet).toBe(base + bonus)
				expect(table.find(names, set.displayName) ~= nil).toBe(true)
				break
			end
		end)
	end)

	describe("0.46 WP16 | quest items are protected (QOL.10)", function()
		local env = Services.engine(Runtime)
		local BulkService = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/BulkService",
			env,
			{ Net = Services.net() }
		)
		it("items asked for by an active quest are listed", function()
			local questId, wanted
			for _, quest in Quests.List do
				if quest.task and quest.task.item then
					questId, wanted = quest.id, quest.task.item
					break
				end
			end
			if not questId then
				return -- no item quests configured
			end
			local items = BulkService.questItems({ Quests = { Active = { [questId] = {} }, Done = {} } })
			expect(items[wanted]).toBe(true)
			expect(next(BulkService.questItems({ Quests = { Active = {}, Done = {} } }))).toBeNil()
		end)
	end)

	describe("0.46 WP16 | Personal Vault expansions (M7.13)", function()
		local VaultRules = Runtime.require("ReplicatedStorage/Shared/Util/VaultRules")
		it("+10 for 250 gold, +100 per earlier gold expansion", function()
			expect(VaultRules.nextCost(50)).toBe(250)
			expect(VaultRules.nextCost(60)).toBe(350)
			expect(VaultRules.nextCost(80)).toBe(550)
			expect(VaultRules.goldExpansions(80)).toBe(3)
		end)
		it("housing and mock Robux add to it; the total never passes 300", function()
			expect(VaultRules.capacity(50, 20, 1)).toBe(80)
			expect(VaultRules.capacity(250, 40, 5)).toBe(300)
			expect(VaultRules.canExpand(280, 0, 0)).toBe(true)
			expect(VaultRules.canExpand(290, 5, 0)).toBe(false)
		end)
	end)

	describe("0.46 WP16 | recovery inbox (FB.14) and cosmetic slots (M12.9, save v27)", function()
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
		local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
		local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
		it("v26 -> v27 adds the four cosmetic slots empty and keeps a worn one", function()
			local data: any = { DataVersion = 26, Cosmetics = { Hat = "PointyHat", WandSkin = "OakWand" } }
			SaveMigrations.Steps[26](data)
			expect(data.Cosmetics.Hat).toBe("PointyHat")
			expect(data.Cosmetics.WandSkin).toBe("OakWand")
			expect(data.Cosmetics.CastEffect).toBe("")
			expect(data.Cosmetics.ExtractEffect).toBe("")
		end)
		it("effect cosmetics give no stats and paid ones are mock products", function()
			local Cosmetics = Runtime.require("ReplicatedStorage/Shared/Config/Cosmetics")
			local Products = Runtime.require("ReplicatedStorage/Shared/Config/Products")
			local skus: { [string]: boolean } = {}
			for _, product in Products.List do
				if product.grants then
					skus[product.grants] = true
				end
			end
			for _, slot in { "WandSkin", "CastEffect", "ImpactEffect", "ExtractEffect" } do
				local free, paid = 0, 0
				for id, def in Cosmetics do
					if def.slot == slot then
						expect((def :: any).stats).toBeNil()
						if def.paid then
							paid += 1
							expect(skus["Cosmetic_" .. id]).toBe(true)
						else
							free += 1
						end
					end
				end
				expect(free >= 1 and paid >= 1).toBe(true)
			end
		end)
		it("recovered items are owned item locations (ledger) and a bad entry refuses the save", function()
			local data: any =
				{ Stash = {}, Recovery = { Inbox = { item("r", "Val_SilverChalice", { rs = "Purchase" }) } } }
			local found = false
			for _, at in ItemLedger.locations(data) do
				if at.place == "Recovery.Inbox" and at.item.uid == "r" then
					found = true
				end
			end
			expect(found).toBe(true)
			local rule
			for _, r in SaveGuard.RECORDS do
				if r.path == "Recovery.Inbox" then
					rule = r
				end
			end
			expect(rule.check(data.Recovery.Inbox)).toBeNil()
			expect(rule.check({ { uid = 5 } }) ~= nil).toBe(true)
		end)
		it("Ascension resets the inbox with the stash", function()
			expect(table.find(Ascension.Reset, "Recovery") ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | provenance certificates (M7.12)", function()
		local Provenance = Runtime.require("ReplicatedStorage/Shared/Util/Provenance")
		it("only Mythical / Divine instances get one, stamped once with owner, date and place", function()
			local divine = item("d1", "Val_FirstArchmageSeal")
			local common = item("c1", "Val_SilverChalice")
			expect(Provenance.applies(divine)).toBe(true)
			expect(Provenance.applies(common)).toBe(false)
			expect(Provenance.stamp(divine, "Finder", 1790000000, "Hollowmere")).toBe(true)
			expect(Provenance.stamp(divine, "Someone", 1790000100, "Elsewhere")).toBe(false)
			expect(divine.pv.o).toBe("Finder")
			expect(divine.pv.p).toBe("Hollowmere")
			expect(divine.pv.n).toBe(Provenance.number("d1"))
			expect(Provenance.stamp(common, "Finder", 1, "x")).toBe(false)
		end)
		it("a new holder is recorded once; the history is bounded and the original stays", function()
			local divine = item("d2", "Val_FirstArchmageSeal")
			Provenance.stamp(divine, "Finder", 1790000000, "Hollowmere")
			expect(Provenance.observe(divine, "Finder", 1790000001)).toBe(false)
			for n = 1, Provenance.HistoryMax + 3 do
				expect(Provenance.observe(divine, "Holder" .. n, 1790000000 + n)).toBe(true)
				expect(Provenance.observe(divine, "Holder" .. n, 1790000000 + n)).toBe(false)
			end
			expect(#divine.pv.h).toBe(Provenance.HistoryMax)
			expect(divine.pv.h[#divine.pv.h].n).toBe("Holder" .. (Provenance.HistoryMax + 3))
			expect(divine.pv.o).toBe("Finder")
			expect(#Provenance.lines(divine)).toBe(1 + Provenance.HistoryMax)
		end)
	end)
end
