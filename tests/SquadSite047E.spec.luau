--!strict
-- 0.47 E closure: OB-E-19 (the bible's "owner/squad" route mark chalks are
-- seen by the owner's squad in the same run, nobody else; owner-only chalks
-- stay owner-only; the lists follow squad join / leave) and OB-E-20 (the
-- Harbor Signal Chalk, Cargo Inspection Lens and Anchor Alignment Plumb sell
-- at their authored site counters, not in the Tavern). Design note + Studio
-- script: docs/audits/0.47/E/ITEM_SEAMS.md (OB-E-19 / OB-E-20 section).

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox") :: any

local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Counters = Runtime.require(Shared .. "Config/SiteCounters047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local Roster = Runtime.require(Server .. "Config/NpcRoster047")
	local Rules = Runtime.require(Server .. "Util/FieldKitRules")
	local CounterRules = Runtime.require(Server .. "Util/SiteCounterRules")

	local function read(path: string): string
		return fs.readFile(path)
	end
	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end
	local function at(text: string, needle: string): number
		local i = string.find(text, needle, 1, true)
		expect(`{needle} {i ~= nil}`).toBe(`{needle} true`)
		return i or 0
	end
	local function ids(marks: { any }): string
		local out = {}
		for _, mark in marks do
			table.insert(out, mark.item)
		end
		table.sort(out)
		return table.concat(out, " ")
	end

	-- bible Items_1500 "use": "place temporary owner/squad route mark"
	-- 0.47 F items: + the four F survey chalks with an owner/squad audience
	-- (0035 / 0049 / 0053 / 0071, Config/Items/Crafted047F, tests/Items047F)
	local SQUAD_CHALKS = {
		"GDE.Utility.0035",
		"GDE.Utility.0049",
		"GDE.Utility.0053",
		"GDE.Utility.0071",
		"GDE.Utility.0078",
		"GDE.Utility.0085",
		"GDE.Utility.0096",
		"GDE.Utility.0107",
		"GDE.Utility.0114",
	}
	-- bible "private" (Harbor Signal Chalk) / contract "owner" (Canalweft Survey Chalk)
	local OWNER_CHALKS = { "GDE.Item.HarborSignalChalk", "GDE.Utility.0017" }

	describe("0.47 E closure | OB-E-19 squad route marks", function()
		it("the bible's owner/squad chalks share with the squad; owner-only chalks stay owner-only", function()
			local squad = {}
			for id, template in Items do
				local c = type(template) == "table" and template.consumable
				if c and c.effect == "RouteMark" and c.squad then
					table.insert(squad, id)
				end
			end
			table.sort(squad)
			expect(table.concat(squad, " ")).toBe(table.concat(SQUAD_CHALKS, " "))
			for _, id in OWNER_CHALKS do
				expect(Items[id].consumable.effect).toBe("RouteMark")
				expect(Items[id].consumable.squad).toBeNil()
			end
		end)

		it("recipients: the owner, plus the squad in this run for a squad chalk; nobody else", function()
			expect(table.concat(Rules.recipients(1, true, { 2, 3 }), " ")).toBe("1 2 3")
			expect(table.concat(Rules.recipients(1, false, { 2, 3 }), " ")).toBe("1")
			expect(table.concat(Rules.recipients(1, true, {}), " ")).toBe("1")
			expect(table.concat(Rules.recipients(1, true, { 1, 2, 2 }), " ")).toBe("1 2")
		end)

		it("a squadmate sees the squad marks only; an outsider sees nothing; owner-only stays private", function()
			local ledger = Rules.newLedger()
			Rules.place(ledger, 1, Vector3.new(0, 0, 0), 0, 0, "GDE.Utility.0078", true)
			Rules.place(ledger, 1, Vector3.new(1, 0, 0), 0, 0, "GDE.Item.HarborSignalChalk", false)
			Rules.place(ledger, 2, Vector3.new(2, 0, 0), 0, 0, "GDE.Utility.0017", false)
			expect(ids(Rules.visibleFor(ledger, 1, { 2 }, 1))).toBe("GDE.Item.HarborSignalChalk GDE.Utility.0078")
			expect(ids(Rules.visibleFor(ledger, 2, { 1 }, 1))).toBe("GDE.Utility.0017 GDE.Utility.0078")
			expect(ids(Rules.visibleFor(ledger, 3, {}, 1))).toBe("") -- not in the squad
			for _, mark in Rules.visibleFor(ledger, 2, { 1 }, 1) do
				expect(mark.owner == 2 or mark.squad).toBe(true)
			end
			-- visibleTo stays own-only
			expect(ids(Rules.visibleTo(ledger, 2, 1))).toBe("GDE.Utility.0017")
		end)

		it("join / leave mid-run: the viewer's list follows squad membership (send / clear)", function()
			local ledger = Rules.newLedger()
			local mark = Rules.place(ledger, 1, Vector3.new(0, 0, 0), 0, 0, "GDE.Utility.0096", true)
			local before = Rules.signature(Rules.visibleFor(ledger, 2, {}, 1)) -- 2 not here yet
			expect(before).toBe("")
			local joined = Rules.signature(Rules.visibleFor(ledger, 2, { 1 }, 1)) -- 2's run starts
			expect(joined).toBe(tostring(mark.id))
			expect(joined ~= before).toBe(true) -- resent: 2 gets the mark
			local left = Rules.signature(Rules.visibleFor(ledger, 2, {}, 1)) -- 2's run ends / leaves
			expect(left ~= joined).toBe(true) -- resent: cleared
			-- the owner's run ends: the squad loses the mark too
			Rules.clear(ledger, 1)
			expect(Rules.signature(Rules.visibleFor(ledger, 2, { 1 }, 1))).toBe("")
		end)

		it("FieldKitService reads the squad from SquadService and sends per recipient only", function()
			local kit = read("src/server/Services/Map/FieldKitService.luau")
			expect(has(kit, "SquadService:GetSquadmatesHere(player)")).toBe(true)
			expect(has(kit, "FieldKitRules.recipients(player.UserId, squad, squadmates(player))")).toBe(true)
			expect(has(kit, "RouteMarks:FireClient(player")).toBe(true)
			expect(has(kit, "FireAllClients")).toBe(false)
			expect(has(kit, "RaidService:OnRunStarted(")).toBe(true)
			expect(has(kit, "RaidService:OnRunEnded(")).toBe(true)
			-- no copy of squad state (SquadService is the owner)
			expect(has(kit, "SquadId")).toBe(false)
			expect(has(kit, "squadOf")).toBe(false)
		end)
	end)

	describe("0.47 E closure | OB-E-20 authored site counters", function()
		-- bible Chapters/0.47C Vendors.json (= Special_Acquisition_80 vendor rows)
		local BINDINGS = {
			{
				id = "GDE.VendorBinding.HarborSignalChalk",
				item = "GDE.Item.HarborSignalChalk",
				site = "GDE.Site.H.D05.2",
				npc = "GDE.NPC.H.D05.1",
				price = 22,
			},
			{
				id = "GDE.VendorBinding.CargoInspectionLens",
				item = "GDE.Item.CargoInspectionLens",
				site = "GDE.Site.S.D03.2",
				npc = "GDE.NPC.S.D03.1",
				price = 153,
			},
			{
				id = "GDE.VendorBinding.AnchorAlignmentPlumb",
				item = "GDE.Item.AnchorAlignmentPlumb",
				site = "GDE.Site.A.D08.2",
				npc = "GDE.NPC.A.D08.1",
				price = 1350,
			},
			{
				-- OB-F-60 (F closure): the M.D03 laboratory supply counter
				id = "GDE.VendorBinding.ThermalWitnessStrip",
				item = "GDE.Item.ThermalWitnessStrip",
				site = "GDE.Site.M.D03.2",
				npc = "GDE.NPC.M.D03.1",
				price = 252,
			},
		}

		it("each item's offer is bound to its authored site, keeper and bible price", function()
			expect(#Counters.List).toBe(#BINDINGS)
			for _, def in BINDINGS do
				local counter = Counters.ById[def.id]
				expect(`{def.id} {counter ~= nil}`).toBe(`{def.id} true`)
				expect(counter.site).toBe(def.site)
				expect(counter.npc).toBe(def.npc)
				expect(#counter.stock).toBe(1)
				expect(counter.stock[1].item).toBe(def.item)
				expect(counter.stock[1].price).toBe(def.price)
				expect(Counters.ByItem[def.item]).toBe(counter)
				-- the site and its room exist; the keeper is the D roster NPC of that district
				local site = Exploration.SiteById[def.site]
				expect(`{def.site} {site ~= nil}`).toBe(`{def.site} true`)
				expect(CounterRules.room(counter, site) ~= nil).toBe(true)
				local npc = Roster.ById[def.npc]
				expect(`{def.npc} {npc ~= nil}`).toBe(`{def.npc} true`)
				expect(npc.district).toBe(site.district)
				-- the B02 registry row agrees (same source, site, trigger and price)
				local row
				for _, source in Sources.Sources do
					if source.id == counter.source then
						row = source
					end
				end
				expect(row.item).toBe(def.item)
				expect(row.site).toBe(def.site)
				expect(row.trigger).toBe(def.npc)
				expect(row.price).toBe(def.price)
				-- a live source: no sourcePending, a Grimoire entry, never sold back
				local template = Items[def.item]
				expect(template.sourcePending).toBeNil()
				expect(Grimoire.ChapterOf[def.item] ~= nil).toBe(true)
				expect(ItemRules.sellPrice({ id = def.item })).toBeNil()
			end
		end)

		it("no Tavern (or Home) stand-in offer remains", function()
			for _, def in BINDINGS do
				expect(Shops.Vendor047ById.Tavern[def.item]).toBeNil()
				expect(Shops.Vendor047ById.Home[def.item]).toBeNil()
				expect(Shops.TavernById[def.item]).toBeNil()
				expect(Shops.HomeById[def.item]).toBeNil()
				for _, shop in { "Tavern", "Home" } do
					for _, offer in Shops.listFor(shop, true) do
						expect(offer.templateId ~= def.item).toBe(true)
					end
				end
			end
		end)

		it("a counter stands only at its own built site: no substitute (fail closed)", function()
			local lens = Counters.ById["GDE.VendorBinding.CargoInspectionLens"]
			expect(CounterRules.counterForAnchor("GDE.Site.S.D03.2.work")).toBe(lens)
			expect(CounterRules.counterForAnchor("GDE.Site.S.D03.5.work")).toBeNil()
			expect(CounterRules.counterForAnchor("GDE.Site.S.D03.2.entry")).toBeNil()
			expect(CounterRules.counterForAnchor("S.D03.route")).toBeNil()
			expect(CounterRules.room(lens, nil)).toBeNil()
			expect(CounterRules.room(lens, Exploration.SiteById["GDE.Site.S.D03.5"])).toBeNil()
			local service = read("src/server/Services/Map/SiteCounterService.luau")
			expect(has(service, "SiteCounterRules.counterForAnchor(id)")).toBe(true)
			expect(has(service, "SiteCounterRules.room(counter, Exploration.SiteById[counter.site])")).toBe(true)
		end)

		it("purchase validation order: types -> range -> rate limit -> state -> rules", function()
			local id = "GDE.VendorBinding.CargoInspectionLens"
			-- types + range: dropped
			expect((CounterRules.parse(123, 1))).toBeNil()
			expect((CounterRules.parse(id, "1"))).toBeNil()
			expect((CounterRules.parse(id, 1.5))).toBeNil()
			expect((CounterRules.parse(id, 0 / 0))).toBeNil()
			expect((CounterRules.parse(id, 0))).toBeNil()
			expect((CounterRules.parse(id, Counters.MaxStock + 1))).toBeNil()
			expect((CounterRules.parse(string.rep("x", 81), 1))).toBeNil()
			expect((CounterRules.parse("GDE.VendorBinding.Nope", 1))).toBeNil()
			local counter, index = CounterRules.parse(id, 1)
			expect(counter).toBe(Counters.ById[id])
			expect(index).toBe(1)
			-- state -> rules, the first failing step wins
			local s = {
				enabled = false,
				built = false,
				alive = false,
				inRun = false,
				police = true,
				inReach = false,
				freeSlots = 0,
				slots = 1,
				gold = 0,
			}
			local order = {
				{ "SiteCounter.Closed", { enabled = true, built = true } },
				{ "SiteCounter.NotNow", { alive = true, inRun = true } },
				{ "SiteCounter.NotForTheWatch", { police = false } },
				{ "SiteCounter.TooFar", { inReach = true } },
				{ "SiteCounter.BagFull", { freeSlots = 1 } },
				{ "SiteCounter.NotEnoughGold", { gold = 153 } },
			}
			for _, step in order do
				expect(CounterRules.refusal(counter, 1, s)).toBe(step[1])
				for k, v in step[2] do
					s[k] = v
				end
			end
			expect(CounterRules.refusal(counter, 1, s)).toBeNil() -- a Ghost may buy: no crime step
			expect(CounterRules.refusal(counter, 2, s)).toBe("SiteCounter.NoSuchOffer")
			s.gold = 152
			expect(CounterRules.refusal(counter, 1, s)).toBe("SiteCounter.NotEnoughGold")
			-- the service runs the steps in that order, then settles atomically
			local service = read("src/server/Services/Map/SiteCounterService.luau")
			local parse = at(service, "SiteCounterRules.parse(counterId, index)")
			local limit = at(service, "if not canBuy(player) then")
			local refusal = at(service, "SiteCounterRules.refusal(counter, i,")
			local spend = at(service, "DataService:TrySpendGold(player, offer.price)")
			local create = at(service, "InventoryService:CreateIntoBag(player, offer.item)")
			local refund = at(service, "DataService:AddGold(player, offer.price)")
			expect(parse < limit and limit < refusal and refusal < spend and spend < create and create < refund).toBe(
				true
			)
			-- legal: buying commits no crime
			expect(has(service, "MarkRed")).toBe(false)
			expect(has(service, "CrimeConsent")).toBe(false)
			expect(has(service, "FireAllClients")).toBe(false)
		end)

		it("remotes, flag and strings", function()
			local net = read("src/shared/Net.luau")
			local deep = at(net, '"RequestDeepExpedition"')
			expect(at(net, '"RequestSiteCounterBuy"') > deep).toBe(true)
			expect(at(net, '"SiteCounterStock"') > deep).toBe(true)
			expect(Counters.Flag).toBe("FieldKit047")
			expect(Features.Flags.FieldKit047.default).toBe(false)
			for _, key in
				{
					"FieldKit.MarkPlacedSquad",
					"Ui.RouteMark.SquadLabel",
					"Ui.ItemUi.RouteMarkSquad",
					"SiteCounter.PromptBrowse",
					"SiteCounter.Sign",
					"SiteCounter.Closed",
					"SiteCounter.NotNow",
					"SiteCounter.NotForTheWatch",
					"SiteCounter.TooFar",
					"SiteCounter.NoSuchOffer",
					"SiteCounter.BagFull",
					"SiteCounter.NotEnoughGold",
					"SiteCounter.Bought",
					"Ui.SiteCounter.Title",
					"Ui.SiteCounter.Note",
					"Ui.SiteCounter.Offer",
					"Ui.SiteCounter.Buy",
					"Ui.SiteCounter.Close",
				}
			do
				expect(`{key} {Strings[key] ~= nil}`).toBe(`{key} true`)
			end
		end)
	end)
end
