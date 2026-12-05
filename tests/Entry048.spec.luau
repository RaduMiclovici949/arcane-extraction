--!strict
-- 0.48 founder amendment (Entry048): Main Menu -> Character Selection ->
-- Lineage Awakening Chamber -> School Selection -> protected prologue ->
-- Tavern. docs/audits/0.48/ENTRY.md.
--   * pure rules (Shared/Util/EntryRules): stages, the no-re-roll rule, the
--     initial-roll odds (every rarity incl. Divine, exact per lineage), menu
--     visibility, slots, school previews
--   * save v35 Identity.Creation (template, migration, guard)
--   * the real IdentityService: the free initial roll is saved before it is
--     revealed, withheld until the chamber press, never re-rolled; the school
--     step; flag off = the old silent random Common
--   * the real TutorialService: the prologue waits for a finished creation
--   * client text: every key exists, every school has a playstyle and traits

local fs = require("@lune/fs")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Features = Runtime.require(Shared .. "Config/Features")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Rarity = Runtime.require(Shared .. "Config/Rarity")
	local IdentityConfig = Runtime.require(Shared .. "Config/Identity")
	local SchoolStudyConfig = Runtime.require(Shared .. "Config/SchoolStudy")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Data = Runtime.require(Shared .. "Config/Data")
	local EntryRules = Runtime.require(Shared .. "Util/EntryRules")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")

	local function near(a: number, b: number): boolean
		return math.abs(a - b) <= 1e-9
	end

	describe("0.48 Entry | flag and config", function()
		it("Entry048 ships off in Release, on in the Gameplay profile; Features.Version 43", function()
			expect(Features.Flags.Entry048 ~= nil).toBe(true)
			expect(Features.Flags.Entry048.default).toBe(false)
			expect(Features.Profiles.Gameplay.Entry048).toBe(true)
			expect(Features.Version).toBe(43)
			expect(FeatureFlags.isEnabled("Entry048")).toBe(false)
		end)
		it("the initial roll can give every rarity, Divine included, and sums to 100", function()
			for _, rarity in Rarity.Order do
				expect((IdentityConfig.InitialRollOdds[rarity] or 0) > 0).toBe(true)
			end
			expect(near(EntryRules.total(), 100)).toBe(true)
			-- [DEFAULT]: the premium-roll distribution (pending founder approval)
			for _, lineage in Lineages.List do
				expect(IdentityConfig.InitialRollOdds[lineage.rarity]).toBe(lineage.premiumOdds)
			end
		end)
		it("exact chances: 7 rarity rows, 49 lineages, per-lineage chances sum to 100", function()
			local rows = EntryRules.rows()
			expect(#rows).toBe(7)
			local count, sum = 0, 0
			for _, row in rows do
				count += #row.ids
				sum += row.each * #row.ids
				expect(near(row.each, row.percent / #row.ids)).toBe(true)
			end
			expect(count).toBe(49)
			expect(near(sum, 100)).toBe(true)
			local seraphim = EntryRules.chance("Seraphim")
			expect(near(seraphim, 1 / 7)).toBe(true)
			expect(EntryRules.formatPercent(seraphim)).toBe("0.143%")
			expect(EntryRules.oneIn(seraphim)).toBe(700)
			expect(EntryRules.oneIn(EntryRules.chance("Ashborn"))).toBe(70)
			expect(EntryRules.formatPercent(30)).toBe("30.0%")
			expect(EntryRules.chance("NoSuchLineage")).toBe(0)
		end)
		it("the roll follows the odds (seeded, 70000 draws, every rarity seen)", function()
			local rng = Runtime.Random.new(4801)
			local counts: { [string]: number } = {}
			local draws = 70000
			for _ = 1, draws do
				local id = EntryRules.roll(rng)
				local rarity = Lineages.ById[id].rarity
				counts[rarity] = (counts[rarity] or 0) + 1
			end
			for _, rarity in Rarity.Order do
				local expected = IdentityConfig.InitialRollOdds[rarity] / 100 * draws
				expect((counts[rarity] or 0) > 0).toBe(true)
				expect(math.abs((counts[rarity] or 0) - expected) < math.max(60, expected * 0.08)).toBe(true)
			end
		end)
		it("slots: 3 character slots (1 usable); 3 lineage slots for a new character", function()
			local total, usable = EntryRules.characterSlots()
			expect(total).toBe(3)
			expect(usable).toBe(1)
			expect(EntryRules.lineageSlots(IdentityConfig.ArchiveBase)).toBe(3)
		end)
	end)

	describe("0.48 Entry | the creation stage machine and the no-re-roll rule", function()
		it("no lineage = Awaken whatever the field says; a lineage never needs a roll", function()
			expect(EntryRules.stage({ Lineage = "", Creation = "Done" })).toBe("Awaken")
			expect(EntryRules.needsRoll({ Lineage = "" })).toBe(true)
			expect(EntryRules.needsRoll({ Lineage = "Ashborn", Creation = "Awaken" })).toBe(false)
			expect(EntryRules.stage({ Lineage = "Ashborn", Creation = "Awaken" })).toBe("Awaken")
			expect(EntryRules.stage({ Lineage = "Ashborn", Creation = "School" })).toBe("School")
			-- a missing or damaged stage with a lineage is finished, never a second roll
			expect(EntryRules.stage({ Lineage = "Ashborn" })).toBe("Done")
			expect(EntryRules.stage({ Lineage = "Ashborn", Creation = "Reroll" })).toBe("Done")
		end)
		it("Awaken -> School (or Done without a school step) -> Done; nothing else moves", function()
			expect(EntryRules.advance("Awaken", "Awaken", true)).toBe("School")
			expect(EntryRules.advance("Awaken", "Awaken", false)).toBe("Done")
			expect(EntryRules.advance("School", "School")).toBe("Done")
			expect(EntryRules.advance("School", "SchoolGone")).toBe("Done")
			expect(EntryRules.advance("Awaken", "School")).toBe("Awaken")
			expect(EntryRules.advance("Done", "Awaken", true)).toBe("Done")
			expect(EntryRules.advance("School", "Awaken", true)).toBe("School")
		end)
		it("the menu: Studio always, creation always, otherwise not after a teleport", function()
			expect(EntryRules.showMenu(true, true, "Done")).toBe(true)
			expect(EntryRules.showMenu(false, true, "Awaken")).toBe(true)
			expect(EntryRules.showMenu(false, true, "Done")).toBe(false)
			expect(EntryRules.showMenu(false, false, "Done")).toBe(true)
		end)
	end)

	describe("0.48 Entry | save v35 Identity.Creation", function()
		it("the template starts new characters at Awaken (DataVersion 35)", function()
			expect(Data.Template.DataVersion).toBe(35)
			expect(Data.Template.Identity.Creation).toBe("Awaken")
		end)
		it("migration: a profile with a lineage is Done, one without is Awaken; nothing rolled", function()
			local old = Saves.ByVersion[34]()
			expect(old.Identity.Lineage ~= "").toBe(true)
			SaveMigrations.run(old)
			expect(old.DataVersion).toBe(35)
			expect(old.Identity.Creation).toBe("Done")
			local fresh = Saves.ByVersion[34]()
			fresh.Identity.Lineage = ""
			SaveMigrations.run(fresh)
			expect(fresh.Identity.Creation).toBe("Awaken")
			expect(fresh.Identity.Lineage).toBe("")
		end)
		it("the guard refuses a non-string stage", function()
			local save = Saves.ByVersion[35]()
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			save.Identity.Creation = 5
			expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
		end)
	end)

	-- The real IdentityService with fake owners.
	local function world(options: any?)
		local opts = options or {}
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local player = Services.player(48, fakes.Players)
		table.insert(fakes.Players.list, player)
		local data: any = opts.data
			or {
				Gold = 25,
				Level = 1,
				Identity = {
					Lineage = "",
					Path = "",
					PathChosen = false,
					PathXP = 0,
					Paths = {},
					Archive = {},
					Tickets = 0,
					Secondary = "",
					Creation = "Awaken",
				},
				Spellbook = { Learned = {} },
				Expedition = { Completed = 0 },
			}
		local saves: { any } = {}
		local saveOk = { value = opts.saveResult ~= false }
		local loaded: any
		local schoolChosen: any
		local starter = { value = opts.starter or "" }
		local service = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/IdentityService",
			env,
			{ Net = net, FeatureFlags = FeatureFlags }
		)
		service:Init({
			DataService = {
				GetData = function(_, p)
					return if p == player then data else nil
				end,
				SaveAndWait = function(_, _, _, accept)
					table.insert(saves, {
						lineage = data.Identity.Lineage,
						shownBefore = player:GetAttribute("Lineage"),
					})
					return saveOk.value and accept(data)
				end,
				OnLoaded = function(_, callback)
					loaded = callback
				end,
			},
			RaidService = { OnSettle = function() end },
			SpellbookService = {
				GetStarter = function()
					return if FeatureFlags.isEnabled("SpellLearning047") then starter.value else ""
				end,
				OnSchoolChosen = function(_, callback)
					schoolChosen = callback
				end,
			},
		})
		if opts.rng then
			service.Random = opts.rng
		end
		service:Start()
		local done = { count = 0 }
		service:OnCreationDone(function()
			done.count += 1
		end)
		local w: any = {
			service = service,
			player = player,
			data = data,
			net = net,
			saves = saves,
			saveOk = saveOk,
			starter = starter,
			done = done,
		}
		function w.load()
			loaded(player, data)
		end
		function w.press(action: any)
			net.get("RequestEntry").OnServerEvent:Fire(player, action)
		end
		function w.school(id: string)
			starter.value = id
			schoolChosen(player, id)
		end
		function w.last(remote: string): any
			for index = #net.sent, 1, -1 do
				if net.sent[index].remote == remote then
					return net.sent[index].args[1]
				end
			end
			return nil
		end
		return w
	end

	-- RateLimit uses os.clock; space the presses
	local task = require("@lune/task")
	local function pause()
		task.wait(0.55)
	end

	local function setFlags(entry: boolean?, school: boolean?)
		FeatureFlags._set("Identities", true)
		FeatureFlags._set("Entry048", entry)
		FeatureFlags._set("SpellLearning047", school)
	end
	local function resetFlags()
		for _, name in { "Identities", "Entry048", "SpellLearning047" } do
			FeatureFlags._set(name, nil)
		end
	end

	-- always the rarest outcome: Divine is impossible for the old silent roll
	local divineRng = {
		NextNumber = function()
			return 0.99999
		end,
		NextInteger = function(_, low: number)
			return low
		end,
	}

	describe("0.48 Entry | IdentityService: the free initial roll", function()
		it("flag off: the old silent random Common, revealed at load, creation Done", function()
			setFlags(nil, true)
			local w = world()
			w.load()
			local lineage = Lineages.ById[w.data.Identity.Lineage]
			expect(lineage ~= nil and lineage.rarity == "Common").toBe(true)
			expect(w.player:GetAttribute("Lineage")).toBe(w.data.Identity.Lineage)
			expect(w.data.Identity.Creation).toBe("Done")
			expect(w.player:GetAttribute("Creation")).toBeNil()
			expect(w.last("EntrySnapshot")).toBeNil()
			resetFlags()
		end)

		it("on: rolled with the initial odds, saved before anything is shown, withheld", function()
			setFlags(true, true)
			local w = world({ rng = divineRng })
			w.load()
			local id = w.data.Identity.Lineage
			expect(Lineages.ById[id].rarity).toBe("Divine")
			expect(#w.saves).toBe(1)
			expect(w.saves[1].lineage).toBe(id)
			expect(w.saves[1].shownBefore).toBeNil()
			-- withheld until the chamber press
			expect(w.player:GetAttribute("Lineage")).toBeNil()
			expect(w.player:GetAttribute("Creation")).toBe("Awaken")
			expect(#w.service:GetModifiers(w.player)).toBe(0)
			local snap = w.last("EntrySnapshot")
			expect(snap.stage).toBe("Awaken")
			expect(snap.lineage).toBeNil()
			expect(snap.lineageSlots).toBe(3)
			expect(w.service:CreationPending(w.player)).toBe(true)
			resetFlags()
		end)

		it("the press reveals the saved roll; pressing again, reloading or re-pressing never re-rolls", function()
			setFlags(true, true)
			local w = world({ rng = divineRng })
			w.load()
			local id = w.data.Identity.Lineage
			-- a reconnect before the press: the same saved roll, no new roll or save
			w.service.Random = Runtime.Random.new(1)
			w.load()
			expect(w.data.Identity.Lineage).toBe(id)
			expect(#w.saves).toBe(1)
			w.press("Awaken")
			expect(w.player:GetAttribute("Lineage")).toBe(id)
			expect(w.player:GetAttribute("Creation")).toBe("School")
			expect(w.data.Identity.Creation).toBe("School")
			local snap = w.last("EntrySnapshot")
			expect(snap.lineage).toBe(id)
			expect(snap.awakened).toBe(true)
			expect(#w.service:GetModifiers(w.player) > 0).toBe(true)
			pause()
			w.press("Awaken")
			expect(w.data.Identity.Lineage).toBe(id)
			expect(w.last("EntrySnapshot").awakened).toBe(false)
			-- a reconnect after the press: still the same, straight to the school step
			w.load()
			expect(w.data.Identity.Lineage).toBe(id)
			expect(w.player:GetAttribute("Creation")).toBe("School")
			expect(#w.saves).toBe(1)
			expect(w.done.count).toBe(0)
			resetFlags()
		end)

		it("an unconfirmed save is never revealed; the press retries the save, not the roll", function()
			setFlags(true, true)
			local w = world({ saveResult = false })
			w.load()
			local id = w.data.Identity.Lineage
			expect(id ~= "").toBe(true)
			w.press("Awaken")
			expect(w.player:GetAttribute("Lineage")).toBeNil()
			expect(w.data.Identity.Creation).toBe("Awaken")
			expect(#w.saves).toBe(2)
			w.saveOk.value = true
			pause()
			w.press("Awaken")
			expect(w.player:GetAttribute("Lineage")).toBe(id)
			expect(w.data.Identity.Lineage).toBe(id)
			expect(#w.saves).toBe(3)
			resetFlags()
		end)

		it("bad requests change nothing (type, unknown action, rate limit)", function()
			setFlags(true, true)
			local w = world()
			w.load()
			local sent = #w.net.sent
			w.press(nil)
			w.press(5)
			w.press("Reroll")
			w.press({ "Awaken" })
			expect(#w.net.sent).toBe(sent)
			expect(w.player:GetAttribute("Lineage")).toBeNil()
			resetFlags()
		end)

		it("the school step: choosing the School Starter finishes creation (once)", function()
			setFlags(true, true)
			local w = world()
			w.load()
			w.press("Awaken")
			expect(w.data.Identity.Creation).toBe("School")
			w.school("Frost")
			expect(w.data.Identity.Creation).toBe("Done")
			expect(w.player:GetAttribute("Creation")).toBe("Done")
			expect(w.done.count).toBe(1)
			expect(w.service:CreationPending(w.player)).toBe(false)
			w.school("Fire")
			expect(w.done.count).toBe(1)
			resetFlags()
		end)

		it("without a school step (learning off or a school known) the press finishes creation", function()
			setFlags(true, nil)
			local w = world()
			w.load()
			w.press("Awaken")
			expect(w.data.Identity.Creation).toBe("Done")
			expect(w.done.count).toBe(1)
			resetFlags()
			setFlags(true, true)
			local known = world({ starter = "Storm" })
			known.load()
			known.press("Awaken")
			expect(known.data.Identity.Creation).toBe("Done")
			resetFlags()
		end)

		it("an existing character (v35 Done) loads straight in: revealed, no roll, no save", function()
			setFlags(true, true)
			local data = Saves.ByVersion[35]()
			local w = world({ data = data })
			w.load()
			expect(w.player:GetAttribute("Lineage")).toBe(data.Identity.Lineage)
			expect(w.player:GetAttribute("Creation")).toBe("Done")
			expect(#w.saves).toBe(0)
			expect(w.service:CreationPending(w.player)).toBe(false)
			expect(w.done.count).toBe(0)
			resetFlags()
		end)
	end)

	describe("0.48 Entry | TutorialService: the prologue waits for a finished creation", function()
		local function tutorial(pending: { value: boolean }, entryApi: boolean)
			local env, fakes = Services.engine(Runtime)
			local net = Services.net()
			local player = Services.player(49, fakes.Players)
			player.Character = { Name = "char" }
			table.insert(fakes.Players.list, player)
			local data: any = {
				Gold = 0,
				Stats = { Raids = 0 },
				Stash = {},
				StashSlots = 10,
				Receipts = {},
				Onboarding = { Done = {}, Skipped = false },
			}
			local hooks: { [string]: any } = {}
			local function hook(name: string)
				return function(_, callback)
					hooks[name] = callback
				end
			end
			local identity: any = { OnChanged = hook("Identity") }
			if entryApi then
				identity.CreationPending = function()
					return pending.value
				end
				identity.OnCreationDone = hook("Created")
			end
			local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/TutorialService", env, {
				Net = net,
				FeatureFlags = FeatureFlags,
				PlaceInfo = {
					kind = function()
						return "Tavern"
					end,
				},
			})
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
					OnLoaded = hook("Loaded"),
				},
				OnboardingService = { OnSkipped = hook("Skipped") },
				SpellService = { OnCastAccepted = hook("Cast") },
				CombatService = { OnDamaged = hook("Damaged"), OnHealed = hook("Healed") },
				InventoryService = { OnEquippedChanged = hook("Equipped"), OnEquipPreviewed = hook("Previewed") },
				RaidService = {
					OnRunStarted = hook("RunStarted"),
					OnRunEnded = hook("RunEnded"),
					OnSettle = function() end,
				},
				ReceiptService = {},
				SpellbookService = {
					OnSchoolChosen = hook("School"),
					GetStarter = function()
						return ""
					end,
				},
				IdentityService = identity,
			})
			service:Start()
			return { service = service, data = data, player = player, hooks = hooks }
		end
		local function flags(on: boolean)
			FeatureFlags._set("Onboarding", on)
			FeatureFlags._set("Prologue048", on)
		end

		it("creation pending at load: no tutorial, no prologue; it starts when creation ends", function()
			flags(true)
			local pending = { value = true }
			local t = tutorial(pending, true)
			t.hooks.Loaded(t.player, t.data)
			expect(t.data.Onboarding.Tutorial).toBeNil()
			expect(t.service:PrologueStage(t.player)).toBeNil()
			pending.value = false
			t.hooks.Created(t.player)
			expect(t.data.Onboarding.Tutorial ~= nil).toBe(true)
			expect(t.service:PrologueStage(t.player)).toBe("Fight")
			-- a second creation-done (or a later one) does not start it again
			local state = t.data.Onboarding.Tutorial
			t.hooks.Created(t.player)
			expect(t.data.Onboarding.Tutorial).toBe(state)
			flags(nil :: any)
		end)

		it("creation already done (or Entry048 off): the tutorial starts at load as before", function()
			flags(true)
			local t = tutorial({ value = false }, true)
			t.hooks.Loaded(t.player, t.data)
			expect(t.service:PrologueStage(t.player)).toBe("Fight")
			local old = tutorial({ value = true }, false) -- an owner without the 0.48 API
			old.hooks.Loaded(old.player, old.data)
			expect(old.service:PrologueStage(old.player)).toBe("Fight")
			flags(nil :: any)
		end)
	end)

	describe("0.48 Entry | text and wiring", function()
		it("every school has a playstyle and characteristics; every preview lists its starter first", function()
			for _, school in SchoolStudyConfig.Schools do
				expect(Strings.en[`Ui.Entry.School.{school.id}.Playstyle`] ~= nil).toBe(true)
				expect(Strings.en[`Ui.Entry.School.{school.id}.Traits`] ~= nil).toBe(true)
				local list = EntryRules.schoolSpells(school.id, school.starter, Spells)
				expect(list[1]).toBe(school.starter)
				expect(#list >= 2 and #list <= 4).toBe(true)
				for _, id in list do
					expect(Spells[id].element).toBe(school.id)
				end
			end
		end)
		it("the entry remotes are declared under 0.48 Entry; the station opens Character > Lineage", function()
			local net = fs.readFile("src/shared/Net.luau")
			expect(string.find(net, '"RequestEntry"', 1, true) ~= nil).toBe(true)
			expect(string.find(net, '"EntrySnapshot"', 1, true) ~= nil).toBe(true)
			local menu = fs.readFile("src/client/Controllers/Tavern/MainMenuController.luau")
			expect(string.find(menu, 'Nav.open("Character", "Lineage")', 1, true) ~= nil).toBe(true)
			local builder = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			expect(string.find(builder, '"LineageService"', 1, true) ~= nil).toBe(true)
		end)
		it("flag off (Release): no menu, no station, no lineage slot strip, no entry remote", function()
			local function after(source: string, anchor: string, guard: string, within: number): boolean
				local at = string.find(source, anchor, 1, true)
				local found = at and string.find(source, guard, at, true)
				return found ~= nil and at ~= nil and found - at < within
			end
			local menu = fs.readFile("src/client/Controllers/Tavern/MainMenuController.luau")
			expect(after(menu, "function MainMenuController:Start()", "if not on() then", 60)).toBe(true)
			local builder = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			expect(after(builder, 'FeatureFlags.isEnabled("Entry048") and', '"LineageService"', 400)).toBe(true)
			local sections = fs.readFile("src/client/Util/MenuSections046.luau")
			local _, uses = string.gsub(sections, "slotStrip%(kit, s%)", "")
			expect(uses).toBe(1)
			expect(after(sections, "if entryOn() then", "slotStrip(kit, s)", 400)).toBe(true)
			local identity = fs.readFile("src/server/Services/Common/IdentityService.luau")
			expect(after(identity, "-- 0.48 Entry048 (flag read at boot", 'Net.get("RequestEntry")', 120)).toBe(true)
		end)
		it("the client flow never asks the server to roll: only View and Awaken exist", function()
			for _, path in
				{
					"src/client/Controllers/Tavern/MainMenuController.luau",
					"src/client/Controllers/Tavern/AwakeningController.luau",
					"src/client/Controllers/Tavern/CharacterSelectController.luau",
					"src/client/Controllers/Tavern/SchoolSelectController.luau",
				}
			do
				local source = fs.readFile(path)
				for action in string.gmatch(source, 'RequestEntry"%):FireServer%("(%w+)"') do
					expect(action == "View" or action == "Awaken").toBe(true)
				end
				expect(string.find(source, "RequestLineageRoll", 1, true)).toBeNil()
			end
		end)
	end)
end
