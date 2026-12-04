--!strict
-- 0.47 Chapter F housing (docs/audits/0.47/F/HOUSING.md): curated furniture
-- (the 136 F furniture seams + the 44 recipe outputs + the 40 quest rewards),
-- architectural finishes, Trophy Gallery displays (OB-F-08), property rooms,
-- the home appraisal desk (OB-F-06), the 40 neighborhood site briefs
-- (OB-F-02) and the 12 public stations (founder FA-0.47-10).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Furniture = Runtime.require(Shared .. "Config/Furniture")
	local Furniture047 = Runtime.require(Shared .. "Config/Furniture047")
	local FurnitureRules = Runtime.require(Shared .. "Util/FurnitureRules")
	local Placement = Runtime.require(Shared .. "Util/Placement")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Rooms = Runtime.require(Shared .. "Config/PropertyRooms047")
	local PropertyRooms = Runtime.require(Shared .. "Util/PropertyRooms")
	local Restoration047 = Runtime.require(Shared .. "Config/Restoration047")
	local Sites = Runtime.require(Shared .. "Config/HomeSites047")
	local StationConfig = Runtime.require(Shared .. "Config/PublicStations047")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local PublicStations = Runtime.require(Shared .. "Util/PublicStations")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local JobRules = Runtime.require(Shared .. "Util/JobRules")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	local function rowsOf(source: string?): { any }
		local out = {}
		for _, row in Furniture047 do
			if source == nil or row.source == source then
				table.insert(out, row)
			end
		end
		return out
	end

	describe("0.47 F housing | the curated catalogue is placeable", function()
		it("268 rows: 220 furniture, 16 finishes, 32 boss displays, each a placeable piece", function()
			local counts: { [string]: number } = {}
			for _, row in Furniture047 do
				counts[row.category] = (counts[row.category] or 0) + 1
				local def = Furniture.Placeable[row.id]
				expect(`{row.id} {def ~= nil}`).toBe(`{row.id} true`)
				expect(def.displayName).toBe(row.name)
				expect(def.size.X).toBe(row.cells[1] * Furniture.CellStuds)
				expect(def.size.Z).toBe(row.cells[2] * Furniture.CellStuds)
				expect(#def.zones > 0).toBe(true)
				-- 0.46 ids keep their own table (Housing046 pins those)
				expect(Furniture.ById[row.id]).toBeNil()
			end
			expect(#Furniture047).toBe(268)
			expect(counts.furniture).toBe(220)
			expect(counts.finish).toBe(16)
			expect(counts.display).toBe(32)
			expect(#rowsOf("loot")).toBe(128)
			expect(#rowsOf("quest")).toBe(40)
			expect(#rowsOf("craft")).toBe(44)
			expect(#rowsOf("special")).toBe(8)
		end)

		it("every piece has its bible name once and a distinct greybox (FA-0.47-08)", function()
			local names: { [string]: string } = {}
			local looks: { [string]: string } = {}
			for _, row in Furniture047 do
				expect(`{row.name} {names[row.name] or "-"}`).toBe(`{row.name} -`)
				names[row.name] = row.id
				local parts = FurnitureRules.greybox(row.id)
				expect(#parts >= 2).toBe(true)
				local key = `{row.kind} {row.cells[1]}x{row.cells[2]} {row.color} {row.accent}`
				expect(`{row.id} {looks[key] or "-"}`).toBe(`{row.id} -`)
				looks[key] = row.id
				for _, part in parts do
					expect(part.size.X > 0 and part.size.Y > 0 and part.size.Z > 0).toBe(true)
				end
			end
			-- the 0.46 pieces keep their single block
			expect(#FurnitureRules.greybox("Armchair")).toBe(1)
		end)

		it("DecorService has the ServerStorage asset drop-in hook and draws the greybox otherwise", function()
			local source = fs.readFile("src/server/Services/Neighborhood/DecorService.luau")
			expect(string.find(source, 'ASSET_FOLDER = "FurnitureAssets"', 1, true) ~= nil).toBe(true)
			expect(string.find(source, "FurnitureRules.greybox", 1, true) ~= nil).toBe(true)
		end)

		it("furniture are Unlock items; the 128 loot pieces are live in their district pools", function()
			local pooled: { [string]: string } = {}
			for poolId, pool in LootTables.DistrictPools do
				for _, entry in pool.items do
					pooled[entry.id] = poolId
				end
			end
			for _, row in rowsOf(nil) do
				if row.category == "furniture" then
					local template = Items[row.id]
					expect(`{row.id} {template and template.kind}`).toBe(`{row.id} Unlock`)
					expect(template.unlockId).toBe(`Furniture_{row.id}`)
					expect(template.goldValue).toBe(0)
					-- 0.47 F recipes: a furniture piece with a live bible recipe is no longer pending
					-- 0.47 F professions (OB-F-28): the two restoration cache pieces are live too
					local pending = row.pending
						and not Recipes047F.LiveOutputs[row.id]
						and not Restoration047.CacheItems[row.id]
					expect(`{row.id} {template.sourcePending == true}`).toBe(`{row.id} {pending}`)
				end
				if row.source == "loot" then
					expect(`{row.id} {pooled[row.id]}`).toBe(`{row.id} {row.sourceId}`)
					expect(row.pending).toBe(false)
					expect(Grimoire.ChapterOf[row.id]).toBe("Artifacts")
				end
			end
			-- 0.47 F recipes: +30 crafted lenses / furniture with a live bible recipe (v12)
			expect(Grimoire.ById.Artifacts.version).toBeAtLeast(12)
			expect(Grimoire.ById.Artifacts.size).toBeAtLeast(655)
		end)

		it("no furniture seam is left (ItemSeams047, Quests047 reward seams)", function()
			for id, seam in Seams do
				expect(`{id} {seam.category == "furniture"}`).toBe(`{id} false`)
				expect(`{id} {string.sub(id, 1, 14) == "GDE.Furniture."}`).toBe(`{id} false`)
			end
			for _, quest in Quests047.List do
				for _, seam in quest.seams or {} do
					expect(`{quest.id} {string.find(seam, "GDE.Furniture.", 1, true) == nil}`).toBe(`{quest.id} true`)
				end
			end
		end)

		it("every non-loot piece names its source: a live quest, a commission, or an OPEN row", function()
			for _, row in rowsOf("quest") do
				expect(`{row.id} {Quests047.ById[row.sourceId] ~= nil}`).toBe(`{row.id} true`)
				expect(FurnitureRules.questOf(row.id)).toBe(row.sourceId)
			end
			for _, row in rowsOf("chronicle") do
				expect(string.match(row.sourceId, "^GDE%.Quest%.Region%.%u%.[12]$") ~= nil).toBe(true)
				expect(Quests047.ById[row.sourceId] ~= nil).toBe(true)
			end
			-- the 44 recipe outputs: template + placement now, the recipe in wave 2
			for _, row in rowsOf("craft") do
				expect(string.match(row.sourceId, "^GDE%.Recipe%.%d+$") ~= nil).toBe(true)
				expect(`{row.id} {string.find(obligations, row.id, 1, true) ~= nil}`).toBe(`{row.id} true`)
			end
			local commissions = 0
			for _, row in rowsOf("special") do
				local source = Sources.ById[row.sourceId]
				expect(source.item).toBe(row.id)
				if source.family == "Commission" then
					commissions += 1
					expect(Quests047.ById[FurnitureRules.questOf(row.id)] ~= nil).toBe(true)
				else
					-- the two cache pieces wait for their cache socket (OPEN row)
					expect(source.family).toBe("Cache")
					expect(`{row.id} {string.find(obligations, row.id, 1, true) ~= nil}`).toBe(`{row.id} true`)
				end
			end
			expect(commissions).toBe(6)
		end)
	end)

	describe("0.47 F housing | ownership and Trophy Gallery displays (OB-F-08)", function()
		local loot = rowsOf("loot")[1]
		local quest = rowsOf("quest")[1]
		local finish = rowsOf("chronicle")[1]

		it("Regression | F-BENCH-1: a display comes down as soon as its item leaves the stash", function()
			-- Studio found the salvaged diorama still shown until the next redraw
			local source = fs.readFile("src/server/Services/Neighborhood/DecorService.luau")
			local hook = string.find(source, "InventoryService:OnChanged(function(player: Player)", 1, true)
			expect(hook ~= nil).toBe(true)
			local body = string.sub(source, hook :: number, (hook :: number) + 600)
			expect(string.find(body, "FurnitureRules.assignDisplays", 1, true) ~= nil).toBe(true)
			expect(string.find(body, "DecorService:Draw(player)", 1, true) ~= nil).toBe(true)
		end)

		it("an unlock, a finished quest or a finished chronicle gives the right; nothing else does", function()
			local data = { Unlocks = {}, Quests = { Done = {} } }
			expect(FurnitureRules.allowance(loot.id, data, {})).toBe(0)
			expect(FurnitureRules.allowance(quest.id, data, {})).toBe(0)
			expect(FurnitureRules.allowance(finish.id, data, {})).toBe(0)
			data.Unlocks[`Furniture_{loot.id}`] = true
			data.Quests.Done[quest.sourceId] = 1
			data.Quests.Done[finish.sourceId] = 1
			expect(FurnitureRules.allowance(loot.id, data, {})).toBe(Furniture.Placement.MaxCopies)
			expect(FurnitureRules.allowance(quest.id, data, {})).toBe(Furniture.Placement.MaxCopies)
			expect(FurnitureRules.allowance(finish.id, data, {})).toBe(Furniture.Placement.MaxCopies)
			local owned = FurnitureRules.ownedList(data, {})
			expect(table.find(owned, loot.id) ~= nil).toBe(true)
			expect(table.find(owned, finish.id) ~= nil).toBe(true)
		end)

		it("the 16 finishes unlock through their regional chronicle (1-2: .1, 3-4: .2)", function()
			local finishes = rowsOf("chronicle")
			expect(#finishes).toBe(16)
			for _, row in finishes do
				local region, n = string.match(row.id, "^GDE%.Finish%.(%u)%.(%d)$")
				expect(region ~= nil).toBe(true)
				local part = if tonumber(n) :: number <= 2 then 1 else 2
				expect(row.sourceId).toBe(`GDE.Quest.Region.{region}.{part}`)
			end
		end)

		it("the 32 dioramas and trophies are display pieces backed by the owned item", function()
			local displays = rowsOf("display")
			expect(#displays).toBe(32)
			for _, row in displays do
				expect(Furniture.Placeable[row.id].display).toBe(true)
				expect(Items[row.id] ~= nil).toBe(true) -- the boss item itself, not a copy
				expect(table.find(Furniture.Placeable[row.id].zones, "Interior") ~= nil).toBe(true)
			end
			local id = displays[1].id
			local data = { Unlocks = { [`Furniture_{id}`] = true }, Quests = { Done = {} } }
			-- an unlock never stands in for the item: only stash instances count
			expect(FurnitureRules.allowance(id, data, {})).toBe(0)
			local stash = { { uid = "u-b", id = id }, { uid = "u-a", id = id }, { uid = "x", id = loot.id } }
			expect(FurnitureRules.allowance(id, data, stash)).toBe(2)
		end)

		it("each placed display shows one distinct owned UID; without the item it comes down", function()
			local id = rowsOf("display")[1].id
			local pieces = {
				{ Id = id, Zone = "Interior", X = 0, Z = 0, R = 0 },
				{ Id = loot.id, Zone = "Interior", X = 6, Z = 0, R = 0 },
				{ Id = id, Zone = "Interior", X = 12, Z = 0, R = 0 },
				{ Id = id, Zone = "Interior", X = 18, Z = 0, R = 0 },
			}
			local stash = { { uid = "u-b", id = id }, { uid = "u-a", id = id } }
			local shown, orphans = FurnitureRules.assignDisplays(pieces, stash)
			expect(shown[1]).toBe("u-a")
			expect(shown[3]).toBe("u-b")
			expect(shown[2]).toBeNil()
			expect(shown[4]).toBeNil()
			expect(#orphans).toBe(1)
			expect(orphans[1]).toBe(4)
			expect(FurnitureRules.galleryCount(pieces)).toBe(3)
			expect(FurnitureRules.galleryCount(pieces, 1)).toBe(2)
			-- the server prunes the orphan and the stash item is never touched
			local source = fs.readFile("src/server/Services/Neighborhood/DecorService.luau")
			expect(string.find(source, "pruneDisplays", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "InventoryService:Transact", 1, true)).toBeNil()
		end)

		it("Placement refuses beyond the owned count and beyond the gallery capacity", function()
			local id = rowsOf("display")[1].id
			local candidate = { Id = id, Zone = "Interior", X = 0, Z = 0, R = 0 }
			local zones = Placement.zones(4, 60, 60)
			local rect = zones.Interior.rect
			candidate.X, candidate.Z = Placement.snap(rect.minX + 4, rect.minZ + 4, 0)
			local base = { pieces = {}, candidate = candidate, tier = 4, plotX = 60, plotZ = 60, owned = true }
			expect(Placement.check(base)).toBeNil()
			local one = table.clone(base)
			one.pieces = { { Id = id, Zone = "Garden", X = 0, Z = 0, R = 0 } }
			one.allowance = 1
			expect(Placement.check(one)).toBe("you own 1 of that piece")
			local full = table.clone(base)
			local others = rowsOf("display")
			full.pieces = {}
			for i = 2, Furniture.Gallery.Capacity + 1 do
				table.insert(full.pieces, { Id = others[i].id, Zone = "Garden", X = 0, Z = 0, R = 0 })
			end
			expect(Placement.check(full)).toBe(`your Trophy Gallery holds {Furniture.Gallery.Capacity} displays`)
		end)
	end)

	describe("0.47 F housing | property rooms are functions of the house (no new entitlement)", function()
		local function house(tier: number, buildings: { [string]: number }): any
			local list = {}
			for kind, level in buildings do
				table.insert(list, { Type = kind, Level = level })
			end
			return { House = { Tier = tier, Buildings = list, Decor = {} }, Level = 60 }
		end

		it("six bible rooms; no save field, no product", function()
			expect(#Rooms.List).toBe(6)
			for _, room in Rooms.List do
				expect(string.sub(room.id, 1, 9)).toBe("GDE.Room.")
				expect(#room.homeOnly > 0).toBe(true)
			end
			local template = Data.Template
			expect(template.Rooms).toBeNil()
			expect(template.PropertyRooms).toBeNil()
			local products = fs.readFile("src/shared/Config/Products.luau")
			expect(string.find(products, "GDE.Room.", 1, true)).toBeNil()
			expect(Products ~= nil).toBe(true)
		end)

		it("no house: every room closed, only the public plot slot, tier <= 2 research only", function()
			local data = house(0, {})
			for _, state in PropertyRooms.describe(data) do
				expect(`{state.id} {state.open}`).toBe(`{state.id} false`)
			end
			expect(PropertyRooms.greenhouseSlots(data)).toBe(0)
			expect(PropertyRooms.cultivationSlots(data)).toBe(Rooms.PublicPlotSlots)
			expect(PropertyRooms.laboratoryAllows(data, 2)).toBe(true)
			expect(PropertyRooms.laboratoryAllows(data, 3)).toBe(false)
		end)

		it("rooms open with the house tier and their facility building", function()
			local data = house(3, { ArcaneLibrary = 1, HerbGarden = 1, WandWorkshop = 1, Observatory = 1 })
			expect(PropertyRooms.isOpen(data, "GDE.Room.Library")).toBe(true)
			expect(PropertyRooms.isOpen(data, "GDE.Room.Laboratory")).toBe(true)
			expect(PropertyRooms.isOpen(data, "GDE.Room.TrophyGallery")).toBe(true)
			expect(PropertyRooms.greenhouseSlots(data) >= 1).toBe(true)
			expect(PropertyRooms.cultivationSlots(data)).toBe(
				Rooms.PublicPlotSlots + PropertyRooms.greenhouseSlots(data)
			)
			local small = house(1, { ArcaneLibrary = 1 })
			expect(PropertyRooms.isOpen(small, "GDE.Room.Laboratory")).toBe(false)
			expect(PropertyRooms.isOpen(small, "GDE.Room.Greenhouse")).toBe(false)
		end)

		it("the Trophy Gallery capacity is the room's capacity", function()
			expect(Furniture.Gallery.Capacity).toBe(Rooms.ById["GDE.Room.TrophyGallery"].capacity)
		end)
	end)

	describe("0.47 F housing | home appraisal desk (OB-F-06, FA-0.47-07)", function()
		it("the Neighborhood has an Appraiser station served by the same service and window", function()
			local service = fs.readFile("src/server/Services/Common/AppraisalService.luau")
			expect(
				string.find(service, "Places = table.freeze({ Tavern = true, Neighborhood = true })", 1, true) ~= nil
			).toBe(true)
			local builder = fs.readFile("src/server/Services/Neighborhood/NeighborhoodBuilderService.luau")
			expect(string.find(builder, '"Appraiser"', 1, true) ~= nil).toBe(true)
			for _, path in
				{
					"src/client/Controllers/Tavern/AppraiserController.luau",
					"src/client/Controllers/Neighborhood/HomeAppraiserController.luau",
				}
			do
				local source = fs.readFile(path)
				expect(`{path} {string.find(source, "AppraiserWindow.build", 1, true) ~= nil}`).toBe(`{path} true`)
				-- only the shared window sends the request
				expect(string.find(source, 'Net.get("RequestAppraise")', 1, true)).toBeNil()
			end
			local window = fs.readFile("src/client/Util/AppraiserWindow.luau")
			expect(string.find(window, 'Net.get("RequestAppraise")', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 F housing | the 40 neighborhood site briefs (OB-F-02)", function()
		it("each brief is built with its function's stations, or OPEN with an owner row", function()
			expect(#Sites.List).toBe(40)
			local client = ""
			for _, folder in
				{ "src/client/Controllers/Neighborhood", "src/client/Controllers/Common", "src/client/Util" }
			do
				for _, name in fs.readDir(folder) do
					client ..= fs.readFile(`{folder}/{name}`)
				end
			end
			local built = 0
			for _, region in { "H", "S", "M", "A" } do
				for index = 1, 10 do
					local site = Sites.ById[`GDE.Site.{region}.HOME.{index}`]
					expect(site ~= nil).toBe(true)
					expect(site.hub).toBe(`{region}.HOME`)
					if site.built then
						built += 1
						expect(#site.booths > 0 or site.quiet == true).toBe(true)
						for _, booth in site.booths do
							-- a station type the client really registers (no fake building)
							local registered = string.find(client, `window("{booth.station}"`, 1, true) ~= nil
								or string.find(client, `action("{booth.station}"`, 1, true) ~= nil
								or string.find(client, `stationType = "{booth.station}"`, 1, true) ~= nil
								or string.find(client, `"{booth.station}", \`SP.Public`, 1, true) ~= nil
							expect(`{site.id} {booth.station} {registered}`).toBe(`{site.id} {booth.station} true`)
							if booth.publicStation then
								expect(StationConfig.ById[booth.publicStation].hub).toBe(site.hub)
							end
						end
					else
						expect(#site.booths).toBe(0)
						expect(`{site.id} {string.find(obligations, `| {site.open} |`, 1, true) ~= nil}`).toBe(
							`{site.id} true`
						)
					end
				end
			end
			expect(built).toBeAtLeast(32)
		end)

		it("the builder places the sites in both layouts and the pavilion blocks duels", function()
			local builder = fs.readFile("src/server/Services/Neighborhood/NeighborhoodBuilderService.luau")
			expect(string.find(builder, "HomeSites.build(root", 1, true) ~= nil).toBe(true)
			local duel = fs.readFile("src/server/Services/Common/DuelService.luau")
			expect(select(2, string.gsub(duel, "HomeSites.inQuietZone", ""))).toBe(3)
		end)
	end)

	describe("0.47 F housing | public stations (FA-0.47-10)", function()
		local station = "SP.Public.H.Workshop"
		local here = { here = "H.HOME", level = 1, distance = 4 }
		local function recipe(fields: { [string]: any }): any
			local r = { where = "Workshop", access = "public", publicStation = station }
			for k, v in fields do
				r[k] = v
			end
			return r
		end

		it("12 stations, three per hub, tier = hub tier, at the hub's community sites", function()
			expect(#StationConfig.List).toBe(12)
			for _, s in StationConfig.List do
				expect(s.id).toBe(`SP.Public.{s.region}.{s.kind}`)
				expect(Sites.ById[s.site].hub).toBe(s.hub)
			end
			expect(table.concat(StationConfig.AccessClasses, " ")).toBe("public home")
		end)

		it("a public station serves public content with no ownership at all", function()
			-- no House, no plot, no building: only hub, level gate and reach
			expect(PublicStations.blocked(station, recipe({}), 1, here)).toBeNil()
			expect(PublicStations.blocked(station, recipe({}), 2, here)).toBeNil()
			expect(PublicStations.blocked(station, recipe({ mandatory = true }), 4, here)).toBeNil()
		end)

		it("home-exclusive classes are refused at a public station", function()
			expect(PublicStations.blocked(station, recipe({ access = "home" }), 1, here)).toBe(
				"PublicStations.HomeOnly"
			)
			local untagged = { where = "Workshop", publicStation = station } -- no access = home
			expect(PublicStations.blocked(station, untagged, 1, here)).toBe("PublicStations.HomeOnly")
			expect(PublicStations.blocked(station, recipe({}), 3, here)).toBe("PublicStations.HomeOnly")
			expect(PublicStations.blocked(station, recipe({}), 4, here)).toBe("PublicStations.HomeOnly")
			expect(PublicStations.blocked(station, recipe({ valuables = { BossSeal_Vharax = 1 } }), 1, here)).toBe(
				"PublicStations.HomeOnly"
			)
			expect(PublicStations.blocked(station, recipe({ where = "Cauldron" }), 1, here)).toBe(
				"PublicStations.NotOffered"
			)
			expect(PublicStations.blocked("SP.Public.H.Cauldron", recipe({}), 1, here)).toBe(
				"PublicStations.NotOffered"
			)
		end)

		it("the player must be in the hub, at its level gate and near the station", function()
			expect(PublicStations.blocked(station, recipe({}), 1, { here = "S.HOME", level = 60, distance = 1 })).toBe(
				"PublicStations.NotHere"
			)
			local why, args = PublicStations.blocked(
				"SP.Public.A.Workshop",
				recipe({ publicStation = "SP.Public.A.Workshop" }),
				1,
				{ here = "A.HOME", level = 5, distance = 1 }
			)
			expect(why).toBe("PublicStations.Level")
			expect(args.level).toBe(PublicStations.levelGate("SP.Public.A.Workshop"))
			expect(PublicStations.blocked(station, recipe({}), 1, { here = "H.HOME", level = 1, distance = 30 })).toBe(
				"PublicStations.TooFar"
			)
			expect(PublicStations.blocked(station, recipe({}), 1, { here = "H.HOME", level = 1 })).toBe(
				"PublicStations.TooFar"
			)
		end)

		it(
			"only the wave-2 bible recipes are public (tests/Recipes047F); Tavern and home paths are unchanged",
			function()
				-- 0.47 F recipes (OB-F-31) tagged the basic bible recipes; every inherited one stays home
				for id, r in Crafting.Recipes do
					if not r.facilityTier then
						expect(`{id} {PublicStations.accessOf(r)}`).toBe(`{id} home`)
					end
				end
				for _, s in StationConfig.List do
					local served = #PublicStations.served(s.id, Crafting.Recipes, JobRules.recipeTier)
					expect(`{s.id} {served > 0}`).toBe(`{s.id} {s.kind ~= "Research"}`)
				end
				local source = fs.readFile("src/server/Services/Common/CraftingService.luau")
				expect(string.find(source, "local function homeBlocked", 1, true) ~= nil).toBe(true)
				expect(string.find(source, "PublicStations.blocked(stationId", 1, true) ~= nil).toBe(true)
				expect(string.find(source, "crafting.Jobs[facility]", 1, true) ~= nil).toBe(true)
				-- one public job slot per player, no research queue at a public station
				expect(StationConfig.JobSlot).toBe("PublicStation")
				-- 0.47 F research (OB-F-30): the reading room research path (one slot,
				-- no queue, public projects only) is proven in tests/Research047F
			end
		)

		it("every refusal and label has its text", function()
			for _, key in
				{
					"PublicStations.Unknown",
					"PublicStations.HomeOnly",
					"PublicStations.NotOffered",
					"PublicStations.NotHere",
					"PublicStations.Level",
					"PublicStations.TooFar",
					"Decor.DisplaysTakenDown",
					"Duel.QuietPavilion",
				}
			do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)
	end)
end
