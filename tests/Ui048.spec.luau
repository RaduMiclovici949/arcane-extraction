--!strict
-- 0.48 WP08 Unified UI (Ui048; PX02-67..76, PX06-21..30; seams PX01-17,
-- PX04-41 / 42, PX05-44). docs/audits/0.48/UI.md.
--   * every existing menu tab sits in exactly one of the eight groups, and
--     every client surface (screen / station window / action / touch
--     button) is in the interface register (tools/audit/screens048.json)
--   * Back / context restore, modal discipline, interruption and the one
--     foreground layer are pure rules (Shared/Util/UiRules)
--   * ordinary toasts wait during the protected opening; critical and
--     action notices still show
--   * lineage / Path identity comes before any number
--   * "Claim + start again" sends exactly the server calls of the old flow
--   * the minimal HUD and the run column never overlap
--   * flag off: inert

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local serde = require("@lune/serde")
	local Shared = "ReplicatedStorage/Shared/"
	local UiRules = Runtime.require(Shared .. "Util/UiRules")
	local NoticeRules = Runtime.require(Shared .. "Util/NoticeRules")
	local MenuGroups = Runtime.require(Shared .. "Config/MenuGroups048")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Paths = Runtime.require(Shared .. "Config/Paths")
	local IdentityLore = Runtime.require(Shared .. "Config/IdentityLore047")
	local Settings = Runtime.require(Shared .. "Config/Settings")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Features = Runtime.require(Shared .. "Config/Features")

	local MENU = "src/client/Controllers/Common/MenuController.luau"
	local menuSource = fs.readFile(MENU)
	local sectionsSource = menuSource .. fs.readFile("src/client/Util/MenuSections046.luau")
	-- every client file that supplies book pages through Util/MenuPages
	local pagesSource = ""
	for _, folder in { "src/client/Controllers/Common", "src/client/Controllers/Tavern", "src/client/Util" } do
		for _, name in fs.readDir(folder) do
			if string.sub(name, -5) == ".luau" then
				pagesSource ..= fs.readFile(`{folder}/{name}`)
			end
		end
	end

	local function menuOrder(): { string }
		local block = string.match(menuSource, "local order = (%b{})") :: string
		local out = {}
		for tab in string.gmatch(block, '"(%a+)"') do
			table.insert(out, tab)
		end
		return out
	end

	local function luauFiles(dir: string, out: { string }): { string }
		for _, name in fs.readDir(dir) do
			local path = `{dir}/{name}`
			if fs.isDir(path) then
				luauFiles(path, out)
			elseif string.sub(name, -5) == ".luau" then
				table.insert(out, path)
			end
		end
		return out
	end

	describe("0.48 WP08 + redesign | the menu book (PX06-21, PX02-71; founder reassessment)", function()
		it("has seven destinations in order, each with at most four sections", function()
			local ids = {}
			for _, group in MenuGroups.Groups do
				table.insert(ids, group.id)
				expect(#group.tabs <= 4).toBe(true)
			end
			expect(table.concat(ids, ",")).toBe("Journal,Character,Spells,Items,World,Social,Settings")
			expect(MenuGroups.Landing.destination).toBe("Journal")
			expect(MenuGroups.Landing.section).toBe("Goals")
		end)

		it("every inherited page is drawn by exactly one section, and every part exists", function()
			local UiRules = Runtime.require(Shared .. "Util/UiRules")
			local order = menuOrder()
			expect(#order >= 18).toBe(true)
			local drawn: { [string]: number } = {}
			for _, group in MenuGroups.Groups do
				for _, tab in group.tabs do
					for _, part in UiRules.parts(tab) do
						drawn[part] = (drawn[part] or 0) + 1
						-- drawn by MenuController / MenuSections046, or supplied by a
						-- controller through Util/MenuPages (founder amendment)
						local defined = string.find(sectionsSource, `sections.{part} = function`, 1, true) ~= nil
							or string.find(pagesSource, `MenuPages.register("{part}"`, 1, true) ~= nil
						expect(`{part}:{defined}`).toBe(`{part}:true`)
					end
				end
			end
			-- the inherited Identity page is drawn as Overview / Lineage / Paths
			drawn.Identity = if drawn.IdentityOverview and drawn.IdentityLineage and drawn.IdentityPaths then 1 else 0
			for _, tab in order do
				expect(`{tab}:{drawn[tab] or 0}`).toBe(`{tab}:1`)
			end
		end)

		it("a section made of several pages heads each part", function()
			for section, parts in MenuGroups.Parts do
				if #parts > 1 then
					for _, part in parts do
						expect(`{section}.{part}:{Strings.en[`Ui.Menu048.Part.{part}`] ~= nil}`).toBe(
							`{section}.{part}:true`
						)
					end
				end
			end
		end)

		it("the book draws a rail, a where-am-I title and kit pages; Nav opens any page", function()
			expect(string.find(menuSource, 'railFrame.Name = "Rail"', 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, '"Ui.Menu048.Where"', 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, "kit = MenuKit.new(list, touch)", 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, "Nav.setHandler(", 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, "GuideController:MenuGoals(kit)", 1, true) ~= nil).toBe(true)
		end)

		it("every group, tab and action has player text", function()
			for _, group in MenuGroups.Groups do
				expect(Strings.en[`Ui.Menu048.Group.{group.id}`] ~= nil).toBe(true)
				for _, tab in group.tabs do
					expect(Strings.en[`Ui.Menu048.Tab.{tab}`] ~= nil).toBe(true)
				end
				for _, action in group.actions do
					expect(Strings.en[`Ui.Menu048.Action.{action}`] ~= nil).toBe(true)
				end
			end
		end)

		it("shows only live entries; Settings always; actions only while their surface is live", function()
			local views = UiRules.groups({ Quests = true, Grimoire = true })
			local ids = {}
			for _, view in views do
				table.insert(ids, view.id)
			end
			expect(table.concat(ids, ",")).toBe("Journal,World,Settings")
			expect(UiRules.groupOf("Grimoire")).toBe("World")
			expect(UiRules.groupOf("Stats")).toBe("Character")
			expect(UiRules.groupOf("Nope")).toBe(nil)
			local withGuide = UiRules.groups({ Quests = true, Guide = true })
			-- Goals comes first when live; here only Quests and the Guide action
			expect(table.concat(withGuide[1].entries, ",")).toBe("Quests,Guide")
			expect(UiRules.isAction("Guide")).toBe(true)
			expect(UiRules.isAction("Quests")).toBe(false)
		end)

		it("hub-only tabs say why on an expedition; flag-gated features are never teased", function()
			expect(table.concat(UiRules.hubOnlyIn("Spells"), ",")).toBe("Spellbook")
			expect(table.concat(UiRules.hubOnlyIn("World"), ",")).toBe("Directory")
			expect(#UiRules.hubOnlyIn("Items")).toBe(0) -- Market / Shop are flag-gated: hidden
			expect(Strings.en["Ui.Menu048.HubOnly"] ~= nil and Strings.en["Ui.Menu048.Unavailable"] ~= nil).toBe(true)
			expect(string.find(menuSource, 'PlaceInfo.kind() == "Map"', 1, true) ~= nil).toBe(true)
		end)

		it("the actions open existing surfaces only (stat sheet, guide browse, recovery timers)", function()
			expect(string.find(menuSource, 'Net.get("RequestStatSheet"):FireServer()', 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, "GuideController:OpenBrowse()", 1, true) ~= nil).toBe(true)
			expect(string.find(menuSource, "RecoveryController:Toggle()", 1, true) ~= nil).toBe(true)
			local guide = fs.readFile("src/client/Controllers/Common/GuideController.luau")
			expect(string.find(guide, "function GuideController:OpenBrowse()", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | interface register (PX06-30)", function()
		local register = serde.decode("json", fs.readFile("tools/audit/screens048.json"))

		it("every client screen, station window and touch button has a register row with a group", function()
			local missing = {}
			for _, path in luauFiles("src/client", {}) do
				local source = fs.readFile(path)
				for _, spec in
					{
						{ "screen", 'Ui%.screen%(%s*"([^"]+)"' },
						{ "window", 'stations:window%(%s*"([^"]+)"' },
						{ "window", 'stationType%s*=%s*"([^"]+)"' },
						{ "touch", 'TouchActions%.bind%(%s*"([^"]+)"' },
					}
				do
					for name in string.gmatch(source, spec[2]) do
						local row = register.surfaces[`{spec[1]}:{name}`]
						if not row or not table.find(register.groups, row.group) then
							table.insert(missing, `{spec[1]}:{name} ({path})`)
						end
					end
				end
			end
			expect(table.concat(missing, "\n")).toBe("")
		end)

		it("every menu tab is a register row and all 43 inherited screens are mapped", function()
			for _, group in MenuGroups.Groups do
				for _, tab in group.tabs do
					expect(register.surfaces[`tab:{tab}`] ~= nil).toBe(true)
				end
			end
			expect(#register.inherited).toBe(43)
			for _, row in register.inherited do
				expect(#row.surfaces > 0).toBe(true)
				for _, id in row.surfaces do
					expect(`{row.id}:{register.surfaces[id] ~= nil}`).toBe(`{row.id}:true`)
				end
			end
		end)
	end)

	describe("0.48 WP08 | Back and context restore (PX06-23, PX06-24)", function()
		it("Back returns to the previous tab, skips ones that went away, and closes when empty", function()
			local nav = UiRules.newNav()
			UiRules.go(nav, "Quests")
			UiRules.go(nav, "Grimoire")
			UiRules.go(nav, "Market")
			expect(UiRules.back(nav, { Quests = true, Grimoire = true, Market = true })).toBe("Grimoire")
			-- Quests' snapshot went away: Back skips it, then nothing is left
			expect(UiRules.back(nav, { Grimoire = true })).toBe(nil)
		end)

		it("does not stack repeats and caps the history", function()
			local nav = UiRules.newNav()
			UiRules.go(nav, "Quests")
			UiRules.go(nav, "Quests")
			expect(#nav.stack).toBe(0)
			for i = 1, 30 do
				UiRules.go(nav, if i % 2 == 0 then "Quests" else "Atlas")
			end
			expect(#nav.stack).toBe(UiRules.MAX_BACK)
		end)

		it("a group reopens on its last tab while it is still available", function()
			local nav = UiRules.newNav()
			UiRules.go(nav, "Atlas")
			UiRules.go(nav, "Grimoire")
			local views = UiRules.groups({ Quests = true, Atlas = true, Grimoire = true })
			local world = views[2]
			expect(world.id).toBe("World")
			expect(UiRules.entryFor(nav, world)).toBe("Grimoire")
			local withoutGrimoire = UiRules.groups({ Atlas = true })[1]
			expect(UiRules.entryFor(nav, withoutGrimoire)).toBe("Atlas")
		end)

		it("restores the scroll offset, clamped to the list's current length", function()
			expect(UiRules.restoreScroll(300, 1000, 400)).toBe(300)
			expect(UiRules.restoreScroll(900, 1000, 400)).toBe(600)
			expect(UiRules.restoreScroll(300, 200, 400)).toBe(0)
			expect(UiRules.restoreScroll(nil, 1000, 400)).toBe(0)
			expect(UiRules.restoreScroll(0 / 0, 1000, 400)).toBe(0)
		end)
	end)

	describe("0.48 WP08 | modal discipline and interruption (PX06-25, PX06-29)", function()
		it("one modal at a time: opening another returns the one to close", function()
			local m = UiRules.newModals()
			expect(UiRules.openModal(m, "Menu", "menu", false)).toBe(nil)
			expect(UiRules.openModal(m, "Station:Stash", "station", true)).toBe("Menu")
			expect(UiRules.openModal(m, "Station:Stash", "station", true)).toBe(nil)
			UiRules.closeModal(m, "Menu") -- not the open one: no effect
			expect(m.open.name).toBe("Station:Stash")
			UiRules.closeModal(m, "Station:Stash")
			expect(m.open).toBe(nil)
		end)

		it("death, teleport and run end close everything; a state change closes only transactions", function()
			for _, event in { "Death", "Teleport", "RunEnd" } do
				expect(UiRules.closesOn(event, "menu", false)).toBe(true)
				expect(UiRules.closesOn(event, "sheet", false)).toBe(true)
			end
			expect(UiRules.closesOn("StateChange", "station", false)).toBe(true)
			expect(UiRules.closesOn("StateChange", "menu", true)).toBe(true)
			expect(UiRules.closesOn("StateChange", "menu", false)).toBe(false)
			expect(UiRules.closesOn("StateChange", "sheet", false)).toBe(false)
			expect(UiRules.transactionalTab("Market")).toBe(true)
			expect(UiRules.transactionalTab("Settings")).toBe(false)
			expect(UiRules.transactionalTab(nil)).toBe(false)
		end)

		it("every station window, the menu and the sheets use Util/Modal", function()
			local stations = fs.readFile("src/client/Util/Stations.luau")
			expect(string.find(stations, "Modal.opened(`Station:{stationType}`)", 1, true) ~= nil).toBe(true)
			expect(string.find(stations, "Modal.register(`Station:{stationType}`", 1, true) ~= nil).toBe(true)
			for path, name in
				{
					[MENU] = '"Menu"',
					["src/client/Controllers/Common/StatSheetController.luau"] = '"StatSheet"',
					["src/client/Controllers/Common/RecoveryController.luau"] = '"RecoveryStatus"',
					["src/client/Controllers/Common/GuideController.luau"] = '"GuideWindow"',
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, `Modal.register({name}`, 1, true) ~= nil).toBe(true)
				expect(string.find(source, `Modal.opened({name})`, 1, true) ~= nil).toBe(true)
			end
		end)
	end)

	describe("0.48 WP08 | one foreground card (seam 4: guide / tutorial / discovery)", function()
		it("only the highest layer that wants to show is allowed", function()
			expect(UiRules.foreground({})).toBe(nil)
			expect(UiRules.foreground({ Guide = true, Hint = true })).toBe("Hint")
			expect(UiRules.foreground({ Guide = true, Hint = true, Tutorial = true })).toBe("Tutorial")
			expect(UiRules.foreground({ Tutorial = true, Safety = true })).toBe("Safety")
			expect(UiRules.foreground({ Goal = true, Modal = true })).toBe("Modal")
			expect(UiRules.foreground({ Tutorial = true, Modal = true })).toBe("Tutorial")
			expect(UiRules.foreground({ Guide = false, Goal = true })).toBe("Goal")
		end)

		it("the guide card, tutorial panel, discovery card and goal banner all ask the arbiter", function()
			for path, layer in
				{
					["src/client/Controllers/Common/GuideController.luau"] = '"Guide"',
					["src/client/Controllers/Common/TutorialController.luau"] = '"Tutorial"',
					["src/client/Controllers/Common/OnboardingController.luau"] = '"Goal"',
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, `Foreground.want({layer}`, 1, true) ~= nil).toBe(true)
				expect(string.find(source, `Foreground.allowed({layer})`, 1, true) ~= nil).toBe(true)
			end
			local discovery = fs.readFile("src/client/Controllers/Common/DiscoveryController.luau")
			expect(string.find(discovery, 'then "Safety" else "Hint"', 1, true) ~= nil).toBe(true)
			expect(string.find(discovery, "Foreground.want(layer, true)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | notices during the protected opening (PX01-17)", function()
		it("holds reward, info and ambient while quiet; critical and action still show", function()
			local s = NoticeRules.new()
			expect(NoticeRules.push(s, NoticeRules.make("watch out", "info", { priority = "critical" }, 0), 0)).toBe(
				"show"
			)
			expect(NoticeRules.push(s, NoticeRules.make("refused", "bad", nil, 0), 0)).toBe("show")
			NoticeRules.push(s, NoticeRules.make("+5 gold", "good", nil, 0), 0)
			NoticeRules.push(s, NoticeRules.make("update", "info", nil, 0), 0)
			NoticeRules.push(s, NoticeRules.make("tip", "info", { priority = "ambient" }, 0), 0)
			expect(#NoticeRules.take(s, 1, 3, false, true)).toBe(0)
			expect(#s.queue).toBe(3)
			-- the opening ended: they show (newest budget first), none late
			local shown = NoticeRules.take(s, 2, 3, false, false)
			expect(#shown).toBe(3)
			expect(shown[1].text).toBe("+5 gold")
		end)

		it("a notice that expired while held is dropped, never shown late", function()
			local s = NoticeRules.new()
			NoticeRules.push(s, NoticeRules.make("tip", "info", { priority = "ambient" }, 0), 0)
			expect(#NoticeRules.take(s, 5, 3, false, true)).toBe(0)
			expect(#NoticeRules.take(s, NoticeRules.TTL.ambient + 1, 3, false, false)).toBe(0)
			expect(#s.queue).toBe(0)
		end)

		it("without quiet the combat rule is unchanged", function()
			local n = NoticeRules.make("loot", "good", nil, 0)
			expect(NoticeRules.held(n, true, nil)).toBe(false)
			expect(NoticeRules.held(NoticeRules.make("u", "info", nil, 0), true, nil)).toBe(true)
			expect(NoticeRules.held(n, false, true)).toBe(true)
		end)

		it("NotifyController reads the Prologue attribute", function()
			local source = fs.readFile("src/client/Controllers/Common/NotifyController.luau")
			expect(string.find(source, 'GetAttribute("Prologue") ~= nil', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | identity before numbers (PX04-41, PX04-42)", function()
		it("lineage name, look and lore, then the Path and its playstyle, in that order", function()
			local lineage = Lineages.List[1]
			local path = Paths.List[1]
			local lines = UiRules.identityLines(lineage.id, path.id)
			local keys = {}
			for _, line in lines do
				table.insert(keys, line.key)
			end
			expect(table.concat(keys, ",")).toBe(
				"Ui.Identity048.Lineage,Ui.Identity048.Look,Ui.Identity048.Lore,Ui.Identity048.Path,Ui.Identity048.PathLore"
			)
			expect(lines[1].args.name).toBe(lineage.displayName)
			expect(lines[3].args.text).toBe(IdentityLore.Lineages[lineage.id].lore)
			for _, key in keys do
				expect(Strings.en[key] ~= nil).toBe(true)
			end
		end)

		it("every lineage has a look line and every Path a one-sentence playstyle, without design notes", function()
			for _, lineage in Lineages.List do
				local look = UiRules.appearance(IdentityLore.Lineages[lineage.id].art) :: string
				expect(look ~= nil).toBe(true)
				local lower = string.lower(look)
				expect(string.find(lower, "distinct from", 1, true)).toBe(nil)
				expect(string.find(lower, ", no ", 1, true)).toBe(nil)
				expect(string.find(lower, ", not ", 1, true)).toBe(nil)
			end
			for _, path in Paths.List do
				local style = UiRules.playstyle(IdentityLore.Paths[path.id].use) :: string
				expect(style ~= nil).toBe(true)
				expect(string.find(style, ";", 1, true)).toBe(nil)
				expect(string.find(string.lower(style), "test ", 1, true)).toBe(nil)
			end
			expect(UiRules.appearance("Solar disk motifs and heated amber metal, not white holy wings.")).toBe(
				"Solar disk motifs and heated amber metal."
			)
			expect(UiRules.playstyle("Fast; test this")).toBe("Fast.")
		end)

		it("no Path yet says so; unknown ids give nothing", function()
			local lines = UiRules.identityLines(Lineages.List[1].id, nil)
			expect(lines[#lines].key).toBe("Ui.Identity048.NoPath")
			expect(#UiRules.identityLines("NotALineage", "NotAPath")).toBe(0)
			expect(#UiRules.identityLines(nil, nil)).toBe(0)
		end)

		it("the stat sheet, the identity tab and the reveal render the lines before the numbers", function()
			local sheet = fs.readFile("src/client/Controllers/Common/StatSheetController.luau")
			local a = string.find(sheet, "UiRules.identityLines", 1, true) :: number
			local b = string.find(sheet, "wrappedRow(numbers, -9)", 1, true) :: number
			expect(a ~= nil and b ~= nil and a < b).toBe(true)
			local tab = fs.readFile("src/client/Util/MenuSections046.luau")
			local c = string.find(tab, "UiRules.identityLines", 1, true) :: number
			local d = string.find(tab, "Now: {statLine", 1, true) :: number
			expect(c ~= nil and d ~= nil and c < d).toBe(true)
			local reveal = fs.readFile("src/client/Controllers/Common/IdentityController.luau")
			expect(string.find(reveal, "UiRules.playstyle(lore.use)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | crafting steps (PX05-44, PX06-27)", function()
		it("Claim + start again sends exactly the old two-click flow's calls, in order", function()
			local job = { recipe = "R1", endsAt = 10 }
			local actions = UiRules.craftActions("Workshop", job, 11, { "R1", "R2" })
			expect(#actions).toBe(2)
			local claim, again = actions[1], actions[2]
			expect(claim.id).toBe("Claim")
			expect(again.id).toBe("ClaimAgain")
			-- the old flow: click Claim (RequestCraftClaim), then find the recipe and click Start (RequestCraft)
			local old = {
				{ remote = "RequestCraftClaim", args = { "Workshop" } },
				{ remote = "RequestCraft", args = { "R1" } },
			}
			expect(#again.calls).toBe(#old)
			for i, call in old do
				expect(again.calls[i].remote).toBe(call.remote)
				expect(again.calls[i].args[1]).toBe(call.args[1])
				expect(#again.calls[i].args).toBe(1)
			end
		end)

		it("nothing before the timer ends; no restart for a recipe not made here", function()
			expect(#UiRules.craftActions("Workshop", { recipe = "R1", endsAt = 10 }, 9, { "R1" })).toBe(0)
			expect(#UiRules.craftActions(nil, { recipe = "R1", endsAt = 10 }, 11, { "R1" })).toBe(0)
			expect(#UiRules.craftActions("Workshop", nil, 11, { "R1" })).toBe(0)
			local only = UiRules.craftActions("Workshop", { recipe = "Gone", endsAt = 10 }, 11, { "R1" })
			expect(#only).toBe(1)
			expect(only[1].id).toBe("Claim")
		end)

		it("each row names why it can't start: busy station, then the first missing need", function()
			expect(UiRules.craftReason(nil, true).key).toBe("Ui.Craft048.Busy")
			local status = {
				ready = false,
				needs = { { name = "Ash", have = 3, need = 2 }, { name = "Iron", have = 1, need = 4 } },
			}
			local reason = UiRules.craftReason(status, false)
			expect(reason.key).toBe("Ui.Craft048.Missing")
			expect(reason.args.name).toBe("Iron")
			expect(UiRules.craftReason({ ready = true, needs = {} }, false)).toBe(nil)
			expect(Strings.en["Ui.Craft048.Missing"] ~= nil).toBe(true)
		end)

		it("the window keeps recipes, costs, timers and the server calls (no new remote, no bypass)", function()
			local source = fs.readFile("src/client/Util/CraftingWindow.luau")
			expect(string.find(source, 'Net.get("RequestCraft"):FireServer(id)', 1, true) ~= nil).toBe(true)
			expect(string.find(source, 'Net.get("RequestCraftClaim"):FireServer(claimFacility)', 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(source, "Net.get(call.remote):FireServer(table.unpack(call.args))", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(source, "ReleaseGates.recipeLive(id, recipe)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | HUD (PX02-67, 68, 74, 75)", function()
		local hub = { inRun = false, extracting = false, red = false, event = false }
		local run = { inRun = true, extracting = true, red = true, event = true }

		it("minimal default: vitals, spell bar, navigation, one objective; no level line or bag list", function()
			local view = UiRules.hud("Minimal", hub)
			for _, key in { "Vitals", "Hotbar", "Navigation", "Objective" } do
				expect(view[key]).toBe(true)
			end
			expect(view.Level).toBe(false)
			expect(view.BagList).toBe(false)
			expect(view.RunState).toBe(false)
			expect(Settings.Prefs.HudDetail.default).toBe("Minimal")
		end)

		it("the context layer appears only when it matters", function()
			local view = UiRules.hud("Minimal", run)
			expect(view.RunState and view.Wanted and view.Extraction and view.Event).toBe(true)
			expect(view.EventDetail).toBe(false)
			local calm = UiRules.hud("Minimal", { inRun = true, extracting = false, red = false, event = false })
			expect(calm.Wanted or calm.Extraction or calm.Event).toBe(false)
			expect(
				UiRules.hud(
					"Minimal",
					{ inRun = true, extracting = false, red = false, event = false, expanded = true }
				).BagList
			).toBe(true)
		end)

		it("detailed is opt-in and adds the level line, bag list and event details", function()
			local view = UiRules.hud("Detailed", run)
			expect(view.Level and view.BagList and view.EventDetail).toBe(true)
		end)

		it("the run column never overlaps: panel, district line, session line on any screen", function()
			local p = UiRules.RUN_PANEL
			for _, showBag in { true, false } do
				for _, touch in { true, false } do
					for height = 320, 1200, 40 do
						local layout = UiRules.runLayout(showBag, height, touch)
						local panelBottom = p.y + layout.panelHeight
						expect(layout.districtY >= panelBottom).toBe(true)
						local s = layout.session
						local below = s.y >= layout.districtY + 48
						local beside = s.x >= p.x + p.width
						expect(below or beside).toBe(true)
						if touch and height < UiRules.SHORT_SCREEN and below then
							expect(s.y + 40 <= height - UiRules.THUMB_ZONE).toBe(true)
						end
					end
				end
			end
		end)
	end)

	describe("0.48 WP08 | readability (PX02-73)", function()
		it("every text colour of the shared look reads on the panel colour (WCAG AA)", function()
			local source = fs.readFile("src/client/Util/Ui.luau")
			local base = string.match(source, "local BASE_COLORS = table%.freeze(%b())") :: string
			local colors: { [string]: { number } } = {}
			for name, r, g, b in string.gmatch(base, "(%a+) = Color3%.fromRGB%((%d+), (%d+), (%d+)%)") do
				colors[name] = { tonumber(r) :: number, tonumber(g) :: number, tonumber(b) :: number }
			end
			expect(colors.Panel ~= nil).toBe(true)
			-- text colours sit on panels and on rows / buttons (PanelLight); the
			-- Ghost / Red state colours only label the run HUD panel (Panel)
			for _, name in { "Text", "Muted", "Good", "Bad", "Info", "Gold", "Ghost", "Red" } do
				local backs = if name == "Ghost" or name == "Red" then { "Panel" } else { "Panel", "PanelLight" }
				for _, back in backs do
					local ratio = UiRules.contrast(colors[name], colors[back])
					expect(`{name} on {back}: {ratio >= UiRules.MIN_CONTRAST}`).toBe(`{name} on {back}: true`)
				end
			end
		end)

		it("selection never relies on colour alone in the grouped menu", function()
			expect(string.find(menuSource, "if selected then `> {text}` else text", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP08 | flag off", function()
		it("Ui048 is off in Release and its pref is hidden while off", function()
			expect(Features.Flags.Ui048.default).toBe(false)
			expect(Settings.Prefs.HudDetail.flag).toBe("Ui048")
			FeatureFlags._set("Ui048", nil)
			expect(FeatureFlags.isEnabled("Ui048")).toBe(false)
			expect(SettingsRules.active(Settings.Prefs.HudDetail)).toBe(false)
			FeatureFlags._set("Ui048", true)
			expect(SettingsRules.active(Settings.Prefs.HudDetail)).toBe(true)
			FeatureFlags._set("Ui048", nil)
		end)

		it("every changed surface checks the flag; Modal / Foreground / Ui.fit are no-ops while off", function()
			for _, path in
				{
					MENU,
					"src/client/Controllers/Common/StatSheetController.luau",
					"src/client/Controllers/Common/RecoveryController.luau",
					"src/client/Controllers/Common/HudController.luau",
					"src/client/Controllers/Common/IdentityController.luau",
					"src/client/Controllers/Map/RunHudController.luau",
					"src/client/Util/CraftingWindow.luau",
					"src/client/Util/MenuSections046.luau",
					"src/client/Util/Modal.luau",
					"src/client/Util/Foreground.luau",
					"src/client/Util/Ui.luau",
				}
			do
				local source = fs.readFile(path)
				expect(`{path}:{string.find(source, 'isEnabled("Ui048")', 1, true) ~= nil}`).toBe(`{path}:true`)
			end
			-- flag off keeps the old touch buttons and the old menu strip
			local sheet = fs.readFile("src/client/Controllers/Common/StatSheetController.luau")
			expect(
				string.find(sheet, 'TouchActions.bind("StatSheet", "Stats", 40, onAction, Enum.KeyCode.K)', 1, true)
					~= nil
			).toBe(true)
			-- render draws the book only under Ui048 (the flag-off path keeps the old strip)
			local renderBody =
				string.match(menuSource, "\trender = function%(%)\n\t\tif ui048 then(.-)\n\t\t\treturn\n\t\tend")
			expect(renderBody ~= nil and string.find(renderBody :: string, "renderGrouped()", 1, true) ~= nil).toBe(
				true
			)
		end)

		it("keyboard: the tutorial and prologue give up selection under the book, which keeps it (founder)", function()
			local modal = fs.readFile("src/client/Util/Modal.luau")
			expect(string.find(modal, "function Modal.yieldSelection(root: Instance, own: string?)", 1, true) ~= nil).toBe(
				true
			)
			-- 0.48 final acceptance: the prologue / lesson card is itself a modal and keeps its own selection
			expect(
				string.find(
					fs.readFile("src/client/Controllers/Tavern/PrologueController.luau"),
					'Modal.yieldSelection(gui, "PrologueCard")',
					1,
					true
				) ~= nil
			).toBe(true)
			for _, path in
				{
					"src/client/Controllers/Common/TutorialController.luau",
					"src/client/Controllers/Tavern/PrologueController.luau",
				}
			do
				expect(string.find(fs.readFile(path), "Modal.yieldSelection(", 1, true) ~= nil).toBe(true)
			end
			expect(string.find(menuSource, "panel.SelectionGroup = true", 1, true) ~= nil).toBe(true)
			-- the selection marker is multi-byte: never inside a pattern class
			expect(string.find(menuSource, "[›", 1, true)).toBeNil()
			expect(string.find(menuSource, "local function plainLabel(text: string): string", 1, true) ~= nil).toBe(
				true
			)
		end)

		it("load-time snapshots reach their owners: the feedback observer starts after every other listener", function()
			-- Roblox gives events queued before any listener to the FIRST connection
			-- only; CraftFeedbackController sorts first, so it must StartAfter them
			local path = "src/client/Controllers/Common/CraftFeedbackController.luau"
			local source = fs.readFile(path)
			local block = string.match(source, "StartAfter = (.-)\n\n") :: string
			expect(block ~= nil).toBe(true)
			local watched: { string } = {}
			for remote in string.gmatch(source, 'Net%.get%("([%w_]+)"%)%.OnClientEvent:Connect') do
				table.insert(watched, remote)
			end
			for _, folder in { "Common", "Tavern", "Neighborhood", "Map" } do
				local dir = `src/client/Controllers/{folder}`
				for _, file in fs.readDir(dir) do
					local name = string.match(file, "^(.+)%.luau$")
					if name and name ~= "CraftFeedbackController" then
						local other = fs.readFile(`{dir}/{file}`)
						for _, remote in watched do
							if string.find(other, `Net.get("{remote}").OnClientEvent:Connect`, 1, true) then
								expect(`{name}:{tostring(string.find(block, `"{name}"`, 1, true) ~= nil)}`).toBe(
									`{name}:true`
								)
							end
						end
					end
				end
			end
		end)

		it("adds no remote (presentation only)", function()
			local net = fs.readFile("src/shared/Net.luau")
			local block = string.match(net, "%-%- 0%.48 Ui %(WP08%)(.-)%-%- 0%.48 Access") :: string
			expect(string.find(block, '"', 1, true)).toBe(nil)
		end)
	end)
end
