--!strict
-- 0.48 WP03 Discovery and Grimoire (PX02-01..08, PX02-27..46, PX02-57..66,
-- PX02-77..80, PX01-25 / 26; ED-0.48-01). Pure rules (DiscoveryRules,
-- GrimoireLive / GrimoireRules, QuestCopy, MapLayers, Config/Discovery) and
-- the real DiscoveryService / GrimoireService paths under the Lune harness:
-- state machine, safety override, persistence, no gating, excluded scope
-- never surfaces, live Grimoire denominator incl. milestone edge cases, quest
-- summaries for every quest id, map secret hiding and flag-off.

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Roblox = require("@lune/roblox")
local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Discovery = Runtime.require(Shared .. "Config/Discovery")
	local DiscoveryRules = Runtime.require(Shared .. "Util/DiscoveryRules")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local GrimoireRules = Runtime.require(Shared .. "Util/GrimoireRules")
	local GrimoireLive = Runtime.require(Shared .. "Util/GrimoireLive")
	local Spells = Runtime.require(Shared .. "Config/Spells")

	local GAMEPLAY = Features.Profiles.Gameplay
	local function release(_flag: string): boolean
		return false
	end
	local function gameplay(flag: string): boolean
		return GAMEPLAY[flag] == true
	end
	local function only(flags: { [string]: boolean }): (string) -> boolean
		return function(flag: string): boolean
			return flags[flag] == true
		end
	end

	---------------------------------------------------------------------------
	describe("0.48 WP03 | Config/Discovery registry (C-DISC, Bible §12)", function()
		it("every feature is worded (title, primary, advanced) and names only known flags", function()
			local problems = {}
			for _, feature in Discovery.List do
				for _, prefix in { "Title", "Hint", "More" } do
					if not Strings.en[`Discovery.{prefix}.{feature.id}`] then
						table.insert(problems, `{feature.id} {prefix}`)
					end
				end
				for _, flag in feature.flag or {} do
					if not Features.Flags[flag] then
						table.insert(problems, `{feature.id} flag {flag}`)
					elseif Features.Flags[flag].default ~= false and flag ~= "RetireFishing" then
						-- a feature flag is a release gate (off in Release)
						table.insert(problems, `{feature.id} {flag} on by default`)
					end
				end
			end
			for _, term in Discovery.Terms do
				if not Strings.en[`Discovery.Term.{term}`] or not Strings.en[`Discovery.TermText.{term}`] then
					table.insert(problems, `term {term}`)
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
		end)

		it("covers every Bible §12 trigger, the executive additions and each active 0.47 family", function()
			for _, id in
				{
					"Combat.Cast",
					"Loot.First",
					"Gear.Upgrade",
					"Law.Crime",
					"Merchant.Sell",
					"Property.Room",
					"Identity.Path",
					"Craft.Recipe",
					"Item.Unidentified",
					"Item.Cursed",
					"Event.Nearby",
					"Boss.Nearby",
					"Collection.Log",
					"Research.Project",
					"Ascension.Reset",
					"School.Starter",
					"Knowledge.Tome",
					"Mastery.Choice",
					"Hazard.Natural",
					"Site.Explore",
					"Utility.Magic",
					"Item.Runestone",
					"Item.Provenance",
					"Extraction.Waygate",
					"Identity.DualLineage",
				}
			do
				expect(`{id} {Discovery.ById[id] ~= nil}`).toBe(`{id} true`)
			end
		end)

		it(
			"safety-critical first actions are marked safety: crime, loss-bearing entry, irreversible destroy",
			function()
				for _, id in { "Law.Crime", "Law.Restricted", "Expedition.Risk", "Item.Salvage", "Ascension.Reset" } do
					expect(`{id} {Discovery.ById[id].safety == true}`).toBe(`{id} true`)
				end
			end
		)

		it(
			"PX01-26: Dual Lineage, Ascension, mastery, collections and standing are advanced (never pushed early)",
			function()
				for _, id in
					{
						"Identity.DualLineage",
						"Ascension.Reset",
						"Mastery.Choice",
						"Collection.Log",
						"Faction.Standing",
					}
				do
					expect(`{id} {Discovery.ById[id].advanced == true}`).toBe(`{id} true`)
				end
			end
		)

		it("the 132-row GDE exposure trace is fully mapped; the inactive rows and fishing are exclusions", function()
			local B =
				"C:/Users/radum/Documents/ChatGPT/arcane extraction/reference-archives/bible048/Arcane_Extraction_048_Master_Bible/Registers/Great_depth_exposure.csv"
			local ids: { string } = {}
			if fs.isFile(B) then
				for line in string.gmatch(fs.readFile(B), "[^\n]+") do
					local id = string.match(line, "^(GDE%-%u%d%d),")
					if id then
						table.insert(ids, id)
					end
				end
				expect(#ids).toBe(132)
			else
				for id in Discovery.Gde do
					table.insert(ids, id)
				end
			end
			local count, problems = 0, {}
			for _, id in ids do
				local target = Discovery.Gde[id]
				if target == nil then
					table.insert(problems, `{id} unmapped`)
				elseif target ~= false and target ~= "audit" and not Discovery.ById[target] then
					table.insert(problems, `{id} -> unknown {target}`)
				end
			end
			for _ in Discovery.Gde do
				count += 1
			end
			expect(table.concat(problems, "\n")).toBe("")
			expect(count).toBe(132)
			for _, id in { "GDE-M03", "GDE-N01", "GDE-N02", "GDE-N05", "GDE-J02" } do
				expect(`{id} {Discovery.Gde[id]}`).toBe(`{id} false`)
			end
			expect(table.find(Discovery.Excluded, "GDE-C06") ~= nil).toBe(true)
		end)

		it(
			"excluded scope never surfaces: no Discovery text names familiars, sanctuaries, micro-dungeons, minigames or fishing",
			function()
				local offenders = {}
				local source = fs.readFile("src/shared/Config/Strings048/Discovery.luau")
				for key, value in string.gmatch(source, '%["([^"]+)"%]%s*=%s*"([^\n]*)",') do
					for _, word in Discovery.ExcludedWords do
						if string.find(string.lower(value), word) then
							table.insert(offenders, `{key}: {word}`)
						end
					end
				end
				expect(table.concat(offenders, "\n")).toBe("")
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("0.48 WP03 | DiscoveryRules state machine (§12)", function()
		it("unseen -> encountered -> explained / dismissed -> used, never backwards", function()
			local R = DiscoveryRules
			expect(R.advance(0, "encounter")).toBe(1)
			expect(R.advance(1, "explain")).toBe(2)
			expect(R.advance(2, "encounter")).toBe(2)
			expect(R.advance(2, "dismiss")).toBe(3)
			expect(R.advance(3, "explain")).toBe(3)
			expect(R.advance(3, "use")).toBe(4)
			expect(R.advance(4, "dismiss")).toBe(4)
			expect(R.advance(4, "encounter")).toBe(4)
			-- discover by doing (PX02-08): straight from unseen to used, no tutorial step
			expect(R.advance(0, "use")).toBe(4)
			local states = {}
			expect(R.apply(states, "Loot.First", "encounter")).toBe(true)
			expect(R.apply(states, "Loot.First", "encounter")).toBe(false)
			expect(R.apply(states, "No.Such", "use")).toBe(false)
			expect(states["No.Such"]).toBeNil()
		end)

		it(
			"hints: Full = card, Brief = toast, Off = none; understood topics never hint again (PX02-05 / 45)",
			function()
				local R = DiscoveryRules
				expect(R.presentation("Loot.First", 1, "Full")).toBe("card")
				expect(R.presentation("Loot.First", 1, "Brief")).toBe("toast")
				expect(R.presentation("Loot.First", 1, "Off")).toBeNil()
				for state = 2, 4 do
					expect(R.presentation("Loot.First", state, "Full")).toBeNil()
				end
				-- PX01-26: advanced systems are never pushed as a card
				expect(R.presentation("Identity.DualLineage", 1, "Full")).toBe("toast")
				expect(R.presentation("Identity.DualLineage", 1, "Brief")).toBeNil()
				expect(R.presentation("Ascension.Reset", 1, "Brief")).toBe("card") -- safety wins
			end
		)

		it("safety-critical first actions explain whatever the mode, until explained (PX02-42)", function()
			local R = DiscoveryRules
			for _, mode in { "Full", "Brief", "Off" } do
				expect(R.presentation("Law.Crime", 0, mode)).toBe("card")
				expect(R.presentation("Item.Salvage", 1, mode)).toBe("card")
				expect(R.presentation("Expedition.Risk", 0, mode)).toBe("card")
				expect(R.presentation("Law.Crime", 2, mode)).toBeNil()
			end
		end)

		it("struggle help (PX02-06): after repeated failures, once, never after Off or Don't show again", function()
			local R = DiscoveryRules
			expect(R.offerHelp("Extraction.Waygate", 1, "Full", Discovery.StruggleAfter - 1)).toBe(false)
			expect(R.offerHelp("Extraction.Waygate", 1, "Full", Discovery.StruggleAfter)).toBe(true)
			expect(R.offerHelp("Extraction.Waygate", 4, "Brief", Discovery.StruggleAfter)).toBe(true)
			expect(R.offerHelp("Extraction.Waygate", 1, "Off", 9)).toBe(false)
			expect(R.offerHelp("Extraction.Waygate", 3, "Full", 9)).toBe(false)
		end)

		it("gated features are not live; advanced ones list only once met or on demand (PX01-26, PX02-43)", function()
			local R = DiscoveryRules
			expect(R.live("Item.Runestone", release)).toBe(false)
			expect(R.live("Item.Runestone", gameplay)).toBe(true)
			expect(R.live("Loot.First", release)).toBe(true)
			expect(R.listed("Identity.DualLineage", 0, false)).toBe(false)
			expect(R.listed("Identity.DualLineage", 1, false)).toBe(true)
			expect(R.listed("Identity.DualLineage", 0, true)).toBe(true)
			expect(R.listed("Loot.First", 0, false)).toBe(true)
		end)

		it("request validation: types and ranges first; unknown actions and features are refused", function()
			local R = DiscoveryRules
			expect(R.request("Seen", "Loot.First").arg).toBe("Loot.First")
			expect(R.request("Seen", "Nope")).toBeNil()
			expect(R.request("Seen", 42)).toBeNil()
			expect(R.request("Seen", string.rep("x", 200))).toBeNil()
			expect(R.request("Mode", "Off").arg).toBe("Off")
			expect(R.request("Mode", "Loud")).toBeNil()
			expect(R.request("Reset", nil).action).toBe("Reset")
			expect(R.request("Reset", "x")).toBeNil()
			expect(R.request("Grant", "Loot.First")).toBeNil()
			expect(R.request(nil, nil)).toBeNil()
		end)

		it("persistence: a saved record is sanitized on load; new features start unseen (PX02-04 / 46)", function()
			local clean, mode = DiscoveryRules.sanitize(
				{ ["Loot.First"] = 2, ["Gone.Feature"] = 3, ["Law.Crime"] = 9, ["Gear.Upgrade"] = 1.5 },
				"Loud"
			)
			expect(clean["Loot.First"]).toBe(2)
			expect(clean["Gone.Feature"]).toBeNil()
			expect(clean["Law.Crime"]).toBeNil()
			expect(clean["Gear.Upgrade"]).toBeNil()
			expect(mode).toBe("Full")
			local _, kept = DiscoveryRules.sanitize({}, "Off")
			expect(kept).toBe("Off")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.48 WP03 | ED-0.48-01 the Grimoire counts only live content", function()
		it("Gameplay: every entry is live, so every 0.47 denominator is unchanged", function()
			for _, chapter in Grimoire.Chapters do
				local progress = GrimoireRules.progress({}, chapter, gameplay)
				expect(`{chapter.id} {progress.total}`).toBe(`{chapter.id} {#chapter.entries}`)
			end
		end)

		it("Release: gated 0.47 entries, regions, secrets, feats, mastery and events leave the denominator", function()
			local function liveCount(id: string): number
				return #GrimoireRules.liveEntries(Grimoire.ById[id], release)
			end
			for _, id in { "Arcana", "Artifacts", "Bestiary", "Armory", "Atlas", "Chronicles" } do
				expect(`{id} {liveCount(id) < #Grimoire.ById[id].entries}`).toBe(`{id} true`)
				expect(`{id} {liveCount(id) > 0}`).toBe(`{id} true`)
			end
			expect(liveCount("Feats")).toBe(0)
			expect(liveCount("SpellMastery")).toBe(0)
			expect(liveCount("EventRecords")).toBe(0)
			-- Hollowmere and its 0.46 secrets stay; the gated regions do not
			expect(GrimoireRules.isLive("Place:H", release)).toBe(true)
			expect(GrimoireRules.isLive("Place:S", release)).toBe(false)
			expect(GrimoireRules.isLive("Place:SEC.H.01", release)).toBe(true)
			expect(GrimoireRules.isLive("Enemy:Warden", release)).toBe(true)
			expect(GrimoireRules.isLive("Enemy:ConstableT2", release)).toBe(false)
			expect(GrimoireRules.isLive("Enemy:MoonRat", release)).toBe(false)
		end)

		it("a Chapter A tome follows its spell's flag; a 0.46 tome is always live", function()
			local gated, inherited = nil, nil
			for spellId, spell in Spells do
				if spell.flag and not gated and GrimoireRules.isLive(`Spell_{spellId}`, gameplay) then
					gated = `Spell_{spellId}`
				elseif not spell.flag and not inherited and Grimoire.ChapterOf[`Spell_{spellId}`] then
					inherited = `Spell_{spellId}`
				end
			end
			expect(gated ~= nil and Grimoire.ChapterOf[gated :: string] ~= nil).toBe(true)
			expect(GrimoireRules.isLive(gated :: string, release)).toBe(false)
			expect(GrimoireRules.isLive(gated :: string, only({ Spells047 = true }))).toBe(true)
			expect(GrimoireRules.isLive(inherited :: string, release)).toBe(true)
		end)

		it("every flag a live rule names is a real release flag, off in Release, on in Gameplay", function()
			for _, flag in GrimoireLive.flags() do
				local def = Features.Flags[flag]
				expect(`{flag} {def ~= nil}`).toBe(`{flag} true`)
				expect(`{flag} {def.default}`).toBe(`{flag} false`)
				expect(`{flag} {GAMEPLAY[flag]}`).toBe(`{flag} true`)
			end
		end)

		it(
			"milestones use the live denominator: an unpaid one is judged on it, a paid one is never paid twice",
			function()
				local chapter = Grimoire.ById.Atlas
				local live = GrimoireRules.liveEntries(chapter, release)
				local entries = {}
				-- catalogue a quarter of the LIVE Atlas (rounded up)
				for i = 1, math.ceil(#live / 4) do
					entries[live[i]] = true
				end
				local paid: { [string]: boolean } = {}
				local function isPaid(marker: string): boolean
					return paid[marker] == true
				end
				local due = GrimoireRules.due(chapter, entries, isPaid, release)
				expect(#due).toBe(1)
				expect(due[1].pct).toBe(25)
				-- under Gameplay the same catalogued entries are far less than 25 %
				expect(#GrimoireRules.due(chapter, entries, isPaid, gameplay)).toBe(0)
				-- paid on the small denominator; the flag turns on; the denominator grows
				paid[GrimoireRules.markerId(chapter.id, 25)] = true
				expect(#GrimoireRules.due(chapter, entries, isPaid, release)).toBe(0)
				expect(#GrimoireRules.due(chapter, entries, isPaid, gameplay)).toBe(0)
				-- 50 % is judged on the new (bigger) denominator
				local all = GrimoireRules.liveEntries(chapter, gameplay)
				local half = {}
				for i = 1, math.ceil(#all / 2) do
					half[all[i]] = true
				end
				local next = GrimoireRules.due(chapter, half, isPaid, gameplay)
				expect(#next).toBe(1)
				expect(next[1].pct).toBe(50)
			end
		)

		it("a chapter with no live entry is 0 % and never due (no 0 / 0 = 100 %)", function()
			local feats = Grimoire.ById.Feats
			local entries = {}
			for _, key in feats.entries do
				entries[key] = true
			end
			local progress = GrimoireRules.progress(entries, feats, release)
			expect(progress.total).toBe(0)
			expect(progress.pct).toBe(0)
			expect(#GrimoireRules.due(feats, entries, function()
				return false
			end, release)).toBe(0)
			-- with Achievements on, the same record is complete
			expect(GrimoireRules.progress(entries, feats, only({ Achievements = true })).pct).toBe(100)
		end)

		it("a non-live entry the player somehow holds is neither counted nor listed", function()
			local atlas = Grimoire.ById.Atlas
			local entries = { ["Place:S"] = true }
			local progress = GrimoireRules.progress(entries, atlas, release)
			expect(progress.catalogued).toBe(0)
			expect(table.find(GrimoireRules.liveEntries(atlas, release), "Place:S")).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.48 WP03 | quest copy for every quest id (PX02-27..38, PX02-79)", function()
		local QuestCopy = Runtime.require(Server .. "Util/QuestCopy")
		local QuestTracker = Runtime.require(Shared .. "Util/QuestTracker")
		local Quests = Runtime.require(Shared .. "Config/Quests")
		local Quests047 = Runtime.require(Shared .. "Config/Quests047")
		local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
		local Exploration047 = Runtime.require(Shared .. "Config/Exploration047")

		it("every board, catalogue and district quest has a generated copy", function()
			local ids = QuestCopy.ids()
			local catalogCount = 0
			for _ in Catalog.Quests do
				catalogCount += 1
			end
			expect(#ids).toBe(#Quests.List + catalogCount + #Quests047.List)
			local problems = {}
			for _, id in ids do
				local copy = QuestCopy.of(id)
				if not copy then
					table.insert(problems, `{id}: no copy`)
					continue
				end
				for _, field in { "title", "summary", "where", "finish", "failure" } do
					local value = (copy :: any)[field]
					if type(value) ~= "string" or #value < 3 or string.find(value, "{", 1, true) then
						table.insert(problems, `{id}: {field}`)
					end
				end
				if not QuestCopy.TierRank[copy.tier] then
					table.insert(problems, `{id}: tier {copy.tier}`)
				end
				if #copy.steps == 0 then
					table.insert(problems, `{id}: steps`)
				end
				if not string.find(copy.summary, "^%u") then
					table.insert(problems, `{id}: summary not a sentence: {copy.summary}`)
				end
				for _, line in { copy.lines.offer, copy.lines.done, QuestCopy.line(copy, "active", 0, 2) } do
					if type(line) ~= "string" or line == "" or string.find(line, "{", 1, true) then
						table.insert(problems, `{id}: line`)
					end
				end
			end
			expect(table.concat(problems, "\n")).toBe("")
			expect(QuestCopy.of("No.Such.Quest")).toBeNil()
		end)

		it(
			"relevance tiers: tutorial is introductory, Path oaths and Watch work advanced, district work regional / optional",
			function()
				local tiers: { [string]: number } = {}
				for _, id in QuestCopy.ids() do
					local tier = (QuestCopy.of(id) :: any).tier
					tiers[tier] = (tiers[tier] or 0) + 1
				end
				for _, tier in QuestCopy.Tiers do
					expect(`{tier} {(tiers[tier] or 0) > 0}`).toBe(`{tier} true`)
				end
				for _, def in Quests047.List do
					if def.kind == "Path" then
						expect((QuestCopy.of(def.id) :: any).tier).toBe("Advanced")
					end
				end
				for id, def in Catalog.Quests do
					if def.category == "tutorial" then
						expect(`{id} {(QuestCopy.of(id) :: any).tier}`).toBe(`{id} Introductory`)
					end
				end
			end
		)

		it("missing prerequisites name the quest and how to get it; hidden ones point without revealing", function()
			local checked = 0
			for _, id in QuestCopy.ids() do
				local copy = QuestCopy.of(id) :: any
				for _, after in copy.after do
					checked += 1
					expect(type(after.how) == "string" and #after.how > 10).toBe(true)
					local prereq = Catalog.Quests[after.id]
					if prereq and prereq.secret then
						expect(string.find(after.how, prereq.title, 1, true)).toBeNil()
					end
				end
			end
			expect(checked > 0).toBe(true)
		end)

		it("spoiler-safe clues: no copy names a secret's solution steps or its reveal", function()
			local leaks = {}
			local function scan(id: string, copy: any, needles: { string })
				local texts = { copy.summary, copy.clue or "", copy.finish, copy.failure }
				for _, step in copy.steps do
					table.insert(texts, step)
				end
				for _, text in texts do
					for _, needle in needles do
						if #needle > 12 and string.find(string.lower(text), string.lower(needle), 1, true) then
							table.insert(leaks, `{id}: {needle}`)
						end
					end
				end
			end
			for id, def in Catalog.Quests do
				local secret = def.secret and Catalog.Secrets[def.secret]
				if secret then
					scan(id, QuestCopy.of(id), secret.steps)
				end
			end
			local reveals: { [string]: string } = {}
			for _, secret in Exploration047.Secrets do
				reveals[secret.id] = secret.reveal
			end
			for _, def in Quests047.List do
				for _, secretId in def.secrets or {} do
					if reveals[secretId] then
						scan(def.id, QuestCopy.of(def.id), { reveals[secretId] })
					end
				end
			end
			expect(table.concat(leaks, "\n")).toBe("")
		end)

		it("one primary tracker: a pin wins, then the lowest tier, then the nearest to done (PX02-30)", function()
			local active = {
				{ id = "b", progress = 1, required = 3, tier = "Optional" },
				{ id = "a", progress = 0, required = 5, tier = "Introductory" },
				{ id = "c", progress = 4, required = 5, tier = "Introductory" },
			}
			expect(QuestTracker.primary(active, {})).toBe("c")
			expect(QuestTracker.primary(active, { "zz", "b" })).toBe("b")
			expect(QuestTracker.primary({}, { "b" })).toBeNil()
			expect(QuestTracker.state(false)).toBe("offer")
			expect(QuestTracker.state(true, 1, 3)).toBe("active")
			expect(QuestTracker.state(true, 3, 3)).toBe("ready")
			expect(QuestTracker.state(true, 3, 3, true)).toBe("done")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.48 WP03 | map layers: known content only (PX02-57..66)", function()
		local MapLayers = Runtime.require(Shared .. "Util/MapLayers")
		local Routes = Runtime.require(Shared .. "Config/ExtractionRoutes")

		it("a secret-route Waygate stays hidden until its clue is discovered (ExploreRules.discovered)", function()
			for _, route in Routes.List do
				if route.type == "secret_route" then
					expect(MapLayers.gateKnown("secret_route", route.id, {})).toBe(false)
					expect(MapLayers.gateKnown("secret_route", route.id, nil)).toBe(false)
					expect(MapLayers.gateKnown("secret_route", route.id, { [route.clue] = 1790000000 })).toBe(true)
				else
					expect(MapLayers.gateKnown(route.type, route.id, {})).toBe(true)
				end
			end
			expect(MapLayers.gateKnown("secret_route", "GDE.Extraction.Nope", { ["H.X4"] = 1 })).toBe(false)
			expect(MapLayers.gateKnown(nil, nil, {})).toBe(true) -- an ordinary gate
		end)

		it(
			"undiscovered secrets and Atlas sites never show; a 0.47 secret is not revealed by the atlas alone",
			function()
				expect(MapLayers.siteKnown("H.X1", {})).toBe(false)
				expect(MapLayers.siteKnown("H.X1", { ["H.X1"] = 1 })).toBe(true)
				expect(MapLayers.siteKnown("H.D01", { ["H.D01"] = 1 })).toBe(true)
				expect(MapLayers.siteKnown("GDE.Secret.H.D01.1", { ["GDE.Secret.H.D01.1"] = 1 })).toBe(false)
				expect(MapLayers.siteKnown(42, {})).toBe(false)
			end
		)

		it(
			"layer switches filter; Way out finds the nearest known gate; the district is the nearest sign in range",
			function()
				local points = {
					{ position = Vector3.new(100, 0, 0), kind = "Waygate", label = "a" },
					{ position = Vector3.new(30, 50, 0), kind = "Waygate", label = "b" },
					{ position = Vector3.new(5, 0, 0), kind = "Merchant", label = "m" },
				}
				expect(#MapLayers.filter(points, { Merchant = true })).toBe(2)
				expect(#MapLayers.filter(points, {})).toBe(3)
				expect((MapLayers.nearest(Vector3.zero, points, "Waygate") :: any).label).toBe("b")
				expect(MapLayers.nearest(Vector3.zero, points, "Quest")).toBeNil()
				local signs = {
					{ id = "H.D01", name = "Market Street", position = Vector3.new(40, 0, 0) },
					{ id = "H.D02", name = "Other", position = Vector3.new(70, 0, 0) },
				}
				expect((MapLayers.district(Vector3.zero, signs) :: any).id).toBe("H.D01")
				expect(MapLayers.district(Vector3.new(1000, 0, 0), signs)).toBeNil()
				for _, kind in MapLayers.Categories do
					expect(`{kind} {Strings.en[`Ui.MapLayers.Kind.{kind}`] ~= nil}`).toBe(`{kind} true`)
				end
			end
		)
	end)

	---------------------------------------------------------------------------
	describe("0.48 WP03 | DiscoveryService (owner of Experience.Discovery, C-OWN)", function()
		local function harness(flagOn: boolean)
			local data: any =
				{ Experience = { Discovery = { ["Loot.First"] = 1, ["Retired.Thing"] = 2 }, DiscoveryMode = "Loud" } }
			local net = Services.net()
			local env = Services.engine(Runtime)
			local flags = {
				isEnabled = function(name: string)
					if name == "Discovery048" then
						return flagOn
					end
					return GAMEPLAY[name] == true
				end,
			}
			local Service = Services.load(
				Runtime,
				Server .. "Services/Common/DiscoveryService",
				env,
				{ Net = net, FeatureFlags = flags }
			)
			local loaded: { (any) -> () } = {}
			local DataService = {
				GetData = function()
					return data
				end,
				OnLoaded = function(_, callback)
					table.insert(loaded, callback)
				end,
			}
			Service:Init({ DataService = DataService })
			Service:Start()
			local userId = 0
			local function player(): any
				userId += 1
				return { UserId = userId, Name = `P{userId}` }
			end
			local function request(action: any, arg: any)
				net.get("RequestDiscovery").OnServerEvent:Fire(player(), action, arg)
			end
			return Service, data, net, loaded, player, request
		end

		it("on load the saved record is sanitized and a snapshot of live features is sent", function()
			local _, data, net, loaded, player = harness(true)
			loaded[1](player())
			expect(data.Experience.Discovery["Retired.Thing"]).toBeNil()
			expect(data.Experience.Discovery["Loot.First"]).toBe(1)
			expect(data.Experience.DiscoveryMode).toBe("Full")
			local sent = net.sent[#net.sent]
			expect(sent.remote).toBe("DiscoverySnapshot")
			expect(sent.args[1].states["Loot.First"]).toBe(1)
			expect(sent.args[1].live["Item.Runestone"]).toBe(true)
		end)

		it("an owner fact marks the state; a safety topic hints even in Off mode; ordinary ones not", function()
			local Service, data, net, _, player = harness(true)
			local p = player()
			data.Experience.DiscoveryMode = "Off"
			expect(Service:Mark(p, "Gear.Upgrade", "encounter")).toBe(true)
			expect(net.sent[#net.sent].args[1].hint).toBeNil()
			expect(Service:Mark(p, "Law.Restricted", "encounter")).toBe(true)
			expect(net.sent[#net.sent].args[1].hint).toBe("Law.Restricted")
			expect(Service:Mark(p, "Law.Restricted", "encounter")).toBe(false) -- never backwards / twice
			expect(Service:Mark(p, "Combat.Cast", "use")).toBe(true)
			expect(data.Experience.Discovery["Combat.Cast"]).toBe(4)
			expect(Service:Mark(p, "No.Such", "use")).toBe(false)
		end)

		it("requests: Seen / Dismiss / Mode / Reset change only the record; bad input is ignored", function()
			local Service, data, _, _, player, request = harness(true)
			request("Seen", "Gear.Upgrade")
			expect(data.Experience.Discovery["Gear.Upgrade"]).toBe(2)
			request("Dismiss", "Loot.First")
			expect(data.Experience.Discovery["Loot.First"]).toBe(3)
			request("Mode", "Brief")
			expect(data.Experience.DiscoveryMode).toBe("Brief")
			request("Mode", "Loud")
			request("Seen", { "Gear.Upgrade" })
			request("Seen", 0 / 0)
			request(nil, nil)
			expect(data.Experience.DiscoveryMode).toBe("Brief")
			request("Reset")
			expect(next(data.Experience.Discovery)).toBeNil()
			expect(Service:State(player(), "Loot.First")).toBe(0)
		end)

		it("struggle help is offered once, after repeated failures, and never with Off", function()
			local Service, data, net, _, player = harness(true)
			local p = player()
			for _ = 1, Discovery.StruggleAfter - 1 do
				expect(Service:Struggle(p, "Extraction.Waygate")).toBe(false)
			end
			expect(Service:Struggle(p, "Extraction.Waygate")).toBe(true)
			local notice = net.sent[#net.sent]
			expect(notice.remote).toBe("Notify")
			expect(notice.args[3].key).toBe("discovery:help:Extraction.Waygate")
			expect(Service:Struggle(p, "Extraction.Waygate")).toBe(false)
			local q = player()
			data.Experience.DiscoveryMode = "Off"
			for _ = 1, Discovery.StruggleAfter + 2 do
				expect(Service:Struggle(q, "Extraction.Waygate")).toBe(false)
			end
		end)

		it("flag off: nothing is marked, sent or saved", function()
			local Service, data, net, loaded, player, request = harness(false)
			local before = data.Experience.Discovery["Loot.First"]
			loaded[1](player())
			expect(Service:Mark(player(), "Gear.Upgrade", "encounter")).toBe(false)
			expect(Service:Struggle(player(), "Extraction.Waygate")).toBe(false)
			request("Dismiss", "Loot.First")
			request("Reset")
			expect(Service:Snapshot(player())).toBeNil()
			expect(#net.sent).toBe(0)
			expect(data.Experience.Discovery["Loot.First"]).toBe(before)
			expect(data.Experience.DiscoveryMode).toBe("Loud")
		end)

		it("no gating: no other module reads the discovery record (a hint never decides an action)", function()
			local readers = {}
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.match(name, "%.luau$") then
						local source = fs.readFile(path)
						if
							(
								string.find(source, "Experience.Discovery", 1, true)
								or string.find(source, "DiscoveryService:State", 1, true)
							)
							and not string.find(path, "DiscoveryService", 1, true)
							and not string.find(path, "SaveMigrations", 1, true)
							and not string.find(path, "SaveGuard", 1, true)
							and not string.find(path, "Config/Data", 1, true)
							and not string.find(path, "Config/Discovery", 1, true) -- comments only
							and not string.find(path, "DiscoveryRules", 1, true) -- the owner's pure rules
						then
							table.insert(readers, path)
						end
					end
				end
			end
			scan("src")
			expect(table.concat(readers, "\n")).toBe("")
		end)
	end)
end
