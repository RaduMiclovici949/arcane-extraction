--!strict
-- 0.46 Grimoire: entry states (M9.7), chapters as data (CC.8), milestone
-- rewards against a versioned denominator (M9.8), entry pages and hints
-- (FD42.44, WS.49), item inspection line (FD42.28.c), and the readers that
-- now see false = Discovered (Debrief, achievements).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Rules = Runtime.require(Shared .. "Util/GrimoireRules")
	local Details = Runtime.require(Shared .. "Util/GrimoireDetails")
	local Debrief = Runtime.require("ServerScriptService/Server/Util/Debrief")
	local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")
	local Services = require("./lib/Services")

	local CC8 =
		{ "Arcana", "Artifacts", "Bestiary", "Armory", "Atlas", "Chronicles", "Feats", "SpellMastery", "EventRecords" }

	-- A chapter copy with `extra` more entries and a new version (an expansion).
	local function expanded(chapter: any, extra: number): any
		local entries = table.clone(chapter.entries)
		for i = 1, extra do
			table.insert(entries, `Test:new{i}`)
		end
		local copy = table.clone(chapter)
		copy.entries = entries
		copy.version = chapter.version + 1
		return copy
	end

	-- Catalogues the first `n` entries of a chapter.
	local function catalogued(chapter: any, n: number): { [string]: boolean }
		local entries: { [string]: boolean } = {}
		for i = 1, n do
			entries[chapter.entries[i]] = true
		end
		return entries
	end

	describe("0.46 CC.8 | Grimoire chapters are data", function()
		it("has exactly the nine CC.8 chapters in order, and no Angler's Journal", function()
			expect(#Grimoire.Chapters).toBe(#CC8)
			for i, id in CC8 do
				expect(Grimoire.Chapters[i].id).toBe(id)
				expect(#Grimoire.Chapters[i].entries).toBeAtLeast(1)
			end
			for _, chapter in Grimoire.Chapters do
				expect(string.find(string.lower(chapter.displayName), "angler", 1, true)).toBeNil()
			end
		end)
		it("no fish or quest prop is an entry; every other item kind is", function()
			for id, item in Items do
				local chapter = Grimoire.ChapterOf[id]
				-- 0.47 C01: a catalogue item with no live source yet is not an entry
				if item.theme == "Fish" or item.theme == "Quest" or item.sourcePending then
					expect(chapter).toBeNil()
				else
					expect(chapter).toBe(Grimoire.ItemKinds[item.kind])
				end
			end
		end)
		it("every enemy type is a Bestiary entry with a habitat", function()
			for typeName in Guards do
				expect(Grimoire.ChapterOf[`Enemy:{typeName}`]).toBe("Bestiary")
				expect(Grimoire.Habitats[typeName] ~= nil).toBe(true)
			end
		end)
		it("versioned denominator: size matches the entries (bump version + size when content changes)", function()
			for _, chapter in Grimoire.Chapters do
				if chapter.size ~= #chapter.entries then
					error(
						`{chapter.id}: size {chapter.size} but {#chapter.entries} entries; bump its version and size in Config/Grimoire`
					)
				end
				expect(chapter.version).toBeAtLeast(1)
			end
		end)
		it("rewards are real earnable cosmetics and ConfigCheck passes", function()
			for _, chapter in Grimoire.Chapters do
				expect(Cosmetics[chapter.cosmetic] ~= nil and Cosmetics[chapter.cosmetic].slot ~= "Title").toBe(true)
				expect(Cosmetics[chapter.title] ~= nil and Cosmetics[chapter.title].slot).toBe("Title")
				expect(Cosmetics[chapter.cosmetic].paid).toBeNil()
			end
			expect(table.concat(ConfigCheck.run(ConfigCheck.sources()), "; ")).toBe("")
		end)
		it("ConfigCheck catches a missing reward cosmetic and a missing chapter", function()
			local src = ConfigCheck.sources()
			local chapters = {}
			for i, chapter in Grimoire.Chapters do
				local copy = table.clone(chapter)
				if i == 1 then
					copy.cosmetic = "NoSuchCosmetic"
				end
				if i < #Grimoire.Chapters then
					table.insert(chapters, copy)
				end
			end
			src.Grimoire = { Chapters = chapters, Milestones = Grimoire.Milestones }
			local problems = table.concat(ConfigCheck.run(src), "; ")
			expect(string.find(problems, "NoSuchCosmetic", 1, true) ~= nil).toBe(true)
			expect(string.find(problems, "missing chapter EventRecords", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 M9.7 | Unknown -> Discovered -> Catalogued, permanently", function()
		it("discover and catalogue only ever upgrade", function()
			local entries: { [string]: boolean } = {}
			expect(Rules.state(entries, "Wand_Willow")).toBe("Unknown")
			expect(Rules.discover(entries, "Wand_Willow")).toBe(true)
			expect(Rules.state(entries, "Wand_Willow")).toBe("Discovered")
			expect(Rules.discover(entries, "Wand_Willow")).toBe(false)
			expect(Rules.catalogue(entries, "Wand_Willow")).toBe(true)
			expect(Rules.state(entries, "Wand_Willow")).toBe("Catalogued")
			expect(Rules.discover(entries, "Wand_Willow")).toBe(false)
			expect(Rules.catalogue(entries, "Wand_Willow")).toBe(false)
			expect(entries.Wand_Willow).toBe(true)
			-- straight to Catalogued (a solved secret) is an upgrade too
			expect(Rules.catalogue(entries, "Place:H")).toBe(true)
		end)
		it("merge never downgrades a catalogued entry", function()
			local entries = { a = true, b = false }
			local changed = Rules.merge(entries, { a = false, b = true, c = false })
			expect(changed).toBe(2)
			expect(entries.a).toBe(true)
			expect(entries.b).toBe(true)
			expect(entries.c).toBe(false)
		end)
		it("an old save's extracted items stay catalogued", function()
			local old = { Val_DriedMandrake = true, Val_HexBag = true }
			expect(Rules.state(old, "Val_DriedMandrake")).toBe("Catalogued")
			expect(Rules.state(old, "Val_HexBag")).toBe("Catalogued")
		end)
		it("derives quests, feats, Atlas secrets and spell mastery from their owners' records", function()
			local data = {
				Grimoire = {},
				Quests = { Active = { { Id = "MayorsLedger", Progress = 0 } }, Done = { PristineTaste = 1790000000 } },
				Progress = { Achievements = { FirstEscape = 1790000001 }, Atlas = { Unknown_Site = 5 } },
				Stats = { Kills = 3 },
				Extras = { Mastery = { Fireball = 300, FrostBolt = 10 } },
			}
			local derived = Rules.derive(data)
			expect(derived["Quest:MayorsLedger"]).toBe(false)
			expect(derived["Quest:PristineTaste"]).toBe(true)
			expect(derived["Feat:FirstEscape"]).toBe(true)
			expect(derived["Spell:Fireball"]).toBe(true) -- rank 2 at 250 XP
			expect(derived["Spell:FrostBolt"]).toBe(false)
			expect(derived["Place:Unknown_Site"]).toBeNil() -- only chapter entries
			local dates = Rules.dates(data)
			expect(dates["Quest:PristineTaste"]).toBe(1790000000)
			expect(dates["Feat:FirstEscape"]).toBe(1790000001)
		end)
		it("Debrief counts a Discovered (false) item as a new catalogue, a catalogued one not", function()
			local items = { { id = "Val_HexBag" }, { id = "Wand_Willow" }, { id = "Wand_Willow" } }
			expect(Debrief.discoveries(items, { Val_HexBag = true, Wand_Willow = false })).toBe(1)
			expect(Debrief.discoveries(items, {})).toBe(2)
		end)
		it("the Grimoire achievement stat counts catalogued entries only", function()
			local env = Services.engine(Runtime)
			local AchievementService = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/AchievementService",
				env,
				{ Net = Services.net() }
			)
			local grimoire: { [string]: boolean } = {}
			for i = 1, 200 do
				grimoire[`k{i}`] = false
			end
			local data = { Grimoire = grimoire, Progress = { Achievements = {}, Atlas = {} }, Stats = {} }
			expect(table.find(AchievementService.check(data, 1), "Curator")).toBeNil()
			for key in grimoire do
				grimoire[key] = true
			end
			expect(table.find(AchievementService.check(data, 2), "Curator") ~= nil).toBe(true)
		end)
	end)

	describe("0.46 M9.8 | chapter rewards at 25/50/75/100 %, once, never revoked", function()
		-- 0.48 ED-0.48-01: chapters count only live entries. These cases pin the
		-- full catalogue, so they run under the Gameplay profile (every entry
		-- live); the Release denominator is pinned in tests/Discovery048.
		local Profile = Runtime.require("ReplicatedStorage/Shared/Config/Features")
		local Flags048 = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
		for name, on in Profile.Profiles.Gameplay do
			Flags048._set(name, on)
		end
		local chapter = Grimoire.ById.Bestiary
		local total = #chapter.entries
		it("progress floors the share and milestones follow it", function()
			local quarter = math.ceil(total / 4)
			local p = Rules.progress(catalogued(chapter, quarter - 1), chapter)
			expect(p.pct < 25).toBe(true)
			local paidNone = function()
				return false
			end
			expect(#Rules.due(chapter, catalogued(chapter, quarter - 1), paidNone)).toBe(0)
			local due = Rules.due(chapter, catalogued(chapter, quarter), paidNone)
			expect(#due).toBe(1)
			expect(due[1].pct).toBe(25)
			expect(#Rules.due(chapter, catalogued(chapter, total), paidNone)).toBe(4)
		end)
		it("the four milestones grant gold, emblem, cosmetic, title + trophy", function()
			local list = Grimoire.Milestones
			expect(list[1].gold).toBe(true)
			expect(Rules.unlocksOf(chapter, list[2])[1]).toBe("Emblem_GrimoireBestiary")
			expect(Rules.unlocksOf(chapter, list[3])[1]).toBe(`Cosmetic_{chapter.cosmetic}`)
			local final = Rules.unlocksOf(chapter, list[4])
			expect(final[1]).toBe(`Cosmetic_{chapter.title}`)
			expect(final[2]).toBe("Trophy_GrimoireBestiary")
		end)
		it("gold is 250 per tier of the regions the player's level admits", function()
			expect(Rules.goldFor(1)).toBe(250)
			expect(Rules.goldFor(10)).toBe(500)
			expect(Rules.goldFor(35)).toBe(750)
			expect(Rules.goldFor(100)).toBe(1000)
		end)
		it("receipt keys carry the chapter version; paid markers are version independent", function()
			expect(Rules.receiptKey(chapter, 25)).toBe(`grimoire:Bestiary:25:v{chapter.version}`)
			local bigger = expanded(chapter, total) -- the denominator doubles
			expect(Rules.receiptKey(bigger, 25)).toBe(`grimoire:Bestiary:25:v{chapter.version + 1}`)
			expect(Rules.markerId("Bestiary", 25)).toBe("Grimoire_Bestiary_25")
		end)
		it("an expansion never re-pays or revokes: paid milestones stay paid at the new version", function()
			local unlocks: { [string]: boolean } = {}
			local entries = catalogued(chapter, total) -- 100 % at version 1
			for _, milestone in
				Rules.due(chapter, entries, function(id)
					return unlocks[id] == true
				end)
			do
				unlocks[Rules.markerId(chapter.id, milestone.pct)] = true
			end
			local bigger = expanded(chapter, total) -- now 50 %
			expect(Rules.progress(entries, bigger).pct).toBe(50)
			expect(#Rules.due(bigger, entries, function(id)
				return unlocks[id] == true
			end)).toBe(0)
			expect(#Rules.paid(unlocks).Bestiary).toBe(4)
		end)
		for name in Profile.Flags do
			Flags048._set(name, nil)
		end
	end)

	describe("0.46 FD42.44 / WS.49 / FD42.28.c | entry pages and item inspection", function()
		it("an enemy page shows habitat, tell and counter", function()
			local page = Details.page("Enemy:SwampWitch", { ["Enemy:SwampWitch"] = false }, {})
			expect(page.chapter).toBe("Bestiary")
			expect(page.state).toBe("Discovered")
			local info = table.concat(page.info, " | ")
			expect(string.find(info, "Habitat:", 1, true) ~= nil).toBe(true)
			expect(string.find(info, "frog", 1, true) ~= nil).toBe(true)
			expect(string.find(info, "Counter:", 1, true) ~= nil).toBe(true)
		end)
		it("an item page gives origin and acquisition hints from config", function()
			local page = Details.page("Wand_Willow", {}, {})
			expect(page.chapter).toBe("Armory")
			expect(page.state).toBe("Unknown")
			expect(string.find(table.concat(page.hints, " | "), "Workshop", 1, true) ~= nil).toBe(true)
			local regional = Details.page("H.I1", {}, {})
			expect(string.find(table.concat(regional.info, " | "), "Hollowmere", 1, true) ~= nil).toBe(true)
		end)
		it("a spell page shows school and mastery; a catalogued page shows its date and no hints", function()
			local page = Details.page("Spell:Fireball", {}, { mastery = { Fireball = 1000 } })
			expect(string.find(table.concat(page.info, " | "), "Fire school", 1, true) ~= nil).toBe(true)
			expect(string.find(table.concat(page.info, " | "), "Adept", 1, true) ~= nil).toBe(true)
			local done = Details.page(
				"Quest:MayorsLedger",
				{ ["Quest:MayorsLedger"] = true },
				{ dates = { ["Quest:MayorsLedger"] = 0 + 86400 } }
			)
			expect(#done.hints).toBe(0)
			expect(done.history[1]).toBe("Catalogued 1970-01-02.")
		end)
		it("an unsolved secret keeps its name hidden", function()
			local key = Grimoire.ById.Atlas.entries[1]
			for _, entry in Grimoire.ById.Atlas.entries do
				if #entry > #"Place:X" then
					key = entry
				end
			end
			expect(Details.title(key, "Unknown")).toBe("Undiscovered secret")
		end)
		it("item inspection names the chapter and status; fish are not entries", function()
			local line = Details.itemLine("Wand_Willow", { Wand_Willow = false })
			expect(string.find(line, "Armory", 1, true) ~= nil).toBe(true)
			expect(string.find(line, "Discovered", 1, true) ~= nil).toBe(true)
			expect(Details.itemLine("Fish_Minnow", {})).toBe("Not a Grimoire entry.")
		end)
		it("every entry has a page without errors", function()
			for _, chapter in Grimoire.Chapters do
				for _, key in chapter.entries do
					local page = Details.page(key, { [key] = false }, {})
					expect(#page.title > 0).toBe(true)
				end
			end
		end)
	end)
end
