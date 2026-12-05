--!strict
-- 0.48 WP02 Adventure Guide (PX01-19..24/27/28, PX02-09..26; Bible §11 / §20 / §30).
-- Pure rules (GuideRules / GuideGoals / Config/Activities) and the real
-- AdventureGuideService under the Lune service harness. Every Bible §30 test
-- case: no candidates, stale availability, private quest, not enough gear,
-- squad eligibility, dismissed recovery, secret destination, expired pin,
-- save reload, failed transaction, duplicate acceptance; plus excluded scope,
-- determinism and flag-off.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Activities = Runtime.require("ReplicatedStorage/Shared/Config/Activities")
	local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
	local GuideGoals = Runtime.require("ReplicatedStorage/Shared/Util/GuideGoals")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
	local SchoolStudy = Runtime.require("ReplicatedStorage/Shared/Util/SchoolStudy")
	local Rooms = Runtime.require("ReplicatedStorage/Shared/Config/PropertyRooms047")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local Admission = Runtime.require("ServerScriptService/Server/Util/Admission")
	local PlayerConfig = Runtime.require("ReplicatedStorage/Shared/Config/Player")

	local NOW = 1_800_000_000
	local FLAGS_ON: { [string]: boolean } = {}

	local function newGuide(): any
		return { Pins = {}, Primary = "", Interests = {}, Session = "", Dismissed = {}, Mode = "Full" }
	end

	-- A level-1 wizard in the Tavern: Hollowmere open, Silverport needs level 10,
	-- Moonspire / Astral not live, quests on the board, Watch not qualified.
	local function baseFacts(): { [string]: any }
		return {
			place = "Tavern",
			level = 1,
			inRun = false,
			squadSize = 1,
			["admit.Map1"] = "",
			["admit.Silverport"] = "Silverport needs wizard level 10. P is level 1.",
			["admitWhy.Silverport"] = "Level",
			["admit.Moonspire"] = "That region isn't open yet.",
			["admitWhy.Moonspire"] = "Closed",
			["admit.AstralDominion"] = "That region isn't open yet.",
			["admitWhy.AstralDominion"] = "Closed",
			watchAdmit = "The Arcane Watch takes wizards from level 20.",
			watchWhy = "Level",
			questActive = 0,
			questAvailable = 3,
			questSlots = 3,
			lossStreak = 0,
		}
	end

	local function ctxOf(facts: { [string]: any }, extra: { [string]: any }?): any
		local ctx: any = {
			facts = facts,
			members = {},
			flagOn = function(flag: string): boolean
				return FLAGS_ON[flag] == true
			end,
			place = facts.place or "Tavern",
			now = NOW,
			guide = newGuide(),
		}
		for key, value in extra or {} do
			ctx[key] = value
		end
		return ctx
	end

	local function keys(picks: { any }): string
		local out = {}
		for _, pick in picks do
			table.insert(out, pick.key)
		end
		return table.concat(out, ",")
	end

	local function primaryOf(decision: any): string
		return if decision.primary then `{decision.primary.key}/{decision.primary.reason}` else "none"
	end

	local function row(key: string, overrides: { [string]: any }?): any
		local base: any = {
			key = key,
			category = "Quest",
			tags = {},
			source = "test",
			places = { "Tavern" },
			when = { { fact = "always", truthy = true } },
			at = { { place = "Tavern", kind = "Station", id = "Quests" } },
			duration = "Short",
			risk = "Safe",
			requires = {},
			squad = "Solo",
			action = "Go",
			base = 1,
		}
		for name, value in overrides or {} do
			base[name] = value
		end
		return base
	end

	describe("0.48 WP02 | Config/Activities registry (C-GUIDE)", function()
		it("every row is valid, public, bound to known flags and fully worded", function()
			local missing = {}
			local function need(key: string)
				if Strings.en[key] == nil then
					table.insert(missing, key)
				end
			end
			for _, activity in Activities.List do
				expect(`{activity.key}: {GuideRules.validate(activity) or "ok"}`).toBe(`{activity.key}: ok`)
				expect(activity.scope == nil or not Activities.ExcludedScopes[activity.scope]).toBe(true)
				for _, flag in activity.flags or {} do
					expect(`{activity.key} {flag} {Features.Flags[flag] ~= nil}`).toBe(`{activity.key} {flag} true`)
				end
				need(`Guide.Act.{activity.key}.Title`)
				need(`Guide.Action.{activity.action}`)
				need(`Guide.Duration.{activity.duration or "Unknown"}`)
				need(`Guide.Risk.{activity.risk}`)
				need(`Guide.Reward.{activity.reward or "None"}`)
				for _, stop in activity.at do
					need(`Guide.Dest.{stop.kind}.{stop.id}`)
					need(`Guide.Place.{stop.place}`)
				end
				for _, key in activity.requires do
					need(key)
				end
			end
			for _, reason in GuideRules.Reasons do
				need(`Guide.Why.{reason}`)
			end
			for _, pick in GuideRules.Picks do
				need(`Guide.Reason.{pick}`)
			end
			for _, status in Activities.Statuses do
				need(`Guide.Status.{status}`)
			end
			for _, tag in Activities.Interests do
				need(`Ui.GuideController.Interest.{tag}`)
			end
			expect(table.concat(missing, ", ")).toBe("")
			expect(Strings.en["Guide.Empty"]).toBe("Explore freely, or browse available activities.")
			expect(#Activities.List).toBeAtLeast(20)
		end)

		it("the Bible scoring defaults are the configured ones", function()
			local s = Activities.Score
			expect(`{s.Interest} {s.Milestone} {s.Duration} {s.Chain} {s.Friend} {s.Recent}`).toBe("30 20 15 10 10 -15")
			expect(Activities.MaxAlternatives).toBe(3)
		end)
	end)

	describe("0.48 WP02 | GuideRules decision (§30)", function()
		it("excluded scope (GDE-C06 / M03 / N01 / N02 / N05) is filtered before scoring and never surfaces", function()
			local rows = table.clone(Activities.List)
			table.insert(rows, row("Test.MicroDungeon", { scope = "GDE-C06", base = 10000 }))
			table.insert(rows, row("Test.Minigame", { scope = "GDE-M03", base = 10000, category = "Collection" }))
			table.insert(rows, row("Test.Familiar", { scope = "GDE-N01", base = 10000, category = "Home" }))
			table.insert(rows, row("Test.Companion", { scope = "GDE-N02", base = 10000, category = "Home" }))
			table.insert(rows, row("Test.Sanctuary", { scope = "GDE-N05", base = 10000, category = "Home" }))
			table.insert(rows, row("Test.Category", { category = "Minigame", base = 10000 }))
			local facts = baseFacts()
			facts.always = true
			local ctx = ctxOf(facts, { pinNext = "Test.MicroDungeon" })
			ctx.guide.Primary = "Test.Sanctuary"
			local decision = GuideRules.decide(rows, ctx)
			local seen = keys(decision.eligible) .. "|" .. keys(decision.alternatives) .. "|" .. keys(decision.locked)
			expect(string.find(seen, "Test.", 1, true)).toBeNil()
			expect(primaryOf(decision)).toBe("Expedition.Hollowmere/Default")
			expect(#GuideRules.candidates(rows)).toBe(#Activities.List)
			local ok, reason = GuideRules.check(row("Test.X", { scope = "GDE-N05" }), ctx)
			expect(`{ok} {reason}`).toBe("false Excluded")
		end)

		it("no candidates: no primary, no alternatives, never a dummy card", function()
			local facts = baseFacts()
			facts["admit.Map1"] = "P isn't ready."
			facts["admitWhy.Map1"] = "Busy"
			facts.questAvailable = 0
			local decision = GuideRules.decide(Activities.List, ctxOf(facts))
			expect(decision.primary).toBeNil()
			expect(#decision.alternatives).toBe(0)
			expect(#decision.eligible).toBe(0)
			expect(decision.status).toBeNil()
		end)

		it(
			"the ordinary Hollowmere adventure is the normal first suggestion; alternatives are distinct and never padded",
			function()
				local decision = GuideRules.decide(Activities.List, ctxOf(baseFacts()))
				expect(primaryOf(decision)).toBe("Expedition.Hollowmere/Default")
				expect(keys(decision.alternatives)).toBe("Quest.Board")
				local facts = baseFacts()
				facts.starterDue = true
				facts.studyAvailable = 2
				facts.contractSlots = 5
				facts.houseOwned = true
				FLAGS_ON.SpellLearning047 = true
				FLAGS_ON.Contracts = true
				decision = GuideRules.decide(Activities.List, ctxOf(facts))
				FLAGS_ON.SpellLearning047 = nil
				FLAGS_ON.Contracts = nil
				expect(primaryOf(decision)).toBe("School.Starter/Milestone")
				expect(#decision.alternatives).toBe(3)
				local categories = {}
				for _, pick in decision.alternatives do
					local category = Activities.ByKey[pick.key].category
					expect(categories[category]).toBeNil()
					expect(category ~= "School").toBe(true)
					categories[category] = true
				end
			end
		)

		it("decision order: settlement > pin > intro > recovery > existing objective > ranked", function()
			local facts = baseFacts()
			facts["status.Settlement"] = true
			facts.tutorialActive = true
			facts.starterKitDue = true
			local decision = GuideRules.decide(Activities.List, ctxOf(facts, { pinNext = "Quest.Board" }))
			expect(`{decision.status} {primaryOf(decision)}`).toBe("Settlement none")
			facts["status.Settlement"] = nil
			decision = GuideRules.decide(Activities.List, ctxOf(facts, { pinNext = "Quest.Board" }))
			expect(primaryOf(decision)).toBe("Quest.Board/Pinned")
			decision = GuideRules.decide(Activities.List, ctxOf(facts))
			expect(primaryOf(decision)).toBe("Intro.Continue/Intro")
			facts.tutorialActive = nil
			local ctx = ctxOf(facts)
			ctx.guide.Primary = "Quest.Board"
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Recovery.StarterKit/Recovery")
			facts.lossStreak = 2 -- repeated failure (PX02-13)
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Recovery.StarterKit/LossStreak")
			facts.starterKitDue = nil
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Board/Continue")
			ctx.tracked = true
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Board/Tracked")
		end)

		it("the current primary stays stable until completion, refresh or invalidation (PX02-15 / PX02-14)", function()
			local facts = baseFacts()
			local ctx = ctxOf(facts)
			ctx.guide.Primary = "Quest.Board"
			ctx.guide.Interests = { "Combat" } -- would rank the expedition higher
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Board/Continue")
			-- explicit refresh: something else, without abandoning anything
			ctx.refresh = true
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Expedition.Hollowmere/Interest")
			-- an objective under way still comes first after a refresh
			facts.questActive = 1
			facts.questTitle = "The Mayor's Ledger"
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Continue/Continue")
			-- invalidation: the kept primary is no longer eligible
			ctx.refresh = nil
			facts.questActive = 0
			facts.questAvailable = 0
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Expedition.Hollowmere/Interest")
		end)

		it(
			"interests, session length and a peaceful preference shape the ranking, never access (PX01-22, PX02-10)",
			function()
				local facts = baseFacts()
				local ctx = ctxOf(facts)
				ctx.guide.Session = "Quick"
				expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Board/Session")
				ctx.guide.Session = ""
				ctx.guide.Interests = { "Peaceful" }
				local decision = GuideRules.decide(Activities.List, ctx)
				expect(primaryOf(decision)).toBe("Quest.Board/Interest")
				expect(keys(decision.alternatives)).toBe("Expedition.Hollowmere") -- still offered, just not pushed
				expect(#decision.eligible).toBe(2)
			end
		)

		it("not enough gear: the expedition is never recommended and shows the owner's actual reason", function()
			local facts = baseFacts()
			facts["admit.Map1"] = "P has tier 2 gear equipped; Hollowmere allows tier 1 and below."
			facts["admitWhy.Map1"] = "Gear"
			local decision = GuideRules.decide(Activities.List, ctxOf(facts))
			expect(primaryOf(decision)).toBe("Quest.Board/Default")
			local ok, reason, detail = GuideRules.check(Activities.ByKey["Expedition.Hollowmere"], ctxOf(facts))
			expect(`{ok} {reason} {detail}`).toBe(`false Gear {facts["admit.Map1"]}`)
			local locked = {}
			for _, entry in decision.locked do
				locked[entry.key] = `{entry.reason}:{entry.detail}`
			end
			expect(locked["Expedition.Hollowmere"]).toBe(`Gear:{facts["admit.Map1"]}`)
			expect(locked["Expedition.Silverport"]).toBe(`Level:{facts["admit.Silverport"]}`)
			expect(locked["Expedition.Moonspire"]).toBeNil() -- a closed region is never teased
			-- the owner's pure admission rule names the same kind
			local region = { id = "H", displayName = "Hollowmere", tier = 1, minLevel = 1 }
			local member = { name = "P", level = 1, equippedTiers = { 2 }, power = 0 }
			local text, kind =
				Admission.verdict(member, { mapId = "Map1", region = region, regionOpen = true, now = 0 })
			expect(kind).toBe("Gear")
			expect(Admission.check(member, { mapId = "Map1", region = region, regionOpen = true, now = 0 })).toBe(text)
		end)

		it(
			"squad eligibility: a shared activity needs every member; together it scores the friend bonus (PX02-18)",
			function()
				local facts = baseFacts()
				facts.squadSize = 2
				local mate = baseFacts()
				local decision = GuideRules.decide(Activities.List, ctxOf(facts, { members = { mate } }))
				expect(primaryOf(decision)).toBe("Expedition.Hollowmere/Together")
				mate["admit.Map1"] = "Q has tier 2 gear equipped; Hollowmere allows tier 1 and below."
				mate["admitWhy.Map1"] = "Gear"
				local ok, reason, detail =
					GuideRules.check(Activities.ByKey["Expedition.Hollowmere"], ctxOf(facts, { members = { mate } }))
				expect(`{ok} {reason} {detail}`).toBe(`false Squad {mate["admit.Map1"]}`)
				decision = GuideRules.decide(Activities.List, ctxOf(facts, { members = { mate } }))
				expect(primaryOf(decision)).toBe("Quest.Board/Default") -- solo activities stay open
			end
		)

		it(
			"a dismissed recovery doesn't take priority; it returns after the window (and scores -15 meanwhile)",
			function()
				local facts = baseFacts()
				facts.starterKitDue = true
				local ctx = ctxOf(facts)
				GuideRules.dismiss(ctx.guide, "Recovery.StarterKit", NOW - 10)
				local decision = GuideRules.decide(Activities.List, ctx)
				expect(primaryOf(decision)).toBe("Expedition.Hollowmere/Default")
				for _, pick in decision.eligible do
					if pick.key == "Recovery.StarterKit" then
						expect(pick.score).toBe(Activities.ByKey[pick.key].base + Activities.Score.Recent)
					end
				end
				ctx.now = NOW + Activities.DismissSeconds
				expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Recovery.StarterKit/Recovery")
			end
		)

		it("secret destinations are rejected: never a card, never a beam target", function()
			expect(
				GuideRules.validate(
					row("Test.Secret", { at = { { place = "Tavern", kind = "Station", id = "GDE.Secret.H.1" } } })
				)
			).toBe("secret destination")
			expect(
				GuideRules.validate(row("Test.Menu", { at = { { place = "Tavern", kind = "Menu", id = "Atlas" } } }))
			).toBe("secret destination")
			expect(
				GuideRules.validate(
					row(
						"Test.Flagged",
						{ at = { { place = "Tavern", kind = "Station", id = "Quests", secret = true } } }
					)
				)
			).toBe("destination")
			local rows =
				{ row("Test.Secret", { at = { { place = "Tavern", kind = "Station", id = "GDE.Secret.H.1" } } }) }
			local facts = baseFacts()
			facts.always = true
			expect(#GuideRules.decide(rows, ctxOf(facts)).eligible).toBe(0)
			for _, activity in Activities.List do
				for _, stop in activity.at do
					local public = (stop.kind == "Station" and Activities.GuideStations[stop.id])
						or (stop.kind == "Menu" and Activities.GuideMenus[stop.id])
						or stop.kind == "Here"
					expect(`{activity.key} {stop.id} {public == true}`).toBe(`{activity.key} {stop.id} true`)
				end
			end
		end)

		it("is deterministic: same inputs, same answer; ties break on the stable id", function()
			local facts = baseFacts()
			facts.starterKitDue = true
			facts.recoveryInbox = 2
			local a = GuideRules.decide(Activities.List, ctxOf(facts))
			local reversed = {}
			for index = #Activities.List, 1, -1 do
				table.insert(reversed, Activities.List[index])
			end
			local b = GuideRules.decide(reversed, ctxOf(facts))
			expect(primaryOf(a)).toBe(primaryOf(b))
			expect(keys(a.alternatives)).toBe(keys(b.alternatives))
			expect(keys(a.eligible)).toBe(keys(b.eligible))
			local tie = GuideRules.decide(
				{ row("Test.B", { category = "Home" }), row("Test.A", { category = "Quest" }) },
				ctxOf({ always = true, place = "Tavern" })
			)
			expect(keys(tie.eligible)).toBe("Test.A,Test.B")
		end)

		it("a failed owner transaction changes nothing: the same facts give the same primary", function()
			local facts = baseFacts()
			facts.starterKitDue = true
			local ctx = ctxOf(facts)
			local before = primaryOf(GuideRules.decide(Activities.List, ctx))
			-- the claim was refused by InventoryService: its fact is unchanged
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe(before)
			expect(before).toBe("Recovery.StarterKit/Recovery")
		end)
	end)

	describe("0.48 WP02 | saved record, pins and requests", function()
		it("save reload: a malformed record falls back, stale data is dropped, a valid primary is kept", function()
			local known = function(key: string): boolean
				return Activities.ByKey[key] ~= nil
			end
			local clean = GuideRules.sanitize({
				Pins = { "spell:Fireball", "Spell:Fireball", 42, "Bogus:X", "Item:Armor_BattlemageCoat" },
				Primary = "Expedition.Hollowmere",
				Interests = { "Combat", "Combat", "Hacking" },
				Session = "Forever",
				Mode = "Loud",
				Dismissed = { ["Quest.Board"] = NOW - 5, ["Gone.Row"] = NOW, ["Recovery.Inbox"] = 0 },
			}, NOW, known)
			expect(table.concat(clean.Pins, ",")).toBe("Spell:Fireball,Item:Armor_BattlemageCoat")
			expect(clean.Primary).toBe("Expedition.Hollowmere")
			expect(table.concat(clean.Interests, ",")).toBe("Combat")
			expect(`{clean.Session}|{clean.Mode}`).toBe("|Full")
			expect(clean.Dismissed["Quest.Board"]).toBe(NOW - 5)
			expect(clean.Dismissed["Gone.Row"]).toBeNil()
			expect(clean.Dismissed["Recovery.Inbox"]).toBeNil()
			expect(GuideRules.sanitize({ Primary = "Gone.Row" }, NOW, known).Primary).toBe("")
			expect(GuideRules.sanitize(nil, NOW, known).Mode).toBe("Full")
			-- the kept primary is still the primary after the reload
			local ctx = ctxOf(baseFacts())
			ctx.guide = clean
			ctx.guide.Primary = "Quest.Board"
			expect(primaryOf(GuideRules.decide(Activities.List, ctx))).toBe("Quest.Board/Continue")
		end)

		it("duplicate acceptance is idempotent; pins are capped; highlight moves one to the front (PX02-26)", function()
			local guide = newGuide()
			expect(GuideRules.pin(guide, "Spell:Fireball")).toBeNil()
			expect(GuideRules.pin(guide, "spell:Fireball")).toBe("Duplicate")
			expect(#guide.Pins).toBe(1)
			for index = 2, Activities.MaxPins do
				expect(GuideRules.pin(guide, `Collection:C{index}`)).toBeNil()
			end
			expect(GuideRules.pin(guide, "Collection:Extra")).toBe("Full")
			expect(GuideRules.highlight(guide, "Collection:C3")).toBe(true)
			expect(guide.Pins[1]).toBe("Collection:C3")
			expect(GuideRules.unpin(guide, "Collection:C3")).toBe(true)
			expect(GuideRules.unpin(guide, "Collection:C3")).toBe(false)
		end)

		it("request validation: types and ranges before anything else", function()
			local bad = {
				{ 1, nil },
				{ "Teleport", nil },
				{ string.rep("a", 64), nil },
				{ "Pin", 12 },
				{ "Pin", "nocolon" },
				{ "Pin", "Spell:" .. string.rep("x", 70) },
				{ "Track", 0 / 0 },
				{ "Track", "bad key" },
				{ "Catalog", "Activity" },
				{ "Catalog", "spell" },
				{ "Prefs", "Full" },
				{ "Prefs", {} },
				{ "Prefs", { mode = "Loud" } },
				{ "Prefs", { interests = { "Combat", 5 } } },
				{ "Prefs", { session = "Quick", mode = "Full", interests = {}, extra = 1 } },
			}
			for _, case in bad do
				expect(GuideRules.request(case[1], case[2])).toBeNil()
			end
			expect(GuideRules.request("Pin", "spell:Fireball").arg).toBe("Spell:Fireball")
			expect(GuideRules.request("Prefs", { mode = "Hidden" }).arg.mode).toBe("Hidden")
			expect(GuideRules.request("Refresh", "junk").arg).toBeNil()
		end)
	end)

	describe("0.48 WP02 | personal ambitions (GuideGoals, PX02-20..23)", function()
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
			}
			for key, value in extra or {} do
				v[key] = value
			end
			return v
		end

		local function findSpell(test: (any) -> boolean): string
			local ids = {}
			for id, spell in Spells do
				if test(spell) then
					table.insert(ids, id)
				end
			end
			table.sort(ids)
			assert(#ids > 0, "no spell matches")
			return ids[1]
		end

		it("a public study spell breaks down along its real prerequisite chain", function()
			local id = findSpell(function(spell)
				return spell.source == "Research" and spell.tier == 2 and SchoolStudy.quote(spell.id) ~= nil
			end)
			local goal = GuideGoals.resolve(`Spell:{id}`, view(), {})
			expect(goal.state).toBe("active")
			local texts = {}
			for _, step in goal.steps do
				table.insert(texts, `{step.text}={step.done}`)
			end
			expect(table.concat(texts, ",")).toBe(
				"Guide.Step.KnowSchool=false,Guide.Step.Level=false,Guide.Step.Proof=false,Guide.Step.Study=false"
			)
			expect(goal.next).toBe(nil) -- know the school first: no activity invented for it
			local learned = { [id] = true }
			expect(GuideGoals.resolve(`Spell:{id}`, view({ learned = learned }), {}).state).toBe("done")
		end)

		it("the free school starter is offered only while it is still due", function()
			local goal = GuideGoals.resolve("Spell:Spark", view({ starterDue = true }), {})
			expect(`{goal.steps[1].text} {goal.next}`).toBe("Guide.Step.ChooseSchool School.Starter")
			local later = GuideGoals.resolve("Spell:Spark", view(), {})
			expect(later.steps[1].text ~= "Guide.Step.ChooseSchool").toBe(true)
		end)

		it("spoilers stay hidden: unseen loot-only spells and items can't be pinned; unknown ids expire", function()
			local loot = findSpell(function(spell)
				return spell.source == "Loot" and spell.flag == nil
			end)
			expect(GuideGoals.resolve(`Spell:{loot}`, view(), {}).reason).toBe("Unknown")
			local seen = GuideGoals.resolve(`Spell:{loot}`, view({ grimoire = { [`Spell_{loot}`] = false } }), {})
			expect(`{seen.state} {seen.steps[1].text}`).toBe("active Guide.Step.FindTier")
			expect(GuideGoals.resolve("Spell:NoSuchSpell", view(), {}).reason).toBe("Unavailable")
			expect(GuideGoals.resolve("Item:Val_TreasureMap", view(), {}).reason).toBe("Unknown")
			local found =
				GuideGoals.resolve("Item:Val_TreasureMap", view({ grimoire = { Val_TreasureMap = false } }), {})
			expect(found.state).toBe("active")
			expect(GuideGoals.resolve("Activity:Gone.Row", view(), Activities.List).reason).toBe("Expired")
			local shop = GuideGoals.resolve("Item:Armor_BattlemageCoat", view(), {})
			expect(`{shop.state} {shop.steps[1].text}`).toBe("active Guide.Step.BuyTavern")
			expect(
				GuideGoals.resolve("Item:Armor_BattlemageCoat", view({ owned = { Armor_BattlemageCoat = true } }), {}).state
			).toBe("done")
		end)

		it("rooms and collections show their milestones; rooms follow the Housing047 release gate", function()
			local room = Rooms.List[1]
			expect(GuideGoals.resolve(`Room:{room.id}`, view(), {}).reason).toBe("Unavailable")
			FeatureFlags._set("Housing047", true)
			local goal = GuideGoals.resolve(`Room:{room.id}`, view(), {})
			local done = GuideGoals.resolve(
				`Room:{room.id}`,
				view({ houseTier = 3, buildings = { { Type = room.building, Level = 1 } } }),
				{}
			)
			FeatureFlags._set("Housing047", nil)
			expect(`{goal.state} {goal.steps[1].text} {goal.next}`).toBe("active Guide.Step.OwnHouse Home.Visit")
			expect(done.state).toBe("done")
			local chapter = GuideGoals.resolve("Collection:Bestiary", view(), {})
			expect(#chapter.steps).toBe(4)
			expect(chapter.next).toBe("Expedition.Hollowmere")
			local catalog = GuideGoals.catalog("Collection", view(), 200)
			expect(#catalog).toBeAtLeast(5)
		end)
	end)

	---------------------------------------------------------------------------
	-- The real service under the harness
	---------------------------------------------------------------------------

	local function profile(): any
		local save = Saves.ByVersion[Data.Template.DataVersion]()
		SaveMigrations.run(save)
		return save
	end

	local function harness(opts: { flags: { [string]: boolean }?, place: string? }?)
		local options = opts or {}
		local flags = options.flags or { Guide048 = true }
		local data = profile()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(4802, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local state: any = {
			loaded = true,
			pending = false,
			tutorial = false,
			admit = { Map1 = { nil, nil } },
			quests = { active = 0, available = 2, slots = 3, active047 = 0 },
			squad = nil,
			equipped = { Spells = {} },
		}
		-- a geared wizard: every starter-kit slot filled (no recovery due)
		for _, grant in PlayerConfig.FreeClaims.StarterKit.items do
			if grant.equipKind == "Spell" then
				state.equipped.Spells[grant.equipIndex or 1] = { uid = "u", id = grant.templateId, tier = 1 }
			else
				state.equipped[grant.equipKind] = { uid = "u", id = grant.templateId, tier = 1 }
			end
		end
		local loadedCallbacks = {}
		local noop = function() end
		local DataService = {
			GetData = function(_, who)
				return if who == player and state.loaded then data else nil
			end,
			OnLoaded = function(_, callback)
				table.insert(loadedCallbacks, callback)
			end,
		}
		local registry: any = {
			DataService = DataService,
			RaidService = {
				IsInRun = function()
					return false
				end,
				HasPendingSettlement = function()
					return state.pending
				end,
				OnRunStarted = noop,
				OnRunEnded = noop,
			},
			TutorialService = {
				InTutorial = function()
					return state.tutorial
				end,
			},
			SpellbookService = {
				GetStarter = function()
					return ""
				end,
				OnSchoolChosen = noop,
			},
			InventoryService = {
				GetEquipped = function()
					return state.equipped
				end,
				GetStash = function()
					return data.Stash
				end,
				OnChanged = noop,
			},
			ExpeditionService = {
				LossStreak = function()
					return 0
				end,
			},
			QueueService = {
				Admission = function(_, _who, mapId: string)
					local verdict = state.admit[mapId]
					if verdict then
						return verdict[1], verdict[2]
					end
					return "That region isn't open yet.", "Closed"
				end,
				PoliceAdmission = function()
					return "The Arcane Watch takes wizards from level 20.", "Level"
				end,
			},
			HubBountyService = {
				Rows = function()
					return {}
				end,
			},
			QuestService = {
				GuideSummary = function()
					return state.quests
				end,
				OnChanged = noop,
			},
			SchoolStudyService = {
				View = function()
					return nil
				end,
				GetProven = function()
					return 0
				end,
			},
			ProfessionService = {
				Garden = function()
					return {}
				end,
			},
			SquadService = {
				GetMembers = function()
					return state.squad
				end,
			},
			ContractService = { OnCompleted = noop },
			ProgressionService = { OnGrimoireChanged = noop },
			IdentityService = { OnChanged = noop },
			OnboardingService = { OnSkipped = noop },
		}
		local modules = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string): boolean
					assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
					return flags[name] == true
				end,
				retired = function()
					return false
				end,
			},
			PlaceInfo = {
				kind = function()
					return options.place or "Tavern"
				end,
			},
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
		}
		local Service =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/AdventureGuideService", env, modules)
		Service:Init(registry)
		Service:Start()
		local function fire(action: any, arg: any?)
			net.get("RequestGuide").OnServerEvent:Fire(player, action, arg)
		end
		local function last(remote: string): any
			for index = #net.sent, 1, -1 do
				if net.sent[index].remote == remote then
					return net.sent[index].args[1]
				end
			end
			return nil
		end
		local function load()
			for _, callback in loadedCallbacks do
				callback(player, data)
			end
		end
		return Service, data, player, state, net, fire, last, load
	end

	describe("0.48 WP02 | AdventureGuideService", function()
		it("flag off: inert. No snapshot, no answer, the saved record untouched", function()
			local Service, data, player, _, net, fire, _, load = harness({ flags = {} })
			data.Experience.Guide.Pins = { "spell:Fireball", 42 }
			load()
			fire("View")
			fire("Pin", "Spell:Fireball")
			fire("Prefs", { mode = "Hidden" })
			expect(#net.sent).toBe(0)
			expect(Service:Snapshot(player)).toBeNil()
			expect(#data.Experience.Guide.Pins).toBe(2)
			expect(data.Experience.Guide.Mode).toBe("Full")
		end)

		it("sends a read model: one primary, alternatives, text only; the empty state when nothing fits", function()
			local Service, data, player, state, _, fire, last, load = harness()
			load()
			expect(data.Experience.Guide.Pins[1]).toBe("Spell:Fireball") -- the v34 pin, normalized on reload
			-- the v34 fixture prefers quick sessions: the short quest board ranks first
			expect(Service:Snapshot(player).primary.key).toBe("Quest.Board")
			fire("Prefs", { session = "" })
			expect(last("GuideSnapshot").primary.key).toBe("Quest.Board") -- stable until refresh
			fire("Refresh")
			local snapshot = last("GuideSnapshot")
			expect(snapshot.primary.key).toBe("Expedition.Hollowmere")
			expect(snapshot.primary.destination.id).toBe("MapBoard")
			expect(snapshot.primary.destination.label).toBe("the Map Board")
			expect(snapshot.primary.why ~= nil).toBe(true)
			expect(snapshot.facts).toBeNil()
			expect(snapshot.dismissed).toBeNil()
			expect(data.Experience.Guide.Primary).toBe("Expedition.Hollowmere")
			-- no candidates at all
			state.admit.Map1 = { "P isn't ready.", "Busy" }
			state.quests = { active = 0, available = 0, slots = 3, active047 = 0 }
			local houseTier = data.House.Tier
			data.House.Tier = 0 -- (the fixture owns a house: visiting it is always an option)
			local empty = Service:Snapshot(player)
			data.House.Tier = houseTier
			expect(empty.primary and empty.primary.key).toBeNil()
			expect(#empty.alternatives).toBe(0)
			expect(empty.empty).toBe("Explore freely, or browse available activities.")
			-- an empty starter slot: the free kit (recovery) comes first
			state.admit.Map1 = { nil, nil }
			state.equipped = { Spells = {} }
			expect(Service:Snapshot(player).primary.key).toBe("Recovery.StarterKit")
			-- an unresolved settlement is a status, not an activity
			state.pending = true
			local held = Service:Snapshot(player)
			expect(held.status ~= nil and held.primary == nil).toBe(true)
			-- the saved record still passes the save guard (C-SAVE)
			expect(SaveGuard.check(data, Data.Template)).toBe("ok")
		end)

		it("stale availability: Track re-checks and answers with the owner's actual reason", function()
			local _, data, _, state, _, fire, last, load = harness()
			load()
			fire("View")
			state.admit.Map1 = { "P has tier 2 gear equipped; Hollowmere allows tier 1 and below.", "Gear" }
			fire("Track", "Expedition.Hollowmere")
			local notice = last("Notify")
			expect(string.find(notice, "tier 2 gear", 1, true) ~= nil).toBe(true)
			expect(data.Experience.Guide.Primary ~= "Expedition.Hollowmere").toBe(true)
			fire("Track", "No.SuchRow")
			expect(last("Notify")).toBe("Can't follow that right now: This is no longer available.")
		end)

		it("Track / Pin / Dismiss / Prefs: duplicates are idempotent, prefs reversible with no penalty", function()
			local _, data, _, _, _, fire, last, load = harness()
			load()
			local guide = data.Experience.Guide
			fire("Track", "Quest.Board")
			fire("Track", "Quest.Board")
			expect(guide.Primary).toBe("Quest.Board")
			expect(last("GuideSnapshot").primary.why).toBe("You chose to follow this.")
			local before = #guide.Pins
			fire("Pin", "Item:Armor_BattlemageCoat")
			fire("Pin", "item:Armor_BattlemageCoat")
			expect(#guide.Pins).toBe(before + 1)
			expect(last("Notify")).toBe("That's already pinned.")
			fire("Pin", "Spell:NoSuchSpell")
			expect(#guide.Pins).toBe(before + 1)
			fire("Dismiss", "Quest.Board")
			expect(guide.Dismissed["Quest.Board"] ~= nil).toBe(true)
			expect(guide.Primary ~= "Quest.Board").toBe(true)
			fire("Prefs", { mode = "Hidden", interests = { "Peaceful" }, session = "Quick" })
			expect(`{guide.Mode} {guide.Session} {guide.Interests[1]}`).toBe("Hidden Quick Peaceful")
			local hidden = last("GuideSnapshot")
			expect(hidden.mode).toBe("Hidden")
			expect(#hidden.all).toBeAtLeast(1) -- Hidden hides the card, never access
			fire("Prefs", { mode = "Full", interests = {}, session = "" })
			expect(`{guide.Mode} {guide.Session} {#guide.Interests}`).toBe("Full  0")
			-- not loaded: nothing changes, nothing is sent
		end)

		it("an expired pin stays visible with its reason and never drives the primary", function()
			local _, data, _, _, _, fire, last, load = harness()
			data.Experience.Guide.Pins = { "Spell:NoSuchSpell" }
			data.Experience.Guide.Session = ""
			load()
			fire("View")
			local snapshot = last("GuideSnapshot")
			expect(snapshot.ambitions[1].state).toBe("expired")
			expect(snapshot.ambitions[1].why).toBe("Not available right now.")
			expect(snapshot.primary.key).toBe("Expedition.Hollowmere")
			fire("Pin", "Item:Armor_BattlemageCoat")
			fire("Highlight", "Item:Armor_BattlemageCoat")
			expect(data.Experience.Guide.Pins[1]).toBe("Item:Armor_BattlemageCoat")
			fire("Catalog", "Collection")
			expect(#last("GuideCatalog").rows).toBeAtLeast(5)
		end)

		it(
			"0.48 guidance: a pinned ambition says how, numbers, next step, where, page, reward, next entries",
			function()
				local _, data, _, _, _, fire, last, load = harness()
				data.Experience.Guide.Pins = { "Collection:Bestiary", "Item:Armor_BattlemageCoat" }
				load()
				fire("View")
				local snapshot = last("GuideSnapshot")
				local bestiary, coat = snapshot.ambitions[1], snapshot.ambitions[2]
				expect(string.find(bestiary.how, "help defeat one", 1, true) ~= nil).toBe(true)
				expect(string.find(bestiary.counts, "catalogued", 1, true) ~= nil).toBe(true)
				expect(string.find(bestiary.nextStep, "Catalogue ", 1, true)).toBe(1)
				expect(string.find(bestiary.nextStep, "%", 1, true) ~= nil).toBe(true) -- the share is still shown...
				expect(string.find(bestiary.nextStep, " of ", 1, true) ~= nil).toBe(true) -- ...next to the counts
				expect(bestiary.where).toBe("the Map Board") -- the next expedition, Tavern
				expect(`{bestiary.nav.destination}/{bestiary.nav.section}`).toBe("World/Grimoire")
				expect(bestiary.progress.need >= 1 and bestiary.progress.have == 0).toBe(true)
				expect(#bestiary.targets).toBeAtLeast(1)
				expect(string.find(bestiary.reward, "gold", 1, true) ~= nil).toBe(true)
				expect(coat.where).toBe("the Tavern shop")
				expect(coat.station).toBe("Shop")
				expect(coat.how).toBe("Sold at the Tavern shop for gold.")
				expect(coat.nextStep).toBe("Buy it at the Tavern shop")
			end
		)

		it("a failed transaction (profile not loaded) changes nothing and answers nothing", function()
			local _, data, _, state, net, fire, _, load = harness()
			load()
			state.loaded = false
			local count = #net.sent
			fire("Track", "Quest.Board")
			fire("Pin", "Spell:Fireball")
			expect(#net.sent).toBe(count)
			expect(data.Experience.Guide.Primary).toBe("")
		end)

		it(
			"RegisterSource adds facts and rows without editing the guide; excluded or secret rows can't get in",
			function()
				local Service, _, player, _, _, fire, last, load = harness()
				Service:RegisterSource("TestLane", {
					facts = function()
						return { ["TestLane.ready"] = true }
					end,
					rows = {
						row("TestLane.Thing", {
							category = "Collection",
							places = { "Tavern" },
							when = { { fact = "TestLane.ready", truthy = true } },
							base = 500,
						}),
						row("TestLane.Dungeon", {
							scope = "GDE-C06",
							when = { { fact = "TestLane.ready", truthy = true } },
							base = 900,
						}),
					},
				})
				local ok = pcall(function()
					Service:RegisterSource("BadLane", {
						rows = {
							row("BadLane.Secret", { at = { { place = "Tavern", kind = "Station", id = "Vault" } } }),
						},
					})
				end)
				expect(ok).toBe(false)
				load()
				fire("View")
				local snapshot = last("GuideSnapshot")
				expect(snapshot.primary.key).toBe("TestLane.Thing")
				for _, card in snapshot.all do
					expect(card.key ~= "TestLane.Dungeon").toBe(true)
				end
				expect(Service:Snapshot(player).primary.key).toBe("TestLane.Thing")
			end
		)
	end)
end
