--!strict
-- 0.49 quest comprehension (FA-0.49-02 F8 / F9 / F10 / F11 / F17).
--   * every objective line is the CURRENT step, written from the mechanic the
--     player physically meets, verb first, no ids, no unfilled placeholder;
--     the authored narrative stays available as `story` (nothing deleted);
--   * the journal lists the open district quests of the region even away
--     from their giver (`here` = can be accepted now, `startAnchor` = where);
--   * catalogue steps lead with a verb that matches their evidence source;
--   * the Last Harvest journey: starting counts as the first action, the
--     next action and its site are known at every status, a pause is
--     resumable and keeps the secured credit, a lost route shows no panel.

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local QuestText = Runtime.require(Shared .. "Util/QuestText")
	local Rules = Runtime.require(Shared .. "Util/QuestRules047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Quests = Runtime.require(Shared .. "Config/Quests")
	local Deep = Runtime.require(Shared .. "Config/DeepExpeditions")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local Runtime047 = Runtime.require("ServerScriptService/Server/Util/Quests047Runtime")
	local DeepRoute = Runtime.require("ServerScriptService/Server/Util/DeepRoute")

	-- what a player must never read in an objective line
	local function raw(text: string): string?
		for _, pattern in { "GDE%.", "%u%.D%d", "%w_%w", "{%w+}", "@%d" } do
			if string.find(text, pattern) then
				return pattern
			end
		end
		return nil
	end
	-- the first word of every mechanic line (the thing the player does)
	local MECHANIC_VERBS: { [string]: true } = {
		Examine = true,
		Cast = true,
		Touch = true,
		Help = true,
		Get = true,
		Record = true,
		Extract = true,
		Choose = true,
	}

	describe("0.49 quests | district quest objectives are the mechanic, verb first", function()
		it("every step of every district quest (and every offered branch) reads as one action", function()
			local bad: { string } = {}
			local count = 0
			for _, def in Quests047.List do
				for _, step in def.steps do
					count += 1
					local line = QuestText.step047(def, step, nil)
					local first = string.match(line, "^(%a+)")
					if line == "" or raw(line) or not first or not MECHANIC_VERBS[first] then
						table.insert(bad, `{step.id}: {line}`)
					end
					-- the narrative label is not what the objective says (it stays as story)
					if string.lower(line) == string.lower(step.label) then
						table.insert(bad, `{step.id}: still the narrative label`)
					end
				end
			end
			expect(count).toBeAtLeast(180)
			expect(table.concat(bad, "\n")).toBe("")
		end)

		it("an active row shows ONLY the current step, its place, a step bar, the story and the pointer", function()
			local def = Quests047.ById["GDE.Quest.H.D01.1"]
			local instance = Rules.new(7, def, "i1", 0)
			local row = Rules.row(def, instance, 7, nil)
			row.where = "Market Street"
			local info = QuestText.of(row)
			expect(info.objective).toBe("Examine the 3 marked stones, then press Weigh on the one that answers")
			expect(QuestText.line(info)).toBe(
				"Examine the 3 marked stones, then press Weigh on the one that answers · Market Street"
			)
			expect(info.story).toBe("Weigh two loaves and identify the one casting an oversized shadow")
			expect(info.target.kind).toBe("anchor")
			expect(info.target.id).toBe(`{def.steps[1].id}@7`)
			-- every step done: the line says where to hand it in
			instance.matched[def.steps[1].id] = "done"
			local ready = QuestText.of(Rules.row(def, instance, 7, def.giver))
			expect(ready.objective).toBe(`Return to {def.giverName}`)
			expect(ready.target.id).toBe(def.giver)
		end)

		it("fixture steps name the spell and the marked objects, and say what the step needs", function()
			local found = 0
			for _, def in Quests047.List do
				for _, step in def.steps do
					if step.kind == "fixture" and step.fixture ~= "Levitate" then
						found += 1
						local info = QuestText.authored(Rules.row(def, Rules.new(1, def, "i", 0), 1, nil))
						if info.needs == nil and def.steps[1] == step then
							error(`{def.id}: fixture step without the spell it needs`)
						end
						local line = QuestText.step047(def, step, nil)
						expect(string.find(line, "^Cast ") ~= nil).toBe(true)
					end
				end
			end
			expect(found).toBeAtLeast(10)
		end)

		it("a recover step offers the legal way first and names the crime only when it is offered", function()
			local def = Quests047.ById["GDE.Quest.H.D01.3"]
			local step = def.steps[1]
			expect(string.find(QuestText.step047(def, step, { "permit", "covert" }), "sealed archive", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(QuestText.step047(def, step, { "permit" }), "sealed archive", 1, true)).toBeNil()
		end)
	end)

	describe("0.49 quests | catalogue steps lead with a verb", function()
		it("every requirement of every catalogue quest", function()
			local bad: { string } = {}
			local count = 0
			for id, def in Catalog.Quests do
				for _, requirement in def.objective.requirements do
					count += 1
					local line = QuestText.catalogStep(requirement.label, requirement.source)
					if
						raw(line)
						or not string.find(line, "^%u")
						or not string.find(string.lower(line), string.lower(requirement.label), 1, true)
					then
						table.insert(bad, `{id}: {line}`)
					end
				end
			end
			expect(count).toBeAtLeast(200)
			expect(table.concat(bad, "\n")).toBe("")
			expect(QuestText.catalogStep("the miller's loose rain shutter", "fixture.restore")).toBe(
				"Repair the miller's loose rain shutter"
			)
			expect(QuestText.catalogStep("reed tips that stayed above the floodline", "gather.commit")).toBe(
				"Gather the reed tips that stayed above the floodline"
			)
			expect(QuestText.catalogStep("cast the equipped training spell at a dummy", "onboarding.dummy_hit")).toBe(
				"Cast the equipped training spell at a dummy"
			)
		end)
	end)

	describe("0.49 quests | the journal is never empty without a reason (F11)", function()
		local function runtime()
			return Runtime047.new({}, {
				holds = function()
					return true
				end,
				grant = function() end,
			})
		end
		local player: any = { UserId = 3 }
		local function far()
			return false
		end
		local function giverOf(def: any): string?
			return def.giver
		end

		it("open district quests of the region are listed away from their giver, with where to start", function()
			local save: any = { Quests = { Done = {}, Authored = {} } }
			local rows = runtime().list(player, save, {}, far, giverOf, "H")
			local open = 0
			for _, row in rows do
				expect(row.active).toBe(false)
				expect(row.here).toBe(false)
				expect(row.startAnchor ~= nil).toBe(true)
				expect(Quests047.ById[row.id].region).toBe("H")
				local info = QuestText.of(row)
				expect(info.here).toBe(false)
				expect(info.target.id).toBe(row.startAnchor)
				open += 1
			end
			expect(open).toBeAtLeast(9) -- at least the first quest of every Hollowmere district
			-- without a region (0.47 behaviour) only the quests whose giver is near
			expect(#runtime().list(player, save, {}, far, giverOf, nil)).toBe(0)
		end)

		it("an active row carries the offered branches and the current step id", function()
			local save: any = { Quests = { Done = {}, Authored = {} } }
			local r = runtime()
			local def = Quests047.ById["GDE.Quest.H.D01.3"]
			save.Quests.Done["GDE.Quest.H.D01.1"] = 1
			save.Quests.Done["GDE.Quest.H.D01.2"] = 1
			expect(r.issue(player, save, def.id, "inst", {})).toBe(true)
			for _, row in r.list(player, save, {}, far, giverOf, "H") do
				if row.id == def.id then
					expect(row.stepId).toBe(def.steps[1].id)
					expect(table.find(row.options, "permit") ~= nil).toBe(true)
				end
			end
			for _, row in r.list(player, save, { police = true }, far, giverOf, "H") do
				if row.id == def.id then
					expect(table.find(row.options, "covert")).toBeNil()
				end
			end
		end)

		it("the Quests page is the book's page, draws an empty state with a way forward, and points", function()
			local source = fs.readFile("src/client/Controllers/Common/QuestController.luau")
			expect(string.find(source, 'MenuPages.register("Quests"', 1, true) ~= nil).toBe(true)
			expect(string.find(source, '"Guide049.EmptyTavern"', 1, true) ~= nil).toBe(true)
			expect(string.find(source, '"Guide049.ShowWay"', 1, true) ~= nil).toBe(true)
			expect(string.find(source, "QuestPointer.point", 1, true) ~= nil).toBe(true)
			expect(Strings.en["Guide049.EmptyMap"] ~= nil).toBe(true)
		end)

		it("board quests keep their 0.48 text and now carry a place and a pointer target", function()
			for _, def in Quests.List do
				local info = QuestText.board(def.id, nil)
				expect(info.place ~= nil).toBe(true)
				expect(info.target ~= nil).toBe(true)
			end
			local toads = QuestText.of({ id = "ToadTrouble", progress = 2, count = 5 })
			expect(toads.target.kind).toBe("enemy")
			expect(toads.have).toBe(2)
			expect(toads.need).toBe(5)
		end)
	end)

	describe("0.49 quests | The Last Harvest deep expedition (F9 / F10)", function()
		local route = Deep.ById["GDE.DeepRoute.H.3"]

		it("is the route the founder played: repair at the chapel, then two searches", function()
			expect(route.name).toBe("The Last Harvest")
			expect(route.stages[1].interaction).toBe("repair")
			expect(route.stages[2].interaction).toBe("search")
			expect(route.stages[3].interaction).toBe("search")
		end)

		it("the next action and its site are known at every status", function()
			local state = DeepRoute.new(route.id, 0)
			-- starting counts as the first repair (the service passes the first action)
			expect(DeepRoute.act(state, route, "repair", Deep.RepairHolds)).toBe(false)
			local kind, anchor = DeepRoute.nextAction(state, route)
			expect(kind).toBe("repair")
			expect(anchor).toBe(route.stages[1].anchor)
			DeepRoute.act(state, route, "repair", Deep.RepairHolds)
			expect(DeepRoute.act(state, route, "repair", Deep.RepairHolds)).toBe(true)
			kind, anchor = DeepRoute.nextAction(state, route)
			expect(kind).toBe("next")
			expect(anchor).toBe(route.stages[2].anchor)
			DeepRoute.advance(state, route)
			kind, anchor = DeepRoute.nextAction(state, route)
			expect(kind).toBe("search")
			expect(anchor).toBe(route.stages[2].anchor)
		end)

		it("a pause hides nothing it secured and resumes where it stood", function()
			local state = DeepRoute.new(route.id, 0)
			for _ = 1, Deep.RepairHolds do
				DeepRoute.act(state, route, "repair", Deep.RepairHolds)
			end
			expect(state.status).toBe("Choice")
			expect(DeepRoute.abandon(state)).toBe(true)
			expect(state.status).toBe("Stopped")
			expect((DeepRoute.nextAction(state, route))).toBeNil()
			expect(DeepRoute.resume(state)).toBe(true)
			expect(state.status).toBe("Choice")
			expect(state.cleared).toBe(1)
			expect(DeepRoute.resume(state)).toBe(false)
			-- paused mid-stage: back to that stage, partial progress dropped
			DeepRoute.advance(state, route)
			DeepRoute.abandon(state)
			DeepRoute.resume(state)
			expect(state.status).toBe("Active")
			expect(state.stage).toBe(2)
			-- a paused route still pays its secured stages on extraction
			DeepRoute.abandon(state)
			expect(#DeepRoute.settle(state, "Extracted")).toBe(1)
		end)

		it("the panel collapses on pause, a lost route sends no panel, prompts say what they do", function()
			local controller = fs.readFile("src/client/Controllers/Map/DeepExpeditionController.luau")
			expect(string.find(controller, 'active.status == "Stopped"', 1, true) ~= nil).toBe(true)
			local service = fs.readFile("src/server/Services/Map/DeepExpeditionService.luau")
			expect(string.find(service, 'state.status ~= "Lost"', 1, true) ~= nil).toBe(true)
			expect(string.find(service, '"Resume"', 1, true) ~= nil).toBe(true)
			for _, key in
				{
					"DeepRoute049.Prompt.Repair",
					"DeepRoute049.Prompt.Search",
					"DeepRoute049.Act.Repair",
					"DeepRoute049.Paused",
					"DeepRoute049.Resume",
				}
			do
				expect(Strings.en[key] ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.49 quests | 0.49 text files", function()
		it("Strings049 Quests / Guide keys are namespaced, words, plain placeholders, no ids", function()
			for _, name in { "Quests", "Guide" } do
				local source = fs.readFile(`src/shared/Config/Strings049/{name}.luau`)
				local count = 0
				for key, value in string.gmatch(source, '%["([^"]+)"%]%s*=%s*"([^"]*)"') do
					count += 1
					expect(string.find(key, "^[%a][%w]*%.[%w%.]+$") ~= nil).toBe(true)
					expect(Strings.en[key]).toBe((string.gsub(value, "\\n", "\n")))
					expect(raw((string.gsub(value, "{%w+}", "")))).toBeNil()
				end
				expect(count).toBeAtLeast(20)
			end
		end)
	end)
end
