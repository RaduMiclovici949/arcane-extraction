--!strict
-- 0.47 H01: the accepted 0.46 staged tutorial, extended (not duplicated) with
-- the first-extraction Flood Bell (Bell), the wand comparison (Compare) and
-- the School Starter access (School). The 14 original steps keep their ids,
-- order, skip and crime lock (tests/Tutorial046 runs unchanged); every new
-- step completes only on its real server fact; the keepsake is paid once,
-- inside a real Waygate settlement, through ReceiptService.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Shared = "ReplicatedStorage/Shared/"
	local Tutorial = Runtime.require(Shared .. "Config/Tutorial")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Maps = Runtime.require(Shared .. "Config/Maps")
	local TutorialSteps = Runtime.require(Shared .. "Util/TutorialSteps")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Settlement = Runtime.require("ServerScriptService/Server/Util/Settlement")
	local Services = require("./lib/Services")

	local ORIGINAL = {
		"Move",
		"Cast",
		"Sprint",
		"Crouch",
		"Dodge",
		"Mana",
		"Attack",
		"Armor",
		"Expedition",
		"Heal",
		"Broom",
		"Loot",
		"Crime",
		"Extract",
	}
	local NEW = { "Bell", "Compare", "School" }

	local function doneAll(state: any, except: { string }, at: number)
		for _, step in Tutorial.Steps do
			if not table.find(except, step.id) then
				state.Steps[step.id] = at
			end
		end
	end

	describe("0.47 H01 | tutorial data: extended, not duplicated", function()
		it("the 14 original steps keep their ids and order; Extract stays last; 3 steps added", function()
			local seen = {}
			for _, step in Tutorial.Steps do
				if table.find(ORIGINAL, step.id) then
					table.insert(seen, step.id)
				end
			end
			expect(table.concat(seen, ",")).toBe(table.concat(ORIGINAL, ","))
			expect(#Tutorial.Steps).toBe(#ORIGINAL + #NEW)
			expect(Tutorial.Steps[#Tutorial.Steps].id).toBe("Extract")
			for _, id in NEW do
				local step = Tutorial.ById[id]
				expect(step ~= nil).toBe(true)
				expect(step.early).toBe(true) -- a real fact completes it whenever it happens
				expect(#(step.after or {}) > 0).toBe(true) -- shown at its point in the journey
				for _, before in step.after do
					expect(Tutorial.ById[before] ~= nil).toBe(true)
				end
			end
			-- the one tutorial: no second step list, no second tutorial service
			expect(fs.isFile("src/server/Services/Common/TutorialService.luau")).toBe(true)
			for _, folder in { "src/server/Services/Common", "src/server/Services/Map", "src/server/Services/Tavern" } do
				for _, name in fs.readDir(folder) do
					if name ~= "TutorialService.luau" and name ~= "OnboardingService.luau" then
						expect(string.find(string.lower(name), "tutorial", 1, true)).toBeNil()
					end
				end
			end
		end)
		it("Bell is the first-extraction keepsake: a real Waygate item, receipt-guarded", function()
			local bell = Tutorial.ById.Bell
			expect(bell.place).toBe("Map")
			expect(bell.target).toBe("Channel")
			expect(bell.ackAfter).toBeNil() -- no "Got it": only the settlement completes it
			local item = Items[Tutorial.FirstBank.item]
			expect(item ~= nil).toBe(true)
			expect(item.displayName).toBe("Flood Bell")
			expect(item.kind).toBe("Valuable")
			expect(Tutorial.FirstBank.receipt).toBe("tutorial:FloodBell")
			expect(Maps.ChannelSeconds).toBe(8)
		end)
		it("Compare and School point at real Tavern stations and the real comparison / choice", function()
			expect(Tutorial.ById.Compare.station).toBe("Stash")
			expect(Tutorial.ById.School.station).toBe("SchoolArchive")
			local stash = fs.readFile("src/client/Util/StashWindow.luau")
			expect(
				string.find(stash, 'Net.get("RequestEquipPreview"):FireServer(item.uid, template.kind, 1)', 1, true)
					~= nil
			).toBe(true)
			local archive = fs.readFile("src/client/Controllers/Tavern/SchoolArchiveController.luau")
			expect(string.find(archive, "RequestSchoolStarter", 1, true) ~= nil).toBe(true)
			local inventory = fs.readFile("src/server/Services/Common/InventoryService.luau")
			expect(string.find(inventory, "for _, callback in previewedCallbacks do", 1, true) ~= nil).toBe(true)
			local spellbook = fs.readFile("src/server/Services/Common/SpellbookService.luau")
			local committed = string.find(spellbook, 'if outcome ~= "committed" then', 1, true) :: number
			local fired = string.find(spellbook, "for _, callback in schoolChosenCallbacks do", 1, true) :: number
			expect(committed ~= nil and fired ~= nil and fired > committed).toBe(true) -- only after the commit
		end)
		it(
			"every new line is in Config/Strings (PC + touch); touch uses Ui buttons, never ContextActionService",
			function()
				for _, id in NEW do
					for _, part in { "Title", "Pc", "Touch" } do
						expect(Strings.en[`Tutorial.{id}.{part}`] ~= nil).toBe(true)
					end
				end
				for _, key in { "Source", "Banked", "BankedRecovery", "NotBanked", "NeedsWaygate", "Failed" } do
					expect(Strings.en[`Tutorial.Bell.{key}`] ~= nil).toBe(true)
				end
				for _, path in
					{
						"src/client/Controllers/Common/TutorialController.luau",
						"src/client/Util/StashWindow.luau",
						"src/client/Controllers/Tavern/SchoolArchiveController.luau",
					}
				do
					expect(string.find(fs.readFile(path), "ContextActionService", 1, true)).toBeNil()
				end
			end
		)
		it("MON.10 stays inside 3-5 minutes with the new steps", function()
			expect(TutorialSteps.totalEstimate()).toBeAtMost(Tutorial.TargetMax)
			expect(TutorialSteps.totalEstimate()).toBeAtLeast(Tutorial.TargetMin)
		end)
	end)

	describe("0.47 H01 | step machine (TutorialSteps)", function()
		it("Bell waits for the loot lesson and the Ghost-or-Red choice; Compare / School for the bell", function()
			local state = TutorialSteps.newState(0)
			doneAll(state, { "Loot", "Crime", "Extract", "Bell", "Compare", "School" }, 1)
			expect(TutorialSteps.view(state, "Map")).toBe("Loot")
			expect(TutorialSteps.view(state, "Hub")).toBe("Expedition") -- Compare / School not yet
			state.Steps.Loot = 2
			expect(TutorialSteps.view(state, "Map")).toBe("Crime")
			TutorialSteps.decide(state, "Legal", 3)
			expect(TutorialSteps.view(state, "Map")).toBe("Bell")
			expect(TutorialSteps.acknowledge(state, "Bell", "Map", 9999, 4)).toBe(false) -- never "Got it"
			expect(TutorialSteps.signal(state, "Banked", "Map", 5)).toBe("Bell")
			expect(TutorialSteps.view(state, "Map")).toBe("Extract")
			state.Steps.Extract = 6
			expect(TutorialSteps.view(state, "Hub")).toBe("Compare")
			expect(TutorialSteps.view(state, "Map")).toBeNil()
			expect(TutorialSteps.active(state, false)).toBe(true)
		end)
		it("each new step completes only on its own fact, early or with Got it after ackAfter", function()
			local state = TutorialSteps.newState(0)
			expect(TutorialSteps.signal(state, "CompareWand", "Hub", 1)).toBe("Compare") -- early
			expect(TutorialSteps.signal(state, "School", "Hub", 2)).toBe("School")
			expect(TutorialSteps.signal(state, "School", "Hub", 3)).toBeNil() -- once
			expect(state.Steps.Bell).toBeNil()
			local hub = TutorialSteps.newState(0)
			doneAll(hub, { "Compare", "School" }, 1)
			expect(TutorialSteps.view(hub, "Hub")).toBe("Compare")
			expect(TutorialSteps.acknowledge(hub, "Compare", "Hub", 5, 2)).toBe(false)
			expect(TutorialSteps.acknowledge(hub, "School", "Hub", 999, 2)).toBe(false) -- not shown yet
			expect(TutorialSteps.acknowledge(hub, "Compare", "Hub", Tutorial.ById.Compare.ackAfter, 3)).toBe(true)
			expect(TutorialSteps.acknowledge(hub, "School", "Hub", Tutorial.ById.School.ackAfter, 4)).toBe(true)
			expect(TutorialSteps.finished(hub)).toBe(true)
			expect(hub.DoneAt).toBe(4)
		end)
		it("FA-0.47-16: a step whose feature flag is off is passed, never shown; on = untouched", function()
			expect(Tutorial.ById.School.flag).toBe("SpellLearning047")
			local function isOn(on: boolean)
				return function(flag: string): boolean
					expect(flag).toBe("SpellLearning047")
					return on
				end
			end
			local on = TutorialSteps.newState(0)
			expect(#TutorialSteps.passGated(on, isOn(true), 1)).toBe(0)
			expect(on.Steps.School).toBeNil()
			local off = TutorialSteps.newState(0)
			local passed = TutorialSteps.passGated(off, isOn(false), 1)
			expect(table.concat(passed, ",")).toBe("School")
			expect(off.Steps.School).toBe(TutorialSteps.PASSED)
			local _, total = TutorialSteps.progress(off)
			expect(total).toBe(#Tutorial.Steps - 1) -- "n of total" never counts it
			expect(TutorialSteps.shownIndex(off)).toBe(1)
			expect(#TutorialSteps.passGated(off, isOn(false), 2)).toBe(0) -- once
			doneAll(off, { "Compare", "School" }, 1)
			expect(TutorialSteps.acknowledge(off, "Compare", "Hub", Tutorial.ById.Compare.ackAfter, 3)).toBe(true)
			expect(TutorialSteps.view(off, "Hub")).toBeNil() -- School never shows
			expect(TutorialSteps.finished(off)).toBe(true)
			expect(off.DoneAt).toBe(3)
			for _, entry in TutorialSteps.timeline(off) do
				expect(entry.id ~= "School").toBe(true)
			end
		end)
		it(
			"a tutorial finished in 0.46 (14 steps, DoneAt) never reopens; one in progress picks up the new steps",
			function()
				local old = TutorialSteps.newState(0)
				for _, id in ORIGINAL do
					old.Steps[id] = 10
				end
				old.Crime = "Legal"
				old.DoneAt = 10
				expect(TutorialSteps.active(old, false)).toBe(false)
				expect(TutorialSteps.crimeLocked(old, false)).toBe(false)
				expect(TutorialSteps.bankDue(old, false, "Extracted", "H.G1")).toBe(false)
				local mid = TutorialSteps.newState(0)
				for _, id in { "Move", "Cast", "Sprint" } do
					mid.Steps[id] = 5
				end
				expect(TutorialSteps.active(mid, false)).toBe(true)
				local _, total = TutorialSteps.progress(mid)
				expect(total).toBe(#ORIGINAL + #NEW)
				expect(TutorialSteps.shownIndex(mid)).toBe(4)
			end
		)
		it("bankDue: only an active tutorial's Waygate extraction while Bell is open", function()
			local state = TutorialSteps.newState(0)
			expect(TutorialSteps.bankDue(state, false, "Extracted", "H.G1")).toBe(true)
			expect(TutorialSteps.bankDue(state, false, "Extracted", nil)).toBe(false) -- map closing / no channel
			expect(TutorialSteps.bankDue(state, false, "Extracted", "")).toBe(false)
			for _, outcome in { "Died", "Arrested", "Returned" } do
				expect(TutorialSteps.bankDue(state, false, outcome, "H.G1")).toBe(false)
			end
			expect(TutorialSteps.bankDue(state, true, "Extracted", "H.G1")).toBe(false) -- skipped
			state.Steps.Bell = 1
			expect(TutorialSteps.bankDue(state, false, "Extracted", "H.G1")).toBe(false)
		end)
		it("the crime lock and skip still hold through the new steps", function()
			local state = TutorialSteps.newState(0)
			doneAll(state, { "Crime", "Bell", "Compare", "School", "Extract" }, 1)
			expect(TutorialSteps.crimeLocked(state, false)).toBe(true) -- the decision still comes first
			expect(TutorialSteps.view(state, "Map")).toBe("Crime") -- Bell waits behind it
			TutorialSteps.skip(state, 2)
			expect(TutorialSteps.active(state, false)).toBe(false)
			expect(TutorialSteps.crimeLocked(state, false)).toBe(false)
			expect(TutorialSteps.bankDue(state, false, "Extracted", "H.G1")).toBe(false)
		end)
	end)

	-- TutorialService with the owners it uses in 0.47 (real ReceiptService and
	-- the real Util/Settlement step runner; owners mocked at their APIs).
	local function harness(kind: string?, options: any?)
		local opts = options or {}
		FeatureFlags._set("Onboarding", true)
		-- FA-0.47-16: the School step teaches SpellLearning047 (on unless a test turns it off)
		FeatureFlags._set("SpellLearning047", opts.spellLearning ~= false)
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local now = 20000
		local place = { kind = kind or "Map" }
		local player = Services.player(11, fakes.Players)
		player.Character = { Name = "char" }
		table.insert(fakes.Players.list, player)
		local data: any = opts.data
			or {
				Gold = 50,
				Stats = { Raids = 0 },
				Stash = {},
				StashSlots = opts.stashSlots or 10,
				Receipts = {},
				Onboarding = { Done = {}, Skipped = false },
			}
		local hooks: { [string]: any } = {}
		local function hook(name: string)
			return function(_, callback)
				hooks[name] = callback
			end
		end
		local starter = { value = opts.starter or "" }
		local created = 0
		local DataService = {
			GetData = function()
				return data
			end,
			OnLoaded = hook("Loaded"),
		}
		local Receipts = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local registry: any = {
			DataService = DataService,
			OnboardingService = {
				Skip = function()
					data.Onboarding.Skipped = true
					return true
				end,
				OnSkipped = hook("Skipped"),
			},
			SpellService = { OnCastAccepted = hook("Cast") },
			CombatService = { OnDamaged = hook("Damaged"), OnHealed = hook("Healed") },
			InventoryService = {
				OnEquippedChanged = hook("Equipped"),
				OnEquipPreviewed = hook("Previewed"),
				GetEquipped = function()
					return {}
				end,
				CreateItem = function(_, id: string)
					if not Items[id] then
						return nil
					end
					created += 1
					return { uid = `item-{created}`, id = id, tier = Items[id].tier }
				end,
				Deliver = function(_, _player, item, source: string)
					if opts.deliverFails then
						return "Failed"
					end
					expect(type(source)).toBe("string")
					if #data.Stash < data.StashSlots then
						table.insert(data.Stash, item)
						return "Stash"
					end
					data.Recovery = data.Recovery or { Inbox = {} }
					table.insert(data.Recovery.Inbox, item)
					return "Recovery"
				end,
			},
			RaidService = {
				OnRunStarted = hook("RunStarted"),
				OnRunEnded = hook("RunEnded"),
				OnSettle = function(_, name: string, callback)
					expect(name).toBe("Tutorial")
					hooks.Settle = callback
				end,
				IsRed = function()
					return false
				end,
			},
			LootService = { OnFound = hook("Found") },
			ReceiptService = Receipts,
			SpellbookService = {
				OnSchoolChosen = hook("School"),
				GetStarter = function()
					return starter.value
				end,
			},
		}
		local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/TutorialService", env, {
			Net = net,
			FeatureFlags = FeatureFlags,
			PlaceInfo = {
				kind = function()
					return place.kind
				end,
			},
			Clock = {
				now = function()
					return now
				end,
			},
		})
		service:Init(registry)
		service:Start()
		local h: any = { service = service, net = net, data = data, player = player, hooks = hooks, place = place }
		-- RaidService runs a required step through Util/Settlement (never yields)
		function h.settle(summary: any): number
			local problems = Settlement.run({ { name = "Tutorial", fn = hooks.Settle } }, player, data, summary)
			return #problems
		end
		function h.bells(): number
			local count = 0
			for _, item in data.Stash do
				if item.id == Tutorial.FirstBank.item then
					count += 1
				end
			end
			for _, item in (data.Recovery and data.Recovery.Inbox) or {} do
				if item.id == Tutorial.FirstBank.item then
					count += 1
				end
			end
			return count
		end
		function h.notices(key: string): number
			local count = 0
			for _, sent in net.sent do
				if sent.remote == "Notify" and sent.args[1] == Strings.en[key] then
					count += 1
				end
			end
			return count
		end
		function h.request(...)
			net.get("RequestTutorial").OnServerEvent:Fire(player, ...)
		end
		function h.advance(seconds: number)
			now += seconds
		end
		hooks.Loaded(player, data)
		return h
	end

	local GATE = { outcome = "Extracted", gateId = "H.G1", items = {}, mapId = "Map1" }

	describe("0.47 H01 | first extraction banks the Flood Bell once (TutorialService)", function()
		it("death, arrest and a trip home without a Waygate pay nothing, keep Bell open and say why", function()
			local h = harness()
			local state = h.data.Onboarding.Tutorial
			for _, summary in
				{
					{ outcome = "Died", items = {} },
					{ outcome = "Arrested", items = {} },
					{ outcome = "Returned", items = {} },
					{ outcome = "Extracted", items = {} }, -- the map closing: no channel, no gate
				}
			do
				expect(h.settle(summary)).toBe(0)
				h.hooks.RunEnded(h.player, summary)
			end
			expect(state.Steps.Bell).toBeNil()
			expect(h.bells()).toBe(0)
			expect(next(h.data.Receipts)).toBeNil()
			expect(h.notices("Tutorial.Bell.NotBanked")).toBe(2)
			expect(h.notices("Tutorial.Bell.NeedsWaygate")).toBe(2)
			expect(h.data.Gold).toBe(50)
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it("a real Waygate settlement banks exactly one bell, records the receipt and completes Bell", function()
			local h = harness()
			local state = h.data.Onboarding.Tutorial
			expect(h.settle(GATE)).toBe(0)
			expect(h.bells()).toBe(1)
			expect(state.Steps.Bell).toBe(20000)
			expect(h.data.Receipts[Tutorial.FirstBank.receipt] ~= nil).toBe(true)
			expect(h.data.Receipts[Tutorial.FirstBank.receipt].Kind).toBe("Tutorial")
			expect(h.notices("Tutorial.Bell.Banked")).toBe(1)
			h.hooks.RunEnded(h.player, GATE) -- observers after the settlement: Extract, no extra message
			expect(state.Steps.Extract ~= nil).toBe(true)
			expect(h.notices("Tutorial.Bell.NeedsWaygate") + h.notices("Tutorial.Bell.NotBanked")).toBe(0)
			-- retry of the same settlement, a later extraction: no second bell
			h.advance(60)
			expect(h.settle(GATE)).toBe(0)
			expect(h.settle({ outcome = "Extracted", gateId = "H.G2", items = {} })).toBe(0)
			expect(h.bells()).toBe(1)
			expect(h.data.Gold).toBe(50)
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it("rejoin / retry: a held receipt completes Bell without a second bell", function()
			local first = harness()
			first.settle(GATE)
			local data = first.data
			-- the step record is gone (e.g. a support restore) but the receipt is not
			data.Onboarding.Tutorial.Steps.Bell = nil
			local rejoin = harness("Map", { data = data })
			expect(rejoin.service:Begin(rejoin.player, data)).toBe(false) -- never restarts
			expect(rejoin.settle(GATE)).toBe(0)
			expect(data.Onboarding.Tutorial.Steps.Bell ~= nil).toBe(true)
			expect(rejoin.bells()).toBe(1)
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it(
			"a full stash sends the bell to the recovery inbox; a failed delivery pays nothing and retries later",
			function()
				local full = harness("Map", { stashSlots = 0 })
				expect(full.settle(GATE)).toBe(0)
				expect(#full.data.Recovery.Inbox).toBe(1)
				expect(full.notices("Tutorial.Bell.BankedRecovery")).toBe(1)
				local broken = harness("Map", { deliverFails = true })
				expect(broken.settle(GATE)).toBe(0) -- never fails the settlement (travel is not held up)
				expect(broken.data.Onboarding.Tutorial.Steps.Bell).toBeNil()
				expect(next(broken.data.Receipts)).toBeNil() -- rolled back with the claim
				expect(broken.notices("Tutorial.Bell.Failed")).toBe(1)
				FeatureFlags._set("Onboarding", nil)
				FeatureFlags._set("SpellLearning047", nil)
			end
		)
		it("skipped, finished-in-0.46 and flag-off profiles get no bell", function()
			local skipped = harness()
			skipped.request("Skip")
			expect(skipped.settle(GATE)).toBe(0)
			expect(skipped.bells()).toBe(0)
			local veteran = TutorialSteps.newState(0)
			for _, id in ORIGINAL do
				veteran.Steps[id] = 1
			end
			veteran.DoneAt = 1
			local old = harness("Map", {
				data = {
					Gold = 0,
					Stats = { Raids = 9 },
					Stash = {},
					StashSlots = 10,
					Receipts = {},
					Onboarding = { Done = {}, Skipped = false, Tutorial = veteran },
				},
			})
			expect(old.service:InTutorial(old.player)).toBe(false) -- the store stays open for them
			expect(old.settle(GATE)).toBe(0)
			expect(old.bells()).toBe(0)
			local off = harness()
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
			expect(off.settle(GATE)).toBe(0)
			expect(off.bells()).toBe(0)
		end)
	end)

	describe("0.47 H01 | wand comparison and School Starter steps (TutorialService)", function()
		it("Compare completes on a real wand comparison only", function()
			local h = harness("Tavern")
			local state = h.data.Onboarding.Tutorial
			h.hooks.Previewed(h.player, { kind = "Armor", uid = "robe" })
			expect(state.Steps.Compare).toBeNil()
			h.hooks.Previewed(h.player, { kind = "Wand", uid = "oak" })
			expect(state.Steps.Compare ~= nil).toBe(true)
			expect(h.bells()).toBe(0) -- teaches only
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it("School completes on the committed School Starter choice, or on load if already chosen", function()
			local h = harness("Tavern")
			local state = h.data.Onboarding.Tutorial
			expect(state.Steps.School).toBeNil()
			h.hooks.School(h.player, "Storm")
			expect(state.Steps.School ~= nil).toBe(true)
			local chosen = harness("Tavern", { starter = "Fire" })
			expect(chosen.data.Onboarding.Tutorial.Steps.School ~= nil).toBe(true)
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it("FA-0.47-16: SpellLearning047 off = the School step is passed on load and never shown", function()
			local h = harness("Tavern", { spellLearning = false })
			local state = h.data.Onboarding.Tutorial
			expect(state.Steps.School).toBe(TutorialSteps.PASSED)
			expect(h.player:GetAttribute("TutorialStep")).toBe("Move")
			expect(state.Steps.Compare).toBeNil()
			expect(h.bells()).toBe(0) -- passing grants nothing
			doneAll(state, { "Compare" }, 1)
			state.Crime = "Legal"
			h.hooks.Loaded(h.player, h.data)
			expect(h.player:GetAttribute("TutorialStep")).toBe("Compare")
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
		it("the hub shows Compare then School after the bell; Got it is the recovery when there is no wand", function()
			local h = harness("Tavern")
			local state = h.data.Onboarding.Tutorial
			doneAll(state, { "Compare", "School" }, 1)
			state.Crime = "Legal"
			h.hooks.Loaded(h.player, h.data) -- refresh the panel
			expect(h.player:GetAttribute("TutorialStep")).toBe("Compare")
			h.request("Step", "Compare") -- too early
			expect(state.Steps.Compare).toBeNil()
			FeatureFlags._set("Onboarding", nil)
			FeatureFlags._set("SpellLearning047", nil)
		end)
	end)
end
