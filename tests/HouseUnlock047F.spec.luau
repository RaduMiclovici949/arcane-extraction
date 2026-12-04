--!strict
-- 0.47 Chapter F correction, founder FA-0.47-11 (docs/audits/0.47/F/HOUSE_UNLOCK.md):
-- house ownership unlocks crafting, gardening, research and restoration; the
-- public neighborhood facilities (12 SP.Public.* stations, briefs HOME.3 / 4 /
-- 5 / 9) are removed (OB-F-61). These are the invariants of that decision:
--   * nothing public stands in for the removed facilities;
--   * every Chapter F recipe and research project runs at the player's home
--     (Tavern / Community Hall / field / quest routes keep their 0.46 content);
--   * gardening is the home Greenhouse; stash restoration the home Workshop
--     (the real GardenService);
--   * every material keeps a live source, nothing before the house needs a
--     home-only output, and the research -> recipe chain has no cycle.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Research047 = Runtime.require(Shared .. "Config/Research047")
	local Gardening = Runtime.require(Shared .. "Config/Gardening047")
	local Gathering = Runtime.require(Shared .. "Config/Gathering047")
	local PoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local Restoration = Runtime.require(Shared .. "Config/Restoration047")
	local Rooms = Runtime.require(Shared .. "Config/PropertyRooms047")
	local HomeSites = Runtime.require(Shared .. "Config/HomeSites047")
	local Houses = Runtime.require(Shared .. "Config/Houses")
	local Buildings = Runtime.require(Shared .. "Config/Buildings")
	local Housing = Runtime.require(Shared .. "Config/Housing")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local PropertyRooms = Runtime.require(Shared .. "Util/PropertyRooms")
	local GardenRules = Runtime.require(Shared .. "Util/GardenRules")
	local RestorationRules = Runtime.require(Shared .. "Util/RestorationRules")
	local Knowledge = Runtime.require(Shared .. "Util/ResearchKnowledge")
	local Text = Runtime.require(Shared .. "Util/Text")
	local Vector3 = Runtime.Vector3

	local REMOVED_INDEX = { [3] = true, [4] = true, [5] = true, [9] = true }
	local REMOVED_STATIONS =
		{ "PublicWorkshop", "PublicCauldron", "PublicResearch", "PublicGarden", "MaintenanceCourt" }

	local function list(bad: { string }): string
		table.sort(bad)
		return #bad .. " " .. table.concat(bad, ", ", 1, math.min(#bad, 8))
	end

	local function sources(dir: string, out: { [string]: string }?): { [string]: string }
		local acc = out or {}
		for _, name in fs.readDir(dir) do
			local path = `{dir}/{name}`
			if fs.isDir(path) then
				sources(path, acc)
			elseif string.sub(name, -5) == ".luau" then
				acc[path] = fs.readFile(path)
			end
		end
		return acc
	end

	-- a recipe made only at the player's own home facility
	local function homeFacility(r: any): boolean
		return Crafting.Stations[r.where] ~= nil and Crafting.RegionalFacilities[r.where] == nil
	end

	-- every Chapter F recipe id (bible recipes, inscriptions, boss forges)
	local chapterF: { [string]: boolean } = {}
	for _, row in Recipes047F.List do
		chapterF[row.id] = true
	end

	local function house(tier: number, buildings: { [string]: number }, hood: string?): any
		local list_ = {}
		for kind, level in buildings do
			table.insert(list_, { Type = kind, Level = level })
		end
		return {
			House = { Tier = tier, Buildings = list_, Decor = {} },
			Property = { Neighborhood = hood or "Willowbrook" },
			Level = 60,
		}
	end

	---------------------------------------------------------------------------
	describe("0.47 F correction | no public facility stands (FA-0.47-11, OB-F-61)", function()
		it("Regression | FA-0.47-11: no public station config, rule, reach check or reading-room window", function()
			for _, path in
				{
					"src/shared/Config/PublicStations047.luau",
					"src/shared/Util/PublicStations.luau",
					"src/server/Util/PublicStationReach.luau",
					"src/client/Controllers/Neighborhood/ReadingRoomController.luau",
				}
			do
				expect(`{path} {fs.isFile(path)}`).toBe(`{path} false`)
			end
			local bad = {}
			for path, text in sources("src") do
				for _, needle in { "SP.Public.", "PublicStations", "PublicStationReach", "ReadingRoom" } do
					if string.find(text, needle, 1, true) and not string.find(path, "Config/Community", 1, true) then
						table.insert(bad, `{path}: {needle}`)
					end
				end
				for _, station in REMOVED_STATIONS do
					if string.find(text, `"{station}"`, 1, true) then
						table.insert(bad, `{path}: {station}`)
					end
				end
			end
			expect(list(bad)).toBe("0 ")
		end)

		it("Regression | FA-0.47-11: no public brief, booth, slot or access field", function()
			for _, site in HomeSites.List do
				expect(`{site.id} {REMOVED_INDEX[site.index] == true}`).toBe(`{site.id} false`)
				for _, booth in site.booths do
					expect(table.find(REMOVED_STATIONS, booth.station)).toBeNil()
					expect((booth :: any).publicStation).toBeNil()
				end
			end
			expect(#HomeSites.List).toBe(4 * 6) -- six kept briefs per hub
			expect(Crafting.FacilityNames.PublicStation).toBeNil()
			expect((Rooms :: any).PublicPlotSlots).toBeNil()
			expect((Gardening :: any).PublicSlot).toBeNil()
			expect((Gardening :: any).MaxPublicTier).toBeNil()
			expect((RestorationRules :: any).courtProfiles).toBeNil()
			expect((PropertyRooms :: any).cultivationSlots).toBeNil()
			expect((Knowledge :: any).servedAt).toBeNil()
			local bad = {}
			for id, r in Crafting.Recipes do
				for _, field in { "access", "publicStation", "publicStations", "mandatory" } do
					if (r :: any)[field] ~= nil then
						table.insert(bad, `{id}.{field}`)
					end
				end
			end
			for _, def in Research.List do
				for _, field in { "access", "publicStation" } do
					if (def :: any)[field] ~= nil then
						table.insert(bad, `{def.id}.{field}`)
					end
				end
			end
			expect(list(bad)).toBe("0 ")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F correction | everything runs at home", function()
		it("Regression | FA-0.47-11: every Chapter F recipe needs a home facility at its facility tier", function()
			local bad = {}
			for _, row in Recipes047F.List do
				local r = Crafting.Recipes[row.id]
				if not r or not homeFacility(r) or (r.facilityTier and r.facilityTier < 1) then
					table.insert(bad, row.id)
				end
			end
			expect(list(bad)).toBe("0 ")
			-- the service refuses a home recipe without the building (no public branch)
			local service = fs.readFile("src/server/Services/Common/CraftingService.luau")
			expect(string.find(service, "homeBlocked(player, recipe), recipe.where", 1, true) ~= nil).toBe(true)
		end)

		it("Regression | FA-0.47-11: no Chapter F content at the Community Hall regional benches", function()
			local regional = 0
			local bad = {}
			for id, r in Crafting.Recipes do
				if Crafting.RegionalFacilities[r.where] then
					regional += 1
					-- a 0.46 CAT.nb.5 recipe: none of the 0.47 gates or fields
					if chapterF[id] or r.facilityTier or r.research or r.boss or r.forge or r.inscription then
						table.insert(bad, id)
					end
				elseif not (r.where == "Tavern" or homeFacility(r)) then
					table.insert(bad, `{id} at {r.where}`)
				end
			end
			expect(regional > 0).toBe(true) -- the 0.46 benches stay (founder follow-up)
			for _, p in Gardening.List do
				-- the bible site is only recorded: no neighborhood site, no regional where
				if (p :: any).where ~= nil or HomeSites.ById[p.site] ~= nil then
					table.insert(bad, p.id)
				end
			end
			for _, p in Restoration.List do
				if (p :: any).where ~= nil or Crafting.RegionalFacilities[(p :: any).where or ""] then
					table.insert(bad, p.id)
				end
			end
			expect(list(bad)).toBe("0 ")
		end)

		it("Regression | FA-0.47-11: research runs only at the home Arcane Library", function()
			local service = fs.readFile("src/server/Services/Neighborhood/ResearchService.luau")
			local start = string.find(service, "local function onRequestStart", 1, true) or 0
			local home = string.find(service, "homeBlocked(player, data, def)", start, true) or 0
			local rules = string.find(service, "JobRules.researchBlocked", start, true) or 0
			-- the home check comes first: nothing starts without the player's own Library
			expect(home > start and rules > home).toBe(true)
			expect(string.find(service, 'HasKind(player, "Research")', 1, true) ~= nil).toBe(true)
			for _, def in Research047.List do
				expect(`{def.id} {def.minHouseTier >= 1}`).toBe(`{def.id} true`)
			end
		end)

		it("Regression | FA-0.47-11: Greenhouse only; a tier-1 house has a slot; every crop is plantable", function()
			expect(PropertyRooms.greenhouseSlots(house(0, {}))).toBe(0)
			expect(PropertyRooms.greenhouseSlots(house(1, { HerbGarden = 1 })) >= 1).toBe(true)
			expect(PropertyRooms.greenhouseSlots(house(1, {}))).toBe(0) -- the room needs its building
			for _, p in Gardening.List do
				local seedTier = Items[p.seed].tier
				expect(`{p.id} {seedTier <= Houses.MaxTier}`).toBe(`{p.id} true`)
				local data = house(seedTier, { HerbGarden = 1 })
				local ctx = {
					greenhouseSlots = PropertyRooms.greenhouseSlots(data),
					facilityTier = seedTier,
					tierOf = function(id: string): number
						return Items[id].tier
					end,
					seeds = p.seedQty,
				}
				expect(`{p.id} {GardenRules.plantRefusal({}, "home1", p.id, ctx)}`).toBe(`{p.id} nil`)
			end
			expect(#GardenRules.offered()).toBe(#Gardening.List)
		end)
	end)

	---------------------------------------------------------------------------
	-- the real GardenService: home Greenhouse + home Workshop restoration
	local function harness(o: { workshop: number?, near: { string }?, hood: string?, stash: { any }? })
		local net = Services.net()
		local data: any = house(4, { HerbGarden = 1, WandWorkshop = o.workshop or 0 }, o.hood)
		data.Gold = 100000
		data.Stash = o.stash or {}
		local root = { Position = Vector3.new(0, 0, 0) }
		function root:IsA(class: string)
			return class == "BasePart"
		end
		local parts = {}
		for _, station in o.near or {} do
			local part: any = { Position = Vector3.new(3, 0, 0) }
			function part:IsA(class: string)
				return class == "BasePart"
			end
			function part:GetAttribute(name: string)
				return if name == "Station" then station else nil
			end
			table.insert(parts, part)
		end
		local env, fakes = Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return parts
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
				AddTag = function() end,
				HasTag = function()
					return false
				end,
			},
		})
		local player = Services.player(11, fakes.Players)
		player.Character = {
			FindFirstChild = function(_, name: string)
				return if name == "HumanoidRootPart" then root else nil
			end,
		}
		local receipts: { [string]: boolean } = {}
		local function count(templateId: string): number
			local n = 0
			for _, item in data.Stash do
				if item.id == templateId then
					n += 1
				end
			end
			return n
		end
		local garden: { [string]: any } = {}
		local service = Services.load(Runtime, Server .. "Services/Neighborhood/GardenService", env, {
			Net = net,
			FeatureFlags = {
				isEnabled = function()
					return true
				end,
			},
			PlaceInfo = {
				kind = function()
					return "Neighborhood"
				end,
				neighborhoodId = function()
					return "H.HOME"
				end,
			},
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
		})
		service:Init({
			DataService = {
				GetData = function()
					return data
				end,
				GetGold = function()
					return data.Gold
				end,
				Refresh = function() end,
			},
			InventoryService = {
				GetStash = function()
					return data.Stash
				end,
				CountInStash = function(_, _p, templateId: string)
					return count(templateId)
				end,
				Transact = function(_, _p, spec: any)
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
					for _, item in data.Stash do
						if spec.setFields and item.uid == spec.setFields.uid then
							for k, v in spec.setFields.fields do
								item[k] = v
							end
						end
					end
					return true
				end,
			},
			ReceiptService = {
				Claim = function(_, _p, key: string, _kind: string, fn: () -> ())
					if receipts[key] then
						return "duplicate"
					end
					fn()
					receipts[key] = true
					return "committed"
				end,
			},
			ProfessionService = {
				Garden = function()
					return garden
				end,
				NoteRestored = function() end,
				Credit = function() end,
			},
			BuildingService = {
				GetLevel = function(_, _p, building: string)
					return if building == "WandWorkshop" then o.workshop or 0 else 1
				end,
			},
		})
		service:Start()
		local function last(remote: string): any
			for i = #net.sent, 1, -1 do
				if net.sent[i].remote == remote then
					return net.sent[i].args
				end
			end
			return nil
		end
		return {
			data = data,
			receipts = receipts,
			count = count,
			restoreList = function()
				net.get("RequestGarden").OnServerEvent:Fire(player, "Restore")
			end,
			restore = function(profileId: string, uid: string)
				net.get("RequestRestore").OnServerEvent:Fire(player, profileId, uid)
			end,
			plant = function(slot: string, profileId: string)
				net.get("RequestGarden").OnServerEvent:Fire(player, "Plant", slot, profileId)
			end,
			note = function(): string
				local args = last("Notify")
				return if args then args[1] else ""
			end,
			stock = function(): any
				local args = last("ServiceDeskStock")
				return args and args[1]
			end,
		}
	end

	describe("0.47 F correction | the real GardenService at home", function()
		-- Aetherhaven (A) house: GDE.Restore.A.D01 restores the relic GDE.Valuable.0238
		local profile = Restoration.ById["GDE.Restore.A.D01"]
		local relic = "GDE.Valuable.0238"
		local function stash(): { any }
			local out: { any } = { { uid = "relic-1", id = relic, tier = 4, c = "D" } }
			for i = 1, profile.inputQty do
				table.insert(out, { uid = `in-{i}`, id = profile.input, tier = 1 })
			end
			return out
		end

		it("Regression | FA-0.47-11: restoration needs the player's own Wand Workshop, in reach", function()
			local none = harness({ workshop = 0, near = { "Workshop" }, hood = "Aetherhaven", stash = stash() })
			none.restoreList()
			expect(none.note()).toBe(Text.get("Restoration.NeedsWorkshop"))
			expect(none.stock()).toBeNil()
			none.restore(profile.id, "relic-1")
			expect(none.data.Stash[1].c).toBe("D")
			local far = harness({ workshop = 1, near = {}, hood = "Aetherhaven", stash = stash() })
			far.restore(profile.id, "relic-1")
			expect(far.note()).toBe(Text.get("Garden.TooFar"))
			expect(far.data.Stash[1].c).toBe("D")
		end)

		it(
			"Regression | FA-0.47-11: the home Workshop lists and restores its house region's items, same UID",
			function()
				local h = harness({ workshop = 1, near = { "Workshop" }, hood = "Aetherhaven", stash = stash() })
				h.restoreList()
				local stock = h.stock()
				expect(stock.where).toBe("workshop")
				expect(#stock.restore).toBe(1)
				expect(stock.restore[1].uid).toBe("relic-1")
				local fee = RestorationRules.fee(profile, h.data.Stash[1])
				local key = RestorationRules.receiptKey(profile, h.data.Stash[1])
				h.restore(profile.id, "relic-1")
				expect(h.data.Stash[1].uid).toBe("relic-1") -- the same item, never a replica
				expect(h.data.Stash[1].c).toBe("W")
				expect(h.data.Gold).toBe(100000 - fee)
				expect(h.count(profile.input)).toBe(0)
				expect(h.receipts[key]).toBe(true)
				-- a house in another region lists nothing of A and refuses its profile
				local other = harness({ workshop = 1, near = { "Workshop" }, hood = "Willowbrook", stash = stash() })
				other.restoreList()
				expect(#other.stock().restore).toBe(0)
				other.restore(profile.id, "relic-1")
				expect(other.note()).toBe(Text.get("Restoration.OtherRegion"))
				expect(other.data.Stash[1].c).toBe("D")
			end
		)

		it("Regression | FA-0.47-11: planting is the Greenhouse only (no public slot)", function()
			local crop = Gardening.ById["GDE.Garden.H.D03"]
			local seeds = {}
			for i = 1, crop.seedQty do
				table.insert(seeds, { uid = `s{i}`, id = crop.seed, tier = Items[crop.seed].tier })
			end
			local h = harness({ near = { "Greenhouse" }, stash = seeds })
			h.plant("public", crop.id) -- the removed public plot: ignored
			expect(h.count(crop.seed)).toBe(crop.seedQty)
			local away = harness({ near = {}, stash = table.clone(seeds) })
			away.plant("home1", crop.id)
			expect(away.note()).toBe(Text.get("Garden.TooFar"))
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 F correction | dependencies", function()
		it("Regression | FA-0.47-11: every material keeps a live source; garden crops have a field source", function()
			-- a pending input is only allowed while an OPEN obligation row names it
			-- (the Resonator Chip's commission source, OB-F-50: not a FA-0.47-11 loss)
			local open = ""
			for line in string.gmatch(fs.readFile("docs/audits/0.47/OBLIGATIONS.md"), "[^\n]+") do
				if string.find(line, " | OPEN | ", 1, true) then
					open ..= line
				end
			end
			local bad = {}
			local function needLive(owner: string, id: string)
				local t = Items[id]
				if not t or (t.sourcePending and not string.find(open, id, 1, true)) then
					table.insert(bad, `{owner} {id}`)
				end
			end
			for _, row in Recipes047F.List do
				local r = Crafting.Recipes[row.id]
				for id in r.valuables or {} do
					needLive(row.id, id)
				end
			end
			for _, def in Research047.List do
				for _, req in def.valuables do
					needLive(def.id, req.templateId)
				end
			end
			local pooled: { [string]: boolean } = {}
			for _, entries in PoolItems do
				for _, e in entries do
					pooled[e.id] = true
				end
			end
			for _, p in Gardening.List do
				needLive(p.id, p.seed)
				needLive(p.id, p.item)
				-- the public garden is gone: the crop is also gathered or looted
				if not (Gathering.LiveItems[p.item] or pooled[p.item]) then
					table.insert(bad, `{p.id} {p.item} garden-only`)
				end
			end
			for _, p in Restoration.List do
				needLive(p.id, p.input)
			end
			expect(list(bad)).toBe("0 ")
		end)

		it("Regression | FA-0.47-11: nothing before the house needs a home-only output, research or crop", function()
			-- the home-only results of FA-0.47-11
			local homeOnly: { string } = {}
			for _, row in Recipes047F.List do
				table.insert(homeOnly, row.output)
				table.insert(homeOnly, row.id)
			end
			for _, def in Research047.List do
				table.insert(homeOnly, def.id)
			end
			for _, p in Gardening.List do
				table.insert(homeOnly, p.id)
			end
			for _, p in Restoration.List do
				table.insert(homeOnly, p.id)
			end
			-- quests, contracts, quest givers, tutorial, onboarding, admission, ascension, school study
			local gates = {
				"src/shared/Config/Quests.luau",
				"src/shared/Config/Quests047.luau",
				"src/shared/Config/QuestCrafts047.luau",
				"src/shared/Config/Contracts.luau",
				"src/shared/Config/Tutorial.luau",
				"src/shared/Config/Expedition.luau",
				"src/shared/Config/DeepExpeditions.luau",
				"src/shared/Config/SchoolStudy.luau",
				"src/server/Config/NpcRoster047.luau",
				"src/server/Config/TreasureTrails.luau",
				"src/server/Util/Admission.luau",
				"src/server/Util/Ascension.luau",
				"src/server/Util/AuthoredFieldQuests.luau",
				"src/server/Util/Quests047Runtime.luau",
				"src/server/Services/Common/OnboardingService.luau",
				"src/server/Services/Common/TutorialService.luau",
				"content/0.4.2/catalog/quests.json",
			}
			local bad = {}
			for _, path in gates do
				local text = fs.readFile(path)
				for _, id in homeOnly do
					if string.find(text, `"{id}"`, 1, true) then
						table.insert(bad, `{path}: {id}`)
					end
				end
			end
			expect(list(bad)).toBe("0 ")
			-- the 21 quest crafts are made at their own quest anchors, never at a home facility
			local catalog = serde.decode("json", fs.readFile("content/0.4.2/catalog/quests.json"))
			for _, q in (if catalog.quests then catalog.quests else catalog) :: { any } do
				for _, req in (q.objective or {}).requirements or {} do
					if req.source == "craft.complete" then
						expect(`{q.id} {req.anchorId ~= nil}`).toBe(`{q.id} true`)
					end
				end
			end
		end)

		it("Regression | FA-0.47-11: the Cottage and the level-1 facilities cost gold only", function()
			local cottage = Houses.Tiers[1]
			expect(type(cottage.price)).toBe("number")
			expect(Housing.Neighborhoods[1].price).toBe(0) -- Willowbrook, level 1
			for _, id in { "WandWorkshop", "CauldronHut", "ArcaneLibrary", "HerbGarden" } do
				local def = Buildings.ById[id]
				for n, level in def.levels do
					expect(`{id} L{n} {type(level.cost)}`).toBe(`{id} L{n} number`)
					for _, field in { "materials", "valuables", "items", "research" } do
						expect(`{id} L{n} {field} {(level :: any)[field]}`).toBe(`{id} L{n} {field} nil`)
					end
				end
				for _, field in { "materials", "valuables", "items", "research" } do
					expect(`{id} {field} {(def :: any)[field]}`).toBe(`{id} {field} nil`)
				end
			end
			for _, tier in Houses.Tiers do
				for _, field in { "materials", "valuables", "items", "research" } do
					expect(`{tier.displayName} {field} {(tier :: any)[field]}`).toBe(`{tier.displayName} {field} nil`)
				end
			end
		end)

		it("Regression | FA-0.47-12: the Cauldron Hut opens at the Cottage; nothing else about it changed", function()
			local hut = Buildings.ById.CauldronHut
			expect(hut.minHouseTier).toBe(1)
			expect(#hut.levels).toBe(1)
			expect(hut.levels[1].cost).toBe(3500)
			expect((hut :: any).minHouseTierPerLevel).toBe(nil)
			-- every home facility a tier-1 recipe needs now stands at the Cottage
			for _, id in { "WandWorkshop", "CauldronHut", "ArcaneLibrary", "HerbGarden" } do
				expect(`{id} {Buildings.ById[id].minHouseTier}`).toBe(`{id} 1`)
			end
		end)

		it("Regression | FA-0.47-11: the research -> recipe chain has no cycle", function()
			-- conservative graph: a node needs every producer of every input
			local producers: { [string]: { string } } = {}
			for id, r in Crafting.Recipes do
				producers[r.output] = producers[r.output] or {}
				table.insert(producers[r.output], `recipe:{id}`)
			end
			local edges: { [string]: { string } } = {}
			local function need(from: string, item: string)
				for _, node in producers[item] or {} do
					table.insert(edges[from], node)
				end
			end
			for id, r in Crafting.Recipes do
				local node = `recipe:{id}`
				edges[node] = {}
				if r.research then
					table.insert(edges[node], `research:{r.research}`)
				end
				for item in r.valuables or {} do
					need(node, item)
				end
			end
			local gated = 0
			for _, def in Research.List do
				local node = `research:{def.id}`
				edges[node] = edges[node] or {}
				for _, req in (def :: any).valuables or {} do
					need(node, req.templateId)
				end
			end
			for _, r in Crafting.Recipes do
				if r.research and Research.ById[r.research] then
					gated += 1
				end
			end
			expect(gated > 0).toBe(true)
			local state: { [string]: number } = {} -- 1 visiting, 2 done
			local cycle: string? = nil
			local function visit(node: string, path: { string })
				if cycle then
					return
				end
				if state[node] == 1 then
					cycle = table.concat(path, " -> ") .. " -> " .. node
					return
				end
				if state[node] == 2 then
					return
				end
				state[node] = 1
				table.insert(path, node)
				for _, next_ in edges[node] or {} do
					visit(next_, path)
				end
				table.remove(path)
				state[node] = 2
			end
			for node in edges do
				visit(node, {})
			end
			expect(cycle).toBeNil()
		end)
	end)

	describe("0.47 F correction | text", function()
		it("every new refusal and label has its text; the removed keys are gone", function()
			for _, key in
				{
					"Restoration.NeedsWorkshop",
					"Restoration.OtherRegion",
					"Ui.CraftingWindow.Restore",
					"Ui.ServiceDesk.WorkshopNote",
					"Ui.Professions.WorkshopTitle",
				}
			do
				expect(`{key} {type(Strings[key])}`).toBe(`{key} string`)
			end
			for key in Strings do
				local removed = string.sub(key, 1, 15) == "PublicStations."
					or string.sub(key, 1, 15) == "Ui.ReadingRoom."
					or key == "Research.PublicSlotBusy"
					or string.find(key, "Court", 1, true) ~= nil
				expect(`{key} {removed}`).toBe(`{key} false`)
			end
		end)
	end)
end
