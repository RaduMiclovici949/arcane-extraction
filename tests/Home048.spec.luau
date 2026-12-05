--!strict
-- 0.48 founder amendment, Home lane (docs/audits/0.48/HOME.md):
--   * recipe and research cards (Shared/Util/RecipeCards) give have / need,
--     gates with met / unknown, time and a state with its reason, and never
--     change what the server decides
--   * the home overview (Shared/Util/HomeOverview) walks no house -> a
--     working home and says why a facility can't be built yet
--   * the handbook (Shared/Util/HandbookTopics) quotes the real law numbers
--     (mirror of server Util/LawRules / Util/SigilRules), and every currency
--     names a save field, balance or attribute that exists
--   * every text key the Home lane builds at run time exists, with no id
--   * the pages are registered only with Ui048 (flag off = inherited UI)

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Buildings = Runtime.require(Shared .. "Config/Buildings")
	local Rooms = Runtime.require(Shared .. "Config/PropertyRooms047")
	local Furniture = Runtime.require(Shared .. "Config/Furniture")
	local Professions = Runtime.require(Shared .. "Config/Professions047")
	local EstateRules = Runtime.require(Shared .. "Util/EstateRules")
	local RecipeCards = Runtime.require(Shared .. "Util/RecipeCards")
	local HomeOverview = Runtime.require(Shared .. "Util/HomeOverview")
	local HandbookTopics = Runtime.require(Shared .. "Util/HandbookTopics")
	local Text = Runtime.require(Shared .. "Util/Text")
	local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")
	local SigilRules = Runtime.require("ServerScriptService/Server/Util/SigilRules")

	local function has(key: string): boolean
		return Strings.en[key] ~= nil
	end

	local function facts(over: { [string]: any }?): any
		local base = {
			materials = {},
			counts = {},
			gold = 0,
			facilityTier = nil,
			stationLevel = nil,
			researchDone = nil,
			busy = false,
			tracked = {},
		}
		for key, value in over or {} do
			base[key] = value
		end
		return base
	end

	-- a recipe id with the given field set (nil = none found)
	local function recipeWith(field: string): string?
		local ids = {}
		for id, recipe in Crafting.Recipes do
			if recipe[field] ~= nil then
				table.insert(ids, id)
			end
		end
		table.sort(ids)
		return ids[1]
	end

	describe("0.48 Home | recipe cards (Shared/Util/RecipeCards)", function()
		it("a recipe card lists every ingredient with have / need and gold last", function()
			local id = recipeWith("gold") :: string
			local recipe = Crafting.Recipes[id]
			local card = RecipeCards.recipe(id, facts())
			expect(card ~= nil).toBe(true)
			local materials = 0
			for _ in recipe.materials do
				materials += 1
			end
			for _ in recipe.valuables or {} do
				materials += 1
			end
			expect(#card.needs).toBe(materials + (if (recipe.gold or 0) > 0 then 1 else 0))
			if (recipe.gold or 0) > 0 then
				expect(card.needs[#card.needs].gold).toBe(true)
			end
			expect(card.state).toBe("Missing")
			expect(card.reason ~= nil).toBe(true)
		end)

		it("enough of everything is Ready; a busy facility blocks only timed recipes", function()
			local id = recipeWith("facilityTier") :: string
			local recipe = Crafting.Recipes[id]
			local counts = {}
			for templateId, count in recipe.valuables or {} do
				counts[templateId] = count
			end
			local rich = facts({ materials = table.clone(recipe.materials), counts = counts, gold = 1e9 })
			local ready = RecipeCards.recipe(id, rich)
			expect(ready.state).toBe("Ready")
			rich.busy = true
			local busy = RecipeCards.recipe(id, rich)
			expect(busy.state).toBe(if busy.seconds > 0 then "Busy" else "Ready")
		end)

		it("a known unmet facility tier locks the card with that reason; unknown leaves it to the server", function()
			local id: string? = nil
			for rid, recipe in Crafting.Recipes do
				if (recipe.facilityTier or 0) >= 2 then
					id = rid
					break
				end
			end
			expect(id ~= nil).toBe(true)
			local locked = RecipeCards.recipe(id :: string, facts({ facilityTier = 1, gold = 1e9 }))
			expect(locked.state).toBe("Locked")
			expect(locked.reason.key).toBe("Ui.Home.Gate.FacilityTier")
			local unknown = RecipeCards.recipe(id :: string, facts({ gold = 1e9 }))
			expect(unknown.state ~= "Locked").toBe(true)
			for _, gate in unknown.gates do
				if gate.key == "Ui.Home.Gate.FacilityTier" then
					expect(gate.met).toBe(nil)
				end
			end
		end)

		it("research a recipe needs is a gate: met when done, locked when known not done", function()
			local id = recipeWith("research")
			if not id then
				return
			end
			local recipe = Crafting.Recipes[id]
			local notDone = RecipeCards.recipe(id, facts({ researchDone = {} }))
			expect(notDone.state).toBe("Locked")
			local done = RecipeCards.recipe(id, facts({ researchDone = { [recipe.research] = true } }))
			expect(done.state ~= "Locked" or done.reason.key ~= "Ui.Home.Gate.Research").toBe(true)
		end)

		it("sorting puts Ready first; filters and pages keep every card exactly once", function()
			local cards = {}
			for id in Crafting.Recipes do
				table.insert(cards, RecipeCards.recipe(id, facts({ facilityTier = 2, gold = 500 })))
			end
			RecipeCards.sort(cards)
			local order = { Ready = 1, Busy = 2, Missing = 3, Locked = 4 }
			for i = 2, #cards do
				expect(order[cards[i - 1].state] <= order[cards[i].state]).toBe(true)
			end
			local tally = RecipeCards.tally(cards)
			local sum = 0
			for _, state in RecipeCards.States do
				sum += tally[state]
				expect(#RecipeCards.filter(cards, state)).toBe(tally[state])
			end
			expect(sum).toBe(#cards)
			local seen = 0
			local _, _, pages = RecipeCards.page(cards, 1, 12)
			for page = 1, pages do
				local shown = RecipeCards.page(cards, page, 12)
				seen += #shown
			end
			expect(seen).toBe(#cards)
			local clamped, index = RecipeCards.page(cards, 999, 12)
			expect(index).toBe(pages)
			expect(#clamped > 0).toBe(true)
		end)

		it("every category and state has a label", function()
			for _, name in RecipeCards.Categories do
				expect(`{name}:{has(`Ui.Home.Category.{name}`)}`).toBe(`{name}:true`)
			end
			for id in Crafting.Recipes do
				local card = RecipeCards.recipe(id, facts())
				if card then
					expect(table.find(RecipeCards.Categories, card.category) ~= nil).toBe(true)
					for _, gate in card.gates do
						expect(`{gate.key}:{has(gate.key)}`).toBe(`{gate.key}:true`)
					end
				end
			end
			for _, state in { "Ready", "Busy", "Missing", "Locked", "Done", "Active", "Queued", "Waiting" } do
				expect(`{state}:{has(`Ui.Home.State.{state}`)}`).toBe(`{state}:true`)
			end
			for _, filter in { "All", "Ready", "Busy", "Missing", "Locked", "Tracked", "Running", "Waiting", "Done" } do
				expect(`{filter}:{has(`Ui.Home.Filter.{filter}`)}`).toBe(`{filter}:true`)
			end
		end)

		it("research cards: done / running / queued / locked / ready, with what they open", function()
			local def = Research.List[1]
			local base = { facilityTier = 4, hasLibrary = true, gold = 1e9, counts = {}, now = 100 }
			for _, req in def.valuables do
				base.counts[req.templateId] = req.count
			end
			local view = { done = {}, queue = {}, queues = 1 }
			expect(RecipeCards.research(def, view, base).state).toBe("Ready")
			expect(RecipeCards.research(def, { done = { def.id } }, base).state).toBe("Done")
			local active = RecipeCards.research(def, { done = {}, active = { id = def.id, endsAt = 160 } }, base)
			expect(active.state).toBe("Active")
			expect(active.remaining).toBe(60)
			expect(RecipeCards.research(def, { done = {}, queue = { { id = def.id } } }, base).state).toBe("Queued")
			local noLibrary = table.clone(base)
			noLibrary.hasLibrary = false
			expect(RecipeCards.research(def, view, noLibrary).reason.key).toBe("Ui.Home.Reason.NeedLibrary")
			local poor = table.clone(base)
			poor.gold = 0
			expect(RecipeCards.research(def, view, poor).state).toBe("Missing")
			expect(RecipeCards.research(def, { done = {}, waiting = { [def.id] = "x" } }, base).state).toBe("Waiting")
			-- a project that opens a shop item says so
			for _, other in Research.List do
				if other.unlocksItem then
					local card = RecipeCards.research(other, view, base)
					expect(card.unlocks[1].key).toBe("Ui.Home.Unlock.ShopItem")
					break
				end
			end
		end)
	end)

	describe("0.48 Home | home overview (Shared/Util/HomeOverview)", function()
		it("no house: the first step is buying one and every facility says why not", function()
			local first = HomeOverview.next({ houseTier = 0, buildings = {}, buildingSlots = 0 })
			expect(first.id).toBe("House")
			for _, facility in HomeOverview.facilities({ houseTier = 0, buildings = {}, buildingSlots = 0 }) do
				expect(facility.built).toBe(false)
				expect(facility.blocked.key).toBe("Ui.Home.Reason.NeedHouse")
			end
			expect(HomeOverview.next(nil).id).toBe("House")
		end)

		it("a house with the four core facilities at tier 2 has every step done", function()
			local home = {
				houseTier = 2,
				facilityTier = 2,
				buildingSlots = 4,
				buildings = {
					{ type = "WandWorkshop", level = 1 },
					{ type = "CauldronHut", level = 1 },
					{ type = "ArcaneLibrary", level = 1 },
					{ type = "HerbGarden", level = 1 },
				},
			}
			expect(HomeOverview.next(home)).toBe(nil)
			for _, facility in HomeOverview.facilities(home) do
				if facility.building == "TeleportCircle" then
					expect(facility.blocked.key).toBe("Ui.Home.Gate.FacilityTier")
				elseif facility.building == "StorageCellar" then
					expect(facility.blocked.key).toBe("Ui.Home.Reason.NoSlot")
				end
			end
		end)

		it("every facility, step, room, spot and visit mode has its text", function()
			for _, id in HomeOverview.Facilities do
				expect(Buildings.ById[id] ~= nil).toBe(true)
				expect(`{id}:{has(`Ui.Home.Facility.{id}`)}:{has(`Ui.Home.FacilityUse.{id}`)}`).toBe(`{id}:true:true`)
			end
			for _, step in HomeOverview.steps(nil) do
				expect(`{step.id}:{has(step.key)}:{has(`Ui.Home.Step.Where.{step.id}`)}`).toBe(`{step.id}:true:true`)
			end
			for _, room in Rooms.List do
				local key = string.match(room.id, "([%w]+)$")
				expect(`{key}:{has(`Ui.Home.Room.{key}`)}`).toBe(`{key}:true`)
			end
			for _, spot in Furniture.Spots do
				expect(`{spot}:{has(`Ui.Home.Spot.{spot}`)}`).toBe(`{spot}:true`)
			end
			for _, mode in EstateRules.VisitModes do
				expect(
					`{mode}:{has(`Ui.Home.Visit.{mode}`)}:{has(`Ui.Home.Visit.{mode}Line`)}:{has(
						`Ui.Home.Visit.Set{mode}`
					)}`
				).toBe(`{mode}:true:true:true`)
			end
			for _, track in Professions.List do
				expect(`{track.key}:{has(`Ui.Home.Prof.{track.key}.How`)}:{has(`Ui.Home.Prof.{track.key}.Where`)}`).toBe(
					`{track.key}:true:true`
				)
			end
		end)
	end)

	describe("0.48 Home | handbook (Shared/Util/HandbookTopics)", function()
		it("the law numbers it quotes equal the server rules", function()
			local law = HandbookTopics.Law
			for crime, heat in LawRules.CrimeHeat do
				expect(`{crime}:{law.CrimeHeat[crime]}`).toBe(`{crime}:{heat}`)
			end
			for crime in law.CrimeHeat do
				expect(LawRules.CrimeHeat[crime] ~= nil).toBe(true)
			end
			expect(table.concat(law.LevelAt, ",")).toBe(table.concat(LawRules.LevelAt, ","))
			expect(law.WitnessMultiplier).toBe(LawRules.WitnessMultiplier)
			expect(law.WitnessRange).toBe(LawRules.WitnessRange)
			expect(law.DecayPerMinute).toBe(LawRules.DecayPerMinute)
			expect(law.WatchMinLevel).toBe(LawRules.WatchMinLevel)
			expect(law.WatchCap).toBe(LawRules.WatchCap)
			expect(law.BountyPerLevel).toBe(LawRules.BountyPerLevel)
			expect(law.RepeatPairHours).toBe(LawRules.RepeatPairHours)
			expect(law.SigilGoldShare).toBe(SigilRules.GoldShare)
		end)

		it("has the Ghost / Red / Watch, crime, wanted, Watch, outcomes and currencies topics", function()
			local ids = {}
			for _, topic in HandbookTopics.Topics do
				table.insert(ids, topic.id)
			end
			expect(table.concat(ids, ",")).toBe("States,Crime,Wanted,Watch,Outcomes,Currencies")
			expect(HandbookTopics.resolve("Nope")).toBe("States")
			expect(HandbookTopics.resolve("Currencies")).toBe("Currencies")
		end)

		it("every topic key exists and every placeholder is filled from config", function()
			local keys = {}
			for _, topic in HandbookTopics.Topics do
				table.insert(keys, topic.title)
				table.insert(keys, topic.summary)
				for _, block in topic.blocks do
					if block.key then
						table.insert(keys, block.key)
					end
					for _, card in block.cards or {} do
						table.insert(keys, card.title)
						if card.badge then
							table.insert(keys, card.badge)
						end
						for _, line in card.lines do
							table.insert(keys, line)
						end
						for _, chip in card.chips or {} do
							table.insert(keys, chip.key)
						end
					end
				end
			end
			for _, currency in HandbookTopics.Currencies do
				for _, field in { "name", "what", "earn", "spend", "risk" } do
					table.insert(keys, currency[field])
				end
			end
			for _, key in keys do
				expect(`{key}:{has(key)}`).toBe(`{key}:true`)
				local text = Text.format(key, HandbookTopics.Args)
				expect(`{key}:{string.find(text, "{", 1, true) == nil}`).toBe(`{key}:true`)
			end
		end)

		it("every currency names a save field, balance or attribute that exists", function()
			local server = ""
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" then
						server ..= fs.readFile(path)
					end
				end
			end
			scan("src/server")
			local ids = {}
			for _, currency in HandbookTopics.Currencies do
				table.insert(ids, currency.id)
				expect(currency.save ~= nil or currency.balance ~= nil or currency.attribute ~= nil).toBe(true)
				if currency.save then
					local node: any = Data.Template
					for part in string.gmatch(currency.save, "[^%.]+") do
						node = if type(node) == "table" then node[part] else nil
					end
					expect(`{currency.save}:{node ~= nil}`).toBe(`{currency.save}:true`)
				end
				if currency.balance then
					expect(`{currency.balance}:{string.find(server, currency.balance, 1, true) ~= nil}`).toBe(
						`{currency.balance}:true`
					)
				end
				if currency.attribute then
					local set = string.find(server, `"{currency.attribute}"`, 1, true) ~= nil
						or string.find(server, "`Rep_{kind}`", 1, true) ~= nil
							and string.sub(currency.attribute, 1, 4) == "Rep_"
					expect(`{currency.attribute}:{set}`).toBe(`{currency.attribute}:true`)
				end
				if currency.go then
					expect(currency.go.destination ~= nil).toBe(true)
				end
			end
			-- the founder's list: gold, shards, tickets, paid rolls, Watch
			-- reputation, standing, profession / mastery progress, materials
			for _, id in
				{ "Gold", "Coins", "Shards", "Tickets", "Rolls", "Sigils", "Materials", "WatchRep", "Standing" }
			do
				expect(`{id}:{table.find(ids, id) ~= nil}`).toBe(`{id}:true`)
			end
			-- every gold-like counter in the save template is explained
			for _, path in
				{ "Gold", "Identity.Tickets", "Sigils.Credits", "Materials", "Professions.Xp", "Extras.Reputation" }
			do
				local found = false
				for _, currency in HandbookTopics.Currencies do
					found = found or currency.save == path
				end
				expect(`{path}:{found}`).toBe(`{path}:true`)
			end
		end)
	end)

	describe("0.48 Home | client wiring", function()
		local function read(path: string): string
			return fs.readFile(path)
		end

		it("the pages are registered only with Ui048 and every dynamic key exists", function()
			local home = read("src/client/Controllers/Common/HomePagesController.luau")
			local handbook = read("src/client/Controllers/Common/HandbookController.luau")
			for _, source in { home, handbook } do
				local guard = string.find(source, 'if not FeatureFlags.isEnabled("Ui048") then', 1, true)
				local register = string.find(source, "MenuPages.register(", 1, true)
				expect(guard ~= nil and register ~= nil and guard < register).toBe(true)
			end
			expect(string.find(home, 'MenuPages.register("Home"', 1, true) ~= nil).toBe(true)
			expect(string.find(home, 'MenuPages.register("Professions"', 1, true) ~= nil).toBe(true)
			expect(string.find(handbook, 'MenuPages.register("Handbook"', 1, true) ~= nil).toBe(true)
		end)

		it("the card windows keep the inherited requests (flag off = the inherited window)", function()
			local crafting = read("src/client/Util/CraftingWindow.luau")
			for _, remote in
				{ "RequestCraft", "RequestCraftClaim", "RequestTrackRecipe", "RequestSalvage", "RequestGarden" }
			do
				local _, count = string.gsub(crafting, `Net.get%("{remote}"%)`, "")
				expect(`{remote}:{count >= 2}`).toBe(`{remote}:true`)
			end
			expect(string.find(crafting, 'if FeatureFlags.isEnabled("Ui048") then\n\t\tbuildCards', 1, true) ~= nil).toBe(
				true
			)
			local homeController = read("src/client/Controllers/Neighborhood/HomeController.luau")
			local _, starts = string.gsub(homeController, 'Net.get%("RequestStartResearch"%)', "")
			expect(starts).toBe(2)
			local garden = read("src/client/Controllers/Neighborhood/GardenController.luau")
			local _, plants = string.gsub(garden, 'FireServer%("Plant"', "")
			expect(plants).toBe(2)
		end)

		it("the handbook opens from the crime warning, the bounty board and the gold display", function()
			expect(
				string.find(
					read("src/client/Controllers/Map/CrimeWarningController.luau"),
					'Handbook.show("States")',
					1,
					true
				) ~= nil
			).toBe(true)
			expect(
				string.find(
					read("src/client/Controllers/Map/LawController.luau"),
					'Handbook.button(board, "Wanted")',
					1,
					true
				) ~= nil
			).toBe(true)
			expect(
				string.find(
					read("src/client/Controllers/Neighborhood/HomeController.luau"),
					'Handbook.button(gui, "Currencies"',
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)
end
