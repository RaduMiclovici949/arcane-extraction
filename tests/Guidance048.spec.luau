--!strict
-- 0.48 guidance pass (founder: "percentage milestones alone are
-- insufficient"). Every ambition kind and every Grimoire chapter resolves to
-- actionable guidance: how it works, numbers, the next step, where to go,
-- what it gives, a book page; collection milestones carry counts, never a
-- bare percentage; spoiler rules hold (no unsolved secret named, no boss or
-- closed-region creature suggested). QuestText covers every quest in config
-- with readable text and no raw ids. Grimoire hints are specific per category.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Activities = Runtime.require("ReplicatedStorage/Shared/Config/Activities")
	local GuideGoals = Runtime.require("ReplicatedStorage/Shared/Util/GuideGoals")
	local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
	local GrimoireDetails = Runtime.require("ReplicatedStorage/Shared/Util/GrimoireDetails")
	local GrimoireRules = Runtime.require("ReplicatedStorage/Shared/Util/GrimoireRules")
	local QuestText = Runtime.require("ReplicatedStorage/Shared/Util/QuestText")
	local QuestRules047 = Runtime.require("ReplicatedStorage/Shared/Util/QuestRules047")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
	local Text = Runtime.require("ReplicatedStorage/Shared/Util/Text")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Grimoire = Runtime.require("ReplicatedStorage/Shared/Config/Grimoire")
	local Quests = Runtime.require("ReplicatedStorage/Shared/Config/Quests")
	local Quests047 = Runtime.require("ReplicatedStorage/Shared/Config/Quests047")
	local Secrets = Runtime.require("ReplicatedStorage/Shared/Config/Secrets")
	local Bestiary047 = Runtime.require("ReplicatedStorage/Shared/Config/Bestiary047")
	local Rooms = Runtime.require("ReplicatedStorage/Shared/Config/PropertyRooms047")
	local MenuGroups = Runtime.require("ReplicatedStorage/Shared/Config/MenuGroups048")
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local QuestJournal = Runtime.require("ServerScriptService/Server/Util/QuestJournal")

	local function view(extra: { [string]: any }?): any
		local v: any = {
			learned = {},
			level = 1,
			starterDue = false,
			owned = {},
			grimoire = {},
			houseTier = 0,
			buildings = {},
			study = { learned = {}, level = 1, proven = 0, now = 0 },
			recipe = { researchDone = {}, proven = 0, catalogued = {}, questsDone = {}, learned = {}, level = 1 },
			stats = {},
			mastery = {},
		}
		for key, value in extra or {} do
			v[key] = value
		end
		return v
	end

	-- Player text with no internal id in it.
	local function raw(text: string): string?
		for _, pattern in { "GDE%.", "%u%.D%d", "%w_%w", "Enemy:", "Place:", "Quest:", "{%w+}" } do
			if string.find(text, pattern) then
				return pattern
			end
		end
		return nil
	end

	-- A goal step / line as the player reads it: a real key, filled, no ids.
	local problems: { string } = {}
	local function say(where: string, step: any): string
		if step == nil then
			table.insert(problems, `{where}: missing`)
			return ""
		end
		if Strings.en[step.text] == nil then
			table.insert(problems, `{where}: unknown key {step.text}`)
		end
		local text = if step.args then Text.format(step.text, step.args) else Text.get(step.text)
		local bad = raw(text)
		if text == "" or bad then
			table.insert(problems, `{where}: "{text}" ({bad})`)
		end
		return text
	end

	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local function profile(on: boolean)
		for name, value in Features.Profiles.Gameplay do
			FeatureFlags._set(name, if on then value else nil)
		end
	end

	local VALID_NAV: { [string]: boolean } = {}
	for _, group in MenuGroups.Groups do
		for _, tab in group.tabs do
			VALID_NAV[`{group.id}/{tab}`] = true
		end
	end

	-- Every active goal: how, numbers, a next step with a place or activity,
	-- reward / page where the kind has one.
	local function actionable(goal: any, label: string)
		if goal.state == "expired" then
			return
		end
		say(`{label} how`, goal.how)
		if goal.nav and not VALID_NAV[`{goal.nav.destination}/{goal.nav.section}`] then
			table.insert(problems, `{label}: nav {goal.nav.destination}/{goal.nav.section}`)
		end
		for index, s in goal.steps do
			say(`{label} step {index}`, s)
		end
		if goal.kind ~= "Activity" then
			if not goal.progress or goal.progress.need <= 0 then
				table.insert(problems, `{label}: no numeric progress`)
			end
			say(`{label} reward`, goal.reward)
			-- a page where one shows it (an item still being sought has no menu
			-- page: its next step carries a station or an expedition instead)
			if not goal.nav and (goal.kind ~= "Item" or goal.state == "done") then
				table.insert(problems, `{label}: no page`)
			end
		end
		if goal.state == "active" then
			local open = nil
			for _, s in goal.steps do
				if not s.done then
					open = s
					break
				end
			end
			if goal.kind ~= "Collection" and not (open and open.at) and not goal.next then
				table.insert(problems, `{label}: next step has no place and no activity`)
			end
			if goal.next and not Activities.ByKey[goal.next] then
				table.insert(problems, `{label}: unknown activity {goal.next}`)
			end
		end
	end

	describe("0.48 guidance | every ambition is actionable", function()
		it("spells, items, rooms and activities say how, where, numbers, reward and page", function()
			table.clear(problems)
			FeatureFlags._set("Housing047", true)
			local counted = 0
			for _, kind in { "Spell", "Item", "Room" } do
				for _, preview in GuideGoals.catalog(kind, view(), 1000) do
					counted += 1
					actionable(GuideGoals.resolve(preview.key, view(), {}), preview.key)
				end
			end
			for _, room in Rooms.List do
				local done = GuideGoals.resolve(
					`Room:{room.id}`,
					view({ houseTier = 4, buildings = { { Type = room.building, Level = 1 } } }),
					{}
				)
				actionable(done, `done {room.id}`)
			end
			FeatureFlags._set("Housing047", nil)
			for _, row in GuideRules.candidates(Activities.List) do
				local goal = GuideGoals.resolve(`Activity:{row.key}`, view(), Activities.List)
				actionable(goal, row.key)
				local nav = (Activities.MenuNav :: any)[GuideRules.stop(row, "Tavern").id]
				if GuideRules.stop(row, "Tavern").kind == "Menu" and nav then
					expect(goal.nav).toBe(nav)
				end
			end
			expect(counted).toBeAtLeast(20)
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("an owned item and a learned spell point to the page that shows them", function()
			local item =
				GuideGoals.resolve("Item:Armor_BattlemageCoat", view({ owned = { Armor_BattlemageCoat = true } }), {})
			expect(`{item.state} {item.nav.destination}/{item.nav.section}`).toBe("done Items/Storage")
			local spell = GuideGoals.resolve("Spell:Spark", view({ learned = { Spark = true } }), {})
			expect(`{spell.state} {spell.nav.destination}/{spell.nav.section}`).toBe("done Spells/Spellbook")
			local shop = GuideGoals.resolve("Item:Armor_BattlemageCoat", view(), {})
			expect(shop.steps[1].at[1].id).toBe("Shop")
			expect(Text.format(shop.how.text, shop.how.args or {})).toBe("Sold at the Tavern shop for gold.")
		end)
	end)

	describe("0.48 guidance | collections explain their progression", function()
		it(
			"every chapter (Release and Gameplay): how, counts, numeric milestones with rewards, next entries",
			function()
				table.clear(problems)
				local checked = 0
				for _, gameplay in { false, true } do
					profile(gameplay)
					for _, chapter in Grimoire.Chapters do
						local goal = GuideGoals.resolve(`Collection:{chapter.id}`, view(), {})
						if #GrimoireRules.liveEntries(chapter) == 0 then
							expect(goal.reason).toBe("Unavailable") -- nothing live to collect (ED-0.48-01)
							continue
						end
						checked += 1
						expect(goal.state).toBe("active")
						actionable(goal, chapter.id)
						say(`{chapter.id} counts`, goal.counts)
						expect(#goal.steps).toBe(#Grimoire.Milestones)
						for _, s in goal.steps do
							-- no percentage-only step: every milestone names the entries it needs
							expect(s.text).toBe("Guide.Step.MilestoneCount")
							expect(type(s.args.need)).toBe("number")
							expect(type(s.args.total)).toBe("number")
							expect(#s.args.reward > 0).toBe(true)
						end
						expect(#goal.targets).toBeAtLeast(1)
						for index, target in goal.targets do
							say(`{chapter.id} target {index}`, target)
						end
						local how = GrimoireDetails.chapterHow(chapter.id)
						expect(how ~= `Guide.How.Chapter.{chapter.id}` and raw(how) == nil).toBe(true)
					end
				end
				profile(false)
				expect(checked).toBeAtLeast(#Grimoire.Chapters + 3)
				expect(Strings.en["Guide.Step.Milestone"]).toBeNil()
				expect(table.concat(problems, "\n")).toBe("")
			end
		)

		it("milestone counts match the floored percentage rule", function()
			local chapter = Grimoire.ById.Bestiary
			local live = GrimoireRules.liveEntries(chapter)
			local goal = GuideGoals.resolve("Collection:Bestiary", view(), {})
			local need = goal.steps[1].args.need
			expect(goal.steps[1].args.total).toBe(#live)
			local entries: { [string]: boolean } = {}
			for index = 1, need - 1 do
				entries[live[index]] = true
			end
			expect(GrimoireRules.progress(entries, chapter).pct < 25).toBe(true)
			entries[live[need]] = true
			expect(GrimoireRules.progress(entries, chapter).pct >= 25).toBe(true)
			local reached = GuideGoals.resolve("Collection:Bestiary", view({ grimoire = entries }), {})
			expect(reached.steps[1].done).toBe(true)
			expect(`{reached.progress.have} / {reached.progress.need}`).toBe(`{need} / {goal.steps[2].args.need}`)
		end)

		it(
			"Bestiary: creatures the player has met come first; new ones only where they can go, never bosses",
			function()
				local goal = GuideGoals.resolve("Collection:Bestiary", view(), {})
				expect(goal.next).toBe("Expedition.Hollowmere")
				local texts = {}
				for _, target in goal.targets do
					table.insert(texts, Text.format(target.text, target.args))
				end
				local joined = table.concat(texts, "\n")
				for _, entry in Bestiary047.List do
					if entry.kind == "boss" then
						expect(string.find(joined, entry.name, 1, true)).toBeNil()
					end
					if string.sub(entry.district, 1, 1) ~= "H" then
						expect(string.find(joined, `({entry.habitat},`, 1, true)).toBeNil()
					end
				end
				-- a creature already seen: "help defeat one" comes first
				local seen = GrimoireRules.liveEntries(Grimoire.ById.Bestiary)[5]
				local met = GuideGoals.resolve("Collection:Bestiary", view({ grimoire = { [seen] = false } }), {})
				expect(met.targets[1].text).toBe("Guide.Target.Enemy.Seen")
				expect(met.targets[1].args.name).toBe(GrimoireDetails.title(seen, "Discovered"))
				-- Gameplay: the 0.47 journal creatures of open regions are suggested too
				profile(true)
				local wider = GuideGoals.resolve("Collection:Bestiary", view({ level = 10 }), {})
				profile(false)
				expect(#wider.targets).toBe(3)
			end
		)

		it("Atlas never names an unsolved secret; Feats and Spell Mastery show numbers", function()
			profile(true)
			local atlas = GuideGoals.resolve("Collection:Atlas", view(), {})
			local joined = ""
			for _, target in atlas.targets do
				joined ..= Text.format(target.text, target.args) .. "\n"
			end
			for _, secret in Secrets.List do
				expect(string.find(joined, secret.displayName, 1, true)).toBeNil()
			end
			local feats = GuideGoals.resolve("Collection:Feats", view(), {})
			expect(feats.targets[1].text).toBe("Guide.Target.FeatNew")
			local first = Grimoire.ById.SpellMastery.entries[1]
			local spellId = string.sub(first, 7)
			local mastery = GuideGoals.resolve(
				"Collection:SpellMastery",
				view({ grimoire = { [first] = false }, mastery = { [spellId] = 40 } }),
				{}
			)
			profile(false)
			expect(mastery.targets[1].text).toBe("Guide.Target.Spell.Train")
			expect(mastery.targets[1].args.have).toBe(40)
		end)
	end)

	describe("0.48 guidance | Grimoire entry hints are specific", function()
		it("no generic hint text is left; every hint is filled and readable", function()
			local bad = {}
			for _, chapter in Grimoire.Chapters do
				for index, key in chapter.entries do
					if index <= 40 then
						local page = GrimoireDetails.page(key, {}, nil)
						for _, hint in page.hints do
							if string.find(hint, "make a start", 1, true) or string.find(hint, "{%w+}") then
								table.insert(bad, `{key}: {hint}`)
							end
						end
						if #page.hints == 0 then
							table.insert(bad, `{key}: no hint`)
						end
					end
				end
			end
			expect(table.concat(bad, "\n")).toBe("")
			local quest = GrimoireDetails.page("Quest:ToadTrouble", {}, nil)
			expect(quest.hints[1]).toBe("Discover it: accept it from Old Marta in the Tavern.")
			local region = GrimoireDetails.page("Place:H", {}, nil)
			expect(string.find(region.hints[1], "Hollowmere", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 guidance | QuestText", function()
		local function readable(info: any, label: string, out: { string })
			if not info then
				table.insert(out, `{label}: nil`)
				return
			end
			for _, field in { "title", "objective", "where" } do
				local value = info[field]
				if type(value) ~= "string" or value == "" or raw(value) then
					table.insert(out, `{label}.{field}: {tostring(value)}`)
				end
			end
			for _, field in { "progress", "reward", "context" } do
				local value = info[field]
				if value ~= nil and (type(value) ~= "string" or raw(value)) then
					table.insert(out, `{label}.{field}: {tostring(value)}`)
				end
			end
		end

		it("every board quest: objective, progress, giver and place, reward", function()
			local out = {}
			for _, def in Quests.List do
				readable(QuestText.board(def.id, nil), def.id, out)
				local active = QuestText.of({ id = def.id, progress = 1, count = def.task.count or 1 })
				readable(active, `{def.id} active`, out)
				if active and not active.progress then
					table.insert(out, `{def.id}: active without progress`)
				end
				if active and not active.reward then
					table.insert(out, `{def.id}: no reward`)
				end
			end
			expect(table.concat(out, "\n")).toBe("")
			local toads = QuestText.of({ id = "ToadTrouble", progress = 2, count = 5 })
			expect(toads.progress).toBe("Swamp Toad: 2 / 5 defeated")
			expect(toads.where).toBe("Old Marta, in the Tavern · the task is in Hollowmere")
			expect(QuestText.of("MayorsLedger").reward).toBe("150 gold, 75 XP")
		end)

		it("every district quest (0.47), open and under way, even when the server sends a district id", function()
			local out = {}
			for _, def in Quests047.List do
				local open = QuestRules047.row(def, nil, 1, nil)
				readable(QuestText.authored(open), def.id, out)
				local instance = QuestRules047.new(1, def, "i1", 0)
				local row = QuestRules047.row(def, instance, 1, nil)
				local info = QuestText.of(row)
				readable(info, `{def.id} active`, out)
				if info and (not info.progress or not info.reward) then
					table.insert(out, `{def.id}: missing progress or reward`)
				end
			end
			expect(table.concat(out, "\n")).toBe("")
		end)

		it("every catalogue quest row reads without ids", function()
			local out = {}
			local count = 0
			for id, def in Catalog.Quests do
				count += 1
				local giver, where = QuestJournal.giverOf(def)
				local requirements = def.objective.requirements
				local row = {
					id = id,
					title = def.title,
					category = def.category,
					giver = giver,
					where = where,
					detail = def.playerText,
					nextLabel = requirements[1] and requirements[1].label,
					prerequisites = {},
					active = true,
					progress = 0,
					required = #requirements,
				}
				readable(QuestText.of(row), id, out)
				row.active = false
				readable(QuestText.of(row), `{id} open`, out)
			end
			expect(count).toBeAtLeast(100)
			expect(table.concat(out, "\n")).toBe("")
		end)

		it("list orders a snapshot: active first, then what you can start", function()
			local list = QuestText.list({
				active = { { id = "RatPatrol", progress = 3, count = 8 } },
				available = { "LostLetters" },
				authored = {},
			})
			expect(`{list[1].title} | {list[1].progress}`).toBe("Rat Patrol | Giant Rat: 3 / 8 defeated")
			expect(`{list[2].title} | {tostring(list[2].active)}`).toBe("Lost Letters | false")
		end)
	end)
end
