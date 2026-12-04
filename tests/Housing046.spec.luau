--!strict
-- 0.46 WP11 housing / neighborhood: furniture placement (M8.7, FD42.56),
-- themes (M8.6), furniture sources (FDL.R7.41), timed crafting + research
-- queues + jobs overview (M8.22, M8.27, FD42.58), businesses (M8.28, FB.24,
-- FB.25), showcase / recommendations / visit previews / directory /
-- community (M8.14, CAT.nb.1-5, QOL.62, FD42.40.b), recipe inspection
-- (QOL.13), v26 save.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local Placement = Runtime.require(Shared .. "Util/Placement")
	local BusinessRules = Runtime.require(Shared .. "Util/BusinessRules")
	local JobRules = Runtime.require(Shared .. "Util/JobRules")
	local EstateRules = Runtime.require(Shared .. "Util/EstateRules")
	local RecipeIndex = Runtime.require(Shared .. "Util/RecipeIndex")
	local Furniture = Runtime.require(Shared .. "Config/Furniture")
	local HouseThemes = Runtime.require(Shared .. "Config/HouseThemes")
	local Businesses = Runtime.require(Shared .. "Config/Businesses")
	local Community = Runtime.require(Shared .. "Config/Community")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Achievements = Runtime.require(Shared .. "Config/Achievements")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Data = Runtime.require(Shared .. "Config/Data")
	local SaveMigrations = Runtime.require(Server .. "SaveMigrations")
	local SaveGuard = Runtime.require(Server .. "SaveGuard")
	local Saves = require("./fixtures/Saves")

	local PLOT_X, PLOT_Z = 60, 60

	local function check(pieces: { any }, candidate: any, tier: number?, ignore: number?): string?
		return Placement.check({
			pieces = pieces,
			candidate = candidate,
			ignore = ignore,
			tier = tier or 2,
			plotX = PLOT_X,
			plotZ = PLOT_Z,
			owned = true,
		})
	end

	-- A snapped garden spot that is free on an empty plot
	local function gardenSpot(): (number, number)
		local zone = Placement.zones(2, PLOT_X, PLOT_Z).Garden
		for z = math.ceil(zone.rect.minZ) + 2, math.floor(zone.rect.maxZ) - 2 do
			for x = math.ceil(zone.rect.minX) + 2, math.floor(zone.rect.maxX) - 2 do
				if not check({}, { Id = "Planter", Zone = "Garden", X = x, Z = z, R = 0 }) then
					return x, z
				end
			end
		end
		error("no free garden spot")
	end

	describe("0.46 WP11 | M8.7 / FD42.56 furniture placement (Util/Placement)", function()
		it("snaps to the grid and quarter turns", function()
			local x, z, r = Placement.snap(3.4, -2.6, 100)
			expect(x).toBe(3)
			expect(z).toBe(-3)
			expect(r).toBe(90)
			local _, _, r2 = Placement.snap(0, 0, -90)
			expect(r2).toBe(270)
		end)
		it("accepts a snapped piece in its zone and refuses everything the server must refuse", function()
			local x, z = gardenSpot()
			local piece = { Id = "Planter", Zone = "Garden", X = x, Z = z, R = 0 }
			expect(check({}, piece)).toBeNil()
			expect(check({}, { Id = "Nope", Zone = "Garden", X = x, Z = z, R = 0 })).toBe("unknown furniture")
			expect(check({}, { Id = "Planter", Zone = "Garden", X = x + 0.5, Z = z, R = 0 })).toBe(
				"position is not snapped"
			)
			expect(check({}, { Id = "Planter", Zone = "Garden", X = 0 / 0, Z = z, R = 0 })).toBe("bad position")
			expect(check({}, { Id = "Planter", Zone = "Garden", X = 1e6, Z = z, R = 0 })).toBe("bad position")
			expect(check({}, { Id = "Planter", Zone = "Garden", X = 900, Z = z, R = 0 })).toBe("bad position")
			expect(check({}, { Id = "Planter", Zone = "Garden", X = 200, Z = z, R = 0 })).toBe(
				"outside the placement area"
			)
			expect(check({}, piece, 0)).toBe("buy a house first")
			-- collision with a piece already there
			expect(check({ piece }, piece)).toBe("it would overlap other furniture")
			-- but moving that same piece onto itself is fine (ignore its own index)
			expect(check({ piece }, piece, 2, 1)).toBeNil()
			local notOwned = Placement.check({
				pieces = {},
				candidate = piece,
				tier = 2,
				plotX = PLOT_X,
				plotZ = PLOT_Z,
				owned = false,
			})
			expect(notOwned).toBe("you don't own that piece")
		end)
		it("keeps garden pieces off the house and indoor pieces inside it", function()
			local house = Placement.houseRect(2)
			local cx = math.floor((house.minX + house.maxX) / 2)
			local cz = math.floor((house.minZ + house.maxZ) / 2)
			expect(check({}, { Id = "Planter", Zone = "Garden", X = cx, Z = cz, R = 0 })).toBe(
				"something is already there"
			)
			expect(check({}, { Id = "StoneFountain", Zone = "Interior", X = cx, Z = cz, R = 0 })).toBeTruthy()
		end)
		it("rotation swaps the footprint", function()
			local a = Placement.rectOf("Bookcase", 0, 0, 0)
			local b = Placement.rectOf("Bookcase", 0, 0, 90)
			expect(a.maxX - a.minX).toBe(b.maxZ - b.minZ)
			expect(a.maxZ - a.minZ).toBe(b.maxX - b.minX)
		end)
		it("limits copies of one piece and the pieces per house tier", function()
			local pieces = {}
			local zone = Placement.zones(4, PLOT_X, PLOT_Z).Garden
			local placed = 0
			for z = math.ceil(zone.rect.minZ) + 1, math.floor(zone.rect.maxZ) - 1, 3 do
				for x = math.ceil(zone.rect.minX) + 1, math.floor(zone.rect.maxX) - 1, 3 do
					local candidate = { Id = "Planter", Zone = "Garden", X = x, Z = z, R = 0 }
					if placed < Furniture.Placement.MaxCopies and not check(pieces, candidate, 4) then
						table.insert(pieces, candidate)
						placed += 1
					end
				end
			end
			expect(placed).toBe(Furniture.Placement.MaxCopies)
			local x, z = gardenSpot()
			local why = check(pieces, { Id = "Planter", Zone = "Garden", X = x + 30, Z = z, R = 0 }, 4)
			expect(why ~= nil).toBe(true)
			-- tier limit: a full list of other pieces at tier 1
			local full = {}
			for i = 1, Furniture.Placement.MaxPieces[1] do
				full[i] = { Id = "Rug", Zone = "Interior", X = 1000 + i * 10, Z = 0, R = 0 }
			end
			local _, gz = gardenSpot()
			local garden1 = Placement.zones(1, PLOT_X, PLOT_Z).Garden
			local free: string? = "none"
			for x2 = math.ceil(garden1.rect.minX) + 2, math.floor(garden1.rect.maxX) - 2 do
				local candidate = { Id = "Planter", Zone = "Garden", X = x2, Z = gz, R = 0 }
				if not check({}, candidate, 1) then
					free = check(full, candidate, 1)
					break
				end
			end
			expect(free).toBe(`your house holds {Furniture.Placement.MaxPieces[1]} placed pieces`)
		end)
		it("finds pieces that no longer fit (misfits, highest index first)", function()
			local x, z = gardenSpot()
			local pieces = {
				{ Id = "Planter", Zone = "Garden", X = x, Z = z, R = 0 },
				{ Id = "Planter", Zone = "Garden", X = x, Z = z, R = 0 }, -- overlaps the first
				{ Id = "Planter", Zone = "Garden", X = 400, Z = z, R = 0 }, -- outside
			}
			local out = Placement.misfits(pieces, 2, PLOT_X, PLOT_Z)
			expect(#out).toBe(2)
			expect(out[1]).toBe(3)
			expect(out[2]).toBe(2)
		end)
	end)

	describe("0.46 WP11 | M8.6 themes + FDL.R7.41 furniture sources (config)", function()
		it("every slot has one free default and every theme a valid source", function()
			for _, slot in HouseThemes.Slots do
				local default = HouseThemes.ById[HouseThemes.Default[slot]]
				expect(default ~= nil).toBe(true)
				expect(default.source.kind).toBe("Free")
			end
			for _, theme in HouseThemes.List do
				expect(table.find(HouseThemes.Slots, theme.slot) ~= nil).toBe(true)
				if theme.source.kind == "Robux" then
					local product = Products.BySku[theme.source.sku]
					expect(product ~= nil).toBe(true)
					expect(product.kind).toBe("Decor")
					expect(product.grants).toBe(`Theme_{theme.id}`)
				end
				expect(type(theme.material)).toBe("string") -- Enum.Material name (checked in Studio by pcall)
			end
		end)
		it("theme ownership follows the source", function()
			local gold = HouseThemes.ById.Oakwood
			expect(EstateRules.themeOwned(gold, {}, 99)).toBe(false)
			expect(EstateRules.themeOwned(gold, { Theme_Oakwood = true }, 1)).toBe(true)
			local level = HouseThemes.ById.IvyManor
			expect(EstateRules.themeOwned(level, {}, level.source.level - 1)).toBe(false)
			expect(EstateRules.themeOwned(level, {}, level.source.level)).toBe(true)
			expect(EstateRules.themeOf({ Interior = "", Exterior = "" }, "Interior").id).toBe(
				HouseThemes.Default.Interior
			)
			expect(EstateRules.themeOf({ Interior = "Nope" }, "Interior").id).toBe(HouseThemes.Default.Interior)
		end)
		it("furniture comes from gold, mock Robux, crafting, loot and achievements, all wired", function()
			local seen = { gold = false, sku = false, recipe = false, achievement = false, loot = false }
			for id, def in Furniture.ById do
				local s = def.sources
				local any = false
				if s.gold then
					seen.gold, any = true, true
				end
				if s.sku then
					local product = Products.BySku[s.sku]
					expect(product ~= nil and product.kind == "Decor" and product.grants == `Furniture_{id}`).toBe(true)
					seen.sku, any = true, true
				end
				if s.recipe then
					local recipe = Crafting.Recipes[s.recipe]
					expect(recipe ~= nil).toBe(true)
					expect(recipe.output).toBe(`Blueprint_{id}`)
					seen.recipe, any = true, true
				end
				if s.achievement then
					local achievement = Achievements.ById[s.achievement]
					expect(achievement ~= nil and achievement.furniture == id).toBe(true)
					seen.achievement, any = true, true
				end
				if s.loot then
					seen.loot, any = true, true
				end
				expect(any).toBe(true)
				expect(Items[`Blueprint_{id}`] ~= nil).toBe(true)
				for _, zone in def.zones do
					expect(table.find(Furniture.Placement.Zones, zone) ~= nil).toBe(true)
				end
			end
			for source, ok in seen do
				expect(`{source}:{ok}`).toBe(`{source}:true`)
			end
		end)
	end)

	describe("0.46 WP11 | M8.22 timed crafting, M8.27 research queues, FD42.58 overview", function()
		it("basic recipes are instant; advanced tiers take 1 / 5 / 15 minutes", function()
			expect(Crafting.TimedSeconds[2]).toBe(60)
			expect(Crafting.TimedSeconds[3]).toBe(300)
			expect(Crafting.TimedSeconds[4]).toBe(900)
			local instant, timed = 0, 0
			for _, recipe in Crafting.Recipes do
				local seconds = JobRules.craftSeconds(recipe)
				if recipe.where == "Tavern" or JobRules.recipeTier(recipe) <= 1 then
					expect(seconds).toBe(0)
					instant += 1
				else
					expect(seconds).toBe(Crafting.TimedSeconds[math.min(JobRules.recipeTier(recipe), 4)])
					timed += 1
				end
			end
			expect(instant > 0 and timed > 0).toBe(true)
		end)
		it("one job per facility; claimable once its time is up", function()
			local jobs = { Workshop = { Recipe = "BookcaseBlueprint", EndsAt = 100 } }
			expect(JobRules.facilityBusy(jobs, "Workshop") ~= nil).toBe(true)
			expect(JobRules.facilityBusy(jobs, "Cauldron")).toBeNil()
			expect(JobRules.claimable(jobs.Workshop, 99)).toBe(false)
			expect(JobRules.claimable(jobs.Workshop, 100)).toBe(true)
			expect(JobRules.claimable(nil, 100)).toBe(false)
		end)
		it("research queues: 1 free, +1 at the queue level, +1 bought, never above 3", function()
			expect(JobRules.researchQueues(1, 0)).toBe(1)
			expect(JobRules.researchQueues(Research.QueueLevel, 0)).toBe(2)
			expect(JobRules.researchQueues(1, 1)).toBe(2)
			expect(JobRules.researchQueues(Research.QueueLevel, 5)).toBe(Research.MaxQueues)
			expect(Research.MaxQueues).toBe(3)
			expect(Products.BySku[Research.QueueEntitlement] ~= nil).toBe(true)
		end)
		it("one research runs; queued ones chain at the previous end time (offline)", function()
			local a, b = Research.List[1].id, Research.List[2].id
			local state = { Done = {}, Active = { Id = a, EndsAt = 100 }, Queue = {} }
			expect(JobRules.researchBlocked(state, a, 2)).toBe("That's already being researched.")
			expect(JobRules.researchBlocked(state, b, 1) ~= nil).toBe(true)
			expect(JobRules.researchBlocked(state, b, 2)).toBeNil()
			table.insert(state.Queue, { Id = b, Seconds = 50 })
			expect(JobRules.researchBlocked(state, b, 3)).toBe("That's already queued.")
			expect(#JobRules.advanceResearch(state, 99)).toBe(0)
			local done = JobRules.advanceResearch(state, 120)
			expect(#done).toBe(1)
			expect(state.Active.Id).toBe(b)
			expect(state.Active.EndsAt).toBe(150)
			done = JobRules.advanceResearch(state, 1000)
			expect(done[1]).toBe(b)
			expect(state.Active).toBeNil()
			expect(#state.Done).toBe(2)
			expect(JobRules.researchBlocked(state, a, 3)).toBe("Already researched.")
		end)
		it("the overview lists crafting and research jobs, ready first", function()
			local rows = JobRules.overview({
				Workshop = { recipe = "BookcaseBlueprint", endsAt = 500 },
				Cauldron = { recipe = "PlanterBlueprint", endsAt = 50 },
			}, {
				active = { id = Research.List[1].id, endsAt = 300 },
				queue = { { id = Research.List[2].id, seconds = 60 } },
			}, 100)
			expect(#rows).toBe(4)
			expect(rows[1].state).toBe("Ready")
			expect(rows[1].facility).toBe("Cauldron")
			local kinds = {}
			for _, row in rows do
				kinds[row.kind .. row.state] = true
			end
			expect(kinds.CraftRunning).toBe(true)
			expect(kinds.ResearchRunning).toBe(true)
			expect(kinds.ResearchQueued).toBe(true)
		end)
	end)

	describe("0.46 WP11 | M8.28 / FB.24 / FB.25 businesses", function()
		it("six businesses unlock at L5/10/20/35/50/60 with 3 tiers (cost x2/x4, rate x1.5/x2)", function()
			local levels = {}
			for _, def in Businesses.List do
				table.insert(levels, def.level)
			end
			expect(table.concat(levels, ",")).toBe("5,10,20,35,50,60")
			expect(table.concat(Businesses.TierCost, ",")).toBe("1,2,4")
			expect(table.concat(Businesses.TierRate, ",")).toBe("1,1.5,2")
			expect(table.concat(Businesses.IncomeCap, ",")).toBe("30,75,150,300")
			local herb = Businesses.ById.HerbGarden
			expect(BusinessRules.nextCost("HerbGarden", 0)).toBe(herb.cost)
			expect(BusinessRules.nextCost("HerbGarden", 1)).toBe(herb.cost * 2)
			expect(BusinessRules.nextCost("HerbGarden", 2)).toBe(herb.cost * 4)
			expect(BusinessRules.nextCost("HerbGarden", 3)).toBeNil()
			expect(BusinessRules.tierRate("HerbGarden", 2)).toBe(math.floor(herb.goldPerHour * 1.5))
		end)
		it("income is capped per neighborhood tier and the preview shows it before purchase", function()
			local owned = {}
			for _, def in Businesses.List do
				owned[def.id] = 3
			end
			local capped, raw, cap = BusinessRules.rate(owned, 1)
			expect(cap).toBe(30)
			expect(capped).toBe(30)
			expect(raw > 30).toBe(true)
			local preview = BusinessRules.preview({ Owned = {}, LastCollected = 0 }, "HerbGarden", 5, 1, true)
			expect(preview.action).toBe("Buy")
			expect(preview.rateBefore).toBe(0)
			expect(preview.rateAfter).toBe(math.min(Businesses.ById.HerbGarden.goldPerHour, 30))
			expect(preview.cap).toBe(30)
			expect(preview.blocked).toBeNil()
			local early = BusinessRules.preview({ Owned = {}, LastCollected = 0 }, "ScrollPress", 10, 4, true)
			expect(early.blocked).toBe("unlocks at level 60")
			local maxed =
				BusinessRules.preview({ Owned = { HerbGarden = 3 }, LastCollected = 0 }, "HerbGarden", 99, 4, true)
			expect(maxed.blocked).toBe("already at the highest tier")
			local homeless = BusinessRules.preview({ Owned = {}, LastCollected = 0 }, "HerbGarden", 99, 4, false)
			expect(homeless.blocked).toBe("buy a house first")
		end)
		it("the till fills at the capped rate up to the hours cap, offline", function()
			local state = { Owned = { HerbGarden = 1 }, LastCollected = 0 }
			local rate = BusinessRules.rate(state.Owned, 4)
			local gold, full = BusinessRules.pending(state, 3600, 4, 8)
			expect(gold).toBe(rate)
			expect(full).toBe(false)
			gold, full = BusinessRules.pending(state, 3600 * 100, 4, 8)
			expect(gold).toBe(rate * 8)
			expect(full).toBe(true)
		end)
		it("the legacy Alchemy Lab is retired and migrates free to the Potion Distillery", function()
			expect(Businesses.LegacyBuilding).toBe("AlchemyLab")
			expect(Businesses.LegacyBusiness).toBe("PotionDistillery")
			expect(Businesses.ById.PotionDistillery ~= nil).toBe(true)
			local save = Saves.ByVersion[25]()
			SaveMigrations.run(save)
			expect(save.DataVersion).toBeAtLeast(29)
			expect(save.Businesses.Owned.PotionDistillery).toBe(2)
			for _, building in save.House.Buildings do
				expect(building.Type ~= "AlchemyLab").toBe(true)
			end
		end)
	end)

	describe("0.46 WP11 | M8.14 / CAT.nb / QOL.62 / FD42.40.b estates and community", function()
		it("visit previews: Public, Friends, Private and the owner", function()
			local public = EstateRules.visitPreview("Public", "Other", true)
			expect(public.canEnter).toBe(true)
			expect(public.can.take).toBe(false)
			expect(public.can.store).toBe(false)
			expect(public.can.edit).toBe(false)
			expect(public.can.recommend).toBe(true)
			expect(EstateRules.visitPreview("Friends", "Friend", true).canEnter).toBe(true)
			expect(EstateRules.visitPreview("Friends", "Other", true).canEnter).toBe(false)
			expect(EstateRules.visitPreview("Private", "Friend", true).canEnter).toBe(false)
			expect(EstateRules.visitPreview("Public", "Other", false).canEnter).toBe(false)
			local owner = EstateRules.visitPreview("Private", "Owner", true)
			expect(owner.canEnter).toBe(true)
			expect(owner.can.recommend).toBe(false)
			expect(owner.can.edit).toBe(true)
			expect(EstateRules.validMode("Friends")).toBe(true)
			expect(EstateRules.validMode("Everyone")).toBe(false)
		end)
		it("recommendations: showcased only, never yourself, once a day, pruned", function()
			local memory = {}
			expect(EstateRules.canRecommend(memory, 7, 10, true, true)).toBe("You can't recommend your own estate.")
			expect(EstateRules.canRecommend(memory, 7, 10, false, false)).toBe("That estate isn't in the showcase.")
			expect(EstateRules.canRecommend(memory, 7, 10, true, false)).toBeNil()
			memory["7"] = 10
			expect(EstateRules.canRecommend(memory, 7, 10, true, false) ~= nil).toBe(true)
			expect(EstateRules.canRecommend(memory, 7, 11, true, false)).toBeNil()
			EstateRules.pruneRecommended(memory, 10 + Community.RecommendDays)
			expect(memory["7"]).toBeNil()
		end)
		it("the directory searches fixed facts, most recommended first", function()
			local function row(name: string, recommends: number, exterior: string): any
				return {
					userId = #name,
					name = name,
					neighborhood = "H.HOME",
					house = "Cottage",
					interior = "Plain floor",
					exterior = exterior,
					recommends = recommends,
					pieces = 0,
					businesses = 0,
					visits = "Public",
					server = "x",
				}
			end
			local rows = { row("Ann", 1, "Ivy manor"), row("Bo", 5, "Fieldstone"), row("Cy", 5, "Ivy manor") }
			local all = EstateRules.filterDirectory(rows, "")
			expect(all[1].name).toBe("Bo")
			expect(all[2].name).toBe("Cy")
			local ivy = EstateRules.filterDirectory(rows, "IVY")
			expect(#ivy).toBe(2)
			expect(ivy[1].name).toBe("Cy")
			expect(#EstateRules.filterDirectory(rows, "%[")).toBe(0) -- plain find, no pattern errors
		end)
		it("noticeboard: fixed templates only", function()
			expect(EstateRules.notice("Business", { "Ann", "Herb Garden" })).toBe("Ann opened a Herb Garden.")
			expect(EstateRules.notice("Anything the client typed", { "x" })).toBeNil()
			for kind, template in Community.Notices do
				expect(type(EstateRules.notice(kind, { "a", "b", "c" }))).toBe("string")
				expect(string.find(template, "{1}", 1, true) ~= nil).toBe(true)
			end
		end)
		it("every neighborhood has a community activity with a daily cap and no salvage-for-gold loop", function()
			for _, id in { "H.HOME", "S.HOME", "M.HOME", "A.HOME" } do
				local act = Community.Activities[id]
				expect(act ~= nil).toBe(true)
				expect(table.find(Crafting.Materials, act.material) ~= nil).toBe(true)
				-- paying less than the materials' salvage value: no gold loop
				expect(act.gold < Crafting.goldPerMaterial * act.per).toBe(true)
			end
			local state = { Day = 0, Count = 0 }
			local act = Community.Activities["H.HOME"]
			expect(EstateRules.handInBlocked(state, act, 5, 0) ~= nil).toBe(true)
			for i = 1, act.dailyCap do
				expect(EstateRules.handInBlocked(state, act, 5, 99)).toBeNil()
				expect(EstateRules.recordHandIn(state, 5)).toBe(i)
			end
			expect(EstateRules.handInsLeft(state, act, 5)).toBe(0)
			expect(EstateRules.handInBlocked(state, act, 5, 99) ~= nil).toBe(true)
			expect(EstateRules.handInsLeft(state, act, 6)).toBe(act.dailyCap)
		end)
		it("construction preview: cost, slots, refund and why it can't be built", function()
			local preview = EstateRules.constructionPreview("HerbGarden", 1, 1, {}, 2, 1e9, false)
			expect(preview.blocked).toBeNil()
			expect(preview.slotsUsed).toBe(1)
			expect(preview.refund > 0).toBe(true)
			expect(EstateRules.constructionPreview("HerbGarden", 1, 1, { "HerbGarden" }, 2, 1e9, false).blocked).toBe(
				"you already have one"
			)
			expect(EstateRules.constructionPreview("HerbGarden", 0, 0, {}, 0, 1e9, false).blocked).toBe(
				"buy a house first"
			)
			expect(EstateRules.constructionPreview("AlchemyLab", 3, 3, {}, 4, 1e9, false).blocked).toBe(
				"can't be built"
			)
			expect(EstateRules.constructionPreview("HerbGarden", 1, 1, {}, 2, 0, false).blocked ~= nil).toBe(true)
		end)
		it("CAT.nb.5: one regional facility per neighborhood, each with recipes", function()
			local sites = {}
			for facility, site in Crafting.RegionalFacilities do
				expect(sites[site]).toBeNil()
				sites[site] = facility
				local recipes = 0
				for _, recipe in Crafting.Recipes do
					if recipe.where == facility then
						recipes += 1
					end
				end
				expect(recipes >= 2).toBe(true)
				expect(type(Crafting.FacilityNames[facility])).toBe("string")
			end
			for _, id in { "H.HOME", "S.HOME", "M.HOME", "A.HOME" } do
				expect(sites[id] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.46 WP11 | QOL.13 item inspection with recipes and tracked ingredients", function()
		it("shows recipes that make and use an item and tracked ingredient status", function()
			local recipeId, recipe
			for id, r in Crafting.Recipes do
				if r.valuables and next(r.valuables) then
					recipeId, recipe = id, r
					break
				end
			end
			expect(recipeId ~= nil).toBe(true)
			local templateId = next(recipe.valuables)
			expect(table.find(RecipeIndex.using(templateId), recipeId) ~= nil).toBe(true)
			expect(table.find(RecipeIndex.making(recipe.output), recipeId) ~= nil).toBe(true)
			local status = RecipeIndex.status(recipeId, {}, {}, 0)
			expect(status.ready).toBe(false)
			local materials, counts = {}, {}
			for material, n in recipe.materials do
				materials[material] = n
			end
			for id, n in recipe.valuables do
				counts[id] = n
			end
			expect(RecipeIndex.status(recipeId, materials, counts, 1e9).ready).toBe(true)
			local text = RecipeIndex.inspect(templateId, { recipeId }, materials, counts, 1e9)
			expect(string.find(text, RecipeIndex.label(recipeId), 1, true) ~= nil).toBe(true)
			expect(string.find(text, "ready", 1, true) ~= nil).toBe(true)
			expect(Crafting.MaxTracked).toBe(5)
			local stash = { { uid = "a", id = templateId, tier = 1 }, { uid = "b", id = templateId, tier = 1 } }
			expect(RecipeIndex.counts(stash)[templateId]).toBe(2)
		end)
	end)

	describe("0.46 WP11 | save v26", function()
		it("v26 adds the housing records write-if-absent and is idempotent", function()
			expect(Data.Template.DataVersion).toBeAtLeast(29)
			for version, make in Saves.ByVersion do
				local save = make()
				SaveMigrations.run(save)
				expect(`v{version}:{save.DataVersion}`).toBe(`v{version}:{Data.Template.DataVersion}`)
				expect(type(save.House.Decor)).toBe("table")
				expect(type(save.House.Theme)).toBe("table")
				expect(type(save.Research.Queue)).toBe("table")
				expect(type(save.Crafting.Jobs)).toBe("table")
				expect(type(save.Businesses.Owned)).toBe("table")
				expect(type(save.Estate.Recommended)).toBe("table")
				local verdict, why = SaveGuard.check(save, Data.Template)
				expect(`v{version}:{verdict}:{why}`).toBe(`v{version}:ok:{why}`)
			end
			local save = Saves.ByVersion[26]()
			local before = save.Businesses.Owned.PotionDistillery
			SaveMigrations.run(save)
			SaveMigrations.run(save)
			expect(save.Businesses.Owned.PotionDistillery).toBe(before)
		end)
		it("SaveGuard refuses malformed v26 housing records", function()
			local function bad(mutate: (any) -> ()): string
				local save = Saves.ByVersion[26]()
				mutate(save)
				return (SaveGuard.check(save, Data.Template))
			end
			expect(bad(function(s)
				s.House.Decor = { { Id = "Rug", Zone = "Interior", X = "1", Z = 0, R = 0 } }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Crafting.Jobs = { Workshop = { Recipe = "X" } }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Businesses.Owned = { HerbGarden = "3" }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Research.Queue = { { Id = 5, Seconds = 1 } }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Estate.Recommended = { ["1"] = 0 / 0 }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Crafting.Tracked = { 1 }
			end)).toBe("malformed")
			expect(bad(function(s)
				s.Crafting = nil
			end) ~= "ok").toBe(true)
			expect(bad(function() end)).toBe("ok")
		end)
	end)
end
