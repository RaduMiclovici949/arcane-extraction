--!strict
-- 0.47 Chapter F, lane F-professions (docs/audits/0.47/F/PROFESSIONS.md; bible
-- F04 Profession_Tracks_8, Gather_Nodes, Gardening_Profiles,
-- Restoration_Profiles_40, Material_Service_Sinks, Fishing_16_New_Species and
-- the 26 `work_or_gather` rows of B Special_Acquisition_80; fixture
-- tests/fixtures/Professions047F.json written by tools/audit/professions047.py):
--   * every record resolves to real ids and a runtime path;
--   * profession xp only from verified outcomes, deduplicated and capped;
--   * gather respawn, seeded quality and the gatherTime stat (OB-F-23);
--   * fishing records ACCEPTED_BLOCKED and no fishing code (FA-0.47-09);
--   * gardening caps, offline growth, the home Greenhouse only and the
--     facility tier limit (founder FA-0.47-11);
--   * restoration keeps the same UID, costs more than it gains, one receipt;
--   * sinks are atomic and take each UID once, once per cycle;
--   * the v29 -> v30 migration and the save guard.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Professions = Runtime.require(Shared .. "Config/Professions047")
	local Gathering = Runtime.require(Shared .. "Config/Gathering047")
	local Gardening = Runtime.require(Shared .. "Config/Gardening047")
	local Restoration = Runtime.require(Shared .. "Config/Restoration047")
	local Sinks = Runtime.require(Shared .. "Config/MaterialSinks047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local HomeSites = Runtime.require(Shared .. "Config/HomeSites047")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Data = Runtime.require(Shared .. "Config/Data")
	local BossMaterials = Runtime.require(Shared .. "Config/BossMaterials047")
	local Rarity = Runtime.require(Shared .. "Config/Rarity")
	local ProfessionRules = Runtime.require(Shared .. "Util/ProfessionRules")
	local GardenRules = Runtime.require(Shared .. "Util/GardenRules")
	local RestorationRules = Runtime.require(Shared .. "Util/RestorationRules")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local AcquisitionKeys = Runtime.require(Shared .. "Util/AcquisitionKeys")
	local GatherRules = Runtime.require(Server .. "Util/GatherRules")
	local ServiceDeskRules = Runtime.require(Server .. "Util/ServiceDeskRules")
	local SaveGuard = Runtime.require(Server .. "Util/SaveGuard")
	local SaveMigrations = Runtime.require(Server .. "Util/SaveMigrations")
	local Ascension = Runtime.require(Server .. "Util/Ascension")
	local Roster = Runtime.require(Server .. "Config/NpcRoster047")
	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Professions047F.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	local function count(map: { [string]: any }): number
		local n = 0
		for _ in map do
			n += 1
		end
		return n
	end
	local function room(siteId: string, roomId: string): any?
		local site = Exploration.SiteById[siteId]
		for _, r in site and site.rooms or {} do
			if r.id == roomId then
				return r
			end
		end
		return nil
	end
	local function source(path: string): string
		return fs.readFile(path)
	end
	local function row(id: string): string?
		for line in string.gmatch(obligations, "[^\n]+") do
			if string.sub(line, 1, #id + 3) == `| {id} ` then
				return line
			end
		end
		return nil
	end

	---------------------------------------------------------------------------
	describe("0.47 F professions | records resolve to real ids and a runtime path", function()
		it("7 built tracks with the bible thresholds and non-power rewards; Fishing blocked", function()
			expect(#Professions.List).toBe(7)
			for _, track in Professions.List do
				local bible = fixture.tracks[track.id]
				expect(`{track.id} {bible ~= nil}`).toBe(`{track.id} true`)
				expect(table.concat(track.thresholds, ",")).toBe(table.concat(bible.thresholds, ","))
				expect(table.concat(track.rewards, "|")).toBe(table.concat(bible.rewards, "|"))
				expect(bible.noCombatPower).toBe(true)
				for _, kind in { "Collector", "Grandmaster" } do
					local title = (Cosmetics :: any)[ProfessionRules.titleId(track.key, kind)]
					expect(title and title.slot).toBe("Title")
				end
			end
			expect(Professions.Blocked[1].id).toBe("GDE.Profession.Fishing")
			expect(Professions.ById["GDE.Profession.Fishing"]).toBeNil()
			-- every source the services credit maps to a built track
			for _, sourceKind in
				{ "Gather", "Task", "Potion", "Rune", "Restore", "Sink", "Secret", "Garden", "Research" }
			do
				expect(Professions.ByKey[Professions.Sources[sourceKind]] ~= nil).toBe(true)
			end
		end)

		it("143 gather nodes: real material at the work room of its commission site, bible respawn", function()
			expect(#Gathering.Nodes).toBe(count(fixture.nodes))
			expect(#Gathering.Nodes).toBe(143)
			for _, node in Gathering.Nodes do
				local bible = fixture.nodes[node.id]
				expect(`{node.id} {node.item} {node.site} {node.respawn}`).toBe(
					`{node.id} {bible.item} {bible.site} {bible.respawn}`
				)
				local t = Items[node.item]
				expect(`{node.id} {t ~= nil and not t.sourcePending}`).toBe(`{node.id} true`)
				expect(`{node.id} {room(node.site, Gathering.Room) ~= nil}`).toBe(`{node.id} true`)
				expect(Exploration.SiteById[node.site].access).toBe("commission")
			end
		end)

		it("26 work sources: bound sources at their public site, live items, real conditions", function()
			expect(#Gathering.Work).toBe(26)
			for _, work in Gathering.Work do
				local bible = fixture.work[work.id]
				expect(`{work.id} {work.item} {work.site} {work.source}`).toBe(
					`{work.id} {bible.item} {bible.site} {bible.source}`
				)
				local src = Sources.ById[work.source]
				expect(`{work.source} {src.status} {src.owner} {src.trigger}`).toBe(`{work.source} bound F {work.id}`)
				expect(`{work.item} {Items[work.item].sourcePending == true}`).toBe(`{work.item} false`)
				expect(`{work.id} {room(work.site, Gathering.Room) ~= nil}`).toBe(`{work.id} true`)
				for _, condition in work.conditions do -- the extra bible conditions only
					expect(`{work.id} {table.find(bible.conditions, condition) ~= nil}`).toBe(`{work.id} true`)
				end
			end
			-- OB-F-24: the four gather / work sources of lane F-items
			for _, item in
				{
					"GDE.Item.CryostaticSalt",
					"GDE.Item.LowwaterLumenMoss",
					"GDE.Item.MillstoneGrit",
					"GDE.Item.SuspendedGardenNectar",
				}
			do
				expect(`{item} {Gathering.WorkByItem[item] ~= nil}`).toBe(`{item} true`)
			end
		end)

		it("6 garden profiles grown in the home Greenhouse (FA-0.47-11), real seed and crop", function()
			expect(#Gardening.List).toBe(6)
			for _, profile in Gardening.List do
				local bible = fixture.gardens[profile.id]
				expect(`{profile.item} {profile.growth} {profile.harvest} {profile.cap}`).toBe(
					`{bible.item} {bible.growth} {bible.harvest} {bible.cap}`
				)
				expect(Items[profile.seed] ~= nil and Items[profile.item] ~= nil).toBe(true)
				-- the bible site (the HOME.5 public garden) is only recorded: it was removed
				expect(`{profile.site} {HomeSites.ById[profile.site] ~= nil}`).toBe(`{profile.site} false`)
			end
		end)

		it("40 restorations at their site's service gallery; real eligible items and inputs", function()
			expect(#Restoration.List).toBe(40)
			for _, profile in Restoration.List do
				local bible = fixture.restores[profile.id]
				expect(`{profile.id} {table.concat(profile.eligible, ",")} {profile.input}`).toBe(
					`{profile.id} {table.concat(bible.eligible, ",")} {bible.input}`
				)
				expect(profile.fee >= bible.fee).toBe(true)
				expect(`{profile.id} {room(profile.site, Restoration.Room) ~= nil}`).toBe(`{profile.id} true`)
				expect(Items[profile.input] ~= nil).toBe(true)
				for _, item in profile.eligible do
					expect(`{item} {Items[item] ~= nil}`).toBe(`{item} true`)
				end
			end
		end)

		it("203 sinks at their site's NPC; boss rows sink boss materials (FA-0.47-06)", function()
			expect(#Sinks.List).toBe(count(fixture.sinks))
			expect(#Sinks.List).toBe(203)
			local bossRows = 0
			for _, sink in Sinks.List do
				local bible = fixture.sinks[sink.id]
				expect(`{sink.item} {sink.npc} {sink.quantity} {sink.xp}`).toBe(
					`{bible.item} {bible.npc} {bible.quantity} {bible.xp}`
				)
				expect(`{sink.item} {Items[sink.item] ~= nil}`).toBe(`{sink.item} true`)
				expect(`{sink.npc} {Roster.ById[sink.npc] ~= nil}`).toBe(`{sink.npc} true`)
				expect(`{sink.id} {room(sink.site, Sinks.Room) ~= nil}`).toBe(`{sink.id} true`)
				if sink.boss then
					bossRows += 1
					expect(`{sink.item} {BossMaterials.ByItem[sink.item] ~= nil}`).toBe(`{sink.item} true`)
				end
			end
			expect(bossRows).toBeAtLeast(1)
		end)

		it("each record has its runtime path: services read the configs, remotes and strings exist", function()
			local gather = source("src/server/Services/Map/GatherService.luau")
			local desk = source("src/server/Services/Map/ServiceDeskService.luau")
			local garden = source("src/server/Services/Neighborhood/GardenService.luau")
			local loot = source("src/server/Services/Map/LootService.luau")
			expect(string.find(gather, "Gathering.NodesBySite[siteId]", 1, true) ~= nil).toBe(true)
			expect(string.find(gather, "Gathering.WorkBySite[siteId]", 1, true) ~= nil).toBe(true)
			expect(string.find(desk, "Sinks.BySite[siteId]", 1, true) ~= nil).toBe(true)
			expect(string.find(desk, "Restoration.BySite[siteId]", 1, true) ~= nil).toBe(true)
			expect(string.find(loot, "ServiceDeskService:SearchCache(player, socketId)", 1, true) ~= nil).toBe(true)
			expect(string.find(garden, 'garden = "Greenhouse"', 1, true) ~= nil).toBe(true)
			expect(string.find(garden, 'restore = "Workshop"', 1, true) ~= nil).toBe(true)
			local net = source("src/shared/Net.luau")
			for _, remote in
				{
					"ProfessionSnapshot",
					"RequestProfessionSnapshot",
					"ServiceDeskStock",
					"RequestMaterialSink",
					"RequestRestore",
					"RequestGarden",
				}
			do
				expect(string.find(net, `"{remote}"`, 1, true) ~= nil).toBe(true)
			end
			for _, path in { gather, desk, garden, source("src/server/Services/Common/ProfessionService.luau") } do
				for key in string.gmatch(path, `"((%u%a+)%.%u%a+)"`) do
					if
						string.match(key, "^Gather%.")
						or string.match(key, "^ServiceDesk%.")
						or string.match(key, "^Restoration%.")
						or string.match(key, "^Garden%.")
						or string.match(key, "^Profession%.")
					then
						expect(`{key} {Strings[key] ~= nil}`).toBe(`{key} true`)
					end
				end
			end
			-- both flags are new, off by default, on in the Gameplay profile
			for _, flag in { "Professions047", "Gathering047" } do
				expect(Features.Flags[flag].default).toBe(false)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | xp only from verified outcomes, capped", function()
		it("an action key credits once; a target pays at most the daily cap; the day rolls", function()
			local state = ProfessionRules.empty()
			local day0 = 20000 * 86400
			local a = ProfessionRules.award(state, "Herbalism", "node1", "gather:node1:i1", 20, day0)
			expect(a.granted).toBe(20)
			expect(ProfessionRules.award(state, "Herbalism", "node1", "gather:node1:i1", 20, day0).reason).toBe(
				"duplicate"
			)
			for i = 2, 10 do
				ProfessionRules.award(state, "Herbalism", "node1", `gather:node1:i{i}`, 20, day0)
			end
			expect(state.Xp.Herbalism).toBe(Professions.DailyCap)
			expect(ProfessionRules.award(state, "Herbalism", "node1", "gather:node1:i11", 20, day0).reason).toBe(
				"capped"
			)
			-- another target still pays the same day; the next day the cap resets
			expect(ProfessionRules.award(state, "Herbalism", "node2", "gather:node2:i1", 20, day0).granted).toBe(20)
			expect(ProfessionRules.award(state, "Herbalism", "node1", "gather:node1:i12", 20, day0 + 86400).granted).toBe(
				20
			)
			-- nothing invalid ever pays
			for _, bad in { 0, -5, 0 / 0, math.huge } do
				expect(ProfessionRules.award(state, "Herbalism", "x", `k{bad}`, bad, day0).granted).toBe(0)
			end
			expect(ProfessionRules.award(state, "Fishing", "x", "k", 20, day0).granted).toBe(0)
		end)

		it("ranks follow the bible thresholds; ranks 5 / 6 give cosmetic titles only", function()
			local track = Professions.ByKey.Alchemy
			expect(ProfessionRules.rank(track, 0)).toBe(1)
			expect(ProfessionRules.rank(track, 79)).toBe(1)
			expect(ProfessionRules.rank(track, 80)).toBe(2)
			expect(ProfessionRules.rank(track, 2400)).toBe(6)
			expect(#ProfessionRules.titlesAt("Alchemy", 4)).toBe(0)
			expect(table.concat(ProfessionRules.titlesAt("Alchemy", 6), ",")).toBe(
				"TitleProfAlchemyCollector,TitleProfAlchemyGrandmaster"
			)
		end)

		it("the real ProfessionService credits committed receipts and service outcomes only", function()
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(30, fakes.Players)
			local data: any = { Professions = ProfessionRules.empty(), House = { Tier = 0 } }
			local granted: { string } = {}
			local Service = Services.load(Runtime, Server .. "Services/Common/ProfessionService", env, {
				Net = net,
				FeatureFlags = {
					isEnabled = function(name: string)
						return name == "Professions047"
					end,
				},
				Clock = {
					now = function()
						return 20000 * 86400
					end,
				},
			})
			Service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
				UnlockService = {
					Has = function(_, _p, id)
						return table.find(granted, id) ~= nil
					end,
					Grant = function(_, _p, id)
						table.insert(granted, id)
					end,
				},
			})
			-- a committed discovery / research receipt credits Archaeology / Scholarship once
			local event = { kind = "ReceiptCommitted", key = "discovery:GDE.Secret.H.D01.1", receiptKind = "Secret" }
			Service._onReceipt(player, event)
			Service._onReceipt(player, event)
			Service._onReceipt(
				player,
				{ kind = "ReceiptCommitted", key = "research:GDE.Research.050", receiptKind = "Research" }
			)
			Service._onReceipt(player, { kind = "ReceiptCommitted", key = "quest:Q1", receiptKind = "Quest" })
			expect(data.Professions.Xp.Archaeology).toBe(20)
			expect(data.Professions.Xp.ArcaneScholarship).toBe(20)
			expect(count(data.Professions.Xp)).toBe(2)
			-- an unknown source credits nothing; a sink pays its bible xp
			expect(Service:Credit(player, "Trade", "x", "trade:1")).toBe(0)
			expect(Service:Credit(player, "Sink", "s1", "sink:s1:1", 80)).toBe(80)
			expect(Service:Rank(player, "Restoration")).toBe(2)
			-- titles at rank 5 / 6, never stats
			data.Professions.Xp.Herbalism = 2390
			Service:Credit(player, "Gather", "n1", "gather:n1:a", 20)
			expect(table.find(granted, "Cosmetic_TitleProfHerbalismGrandmaster") ~= nil).toBe(true)
			-- no remote grants xp: the only client request is the snapshot
			local src = source("src/server/Services/Common/ProfessionService.luau")
			local _, requests = string.gsub(src, 'Net%.get%("Request', "")
			expect(requests).toBe(1)
		end)

		it("callers credit after the committed step (crafts, runes, gathers, desks, gardens)", function()
			local crafting = source("src/server/Services/Common/CraftingService.luau")
			local runes = source("src/server/Services/Common/RunestoneService.luau")
			expect(string.find(crafting, "collectUnlocks(player, output)\n\tcreditCraft(", 1, true) ~= nil).toBe(true)
			expect(string.find(runes, "if ok and ProfessionService then", 1, true) ~= nil).toBe(true)
			local desk = source("src/server/Services/Map/ServiceDeskService.luau")
			-- the credit follows `outcome ~= "committed" ... return`
			local commit = string.find(desk, 'if outcome ~= "committed" then', 1, true) :: number
			local credit = string.find(desk, 'ProfessionService:Credit(player, "Sink"', 1, true) :: number
			expect(commit < credit).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | gathering: respawn, seeded quality, gatherTime", function()
		it("Regression | F-BENCH-1: profession services read the server clock through Util/Clock", function()
			-- Studio found GardenService checking ripeness with os.time() while
			-- ProfessionService planted with Clock.now() (DebugTimeOffset split them)
			for _, path in
				{
					"src/server/Services/Neighborhood/GardenService.luau",
					"src/server/Services/Map/GatherService.luau",
					"src/server/Services/Map/ServiceDeskService.luau",
					"src/server/Services/Common/ProfessionService.luau",
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, "os.time()", 1, true) == nil).toBe(true)
				expect(string.find(source, "require(Util.Clock)", 1, true) ~= nil).toBe(true)
			end
		end)

		it("quality is seeded from the server Random, repeatable, a real condition code", function()
			local a, b = Runtime.Random.new(7), Runtime.Random.new(7)
			for _ = 1, 50 do
				local q = GatherRules.quality(a)
				expect(q).toBe(GatherRules.quality(b))
				expect(Rarity.ConditionByCode[q] ~= nil).toBe(true)
			end
		end)

		it("each node rests its bible respawn after a gather (GatherService)", function()
			local gather = source("src/server/Services/Map/GatherService.luau")
			expect(string.find(gather, "rest(spot, node.respawn)", 1, true) ~= nil).toBe(true)
			expect(string.find(gather, "spot.quality = GatherRules.quality(rng)", 1, true) ~= nil).toBe(true)
			expect(string.find(gather, "CreateIntoBag(player, node.item, spot.quality)", 1, true) ~= nil).toBe(true)
			for _, node in Gathering.Nodes do
				expect(node.respawn).toBe(fixture.nodes[node.id].respawn)
			end
		end)

		it("OB-F-23: the Gatherer Brooch (gatherTime 0.82) gathers 18 % faster", function()
			local base = GatherRules.duration(Gathering.GatherSeconds, 1)
			local brooch = GatherRules.duration(Gathering.GatherSeconds, 0.82)
			expect(math.abs(brooch / base - 0.82) < 1e-9).toBe(true)
			expect(GatherRules.duration(2, 0.1)).toBe(1.4) -- clamped to the stat cap 0.70
			expect(GatherRules.duration(2, 0 / 0)).toBe(2)
			local gear = source("src/server/Services/Common/GearService.luau")
			expect(string.find(gear, 'holdKind == "Gather"', 1, true) ~= nil).toBe(true)
			expect(string.find(gear, 'GearService:Get(player, "gatherTime")', 1, true) ~= nil).toBe(true)
		end)

		it("access is lawful with a permit, theft for a Ghost / Red otherwise, never the Watch", function()
			expect(GatherRules.access("commission", { police = false, red = false, ghost = true, permit = true })).toBe(
				"lawful"
			)
			expect(GatherRules.access("commission", { police = false, red = false, ghost = true, permit = false })).toBe(
				"crime"
			)
			expect(GatherRules.access("public", { police = true, red = false, ghost = false, permit = true })).toBe(
				"refused"
			)
			local gather = source("src/server/Services/Map/GatherService.luau")
			expect(string.find(gather, 'CrimeConsentService:Commit(player, "theft"', 1, true) ~= nil).toBe(true)
		end)

		it("work conditions: dry weather (or rack), ebb, weather / event, safe task", function()
			local salt = Gathering.WorkByItem["GDE.Item.SaltglassFlake"]
			local dry = { now = 0, weather = "Rain", eventHere = false, sinceDamage = 99 }
			expect(salt.rack).toBe(true)
			expect(GatherRules.workRefusal(salt, dry)).toBeNil()
			for _, work in Gathering.Work do
				if work.dry and not work.rack then
					expect(GatherRules.workRefusal(work, dry)).toBe("Gather.NeedsDryWeather")
				end
				if work.ebb then
					expect(GatherRules.workRefusal(work, { now = 61, eventHere = false, sinceDamage = 99 })).toBe(
						"Gather.NeedsEbb"
					)
				end
				if work.task then
					local unsafe = {
						now = 0,
						weather = if work.weather then work.weather[1] else nil,
						eventHere = false,
						sinceDamage = 1,
					}
					expect(GatherRules.workRefusal(work, unsafe)).toBe("Gather.NotSafe")
				end
				if work.weather then
					local ok = { now = 0, weather = work.weather[1], eventHere = false, sinceDamage = 99 }
					expect(GatherRules.workRefusal(work, ok)).toBeNil()
				end
			end
			expect(AcquisitionKeys.forWork("GDE.SpecialSource.X", "inst-1")).toBe("acqwork:GDE.SpecialSource.X:inst-1")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | fishing stays retired (FA-0.47-09)", function()
		it("the Fishing track and the 16 species are recorded ACCEPTED_BLOCKED, with no fishing code", function()
			expect(#fixture.fishing.species).toBe(16)
			local text = row("OB-F-03") or ""
			expect(string.find(text, "ACCEPTED_BLOCKED", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "GDE.Profession.Fishing", 1, true) ~= nil).toBe(true)
			for _, path in
				{
					"src/shared/Config/Gathering047.luau",
					"src/shared/Config/Professions047.luau",
					"src/server/Services/Map/GatherService.luau",
					"src/server/Services/Neighborhood/GardenService.luau",
				}
			do
				local src = source(path)
				for _, species in fixture.fishing.species do
					expect(`{path} {species} {string.find(src, species, 1, true) ~= nil}`).toBe(
						`{path} {species} false`
					)
				end
				expect(string.find(src, "FishingSpot", 1, true)).toBeNil()
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | gardening", function()
		local function tierOf(id: string): number
			return Items[id].tier
		end
		local function ctx(seeds: number, slots: number, facility: number): any
			return { greenhouseSlots = slots, facilityTier = facility, tierOf = tierOf, seeds = seeds }
		end

		it("the home Greenhouse only: its slots, up to the home's facility tier (FA-0.47-11)", function()
			local high = "GDE.Garden.A.D03" -- tier 4 seed
			local low = "GDE.Garden.H.D03"
			-- no house / no Greenhouse room: no slot at all (the public plot was removed)
			expect(GardenRules.plantRefusal({}, "home1", low, ctx(1, 0, 0))).toBe("Garden.NeedsGreenhouse")
			expect(GardenRules.plantRefusal({}, "public", low, ctx(1, 4, 4))).toBe("Garden.NeedsGreenhouse")
			expect(GardenRules.plantRefusal({}, "home1", low, ctx(1, 1, 1))).toBeNil()
			expect(GardenRules.plantRefusal({}, "home2", low, ctx(1, 1, 1))).toBe("Garden.NeedsGreenhouse")
			expect(GardenRules.plantRefusal({}, "home1", high, ctx(1, 0, 4))).toBe("Garden.NeedsGreenhouse")
			expect(GardenRules.plantRefusal({}, "home1", high, ctx(1, 1, 3))).toBe("Garden.NeedsFacilityTier")
			expect(GardenRules.plantRefusal({}, "home1", high, ctx(1, 1, 4))).toBeNil()
			expect(GardenRules.plantRefusal({}, "home1", high, ctx(0, 1, 4))).toBe("Garden.NoSeed")
			local busy = { home1 = { P = low, At = 0 } }
			expect(GardenRules.plantRefusal(busy, "home1", low, ctx(1, 1, 1))).toBe("Garden.SlotBusy")
			expect(GardenRules.isSlot("public")).toBe(false)
			expect(#GardenRules.offered()).toBe(#Gardening.List)
		end)

		it("growth runs on the server clock (offline too); a harvest is capped and empties the slot", function()
			local profile = Gardening.ById["GDE.Garden.H.D03"]
			local garden = { home1 = { P = profile.id, At = 1000 } }
			expect(GardenRules.harvestRefusal(garden, "home1", 1000 + profile.growth - 1)).toBe("Garden.NotRipe")
			-- a week offline: still one harvest, never more than the cap
			expect(GardenRules.harvestRefusal(garden, "home1", 1000 + 7 * 86400)).toBeNil()
			expect(GardenRules.yield(profile.id)).toBe(math.min(profile.harvest, profile.cap))
			for _, p in Gardening.List do
				expect(GardenRules.yield(p.id) <= p.cap).toBe(true)
			end
			local service = source("src/server/Services/Neighborhood/GardenService.luau")
			-- the crop leaves the slot and the yield is delivered inside ONE receipt
			expect(string.find(service, 'ReceiptService:Claim(player, key, "Garden"', 1, true) ~= nil).toBe(true)
			expect(string.find(service, "harvesting[player]", 1, true) ~= nil).toBe(true)
			garden.home1 = nil
			expect(GardenRules.harvestRefusal(garden, "home1", 1e12)).toBe("Garden.Empty")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | restoration", function()
		local profile = Restoration.ById["GDE.Restore.A.D01"]
		local relic = "GDE.Valuable.0238"

		it("one grade D -> W -> F, the fee is above the vendor gain, unidentified / bound refused", function()
			expect(Restoration.ByItem[relic]).toBe(profile)
			local item = { uid = "u1", id = relic, c = "D" }
			expect(RestorationRules.nextGrade(item)).toBe("W")
			expect(RestorationRules.nextGrade({ uid = "u1", id = relic, c = "F" })).toBeNil()
			expect(RestorationRules.nextGrade({ uid = "u1", id = relic, c = "P" })).toBeNil()
			for _, p in Restoration.List do
				for _, id in p.eligible do
					for _, code in { "D", "W" } do
						local it_ = { uid = "x", id = id, c = code }
						expect(RestorationRules.fee(p, it_) > RestorationRules.gain(it_)).toBe(true)
					end
				end
			end
			local rich = { inputs = 99, gold = 1e9 }
			expect(RestorationRules.refusal(profile, item, rich)).toBeNil()
			expect(RestorationRules.refusal(profile, { uid = "u", id = relic, c = "D", u = true }, rich)).toBe(
				"Restoration.Unidentified"
			)
			expect(RestorationRules.refusal(profile, { uid = "u", id = relic, c = "D", bound = true }, rich)).toBe(
				"Restoration.NotEligible"
			)
			expect(RestorationRules.refusal(profile, item, { inputs = 0, gold = 1e9 })).toBe("Restoration.NeedsInput")
			expect(RestorationRules.receiptKey(profile, item)).toBe(`{profile.receipt}:u1:D`)
		end)

		it("the bench changes the SAME carried item in one step and writes its receipt", function()
			local data: any = Saves.ByVersion[30]()
			data.Run = {
				Carried = {
					{ uid = "relic-1", id = relic, tier = 4, c = "D" },
					{ uid = "in-1", id = profile.input, tier = 1 },
					{ uid = "in-2", id = profile.input, tier = 1 },
				},
			}
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(31, fakes.Players)
			table.insert(fakes.Players.list, player)
			local Inventory = Services.load(Runtime, Server .. "Services/Common/InventoryService", env, { Net = net })
			Inventory:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
			})
			-- an invalid grade or a missing input changes nothing
			expect(Inventory:TransactCarried(player, "relic-1", { c = "Z" }, { "in-1" })).toBe("field c can't be set")
			expect(Inventory:TransactCarried(player, "relic-1", { c = "W" }, { "nope" })).toBe("input not carried")
			expect(#data.Run.Carried).toBe(3)
			local before = data.Run.Carried[1]
			expect(Inventory:TransactCarried(player, "relic-1", { c = "W" }, { "in-1", "in-2" })).toBeNil()
			expect(#data.Run.Carried).toBe(1)
			expect(data.Run.Carried[1]).toBe(before) -- the same item, never a replica
			expect(data.Run.Carried[1].uid).toBe("relic-1")
			expect(data.Run.Carried[1].c).toBe("W")
			local desk = source("src/server/Services/Map/ServiceDeskService.luau")
			expect(string.find(desk, "ReceiptService:Claim(player, key, Restoration.ReceiptKind", 1, true) ~= nil).toBe(
				true
			)
		end)

		it("OB-F-28: each cache socket gives its piece once per committed restoration service", function()
			expect(#Restoration.Caches).toBe(2)
			for _, cache in Restoration.Caches do
				local src = Sources.ById[cache.source]
				expect(`{cache.item} {src.status} {src.socket}`).toBe(`{cache.item} bound {cache.socket}`)
				expect(Items[cache.item].sourcePending).toBeNil()
				expect(Restoration.ById[cache.service] ~= nil).toBe(true)
				expect(RestorationRules.cacheDue(cache, 0, 0, false)).toBeNil() -- no service committed
				expect(RestorationRules.cacheDue(cache, 1, 0, false)).toBe(1)
				expect(RestorationRules.cacheDue(cache, 1, 1, false)).toBeNil() -- this service already answered
				expect(RestorationRules.cacheDue(cache, 2, 1, true)).toBeNil() -- still holds the piece
				expect(RestorationRules.cacheDue(cache, 2, 1, false)).toBe(2)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | material sinks", function()
		it("a delivery takes exactly the owned, unbound, identified items: each UID once", function()
			local sink = Sinks.List[1]
			local carried = {
				{ uid = "a", id = sink.item, bound = true },
				{ uid = "b", id = sink.item, u = true },
				{ uid = "c", id = "Other" },
			}
			expect(ServiceDeskRules.pick(sink, carried)).toBeNil()
			for i = 1, sink.quantity do
				table.insert(carried, { uid = `ok{i}`, id = sink.item })
			end
			local uids = ServiceDeskRules.pick(sink, carried) :: { string }
			expect(#uids).toBe(sink.quantity)
			local seen = {}
			for _, uid in uids do
				expect(seen[uid]).toBeNil()
				seen[uid] = true
				expect(string.sub(uid, 1, 2)).toBe("ok")
			end
			-- once delivered the items are gone: the same UIDs can't be delivered again
			local left = {}
			for _, item in carried do
				if not seen[item.uid] then
					table.insert(left, item)
				end
			end
			expect(ServiceDeskRules.pick(sink, left)).toBeNil()
		end)

		it("one verified commission per sink per server cycle; the steps are atomic", function()
			local day = 20000 * 86400
			expect(ServiceDeskRules.receiptKey("S", day)).toBe(ServiceDeskRules.receiptKey("S", day + 86399))
			expect(ServiceDeskRules.receiptKey("S", day) ~= ServiceDeskRules.receiptKey("S", day + 86400)).toBe(true)
			expect(ServiceDeskRules.refusal({
				enabled = true,
				alive = true,
				inRun = true,
				police = false,
				inReach = true,
				doneToday = true,
			})).toBe("ServiceDesk.DoneToday")
			expect(ServiceDeskRules.refusal({
				enabled = true,
				alive = true,
				inRun = true,
				police = true,
				inReach = true,
				doneToday = false,
			})).toBe("ServiceDesk.WatchDoesNot")
			local desk = source("src/server/Services/Map/ServiceDeskService.luau")
			-- the items, the reputation and the receipt are one ReceiptService step
			local claim = string.find(desk, "ReceiptService:Claim(player, key, ServiceDeskRules.ReceiptKind", 1, true)
			local take = string.find(desk, "InventoryService:TakeFromBagUids(player, uids)", 1, true)
			local rep = string.find(desk, "ProgressExtrasService:AddReputation(", 1, true)
			expect(claim ~= nil and take ~= nil and rep ~= nil).toBe(true)
			expect((claim :: number) < (take :: number) and (take :: number) < (rep :: number)).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | save v30", function()
		it("v29 -> v30 adds the empty profession record; the guard accepts it", function()
			expect(Data.Template.DataVersion).toBeAtLeast(30)
			local save = Saves.ByVersion[29]()
			SaveMigrations.run(save)
			expect(save.DataVersion).toBeAtLeast(30)
			expect(save.Professions.Day).toBe(0)
			expect(count(save.Professions.Xp) + count(save.Professions.Garden)).toBe(0)
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			-- write-if-absent: a present record is kept
			local again = Saves.ByVersion[30]()
			SaveMigrations.run(again)
			expect(again.Professions.Xp.Herbalism).toBe(120)
		end)

		it("a v30 save is ok; a malformed profession record refuses the save", function()
			expect(SaveGuard.check(Saves.ByVersion[30](), Data.Template)).toBe("ok")
			local bad1 = Saves.ByVersion[30]()
			bad1.Professions.Garden.home1 = { P = 5, At = "x" }
			expect(SaveGuard.check(bad1, Data.Template)).toBe("malformed")
			local bad2 = Saves.ByVersion[30]()
			bad2.Professions.Xp.Herbalism = 0 / 0
			expect(SaveGuard.check(bad2, Data.Template)).toBe("malformed")
			local bad3 = Saves.ByVersion[30]()
			bad3.Professions.Done.x = "yes"
			expect(SaveGuard.check(bad3, Data.Template)).toBe("malformed")
		end)

		it("Ascension keeps profession xp and clears crops in progress", function()
			expect(string.find(table.concat(Ascension.Preserve, "|"), "Professions", 1, true) ~= nil).toBe(true)
			local apply = source("src/server/Util/Ascension.luau")
			expect(string.find(apply, "data.Professions.Garden = {}", 1, true) ~= nil).toBe(true)
			local state = ProfessionRules.empty()
			state.Xp.Herbalism = 500
			state.Garden.home1 = { P = "GDE.Garden.H.D03", At = 1 }
			ProfessionRules.ascend(state)
			expect(state.Xp.Herbalism).toBe(500)
			expect(count(state.Garden)).toBe(0)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F professions | obligation rows", function()
		it("the professions rows are IMPLEMENTED (never runtime-verified here), new rows are owned", function()
			for _, id in
				-- OB-F-52 (quality calibration) closed by 0.47 H (Obligations047H)
				{
					"OB-F-22",
					"OB-F-23",
					"OB-F-24",
					"OB-F-25",
					"OB-F-28",
					"OB-F-29",
					"OB-F-32",
					"OB-F-33",
					"OB-F-40",
					"OB-F-52",
				}
			do
				local text = row(id) or ""
				local cols = string.split(text, " | ")
				expect(`{id} {cols[6]}`).toBe(`{id} IMPLEMENTED`)
			end
			for _, id in { "OB-F-50", "OB-F-51" } do
				local text = row(id) or ""
				local cols = string.split(text, " | ")
				-- 0.47 G commissions closed OB-F-50 / 51 (IMPLEMENTED on their own branch);
				-- the row stays, owned, never silently removed
				local open = cols[6] == "OPEN"
				-- (or RUNTIME_VERIFIED once a Studio bench records it, G-BENCH-3)
				local status = cols[6] or ""
				local closedByG = (id == "OB-F-50" or id == "OB-F-51")
					and (status == "IMPLEMENTED" or string.sub(status, 1, 16) == "RUNTIME_VERIFIED")
				expect(`{id} {open or closedByG}`).toBe(`{id} true`)
				expect(#cols[4] > 0).toBe(true)
			end
		end)
	end)
end
