--!strict
-- Update 0.45 integration regressions (docs/UPDATE_0.45.md).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	describe("Regression | 0.45 Hollowmere reserved socket aliases", function()
		local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
		local IdCrosswalk = Runtime.require("ReplicatedStorage/Shared/Config/IdCrosswalk")
		local StableIds = Runtime.require("ReplicatedStorage/Shared/Util/StableIds")
		local Hollowmere = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
		local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")

		local function reserved(): { [string]: string }
			local out: { [string]: string } = {}
			for _, district in Catalog.Regions.H.districts do
				for _, socket in district.containers do
					if socket.reuseBaseline then
						out[socket.id] = district.id
					end
				end
			end
			return out
		end

		local function legacy(): { [string]: any }
			local out: { [string]: any } = {}
			for _, building in Hollowmere.buildings do
				for _, socket in building.containers do
					out[socket.socketId] = { building = building.name, type = socket.type }
				end
			end
			return out
		end

		it("every one of the 58 reserved catalog sockets is bound to exactly one retained container", function()
			local targets = reserved()
			local count = 0
			for alias in targets do
				count += 1
				local socketId = StableIds.socketForAlias(alias)
				if not socketId then
					error(`{alias} is not bound`)
				end
				expect(StableIds.socketAlias(socketId)).toBe(alias)
			end
			expect(count).toBe(58)
			local bound, seen = 0, {}
			for _, entry in IdCrosswalk.Entries do
				if entry.kind == "socket" then
					bound += 1
					expect(entry.status).toBe("bound")
					expect(targets[entry.target] ~= nil).toBe(true) -- only reserved sockets get an alias
					expect(seen[entry.legacy]).toBeNil() -- one-to-one
					seen[entry.legacy] = true
				end
			end
			expect(bound).toBe(58)
		end)

		it("the retained containers keep their ids and loot types; 77 unreserved sockets stay authored", function()
			local containers = legacy()
			local count = 0
			for _ in containers do
				count += 1
			end
			expect(count).toBe(135)
			for _, entry in IdCrosswalk.Entries do
				if entry.kind == "socket" then
					expect(containers[entry.legacy] ~= nil).toBe(true)
				end
			end
			-- Thematic anchors of the mapping (Town Hall desk, manor studies, mill basement).
			expect(containers[StableIds.socketForAlias("H.C2.4") :: string].type).toBe("MayorsDesk")
			expect(containers[StableIds.socketForAlias("H.C10.9") :: string].type).toBe("ManorStudy")
			expect(containers[StableIds.socketForAlias("H.C4.3") :: string].building).toBe("Mill Basement")
			local unreserved = 0
			for _, district in Catalog.Regions.H.districts do
				for _, socket in district.containers do
					if not socket.reuseBaseline then
						unreserved += 1
						expect(StableIds.socketForAlias(socket.id)).toBeNil()
					end
				end
			end
			expect(unreserved).toBe(77)
		end)

		it("each alias stays inside its district's theme group", function()
			local groups: { [string]: { [string]: boolean } } = {
				["1"] = { Bakery = true, Tailor = true, Jeweler = true, Apothecary = true, Blacksmith = true },
				["2"] = { ["Mayor's House"] = true },
				["3"] = {
					["Farmhouse 1"] = true,
					["Farmhouse 2"] = true,
					["Farmhouse 3"] = true,
					["Barn 1"] = true,
					["Barn 2"] = true,
					["Barn 3"] = true,
				},
				["4"] = { ["Old Mill"] = true, ["Mill Basement"] = true },
				["6"] = { ["Inn Room 1"] = true, ["Inn Room 2"] = true, ["Inn Room 3"] = true, ["Inn Room 4"] = true },
				["7"] = { Chapel = true, ["The Crypt"] = true },
				["9"] = { ["Witch's Hut"] = true },
				["10"] = { ["Lord's Manor"] = true },
			}
			local containers = legacy()
			for alias, socketId in IdCrosswalk.SocketByAlias do
				local district = assert(string.match(alias, "^H%.C(%d+)%."))
				local building = containers[socketId].building
				if not groups[district][building] then
					error(`{alias} -> {socketId} ({building}) is outside its district group`)
				end
			end
		end)

		it("ConfigCheck rejects an unknown legacy socket and a doubly bound alias", function()
			local function problemsWith(mutate: (any) -> ()): string
				local src = ConfigCheck.sources()
				local entries = table.clone(src.IdCrosswalk.Entries)
				mutate(entries)
				src.IdCrosswalk = { Entries = entries, Index = src.IdCrosswalk.Index, Version = 0 }
				return table.concat(ConfigCheck.run(src), "\n")
			end
			local unknown = problemsWith(function(entries)
				table.insert(
					entries,
					{ kind = "socket", legacy = "H.LegacySocket.999", status = "bound", target = "H.C99.1", proof = "" }
				)
			end)
			expect(string.find(unknown, "Crosswalk socket:H.LegacySocket.999: legacy id not found", 1, true) ~= nil).toBe(
				true
			)
			local twice = problemsWith(function(entries)
				table.insert(
					entries,
					{ kind = "socket", legacy = "H.LegacySocket.001", status = "bound", target = "H.C1.1", proof = "" }
				)
			end)
			expect(string.find(twice, "socket alias H.C1.1 already bound", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("Regression | 0.45 buyer-visible trade history", function()
		local TradeLedger = Runtime.require("ServerScriptService/Server/Util/TradeLedger")
		local TradeHistory = Runtime.require("ServerScriptService/Server/Util/TradeHistory")
		local function profile(gold: number, uids: { string }): any
			local stash = {}
			for _, uid in uids do
				table.insert(stash, { uid = uid, id = "Wand_Oak", tier = 1 })
			end
			return { Gold = gold, Stash = stash, Trades = { Escrow = {}, Applied = {}, Open = {} } }
		end
		local function record(id: string, price: number, market: boolean): any
			return {
				id = id,
				seller = 1,
				buyer = 2,
				item = { uid = "u" .. id, id = "Wand_Oak", tier = 1 },
				price = price,
				fee = math.floor(price * 0.05),
				state = "Accepted",
				expiresAt = if market then 2000000000 else nil,
			}
		end

		it("a market sale is shown anonymously and in both players' own history", function()
			local store = TradeLedger.memoryStore()
			TradeHistory.recordSale(store, record("t1", 200, true), "Rare", 1790000000)
			local view = TradeHistory.view(store, "Wand_Oak", nil, {})
			expect(#view.sales).toBe(1)
			expect(view.sales[1].price).toBe(200)
			expect(view.sales[1].rarity).toBe("Rare")
			for key in view.sales[1] do
				expect(key == "price" or key == "rarity" or key == "at").toBe(true) -- no ids leave the server
			end
			local bought = TradeHistory.mine(store, 2)[1]
			expect(bought.side).toBe("Bought")
			expect(bought.net).toBe(-200)
			local sold = TradeHistory.mine(store, 1)[1]
			expect(sold.side).toBe("Sold")
			expect(sold.net).toBe(190) -- price minus the 5 % tax
		end)

		it("direct (friend) trades stay out of the market price history", function()
			local store = TradeLedger.memoryStore()
			TradeHistory.recordSale(store, record("gift", 1, false), nil, 1790000000)
			expect(#TradeHistory.view(store, "Wand_Oak", nil, {}).sales).toBe(0)
			expect(TradeHistory.mine(store, 2)[1].market).toBe(false)
		end)

		it("a retried write never adds a second row, and history stays bounded", function()
			local store = TradeLedger.memoryStore()
			TradeHistory.recordSale(store, record("t1", 100, true), nil, 1)
			TradeHistory.recordSale(store, record("t1", 100, true), nil, 2)
			expect(#TradeHistory.view(store, "Wand_Oak", nil, {}).sales).toBe(1)
			expect(#TradeHistory.mine(store, 1)).toBe(1)
			for i = 1, TradeHistory.HistoryKept + 5 do
				TradeHistory.recordSale(store, record(`b{i}`, 10 + i, true), nil, 100 + i)
			end
			expect(#TradeHistory.mine(store, 2)).toBe(TradeHistory.HistoryKept)
			local sales = TradeHistory.view(store, "Wand_Oak", nil, {}).sales
			expect(#sales).toBe(TradeHistory.SalesKept)
			expect(sales[1].at > sales[2].at).toBe(true) -- newest first
		end)

		it("summary gives the range, median and the cheapest current listing", function()
			local odd = TradeHistory.summarize({ { price = 30 }, { price = 10 }, { price = 20 } } :: any, {})
			expect(odd.low).toBe(10)
			expect(odd.median).toBe(20)
			expect(odd.high).toBe(30)
			expect(odd.cheapest).toBeNil()
			local even =
				TradeHistory.summarize({ { price = 10 }, { price = 21 } } :: any, { { price = 50 }, { price = 40 } })
			expect(even.median).toBe(15)
			expect(even.listings).toBe(2)
			expect(even.cheapest).toBe(40)
			local filtered = TradeHistory.view(TradeLedger.memoryStore(), "Wand_Oak", "Rare", {})
			expect(filtered.summary.sales).toBe(0)
		end)

		it("end to end: a real market listing accepted through TradeLedger is recorded once", function()
			local store = TradeLedger.memoryStore()
			local seller, buyer = profile(0, { "w1" }), profile(500, {})
			TradeLedger.expiresAt = 2000000000
			TradeLedger.list(store, seller, 1, "m1", "w1", 120, 6)
			TradeLedger.expiresAt = nil
			expect((TradeLedger.accept(store, buyer, 2, "m1"))).toBe(true)
			local committed = store.update("trade:m1", function()
				return nil
			end)
			TradeHistory.recordSale(store, committed, nil, 1790000000)
			expect(TradeHistory.view(store, "Wand_Oak", nil, {}).summary.median).toBe(120)
			expect(TradeHistory.mine(store, 1)[1].net).toBe(114)
			expect(TradeHistory.mine(store, 2)[1].templateId).toBe("Wand_Oak")
		end)
	end)
	describe("Regression | 0.45 squad and Watch communication rules", function()
		local CommsRules = Runtime.require("ServerScriptService/Server/Util/CommsRules")
		local Comms = Runtime.require("ReplicatedStorage/Shared/Config/Comms")
		local function m(userId: number, squad: string?, watch: boolean?, voice: boolean?): any
			return { userId = userId, squad = squad, watch = watch == true, voice = voice ~= false }
		end

		it("channels hold only squad mates / on-duty officers in this server, at least two", function()
			local channels = CommsRules.channels({
				m(1, "A"),
				m(2, "A"),
				m(3, "B"), -- alone here: no channel
				m(4, nil, true),
				m(5, "A", true), -- an officer is on the Watch Radio, never in a squad channel
				m(6),
			})
			expect(#channels["squad:A"]).toBe(2)
			expect(channels["squad:B"]).toBeNil()
			expect(#channels.watch).toBe(2)
			expect(table.find(channels["squad:A"], 5)).toBeNil()
			local key = CommsRules.peersOf(channels, 6)
			expect(key).toBeNil()
		end)

		it("voice links only connect voice-capable members of the same channel; mutes and blocks cut them", function()
			local roster = { m(1, "A"), m(2, "A"), m(3, "A", false, false), m(4, "B"), m(5, "B") }
			local channels = CommsRules.channels(roster)
			local links = CommsRules.voiceLinks(channels, roster, {})
			expect(links["1>2"]).toBe(true)
			expect(links["2>1"]).toBe(true)
			expect(links["1>3"]).toBeNil() -- 3 has no voice: hears nothing, says nothing
			expect(links["3>1"]).toBeNil()
			expect(links["1>4"]).toBeNil() -- other squad: no listening in
			local muted = CommsRules.voiceLinks(channels, roster, { [2] = { [1] = true } })
			expect(muted["1>2"]).toBeNil() -- 2 muted / blocked 1
			expect(muted["2>1"]).toBeNil() -- and 1 no longer hears 2 either (a block works both ways)
			expect(muted["4>5"]).toBe(true)
		end)

		it("leaving, disconnecting and role changes remove exactly the affected links", function()
			local before = CommsRules.voiceLinks(
				CommsRules.channels({ m(1, "A"), m(2, "A"), m(3, "A") }),
				{ m(1, "A"), m(2, "A"), m(3, "A") },
				{}
			)
			local afterRoster = { m(1, "A"), m(2, "A"), m(3, nil, true) } -- 3 went on Watch duty
			local after = CommsRules.voiceLinks(CommsRules.channels(afterRoster), afterRoster, {})
			local added, removed = CommsRules.diff(before, after)
			expect(#added).toBe(0)
			expect(table.concat(removed, ",")).toBe("1>3,2>3,3>1,3>2")
			local speaker, listener = CommsRules.parseLink("12>34")
			expect(speaker).toBe(12)
			expect(listener).toBe(34)
			expect((CommsRules.parseLink("x>1"))).toBeNil()
		end)

		it("quick messages: presets only, Watch presets only on the Watch Radio, nothing without a channel", function()
			expect(CommsRules.quickMessage("Regroup", "squad:A").text).toBe("Regroup on me!")
			expect(CommsRules.quickMessage("Backup", "squad:A")).toBeNil()
			expect(CommsRules.quickMessage("Backup", "watch") ~= nil).toBe(true)
			expect(CommsRules.quickMessage("Regroup", nil)).toBeNil()
			expect(CommsRules.quickMessage("<b>free text</b>", "watch")).toBeNil()
			expect(CommsRules.quickMessage(42, "watch")).toBeNil()
		end)

		it("ping kinds are a closed list (unknown -> Location)", function()
			expect(CommsRules.pingKind("Danger")).toBe("Danger")
			expect(CommsRules.pingKind("Secret")).toBe(Comms.PingKinds[1])
			expect(CommsRules.pingKind(nil)).toBe("Location")
		end)

		it("communication flags ship off", function()
			local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
			expect(Features.Flags.SquadComms.default).toBe(false)
			expect(Features.Flags.VoiceChannels.default).toBe(false)
		end)
	end)

	describe("Regression | 0.45 world breadth matches the 0.4.2 contract (§8.2)", function()
		local function catalog(name: string): any
			return Runtime.require(`ServerScriptService/Server/Catalog/{name}`)
		end
		it(
			"counts: regions, neighborhoods, districts, gates, NPCs, quests, enemies, bosses, encounters, events, puzzles",
			function()
				local regions = catalog("regions")
				expect(#regions).toBe(4)
				expect(#catalog("neighborhoods")).toBe(4)
				local districts, gates = 0, 0
				for _, region in regions do
					districts += #region.districts
					gates += #region.gates
				end
				expect(districts).toBe(40)
				expect(gates).toBe(28)
				expect(#catalog("npcs")).toBe(101)
				expect(#catalog("quests")).toBe(220)
				expect(#catalog("enemies")).toBe(32)
				expect(#catalog("bosses")).toBe(8)
				expect(#catalog("quest_encounters")).toBe(5)
				expect(#catalog("secrets")).toBe(20)
				local events, variants, bossVariants = catalog("events"), 0, 0
				for _, event in events do
					for _, variant in event.variants do
						variants += 1
						if variant.encounter then
							bossVariants += 1
						end
					end
				end
				expect(#events).toBe(14)
				expect(variants).toBe(28)
				expect(bossVariants).toBe(4)
			end
		)
		it("630 sockets = 572 authored region sockets + 58 bound Hollowmere aliases", function()
			local crosswalk = Runtime.require("ReplicatedStorage/Shared/Config/IdCrosswalk")
			local bound = 0
			for _, entry in crosswalk.Entries do
				if entry.kind == "socket" and entry.status == "bound" then
					bound += 1
				end
			end
			expect(bound).toBe(58)
			-- authored per region (AuthoredWorld.spec builds them): H 77, S 150, M 165, A 180
			expect(77 + 150 + 165 + 180 + bound).toBe(630)
		end)
	end)

	describe("Regression | 0.45 D8 permanent bosses can't be respawned at will", function()
		it("a defeated permanent boss needs the respawn time before a new spawn (and reward)", function()
			local Rules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
			local Encounters = Runtime.require("ReplicatedStorage/Shared/Config/Encounters")
			local wait = Encounters.PermanentRespawnSeconds
			expect(wait >= 600).toBe(true)
			expect(Rules.respawnReady(nil, 1000, wait)).toBe(true)
			expect(Rules.respawnReady(1000, 1000, wait)).toBe(false)
			expect(Rules.respawnReady(1000, 1000 + wait - 1, wait)).toBe(false)
			expect(Rules.respawnReady(1000, 1000 + wait, wait)).toBe(true)
		end)
		it("F03: every catalog permanent boss has its own respawn time (30 min provisional), validated", function()
			local Rules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
			local Encounters = Runtime.require("ReplicatedStorage/Shared/Config/Encounters")
			local bosses = Runtime.require("ServerScriptService/Server/Catalog/bosses")
			expect(#bosses).toBe(8)
			for _, boss in bosses do
				expect(Encounters.RespawnSecondsByBoss[boss.id]).toBe(1800)
				expect(Rules.respawnSeconds(Encounters, boss.id)).toBe(1800)
			end
			local custom = { PermanentRespawnSeconds = 1800, RespawnSecondsByBoss = { ["H.B1"] = 600 } }
			expect(Rules.respawnSeconds(custom, "H.B1")).toBe(600)
			expect(Rules.respawnSeconds(custom, "H.B2")).toBe(1800)
		end)
		it("F03: a wipe never locks or rewards; success settles once; each spawn has its own receipt", function()
			local Rules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
			local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")
			local first = Rules.new("H.B1:job:1")
			Contribution.record(first.ledger, 1, 50)
			Rules.wipe(first)
			expect(first.done).toBe(false)
			expect(first.attempt).toBe(2)
			Contribution.record(first.ledger, 1, 50)
			expect(#Rules.succeed(first)).toBe(1)
			expect(#Rules.succeed(first)).toBe(0) -- a second death / settle grants nothing
			local respawned = Rules.new("H.B1:job:2")
			expect(Rules.receiptKey(respawned) ~= Rules.receiptKey(first)).toBe(true)
		end)
		it("F03: one live instance per boss; the respawn time is checked before anything spawns", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/server/Services/Map/EncounterService.luau")
			local start = assert(string.find(source, "function EncounterService:StartAtArena", 1, true))
			local live = assert(string.find(source, "if entry.def.id == encounterId then", start, true))
			local ready =
				assert(string.find(source, "EncounterRules.respawnReady(defeatedAt[encounterId]", start, true))
			local spawn = assert(string.find(source, "EncounterService:Start_(", ready, true))
			expect(live < ready and ready < spawn).toBe(true)
			-- only a success records the defeat (a wipe resets the boss instead)
			local settleAt = assert(string.find(source, "local function settle", 1, true))
			local _, writes = string.gsub(source, "defeatedAt%[[^%]]+%] = ", "")
			expect(writes).toBe(1)
			expect(string.find(source, "defeatedAt[entry.def.id] = Clock.now()", settleAt, true) ~= nil).toBe(true)
		end)
		it("EncounterService checks the respawn time on the Challenge prompt and in StartAtArena", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/server/Services/Map/EncounterService.luau")
			local _, uses = string.gsub(source, "EncounterRules%.respawnReady%(", "")
			expect(uses >= 2).toBe(true)
			expect(string.find(source, "defeatedAt[entry.def.id] = Clock.now()", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("Regression | 0.45 F01 Ghost status has no time limit", function()
		local fs = require("@lune/fs")
		it("no Ghost timer remains in config, state, run data or HUD", function()
			local Maps = Runtime.require("ReplicatedStorage/Shared/Config/Maps")
			expect(Maps.GhostTimeLimit).toBeNil()
			local state = fs.readFile("src/server/Services/Map/StateService.luau")
			expect(string.find(state, "ghost time ran out", 1, true)).toBeNil()
			expect(string.find(state, "GhostEndsAt", 1, true)).toBeNil()
			expect(string.find(state, "GhostTimeLimit", 1, true)).toBeNil()
			local raid = fs.readFile("src/server/Services/Common/RaidService.luau")
			expect(string.find(raid, "GetGhostSecondsLeft", 1, true)).toBeNil()
			local hud = fs.readFile("src/client/Controllers/Map/RunHudController.luau")
			expect(string.find(hud, "GhostEndsAt", 1, true)).toBeNil()
			-- every remaining way to turn Red names a crime or a sale
			for reason in string.gmatch(state, 'MakeRed%(player, "([^"]+)"') do
				expect(reason ~= "ghost time ran out").toBe(true)
			end
		end)
	end)

	describe("Regression | 0.45 F02 criminal commerce", function()
		local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
		local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
		local TradeLedger = Runtime.require("ServerScriptService/Server/Util/TradeLedger")
		local function firstOf(kind: string, rarity: string?): string
			for id, template in Items do
				if
					type(template) == "table"
					and template.kind == kind
					and (rarity == nil or template.rarity == rarity)
				then
					return id
				end
			end
			error(`no {kind} template`)
		end

		it(
			"ordinary valuables (incl. regional loot) can't trade; equipment and tomes still can; bound never",
			function()
				expect(ItemRules.tradeBlockReason({ uid = "a", id = "H.I1", tier = 1 })).toBe(
					"ordinary loot sells only to merchants in expedition maps"
				)
				expect(ItemRules.tradeBlockReason({ uid = "b", id = firstOf("Valuable"), tier = 1 }) ~= nil).toBe(true)
				expect(ItemRules.tradeBlockReason({ uid = "c", id = firstOf("Wand"), tier = 1 })).toBeNil()
				expect(ItemRules.tradeBlockReason({ uid = "d", id = firstOf("Spell"), tier = 1 })).toBeNil()
				expect(ItemRules.tradeBlockReason({ uid = "e", id = firstOf("Wand"), tier = 1, bound = true }) ~= nil).toBe(
					true
				)
				expect(ItemRules.tradeBlockReason({ uid = "f", id = "Nope", tier = 1 })).toBe("unknown item")
			end
		)

		it(
			"only Mythical and Divine collectibles are tradable valuables; an instance field can't upgrade one",
			function()
				expect(ItemRules.TradableValuableRarities.Mythical).toBe(true)
				expect(ItemRules.TradableValuableRarities.Divine).toBe(true)
				expect(ItemRules.TradableValuableRarities.Legendary).toBeNil()
				-- a forged instance rarity on an ordinary valuable changes nothing
				local forged = { uid = "g", id = "H.I1", tier = 1, r = "Divine" }
				expect(ItemRules.tradeBlockReason(forged) ~= nil).toBe(true)
			end
		)

		it("the ledger refuses to list or offer an ordinary valuable and touches nothing", function()
			local store = TradeLedger.memoryStore()
			local item = { uid = "v1", id = "H.I1", tier = 1 }
			local seller = {
				Gold = 0,
				Stash = { item },
				Trades = { Open = {}, Applied = {}, Escrow = {} },
			}
			local record, reason = TradeLedger.list(store, seller, 1, "tv", "v1", 500, 25)
			expect(record).toBeNil()
			expect(reason).toBe("ordinary loot sells only to merchants in expedition maps")
			expect(seller.Stash[1]).toBe(item)
			expect(#seller.Trades.Escrow).toBe(0)
			expect(store.update("trade:tv", function()
				return nil
			end)).toBeNil()
		end)

		it("merchants trade only in expedition maps, and a Ghost turns Red only after a completed sale", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/server/Services/Map/MerchantService.luau")
			local guard = string.find(source, 'PlaceInfo.kind() ~= "Map"', 1, true)
			local empty = string.find(source, "if #sold == 0 then", 1, true)
			local red = string.find(source, 'StateService:MakeRed(player, "sold to a merchant")', 1, true)
			expect(guard ~= nil and empty ~= nil and red ~= nil).toBe(true)
			expect((guard :: number) < (empty :: number) and (empty :: number) < (red :: number)).toBe(true)
		end)
	end)

	describe("Regression | 0.45 F05 escort control", function()
		local Escort = Runtime.require("ServerScriptService/Server/Util/EscortControl")
		local config = { inactiveSeconds = 12 }
		local function c(near: boolean, extra: { [string]: any }?): any
			local x = { eligible = true, ready = true, near = near, inArea = true }
			for k, v in extra or {} do
				x[k] = v
			end
			return x
		end

		it(
			"only an eligible, event-ready participant next to the cart can take control; one driver at a time",
			function()
				local s = Escort.new()
				expect(Escort.claim(s, 1, c(true, { eligible = false }), 0)).toBe(false)
				expect(Escort.claim(s, 1, c(true, { ready = false }), 0)).toBe(false)
				expect(Escort.claim(s, 1, c(false), 0)).toBe(false)
				expect(Escort.claim(s, 1, c(true), 0)).toBe(true)
				expect(Escort.claim(s, 2, c(true), 0)).toBe(false) -- held by player 1
				expect(Escort.claim(s, 1, c(true), 1)).toBe(true) -- the driver may press again
				expect(s.driver).toBe(1)
			end
		)

		it("disconnect, leaving the run or the area release at once and hand over to a ready player nearby", function()
			for _, case in
				{
					{ nil, "left" },
					{ c(true, { eligible = false }), "ineligible" },
					{ c(false, { inArea = false }), "away" },
				}
			do
				local s = Escort.new()
				Escort.claim(s, 5, c(true), 0)
				local driver, why =
					Escort.update(s, { [5] = case[1], [9] = c(true), [7] = c(true, { ready = false }) }, 1, config)
				expect(why).toBe(case[2])
				expect(driver).toBe(9) -- 7 is near but not event-ready
			end
		end)

		it("inactivity past the threshold releases; staying near keeps control; nobody near = cart waits", function()
			local s = Escort.new()
			Escort.claim(s, 3, c(true), 0)
			expect((Escort.update(s, { [3] = c(false) }, 11, config))).toBe(3) -- away 11 s, still the driver
			expect((Escort.update(s, { [3] = c(true) }, 11.5, config))).toBe(3) -- came back: timer resets
			expect((Escort.update(s, { [3] = c(false) }, 23, config))).toBe(3)
			local driver, why = Escort.update(s, { [3] = c(false), [4] = c(false) }, 24, config)
			expect(driver).toBeNil()
			expect(why).toBe("inactive")
			-- the former driver can retake it by coming back and pressing again
			expect(Escort.claim(s, 3, c(true), 30)).toBe(true)
		end)

		it("reassignment is deterministic and never picks an ineligible player", function()
			local s = Escort.new()
			local driver = Escort.update(s, {
				[30] = c(true),
				[12] = c(true),
				[2] = c(true, { eligible = false, ready = false }),
				[8] = c(false),
			}, 0, config)
			expect(driver).toBe(12)
		end)

		it("the escort uses EscortControl, holds position when released and has valid config", function()
			local fs = require("@lune/fs")
			local source = fs.readFile("src/server/Util/AuthoredFieldEvents.luau")
			expect(string.find(source, "EscortControl.claim(", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "EscortControl.update(", 1, true) ~= nil).toBe(true)
			-- the old rewind-on-leave path is gone: the only reset is after the route ends
			local _, resets = string.gsub(source, "cart%.Position = start", "")
			expect(resets).toBe(1)
			local Events = Runtime.require("ReplicatedStorage/Shared/Config/Events")
			expect(Events.Escort.InactiveSeconds > 0).toBe(true)
			expect(Events.Escort.AreaRadius >= Events.Escort.ControlRange).toBe(true)
		end)
	end)

	describe("Regression | 0.45 D13 every expedition region has a merchant who buys loot", function()
		it("each region's catalog NPCs include at least two buyers (F02 left no other outlet)", function()
			local fs = require("@lune/fs")
			local serde = require("@lune/serde")
			local source = fs.readFile("src/server/Util/AuthoredNpcServices.luau")
			local block = assert(string.match(source, "local buyers: { %[string%]: boolean } = (%b{})"))
			local roles: { [string]: boolean } = {}
			for bare in string.gmatch(block, "%s([%a]+) = true") do
				roles[bare] = true
			end
			for quoted in string.gmatch(block, '%["([^"]+)"%] = true') do
				roles[quoted] = true
			end
			expect(roles.conservator and roles.curator).toBe(true)
			local npcs = serde.decode("json", fs.readFile("content/0.4.2/catalog/npcs.json"))
			for _, region in { "H", "S", "M", "A" } do
				local n = 0
				for _, npc in npcs do
					if string.sub(npc.id, 1, 2) == region .. "." and roles[npc.role] then
						n += 1
					end
				end
				expect(n >= 2).toBe(true)
			end
		end)
	end)
end
