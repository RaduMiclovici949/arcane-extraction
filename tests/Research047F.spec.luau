--!strict
-- 0.47 Chapter F, lane F-research (docs/audits/0.47/F/RESEARCH.md; bible F04
-- Research_100 + Research_Lore_Entries, fixture tests/fixtures/Research047F.json
-- written by tools/audit/research047.py):
--   * the 27 canonical research projects are unchanged;
--   * the 73 new GDE.Research rows: 68 built with their bible ids and numbers,
--     5 fishing-bait knowledge rows never built (FA-0.47-09);
--   * every input is a real template, obtainable now or named in an OPEN row;
--   * founder FA-0.47-10 access classes: public reading room for tier <= 2
--     only, one slot, no queue; tier 3-4 Laboratory experiments at home;
--   * a real prerequisite (field observation in the Atlas) before any start;
--   * each unlock kind has its real effect under one idempotent receipt,
--     offline completion included; lore is granted and readable.
-- Service tests run the REAL ResearchService and ReceiptService with fake
-- owners (inventory, buildings, Grimoire, unlocks) and a fake clock / place.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Services = require("./lib/Services")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Research047 = Runtime.require(Shared .. "Config/Research047")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local StationConfig = Runtime.require(Shared .. "Config/PublicStations047")
	local PoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Acquisition = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Knowledge = Runtime.require(Shared .. "Util/ResearchKnowledge")
	local GrimoireRules = Runtime.require(Shared .. "Util/GrimoireRules")
	local GrimoireDetails = Runtime.require(Shared .. "Util/GrimoireDetails")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")
	local PublicStations = Runtime.require(Shared .. "Util/PublicStations")
	local Text = Runtime.require(Shared .. "Util/Text")

	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Research047F.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")
	local STRIP = "GDE.Item.ThermalWitnessStrip"

	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end

	-- register rows by status (column 6)
	local rowsByStatus: { [string]: { string } } = {}
	for line in string.gmatch(obligations, "[^\n]+") do
		if string.sub(line, 1, 5) == "| OB-" then
			local cells = string.split(line, "|")
			local status = cells[7] and string.gsub(cells[7], "^%s*(.-)%s*$", "%1") or ""
			local key = if string.sub(status, 1, 4) == "OPEN"
				then "OPEN"
				elseif string.sub(status, 1, 16) == "ACCEPTED_BLOCKED" then "BLOCKED"
				else "OTHER"
			rowsByStatus[key] = rowsByStatus[key] or {}
			table.insert(rowsByStatus[key], line)
		end
	end
	local function inRow(status: string, id: string): boolean
		for _, row in rowsByStatus[status] or {} do
			if has(row, `\`{id}\``) then
				return true
			end
		end
		return false
	end

	-- live sources today: unconditioned district pool entries, caravan stock,
	-- 0.47 vendor offers, bound acquisition sources
	local live: { [string]: boolean } = {}
	for _, entries in PoolItems do
		for _, entry in entries do
			if not entry.condition then
				live[entry.id] = true
			end
		end
	end
	for _, caravan in Caravans.List do
		for _, id in caravan.stock do
			live[id] = true
		end
	end
	for _, list in Shops.Vendor047 do
		for _, offer in list do
			live[offer.templateId] = true
		end
	end
	for _, source in Acquisition.Sources do
		if source.status == "bound" then
			live[source.item] = true
		end
	end

	-------------------------------------------------------------------------
	-- the real ResearchService with fake owners
	-------------------------------------------------------------------------
	local function setup(opts: { hub: string?, distance: number?, library: boolean? }?)
		local o = opts or {}
		local net = Services.net()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(47, fakes.Players)
		table.insert(fakes.Players.list, player)
		local clock = { now = 1000 }
		local data: any = {
			Level = 60,
			Gold = 100000,
			Stash = {},
			Research = { Done = {}, Queue = {} },
			Progress = { Atlas = {}, Achievements = {} },
			Grimoire = {},
			Unlocks = {},
			Receipts = {},
			Quests = { Active = {}, Done = {}, ItemClaims = {} },
			House = { Tier = 0, Buildings = {}, Decor = {} },
		}
		local loaded: { (Player) -> () } = {}
		local nextUid = 0
		local function give(templateId: string, count: number)
			for _ = 1, count do
				nextUid += 1
				table.insert(data.Stash, { uid = `u{nextUid}`, id = templateId, tier = 1 })
			end
		end
		local function count(templateId: string): number
			local n = 0
			for _, item in data.Stash do
				if item.id == templateId then
					n += 1
				end
			end
			return n
		end
		local DataService = {
			GetData = function()
				return data
			end,
			IsLoaded = function()
				return true
			end,
			OnLoaded = function(_, fn)
				table.insert(loaded, fn)
			end,
		}
		local modules = {
			Net = net,
			RateLimit = { -- the cooldown is real time; these requests are spaced by intent
				new = function()
					return function()
						return true
					end
				end,
			},
			Clock = {
				now = function()
					return clock.now
				end,
			},
			PlaceInfo = {
				kind = function()
					return "Neighborhood"
				end,
				neighborhoodId = function()
					return o.hub or "H.HOME"
				end,
			},
			PublicStationReach = {
				distance = function()
					return o.distance
				end,
			},
		}
		local Receipts = Services.load(Runtime, Server .. "Services/Common/ReceiptService", env, modules)
		Receipts:Init({ DataService = DataService })
		local Service = Services.load(Runtime, Server .. "Services/Neighborhood/ResearchService", env, modules)
		Service:Init({
			DataService = DataService,
			InventoryService = {
				CountInStash = function(_, _p, templateId)
					return count(templateId)
				end,
				Transact = function(_, _p, spec)
					if spec.spendGold and data.Gold < spec.spendGold then
						return false, "not enough gold"
					end
					for _, req in spec.takeFromStash or {} do
						if count(req.templateId) < req.count then
							return false, "missing"
						end
					end
					data.Gold -= spec.spendGold or 0
					for _, req in spec.takeFromStash or {} do
						local left = req.count
						for i = #data.Stash, 1, -1 do
							if left > 0 and data.Stash[i].id == req.templateId then
								table.remove(data.Stash, i)
								left -= 1
							end
						end
					end
					return true
				end,
				Refresh = function() end,
			},
			BuildingService = {
				HasKind = function()
					return o.library == true
				end,
			},
			HouseService = { PushSnapshot = function() end },
			ReceiptService = Receipts,
			ProgressionService = {
				DiscoverEntry = function(_, _p, key)
					return GrimoireRules.discover(data.Grimoire, key)
				end,
				CatalogueEntries = function(_, _p, keys)
					local n = 0
					for _, key in keys do
						if GrimoireRules.catalogue(data.Grimoire, key) then
							n += 1
						end
					end
					return n
				end,
			},
			UnlockService = {
				Grant = function(_, _p, id)
					if data.Unlocks[id] then
						return false
					end
					data.Unlocks[id] = true
					return true
				end,
			},
		})
		Service:Start()
		local remote = net.get("RequestStartResearch")
		local function request(id: string)
			clock.now += 1
			remote.OnServerEvent:Fire(player, id)
		end
		local function notes(): { string }
			local out = {}
			for _, sent in net.sent do
				if sent.remote == "Notify" then
					table.insert(out, sent.args[1])
				end
			end
			return out
		end
		local function lastNote(): string
			local list = notes()
			return list[#list] or ""
		end
		local function login()
			for _, fn in loaded do
				fn(player)
			end
		end
		return {
			service = Service,
			receipts = Receipts,
			player = player,
			data = data,
			clock = clock,
			give = give,
			count = count,
			request = request,
			notes = notes,
			lastNote = lastNote,
			login = login,
		}
	end

	-- a save that has done the field work of `def` and holds its inputs
	local function ready(h: any, id: string)
		local def = Research.ById[id]
		h.data.Progress.Atlas[def.district] = 1
		for _, req in def.valuables do
			h.give(req.templateId, req.count)
		end
		return def
	end

	-------------------------------------------------------------------------

	describe("0.47 F research | catalogue", function()
		it("the 27 canonical research projects are unchanged (bible legacy_reference)", function()
			expect(#fixture.legacy).toBe(27)
			for _, row in fixture.legacy do
				local def = Research.ById[row.id]
				expect(`{row.id} {def ~= nil}`).toBe(`{row.id} true`)
				local valuables = {}
				for _, req in def.valuables do
					table.insert(valuables, `{req.templateId}:{req.count}`)
				end
				local output = if def.unlocksSpellSlots
					then `unlocksSpellSlots={def.unlocksSpellSlots}`
					else `unlocksItem={def.unlocksItem}`
				expect(`{row.id} {def.minHouseTier} {def.gold} {def.seconds} {table.concat(valuables, ";")} {output}`).toBe(
					`{row.id} {row.tier} {row.gold} {row.seconds} {row.valuables} {row.output}`
				)
				-- untouched by 0.47: no knowledge, no public access, no experiment
				expect(def.unlock == nil and def.access == nil and def.publicStation == nil).toBe(true)
				expect(Knowledge.prerequisite({}, def)).toBeNil()
				expect(Knowledge.laboratory({}, def)).toBeNil()
			end
			expect(Research.List[1].id).toBe("ThirdCircle")
			expect(Research.List[2].id).toBe("FourthCircle")
		end)

		it("73 new bible rows: 68 built with their exact ids and numbers, 5 bait rows never built", function()
			expect(#fixture.new).toBe(73)
			local blocked: { [string]: boolean } = {}
			for _, id in fixture.blocked do
				blocked[id] = true
			end
			expect(#fixture.blocked).toBe(5)
			local built = 0
			for _, row in fixture.new do
				local def = Research.ById[row.id]
				if blocked[row.id] then
					expect(def).toBeNil()
					expect(`{row.id} {row.kind} {inRow("BLOCKED", row.id)}`).toBe(`{row.id} recipe_knowledge true`)
				else
					built += 1
					expect(`{row.id} {def ~= nil}`).toBe(`{row.id} true`)
					expect(
						`{def.minHouseTier} {def.gold} {def.seconds} {def.unlock.kind} {def.unlock.target} {def.region} {def.district} {def.site}`
					).toBe(
						`{row.tier} {row.gold} {row.seconds} {row.kind} {row.target} {row.region} {row.district} {row.site}`
					)
					-- the bible inputs, plus the Thermal Witness Strip on Cryostatic Salt studies
					local want = {}
					for _, input in row.inputs do
						table.insert(want, `{input[1]}:{input[2]}`)
						if input[1] == "GDE.Item.CryostaticSalt" then
							table.insert(want, `{STRIP}:1`)
						end
					end
					local got = {}
					for _, req in def.valuables do
						table.insert(got, `{req.templateId}:{req.count}`)
					end
					expect(`{row.id} {table.concat(got, ",")}`).toBe(`{row.id} {table.concat(want, ",")}`)
					expect(#def.observation > 0).toBe(true)
				end
			end
			expect(built).toBe(68)
			expect(#Research047.List).toBe(68)
		end)

		it("the bible unlock split is 36 recipe / 25 Grimoire / 12 clue; the built rows keep their kind", function()
			local bible, runtime = {}, {}
			for _, row in fixture.new do
				bible[row.kind] = (bible[row.kind] or 0) + 1
			end
			for _, def in Research047.List do
				runtime[def.unlock.kind] = (runtime[def.unlock.kind] or 0) + 1
			end
			expect(`{bible.recipe_knowledge} {bible.grimoire_entry} {bible.clue_index}`).toBe("36 25 12")
			expect(`{runtime.recipe_knowledge} {runtime.grimoire_entry} {runtime.clue_index}`).toBe("31 25 12")
		end)

		it("every input is a template, obtainable now or named in an OPEN row; none is a fish", function()
			local pending, liveCount = 0, 0
			for _, def in Research047.List do
				for _, req in def.valuables do
					local template = Items[req.templateId]
					expect(`{req.templateId} {template ~= nil}`).toBe(`{req.templateId} true`)
					expect(template.theme ~= "Fish" and template.kind ~= "Fish").toBe(true)
					if template.sourcePending or not live[req.templateId] then
						pending += 1
						expect(`{req.templateId} open {inRow("OPEN", req.templateId)}`).toBe(
							`{req.templateId} open true`
						)
					else
						liveCount += 1
					end
				end
			end
			expect(pending > 0 and liveCount > 0).toBe(true)
		end)

		it("OB-F-24: the Thermal Witness Strip is a research specimen input (it is sold today)", function()
			local users = {}
			for _, def in Research047.List do
				for _, req in def.valuables do
					if req.templateId == STRIP then
						table.insert(users, def.id)
					end
				end
			end
			table.sort(users)
			expect(table.concat(users, " ")).toBe("GDE.Research.008 GDE.Research.057")
			expect(live[STRIP]).toBe(true)
		end)
	end)

	describe("0.47 F research | access classes (founder FA-0.47-10)", function()
		it("tier <= 2 is public at its region's reading room; tier 3-4 and inherited research are home only", function()
			for _, def in Research.List do
				if def.unlock and def.minHouseTier <= StationConfig.MaxPublicTier then
					expect(`{def.id} {def.access} {def.publicStation}`).toBe(
						`{def.id} public SP.Public.{def.region}.Research`
					)
				else
					expect(`{def.id} {PublicStations.accessOf(def :: any)}`).toBe(`{def.id} home`)
					expect(def.publicStation).toBeNil()
				end
			end
		end)

		it("each reading room serves exactly its region's basic projects; no station serves tier 3-4", function()
			local total = 0
			for _, station in StationConfig.List do
				local served = Knowledge.served(station.id)
				if station.kind ~= "Research" then
					expect(#served).toBe(0)
				end
				for _, id in served do
					local def = Research.ById[id]
					expect(`{id} {def.minHouseTier <= 2} {def.region}`).toBe(`{id} true {station.region}`)
					expect(station.kind).toBe("Research")
				end
				total += #served
				for _, def in Research.List do
					if def.minHouseTier >= 3 or not def.unlock then
						expect(Knowledge.servedAt(station.id, def)).toBe(false)
					end
				end
			end
			local basic = 0
			for _, def in Research047.List do
				if def.minHouseTier <= 2 then
					basic += 1
				end
			end
			expect(total).toBe(basic)
			expect(basic).toBe(32)
		end)
	end)

	describe("0.47 F research | unlock kinds resolve to their real records", function()
		it("Grimoire targets are Chronicles entries (Chronicles v2 = 12 quests + 12 oaths + 13 lore)", function()
			local chronicles = Grimoire.ById.Chronicles
			expect(chronicles.version).toBeAtLeast(2)
			expect(chronicles.size).toBeAtLeast(37)
			expect(#chronicles.entries).toBeAtLeast(37)
			for _, def in Research047.List do
				local effect = Knowledge.effect(def)
				local kind = def.unlock.kind
				if kind == "recipe_knowledge" then
					expect(string.match(def.unlock.target, "^GDE%.Recipe%.%d%d%d$") ~= nil).toBe(true)
					expect(effect.discover == nil and effect.catalogue == nil).toBe(true)
				elseif kind == "clue_index" then
					expect(Exploration.SecretById[def.unlock.target] ~= nil).toBe(true)
					expect(effect.discover).toBe(`Place:{def.unlock.target}`)
					expect(Grimoire.ChapterOf[effect.discover]).toBe("Atlas")
				else
					local key = effect.catalogue or effect.discover
					expect(`{def.id} {Grimoire.ChapterOf[key]}`).toBe(`{def.id} Chronicles`)
					if effect.catalogue then
						expect(effect.unlock).toBe(`Lore_{def.unlock.target}`)
					else
						expect(Quests047.ById[def.unlock.target].kind).toBe("Path")
					end
				end
			end
		end)

		it("13 lore entries: each granted by its source research, readable once catalogued", function()
			expect(#Research047.Lore).toBe(13)
			expect(#fixture.lore).toBe(13)
			for _, row in fixture.lore do
				local entry = Research047.LoreById[row.id]
				local source = Research.ById[row.source]
				expect(`{row.id} {entry ~= nil} {source ~= nil}`).toBe(`{row.id} true true`)
				expect(source.unlock.target).toBe(row.id)
				expect(Knowledge.loreOf(source)).toBe(entry)
				local key = `Lore:{row.id}`
				local unknown = GrimoireDetails.page(key, {})
				expect(table.find(unknown.info, entry.text)).toBeNil()
				local read = GrimoireDetails.page(key, { [key] = true })
				expect(read.title).toBe(entry.title)
				expect(table.find(read.info, entry.text) ~= nil).toBe(true)
				expect(GrimoireDetails.title(key, "Catalogued")).toBe(entry.title)
			end
		end)

		it("a studied clue shows the clue on the Atlas page and never solves the secret", function()
			local secretId = "GDE.Secret.H.D01.1"
			local key = `Place:{secretId}`
			local page = GrimoireDetails.page(key, { [key] = false })
			expect(page.title).toBe("Undiscovered secret")
			expect(
				table.find(
					page.info,
					Text.format("Grimoire.ResearchClue", { clue = Exploration.SecretById[secretId].clue })
				) ~= nil
			).toBe(true)
			local data = { Grimoire = { [key] = false }, Progress = { Atlas = {} }, Quests = { ItemClaims = {} } }
			expect(ExploreRules.discovered(data, secretId)).toBe(false)
			-- the Path oath page of a GDE quest has its bible title
			expect(GrimoireDetails.title("Quest:GDE.Quest.Path.Pyromancer", "Discovered")).toBe(
				Quests047.ById["GDE.Quest.Path.Pyromancer"].title
			)
		end)
	end)

	describe("0.47 F research | experiment prerequisites", function()
		it("no field observation = refused; a solved secret's clue study = refused; Laboratory for tier 3-4", function()
			local def = Research.ById["GDE.Research.049"] -- clue, H.D01
			local data: any = { Progress = { Atlas = {} }, Quests = { ItemClaims = {} }, Receipts = {} }
			expect(Knowledge.prerequisite(data, def)).toBe("Research.NeedsObservation")
			data.Progress.Atlas["H.D02"] = 1 -- another district proves nothing
			expect(Knowledge.prerequisite(data, def)).toBe("Research.NeedsObservation")
			data.Progress.Atlas["H.D01"] = 1
			expect(Knowledge.prerequisite(data, def)).toBeNil()
			data.Quests.ItemClaims[ExploreRules.claimKey(def.unlock.target)] = true
			expect(Knowledge.prerequisite(data, def)).toBe("Research.ClueSolved")

			local lab = Research.ById["GDE.Research.002"] -- tier 3
			local function house(tier: number, buildings: { [string]: number }): any
				local list = {}
				for kind, level in buildings do
					table.insert(list, { Type = kind, Level = level })
				end
				return { House = { Tier = tier, Buildings = list, Decor = {} }, Level = 60 }
			end
			expect(Knowledge.laboratory(house(2, { ArcaneLibrary = 1 }), lab)).toBe("Research.NeedsLaboratory")
			expect(Knowledge.laboratory(house(3, {}), lab)).toBe("Research.NeedsLaboratory")
			expect(Knowledge.laboratory(house(3, { ArcaneLibrary = 1 }), lab)).toBeNil()
			expect(Knowledge.laboratory(house(0, {}), Research.ById["GDE.Research.004"])).toBeNil() -- tier 2
		end)

		it("every built project's district has a record stone site (the observation is reachable)", function()
			for _, def in Research047.List do
				expect(`{def.id} {table.find(Exploration.Districts, def.district) ~= nil}`).toBe(`{def.id} true`)
				expect(Exploration.SiteById[`GDE.Site.{def.district}.2`] ~= nil).toBe(true)
				expect(Exploration.SiteById[def.site].district).toBe(def.district)
			end
		end)
	end)

	describe("0.47 F research | ResearchService (real) at a reading room and at home", function()
		it("public: a basic project starts at the reading room without any property", function()
			local h = setup({ hub = "S.HOME", distance = 5 })
			local def = ready(h, "GDE.Research.004")
			h.request(def.id)
			expect(h.data.Research.Active and h.data.Research.Active.Id).toBe(def.id)
			expect(h.data.Gold).toBe(100000 - def.gold)
			expect(h.count("GDE.Item.CanalPearlSilt")).toBe(0)
			expect(h.data.House.Tier).toBe(0)
		end)

		it("a bare click (no field observation) starts nothing and takes nothing", function()
			local h = setup({ hub = "S.HOME", distance = 5 })
			local def = Research.ById["GDE.Research.004"]
			for _, req in def.valuables do
				h.give(req.templateId, req.count)
			end
			h.request(def.id)
			expect(h.data.Research.Active).toBeNil()
			expect(h.data.Gold).toBe(100000)
			expect(h.count("GDE.Item.CanalPearlSilt")).toBe(4)
			expect(has(h.lastNote(), "Field observation needed")).toBe(true)
		end)

		it("home-exclusive research is refused at a public station (tier 3-4 and inherited)", function()
			local h = setup({ hub = "M.HOME", distance = 5 })
			local def = ready(h, "GDE.Research.002") -- M, tier 3, home
			h.request(def.id)
			expect(h.data.Research.Active).toBeNil()
			expect(h.data.Gold).toBe(100000)
			h.request("ShadowBolt") -- inherited: home Library only
			expect(h.data.Research.Active).toBeNil()
			expect(h.lastNote()).toBe(Text.get("Research.BuildAnArcaneLibrary"))
			-- wrong hub / too far / level gate: the public rules refuse
			local far = setup({ hub = "S.HOME", distance = 40 })
			ready(far, "GDE.Research.004")
			far.request("GDE.Research.004")
			expect(far.data.Research.Active).toBeNil()
			expect(far.lastNote()).toBe(Text.get("PublicStations.TooFar"))
			local elsewhere = setup({ hub = "H.HOME", distance = 5 })
			ready(elsewhere, "GDE.Research.004")
			elsewhere.request("GDE.Research.004")
			expect(elsewhere.data.Research.Active).toBeNil()
		end)

		it("one public slot and no queue: a second public project waits, nothing is queued", function()
			local h = setup({ hub = "H.HOME", distance = 5 })
			local first = ready(h, "GDE.Research.061")
			local second = ready(h, "GDE.Research.037")
			h.request(first.id)
			expect(h.data.Research.Active.Id).toBe(first.id)
			local gold = h.data.Gold
			h.request(second.id)
			expect(h.data.Research.Active.Id).toBe(first.id)
			expect(#h.data.Research.Queue).toBe(0)
			expect(h.data.Gold).toBe(gold)
			expect(h.lastNote()).toBe(Text.get("Research.PublicSlotBusy"))
		end)

		it("home Laboratory: tier 3-4 projects start only with the Laboratory room at that tier", function()
			local h = setup({ hub = "M.HOME", distance = 999, library = true })
			h.data.House = { Tier = 2, Buildings = { { Type = "ArcaneLibrary", Level = 1 } }, Decor = {} }
			h.data.Property = { Neighborhood = "M.HOME" }
			local def = ready(h, "GDE.Research.008") -- M.D03, tier 3, Cryostatic Salt + strip
			h.request(def.id)
			expect(h.data.Research.Active).toBeNil()
			h.data.House.Tier = 3
			h.request(def.id)
			expect(h.data.Research.Active and h.data.Research.Active.Id).toBe(def.id)
			expect(h.count(STRIP)).toBe(0) -- the specimen record is consumed (OB-F-24)
			expect(h.count("GDE.Item.CryostaticSalt")).toBe(0)
		end)

		it("offline completion settles each unlock kind once under one receipt; lore is granted", function()
			local h = setup({ hub = "H.HOME", distance = 5 })
			local cases = {
				{ id = "GDE.Research.061", key = "Lore:GDE.Lore.H.D06.61", state = true },
				{ id = "GDE.Research.049", key = "Place:GDE.Secret.H.D01.1", state = false },
				{ id = "GDE.Research.037", key = "Quest:GDE.Quest.Path.Pyromancer", state = false },
				{ id = "GDE.Research.004", key = nil, state = nil },
			}
			for _, case in cases do
				local def = ready(h, case.id)
				h.data.Research.Active = { Id = def.id, EndsAt = h.clock.now - 10 } -- finished while offline
				local before = #h.notes()
				h.login()
				expect(table.find(h.data.Research.Done, def.id) ~= nil).toBe(true)
				expect(h.service:IsDone(h.player, def.id)).toBe(true) -- what the recipe lane reads
				expect(h.data.Receipts[Knowledge.receiptKey(def.id)] ~= nil).toBe(true)
				if case.key then
					expect(`{case.id} {h.data.Grimoire[case.key]}`).toBe(`{case.id} {case.state}`)
				end
				expect(Knowledge.applied(h.data, def)).toBe(true)
				expect(#h.notes()).toBe(before + 1)
				-- a retry (next login / tick) grants nothing again
				h.login()
				expect(#h.notes()).toBe(before + 1)
				expect(h.receipts:Claim(h.player, Knowledge.receiptKey(def.id), "Research", function() end)).toBe(
					"duplicate"
				)
			end
			expect(h.data.Unlocks["Lore_GDE.Lore.H.D06.61"]).toBe(true)
			expect(has(h.notes()[1], Research047.LoreById["GDE.Lore.H.D06.61"].title)).toBe(true)
			-- the clue never solved the secret, nothing was claimed or recorded in the Atlas
			expect(ExploreRules.discovered(h.data, "GDE.Secret.H.D01.1")).toBe(false)
			expect(h.data.Progress.Atlas["GDE.Secret.H.D01.1"]).toBeNil()
		end)

		it("a missing effect (refused claim) is retried; an applied one is not", function()
			local h = setup({ hub = "H.HOME", distance = 5 })
			local def = Research.ById["GDE.Research.065"] -- lore H.D07
			table.insert(h.data.Research.Done, def.id) -- done, but the effect never landed
			expect(Knowledge.applied(h.data, def)).toBe(false)
			h.login()
			expect(Knowledge.applied(h.data, def)).toBe(true)
			expect(h.data.Unlocks[`Lore_{def.unlock.target}`]).toBe(true)
			expect(h.data.Receipts[Knowledge.receiptKey(def.id)] ~= nil).toBe(true)
		end)

		it("the window facts: each waiting project says why (server text)", function()
			local h = setup({ hub = "H.HOME", distance = 5 })
			local view = h.service:Describe(h.player)
			expect(has(view.waiting["GDE.Research.049"], "Field observation needed")).toBe(true)
			h.data.Progress.Atlas["H.D01"] = 1
			view = h.service:Describe(h.player)
			expect(view.waiting["GDE.Research.049"]).toBeNil()
			expect(view.waiting.ShadowBolt).toBeNil() -- inherited research has no experiment
		end)
	end)

	describe("0.47 F research | text and obligations", function()
		it("every research message and label has its text", function()
			for _, key in
				{
					"Research.NeedsObservation",
					"Research.ClueSolved",
					"Research.NeedsLaboratory",
					"Research.PublicSlotBusy",
					"Research.CompleteRecipe",
					"Research.CompleteGrimoire",
					"Research.CompleteLore",
					"Research.CompleteClue",
					"Ui.Research.KindRecipe",
					"Ui.Research.KindGrimoire",
					"Ui.Research.KindLore",
					"Ui.Research.KindClue",
				}
			do
				expect(`{key} {type(Strings[key])}`).toBe(`{key} string`)
			end
			for _, def in Research047.List do
				expect(Strings[Knowledge.completeKey(def)] ~= nil).toBe(true)
				expect(Strings[Knowledge.kindLabel(def)] ~= nil).toBe(true)
			end
		end)

		it("OB-F-30 is IMPLEMENTED; the bait rows are ACCEPTED_BLOCKED (FA-0.47-09)", function()
			local row30 = string.match(obligations, "\n| OB%-F%-30 |[^\n]+") or ""
			expect(has(row30, "| IMPLEMENTED |")).toBe(true)
			for _, entry in Research047.Blocked do
				expect(inRow("BLOCKED", entry.id)).toBe(true)
			end
		end)
	end)
end
