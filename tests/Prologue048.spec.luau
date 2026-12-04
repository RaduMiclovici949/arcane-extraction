--!strict
-- 0.48 WP01 protected prologue (ED-0.48-03..08, PX01-01..18; flag Prologue048).
-- Pure rules (Shared/Util/PrologueRules), the TutorialService side under the
-- Lune service harness (real ReceiptService + Util/Settlement; owners mocked
-- at their APIs), the lesson claim through the REAL InventoryService, and
-- static checks on the world / HUD modules (Prompts, flag gates, zero economy).
-- Flag off must be the 0.47 tutorial exactly.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Vector3 = (require("@lune/roblox") :: any).Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Tutorial = Runtime.require(Shared .. "Config/Tutorial")
	local Prologue = Runtime.require(Shared .. "Config/Prologue048")
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local Expedition = Runtime.require(Shared .. "Config/Expedition")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Items = Runtime.require(Shared .. "Config/Items")
	local TutorialSteps = Runtime.require(Shared .. "Util/TutorialSteps")
	local PrologueRules = Runtime.require(Shared .. "Util/PrologueRules")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Settlement = Runtime.require("ServerScriptService/Server/Util/Settlement")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local Services = require("./lib/Services")
	local Saves = require("./fixtures/Saves")
	local Data = Runtime.require(Shared .. "Config/Data")
	local function problems(save: any): number
		return #SaveGuard.nestedProblems(save, Data.Template)
	end

	local BELL = Tutorial.FirstBank.item

	local function flags(prologue: boolean)
		FeatureFlags._set("Onboarding", true)
		FeatureFlags._set("Prologue048", prologue)
		FeatureFlags._set("SpellLearning047", true)
		FeatureFlags._set("Identities", true)
	end
	local function resetFlags()
		for _, name in { "Onboarding", "Prologue048", "SpellLearning047", "Identities" } do
			FeatureFlags._set(name, nil)
		end
	end

	describe("0.48 WP01 | data contract", function()
		it("the tutorial step list is untouched; extras live outside it", function()
			expect(#Tutorial.Steps).toBe(17)
			expect(Tutorial.Steps[#Tutorial.Steps].id).toBe("Extract")
			for _, extra in Prologue.Extras do
				expect(Tutorial.ById[extra.id]).toBeNil()
				for _, before in extra.after do
					expect(Tutorial.ById[before] ~= nil or Prologue.ExtraById[before] ~= nil).toBe(true)
				end
				for _, part in { "Title", "Pc", "Touch" } do
					expect(Strings.en[`Tutorial.{extra.id}.{part}`] ~= nil).toBe(true)
				end
			end
			expect(TutorialSteps.totalEstimate()).toBeAtMost(Tutorial.TargetMax)
		end)
		it("the sentry is H.E2 with its authored sweep; the arch is the full 8 s channel", function()
			local sentry = Enemies047.CatalogById[Prologue.SentryId]
			expect(sentry.name).toBe("Holt's Training Sentry")
			expect(sentry.habitat).toBe("H.D02")
			local strike = sentry.pattern.strikes[1]
			expect(Prologue.Sentry.radius).toBe(strike.radius)
			expect(Prologue.Sentry.width).toBe(strike.width)
			expect(Prologue.ChannelSeconds).toBe(Expedition.ExtractionSeconds)
			expect(Prologue.ChannelSeconds).toBe(8)
			expect(Prologue.Segments).toBe(8)
		end)
		it("measure points cover join, control, cast, hit, victory, bell, gate start and complete", function()
			for _, name in
				{ "Join", "Control", "CastAccepted", "Hit", "Victory", "BellTaken", "GateStart", "GateComplete" }
			do
				expect(table.find(Prologue.Milestones, name) ~= nil).toBe(true)
			end
		end)
		it("the Ward lesson claim is bound, lesson-only, flag-gated and never a Tavern claim button", function()
			local claim = PlayerConfig.FreeClaims[Prologue.Ward.claim]
			expect(claim.lessonOnly).toBe(true)
			expect(claim.flag).toBe("Prologue048")
			expect(claim.items[1].templateId).toBe(`Spell_{Prologue.Ward.spell}`)
			expect(Items[claim.items[1].templateId] ~= nil).toBe(true)
			expect(table.find(PlayerConfig.ClaimOrder, Prologue.Ward.claim)).toBeNil()
			expect(table.find(PlayerConfig.NewPlayerClaims, Prologue.Ward.claim)).toBeNil()
			expect(Items[Prologue.WandTrial.loaners[1].item].displayName).toBe("Oak Wand")
		end)
		it("save records: optional prologue + extras inside Onboarding.Tutorial (no version bump)", function()
			local data: any = Saves.ByVersion[34]()
			data.Onboarding.Tutorial = {
				StartedAt = 1,
				Steps = {},
				Prologue = { Stage = "Carry", StartedAt = 1, Carried = true },
				Extra = { Ward = 5 },
			}
			expect(problems(data)).toBe(0)
			data.Onboarding.Tutorial.Prologue = { Stage = 3 }
			expect(problems(data) > 0).toBe(true)
		end)
	end)

	describe("0.48 WP01 | PrologueRules", function()
		it("stages advance only in order; Leave ends from anywhere; Bank only while carrying", function()
			local state = PrologueRules.new(10)
			expect(state.Stage).toBe("Fight")
			expect(PrologueRules.advance(state, "Take")).toBe(false)
			expect(PrologueRules.advance(state, "Bank")).toBe(false)
			expect(PrologueRules.advance(state, "Yield")).toBe(true)
			expect(PrologueRules.advance(state, "Yield")).toBe(false)
			expect(PrologueRules.advance(state, "Take")).toBe(true)
			expect(state.Carried).toBe(true)
			expect(PrologueRules.advance(state, "Bank")).toBe(true)
			expect(state.Stage).toBe("Done")
			expect(state.Carried).toBeNil()
			expect(PrologueRules.advance(state, "Leave")).toBe(false)
			local skipped = PrologueRules.new(0)
			expect(PrologueRules.advance(skipped, "Leave")).toBe(true)
			expect(PrologueRules.active(skipped, true)).toBe(false)
			expect(PrologueRules.active(PrologueRules.new(0), true)).toBe(true)
			expect(PrologueRules.active(PrologueRules.new(0), false)).toBe(false) -- tutorial over
			expect(PrologueRules.active({ Stage = "Bogus" }, true)).toBe(false)
		end)
		it("the sentry yields only after enough hits and one full sweep", function()
			local fight = PrologueRules.newFight()
			fight.hits = Prologue.Sentry.hitsToYield
			expect(PrologueRules.concedes(fight)).toBe(false)
			fight.sweeps = 1
			expect(PrologueRules.concedes(fight)).toBe(true)
			fight.hits = Prologue.Sentry.hitsToYield - 1
			expect(PrologueRules.concedes(fight)).toBe(false)
		end)
		it("the sweep sector is H.E2's radius and width", function()
			local facing = Vector3.new(0, 0, 1)
			expect(PrologueRules.inSweep(Vector3.new(0, 0, 5), facing)).toBe(true)
			expect(PrologueRules.inSweep(Vector3.new(0, 0, Prologue.Sentry.radius + 0.5), facing)).toBe(false)
			expect(PrologueRules.inSweep(Vector3.new(0, 0, -5), facing)).toBe(false) -- behind
			local half = math.rad(Prologue.Sentry.width / 2)
			expect(PrologueRules.inSweep(Vector3.new(math.sin(half - 0.05), 0, math.cos(half - 0.05)) * 6, facing)).toBe(
				true
			)
			expect(PrologueRules.inSweep(Vector3.new(math.sin(half + 0.1), 0, math.cos(half + 0.1)) * 6, facing)).toBe(
				false
			)
		end)
		it("hints: none for a competent player, then one at a time and clearer when struggling", function()
			local fight = PrologueRules.newFight()
			expect(PrologueRules.hint({ stage = "Fight", seconds = 2, idle = 2, fight = fight })).toBeNil()
			expect(PrologueRules.hint({ stage = "Fight", seconds = Prologue.Hints.aimAfter, idle = 9, fight = fight })).toBe(
				"Aim"
			)
			fight.casts = 1
			expect(PrologueRules.hint({ stage = "Fight", seconds = 30, idle = 1, fight = fight })).toBeNil()
			fight.misses = Prologue.Hints.missesForClarify
			expect(PrologueRules.hint({ stage = "Fight", seconds = 30, idle = 1, fight = fight })).toBe("AimClear")
			fight.hits = 1
			expect(PrologueRules.hint({ stage = "Fight", seconds = 30, idle = 1, fight = fight })).toBeNil()
			fight.sweepHits = 1
			expect(PrologueRules.hint({ stage = "Fight", seconds = 30, idle = 1, fight = fight })).toBe("Dodge")
			fight.sweepHits = Prologue.Hints.sweepHitsForClarify
			expect(PrologueRules.hint({ stage = "Fight", seconds = 30, idle = 1, fight = fight })).toBe("DodgeClear")
			expect(PrologueRules.hint({ stage = "Recess", seconds = 5, idle = 5 })).toBeNil()
			expect(PrologueRules.hint({ stage = "Recess", seconds = 20, idle = Prologue.Hints.recessIdle })).toBe(
				"Recess"
			)
			expect(PrologueRules.hint({ stage = "Carry", seconds = 5, idle = 5 })).toBeNil()
			expect(PrologueRules.hint({ stage = "Carry", seconds = 30, idle = Prologue.Hints.archIdle })).toBe("Arch")
			expect(PrologueRules.hint({ stage = "Carry", seconds = 1, idle = 1, leftGate = true })).toBe("LeftGate")
			for _, key in { "Aim", "AimClear", "Dodge", "DodgeClear", "Recess", "Arch", "LeftGate" } do
				expect(Strings.en[`Prologue.Hint.{key}`] ~= nil).toBe(true)
			end
		end)
		it("channel segments: one per second, never early (7.9 s = 7)", function()
			expect(PrologueRules.segments(0, 8)).toBe(0)
			expect(PrologueRules.segments(1, 8)).toBe(1)
			expect(PrologueRules.segments(7.9, 8)).toBe(7)
			expect(PrologueRules.segments(8, 8)).toBe(8)
			expect(PrologueRules.segments(99, 8)).toBe(8)
			expect(PrologueRules.segments(0 / 0, 8)).toBe(0)
		end)
		it("keepsake catch-up: once, only after the tutorial, never during it or in a run", function()
			local base = {
				flagOn = true,
				hasReceipt = false,
				onboardingSkipped = false,
				runs = 0,
				inRun = false,
				hub = true,
			}
			local function with(changes: any): any
				local facts = table.clone(base)
				for k, v in changes do
					facts[k] = v
				end
				return facts
			end
			local done = { StartedAt = 0, Steps = {}, DoneAt = 5 }
			local skipped = { StartedAt = 0, Steps = {}, SkippedAt = 5 }
			local active = { StartedAt = 0, Steps = {} }
			expect(PrologueRules.keepsakeEligible(with({ tutorial = done }))).toBe(true)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = skipped }))).toBe(true)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = active }))).toBe(false)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = nil, runs = 4 }))).toBe(true) -- predates the tutorial
			expect(PrologueRules.keepsakeEligible(with({ tutorial = nil, runs = 0 }))).toBe(false)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = done, hasReceipt = true }))).toBe(false)
			expect(
				PrologueRules.keepsakeEligible(with({ tutorial = { StartedAt = 0, Steps = { Bell = 3 }, DoneAt = 5 } }))
			).toBe(false) -- the durable guard
			expect(PrologueRules.keepsakeEligible(with({ tutorial = done, inRun = true }))).toBe(false)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = done, hub = false }))).toBe(false)
			expect(PrologueRules.keepsakeEligible(with({ tutorial = done, flagOn = false }))).toBe(false)
		end)
		it("extras: shown after their steps, completed by a fact or Got it after ackAfter, flag-gated", function()
			local on = function()
				return true
			end
			local off = function(flag: string)
				return flag ~= "Identities"
			end
			local tutorial: any = { StartedAt = 0, Steps = {} }
			expect(PrologueRules.extraView(tutorial, on)).toBeNil() -- bell not banked yet
			tutorial.Steps.Bell = 1
			expect(PrologueRules.extraView(tutorial, on)).toBe("Ward")
			expect(PrologueRules.extraAcknowledge(tutorial, "Ward", 5, 2, on)).toBe(false) -- too early
			expect(PrologueRules.extraAcknowledge(tutorial, "Path", 999, 2, on)).toBe(false) -- not shown
			expect(PrologueRules.extraSignal(tutorial, "WardCaught", 3)).toBe("Ward")
			expect(PrologueRules.extraSignal(tutorial, "WardCaught", 4)).toBeNil() -- once
			expect(PrologueRules.extraView(tutorial, on)).toBe("Path")
			expect(PrologueRules.extraView(tutorial, off)).toBeNil() -- Identities off: never shown
			expect(PrologueRules.extraAcknowledge(tutorial, "Path", Prologue.ExtraById.Path.ackAfter, 5, on)).toBe(true)
			expect(PrologueRules.extraView(tutorial, on)).toBeNil()
			expect(TutorialSteps.finished(tutorial)).toBe(false) -- extras never count as tutorial steps
		end)
		it("replay: hub only, outside the opening, a run or another lesson; known lessons only", function()
			local ok = { flagOn = true, hub = true, inRun = false, inPrologue = false, busy = false }
			expect(PrologueRules.replayAllowed("Forecourt", ok)).toBe(true)
			expect(PrologueRules.replayAllowed("Nope", ok)).toBe(false)
			for _, key in { "flagOn", "hub" } do
				local facts = table.clone(ok) :: any
				facts[key] = false
				expect(PrologueRules.replayAllowed("Ward", facts)).toBe(false)
			end
			for _, key in { "inRun", "inPrologue", "busy" } do
				local facts = table.clone(ok) :: any
				facts[key] = true
				expect(PrologueRules.replayAllowed("WandTrial", facts)).toBe(false)
			end
			expect(PrologueRules.isIntroBell({ id = BELL, o = "intro" })).toBe(true)
			expect(PrologueRules.isIntroBell({ id = BELL })).toBe(false) -- older bells are not guessed
		end)
	end)

	-- TutorialService with the owners it uses (real ReceiptService + Settlement)
	local function harness(options: any?)
		local opts = options or {}
		flags(opts.flag ~= false)
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local now = 50000
		local place = { kind = opts.place or "Tavern" }
		local player = Services.player(21, fakes.Players)
		player.Character = { Name = "char" }
		table.insert(fakes.Players.list, player)
		local data: any = opts.data
			or {
				Gold = 50,
				Stats = { Raids = opts.raids or 0 },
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
				CreateItem = function(_, id: string, _bound, _condition, origin: string?)
					created += 1
					return { uid = `item-{created}`, id = id, tier = Items[id].tier, o = origin }
				end,
				Deliver = function(_, _player, item, _source)
					if opts.deliverFails then
						return "Failed"
					end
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
				OnSettle = function(_, _name: string, callback)
					hooks.Settle = callback
				end,
				IsRed = function()
					return false
				end,
			},
			ReceiptService = Receipts,
			SpellbookService = {
				OnSchoolChosen = hook("School"),
				GetStarter = function()
					return ""
				end,
			},
			IdentityService = { OnChanged = hook("Identity") },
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
		h.milestones = {}
		service:OnMilestone(function(_p, name: string, info: any)
			table.insert(h.milestones, { name = name, info = info })
		end)
		function h.settle(summary: any): number
			local problems = Settlement.run({ { name = "Tutorial", fn = hooks.Settle } }, player, data, summary)
			return #problems
		end
		function h.bells(): { any }
			local found = {}
			for _, item in data.Stash do
				if item.id == BELL then
					table.insert(found, item)
				end
			end
			for _, item in (data.Recovery and data.Recovery.Inbox) or {} do
				if item.id == BELL then
					table.insert(found, item)
				end
			end
			return found
		end
		function h.request(...)
			net.get("RequestTutorial").OnServerEvent:Fire(player, ...)
		end
		function h.snapshot(): any
			return service:Snapshot(player)
		end
		function h.named(name: string): number
			local count = 0
			for _, m in h.milestones do
				if m.name == name then
					count += 1
				end
			end
			return count
		end
		if not opts.noLoad then
			hooks.Loaded(player, data)
		end
		return h
	end

	local function toCarry(h: any)
		expect(h.service:AdvancePrologue(h.player, "Yield")).toBe(true)
		expect(h.service:AdvancePrologue(h.player, "Take")).toBe(true)
	end

	describe("0.48 WP01 | the opening's state and the one intro bell (TutorialService)", function()
		it("a new Tavern tutorial opens in the forecourt; Join is measured; the store stays closed", function()
			local h = harness()
			local prologue = h.data.Onboarding.Tutorial.Prologue
			expect(prologue.Stage).toBe("Fight")
			expect(h.service:PrologueStage(h.player)).toBe("Fight")
			expect(h.snapshot().prologue).toBe("Fight")
			expect(h.service:InTutorial(h.player)).toBe(true)
			expect(h.named("Join")).toBe(1)
			expect(type(h.milestones[1].info.at)).toBe("number")
			h.service:Milestone(h.player, "NotAMilestone")
			expect(#h.milestones).toBe(1)
			resetFlags()
		end)
		it("flag off: no prologue, no extras, no tag; the 0.47 tutorial exactly", function()
			local h = harness({ flag = false })
			expect(h.data.Onboarding.Tutorial.Prologue).toBeNil()
			expect(h.service:PrologueStage(h.player)).toBeNil()
			local snap = h.snapshot()
			expect(snap.prologue).toBeNil()
			expect(snap.optional).toBeNil()
			expect(h.service:BankIntroBell(h.player)).toBe("rejected")
			expect(h.service:KeepsakeEligible(h.player)).toBe(false)
			expect(h.service:ClaimKeepsake(h.player)).toBe("rejected")
			expect(#h.milestones).toBe(0)
			-- the Map route still pays the 0.47 bell, untagged
			h.place.kind = "Map"
			h.data.Onboarding.Tutorial.Steps.Loot = 1
			h.data.Onboarding.Tutorial.Crime = "Legal"
			h.data.Onboarding.Tutorial.Steps.Crime = 1
			expect(h.settle({ outcome = "Extracted", gateId = "H.G1", items = {} })).toBe(0)
			local bells = h.bells()
			expect(#bells).toBe(1)
			expect(bells[1].o).toBeNil()
			resetFlags()
		end)
		it("a tutorial starting on a map keeps the Map route (no forecourt)", function()
			local h = harness({ place = "Map" })
			expect(h.data.Onboarding.Tutorial.Prologue).toBeNil()
			resetFlags()
		end)
		it("stages advance through the owner; Bank only via the arch claim", function()
			local h = harness()
			expect(h.service:AdvancePrologue(h.player, "Take")).toBe(false) -- not before the yield
			expect(h.service:AdvancePrologue(h.player, "Bank")).toBe(false)
			expect(h.service:BankIntroBell(h.player)).toBe("rejected") -- nothing carried
			toCarry(h)
			expect(h.data.Onboarding.Tutorial.Prologue.Carried).toBe(true)
			expect(#h.bells()).toBe(0) -- carrying is not owning
			resetFlags()
		end)
		it("the arch pays exactly one bell, tagged intro, marks Bell and ends the opening", function()
			local h = harness()
			toCarry(h)
			local outcome, where = h.service:BankIntroBell(h.player)
			expect(outcome).toBe("committed")
			expect(where).toBe("Stash")
			local bells = h.bells()
			expect(#bells).toBe(1)
			expect(bells[1].o).toBe("intro")
			local state = h.data.Onboarding.Tutorial
			expect(state.Steps.Bell ~= nil).toBe(true)
			expect(state.Prologue.Stage).toBe("Done")
			expect(h.data.Receipts[Tutorial.FirstBank.receipt] ~= nil).toBe(true)
			expect(h.service:PrologueStage(h.player)).toBeNil()
			-- duplicates: the arch again, a later Waygate, the keepsake claim
			expect(h.service:BankIntroBell(h.player)).toBe("rejected")
			h.place.kind = "Map"
			expect(h.settle({ outcome = "Extracted", gateId = "H.G1", items = {} })).toBe(0)
			h.place.kind = "Tavern"
			expect(h.service:ClaimKeepsake(h.player)).toBe("rejected")
			expect(#h.bells()).toBe(1)
			-- no run, no admission, no gold: the opening is not an expedition
			expect(h.data.Gold).toBe(50)
			expect(h.data.Stats.Raids).toBe(0)
			resetFlags()
		end)
		it("a full stash cannot block the carried bell: it banks to the recovery inbox", function()
			local h = harness({ stashSlots = 0 })
			toCarry(h)
			local outcome, where = h.service:BankIntroBell(h.player)
			expect(outcome).toBe("committed")
			expect(where).toBe("Recovery")
			expect(#h.bells()).toBe(1)
			resetFlags()
		end)
		it("a refused delivery keeps the bell carried for a retry and records nothing", function()
			local h = harness({ deliverFails = true })
			toCarry(h)
			expect(h.service:BankIntroBell(h.player)).toBe("rejected")
			expect(h.data.Onboarding.Tutorial.Prologue.Stage).toBe("Carry")
			expect(h.data.Onboarding.Tutorial.Prologue.Carried).toBe(true)
			expect(h.data.Receipts[Tutorial.FirstBank.receipt]).toBeNil()
			expect(h.data.Onboarding.Tutorial.Steps.Bell).toBeNil()
			resetFlags()
		end)
		it("a receipt already present ends the opening without a second bell", function()
			local h = harness()
			h.data.Receipts[Tutorial.FirstBank.receipt] = { Kind = "Tutorial", At = 1 }
			toCarry(h)
			expect(h.service:BankIntroBell(h.player)).toBe("duplicate")
			expect(#h.bells()).toBe(0)
			expect(h.data.Onboarding.Tutorial.Steps.Bell ~= nil).toBe(true)
			expect(h.data.Onboarding.Tutorial.Prologue.Stage).toBe("Done")
			resetFlags()
		end)
		it("reconnect: a carried bell stays carried (durable stage), nothing is paid twice", function()
			local h = harness()
			toCarry(h)
			local saved = h.data
			local again = harness({ data = saved })
			expect(again.service:PrologueStage(again.player)).toBe("Carry")
			expect(again.data.Onboarding.Tutorial.Prologue.Carried).toBe(true)
			expect(again.service:BankIntroBell(again.player)).toBe("committed")
			expect(#again.bells()).toBe(1)
			resetFlags()
		end)
		it("Skip during the opening ends it, pays nothing, and opens the keepsake catch-up once", function()
			local h = harness()
			h.request("Skip")
			expect(h.data.Onboarding.Tutorial.Prologue.Stage).toBe("Done")
			expect(h.named("Skipped")).toBe(1)
			expect(#h.bells()).toBe(0)
			expect(h.service:KeepsakeEligible(h.player)).toBe(true)
			expect(h.service:ClaimKeepsake(h.player)).toBe("committed")
			local bells = h.bells()
			expect(#bells).toBe(1)
			expect(bells[1].o).toBe("intro")
			expect(h.data.Onboarding.Tutorial.Steps.Bell ~= nil).toBe(true)
			expect(h.service:KeepsakeEligible(h.player)).toBe(false)
			expect(h.service:ClaimKeepsake(h.player)).toBe("rejected")
			expect(#h.bells()).toBe(1)
			resetFlags()
		end)
		it("a profile from before the tutorial claims once; its closed record never reopens a tutorial", function()
			local data: any = {
				Gold = 0,
				Stats = { Raids = 6 },
				Stash = {},
				StashSlots = 10,
				Receipts = {},
				Onboarding = { Done = {}, Skipped = false },
			}
			local h = harness({ data = data, raids = 6 })
			expect(data.Onboarding.Tutorial).toBeNil() -- veterans never start the tutorial
			expect(h.service:KeepsakeEligible(h.player)).toBe(true)
			expect(h.service:ClaimKeepsake(h.player)).toBe("committed")
			local record = data.Onboarding.Tutorial
			expect(record.DoneAt ~= nil and record.Keepsake ~= nil and record.Steps.Bell ~= nil).toBe(true)
			expect(TutorialSteps.active(record, false)).toBe(false)
			local save: any = Saves.ByVersion[34]()
			save.Onboarding.Tutorial = record
			expect(problems(save)).toBe(0)
			-- the receipt pruned: the durable guard still refuses a second bell
			data.Receipts = {}
			expect(h.service:KeepsakeEligible(h.player)).toBe(false)
			resetFlags()
		end)
		it("an active tutorial, a run or a map never offers the keepsake", function()
			local h = harness()
			expect(h.service:KeepsakeEligible(h.player)).toBe(false) -- the opening will pay it
			h.data.Onboarding.Tutorial.SkippedAt = 1
			h.data.Run = { MapId = "Map1" }
			expect(h.service:KeepsakeEligible(h.player)).toBe(false)
			h.data.Run = nil
			h.place.kind = "Map"
			expect(h.service:KeepsakeEligible(h.player)).toBe(false)
			h.place.kind = "Tavern"
			expect(h.service:KeepsakeEligible(h.player)).toBe(true)
			resetFlags()
		end)
		it("the Map route tags the bell intro while the flag is on (ED-0.48-04)", function()
			local h = harness({ place = "Map" })
			local state = h.data.Onboarding.Tutorial
			state.Steps.Loot, state.Steps.Crime, state.Crime = 1, 1, "Legal"
			expect(h.settle({ outcome = "Extracted", gateId = "H.G1", items = {} })).toBe(0)
			local bells = h.bells()
			expect(#bells).toBe(1)
			expect(bells[1].o).toBe("intro")
			resetFlags()
		end)
	end)

	describe("0.48 WP01 | optional Ward / Path steps (TutorialService)", function()
		it("after the bell the hub shows Ward (optional, Got it countdown), then Path; facts complete them", function()
			local h = harness()
			toCarry(h)
			h.service:BankIntroBell(h.player)
			local snap = h.snapshot()
			expect(snap.prologue).toBeNil()
			expect(snap.step).toBe("Ward")
			expect(snap.optional).toBe(true)
			expect(snap.ackIn).toBe(Prologue.ExtraById.Ward.ackAfter)
			h.request("Step", "Ward") -- too early: refused
			expect(h.data.Onboarding.Tutorial.Extra == nil or h.data.Onboarding.Tutorial.Extra.Ward == nil).toBe(true)
			expect(h.service:Signal(h.player, "WardCaught")).toBe("Ward")
			expect(h.snapshot().step).toBe("Path")
			h.player:SetAttribute("PathChosen", true)
			h.hooks.Identity(h.player)
			expect(h.data.Onboarding.Tutorial.Extra.Path ~= nil).toBe(true)
			local after = h.snapshot()
			expect(after.optional).toBeNil()
			expect(Tutorial.ById[after.step] ~= nil).toBe(true) -- back to the main steps
			resetFlags()
		end)
		it("flag off: the hub after the bell shows the 0.47 steps, never an extra", function()
			local h = harness({ flag = false })
			h.data.Onboarding.Tutorial.Steps.Bell = 1
			local snap = h.snapshot()
			expect(Prologue.ExtraById[snap.step or ""]).toBeNil()
			expect(h.service:Signal(h.player, "WardCaught")).toBeNil()
			resetFlags()
		end)
	end)

	describe("0.48 WP01 | the Ward lesson claim through the real InventoryService", function()
		local function inventory(place: string)
			local data: any = Saves.ByVersion[34]()
			data.Equipped.Spells = { false, false }
			local net = Services.net()
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(5, fakes.Players)
			table.insert(fakes.Players.list, player)
			local dataService = {
				GetData = function(_, p)
					return if p == player then data else nil
				end,
				IsUsingMock = function()
					return false
				end,
			}
			local Inventory =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/InventoryService", env, {
					Net = net,
					FeatureFlags = FeatureFlags,
					PlaceInfo = {
						kind = function()
							return place
						end,
					},
				})
			Inventory:Init({ DataService = dataService })
			return Inventory, player, data, net
		end
		it("grants one bound Arcane Ward by the claim rules; cooldown; never through RequestClaim", function()
			flags(true)
			local Inventory, player, data, net = inventory("Tavern")
			local given = Inventory:GrantLessonClaim(player, "WardLesson")
			expect(#given).toBe(1)
			local ward = data.Equipped.Spells[1]
			expect(ward.id).toBe("Spell_ArcaneWard")
			expect(ward.bound).toBe(true) -- never sold, 0 gear score
			local again, reason = Inventory:GrantLessonClaim(player, "WardLesson")
			expect(again).toBeNil()
			expect(reason ~= nil).toBe(true)
			data.ClaimTimes.WardLesson = nil
			data.Equipped.Spells[1] = false
			net.get("RequestClaim").OnServerEvent:Fire(player, "WardLesson")
			expect(data.Equipped.Spells[1]).toBe(false)
			expect(Inventory:GrantLessonClaim(player, "StarterKit")).toBeNil() -- not a lesson claim
			resetFlags()
		end)
		it("refused with the flag off, outside the Tavern and during a run", function()
			flags(false)
			local Inventory, player, data = inventory("Tavern")
			expect(Inventory:GrantLessonClaim(player, "WardLesson")).toBeNil()
			flags(true)
			data.Run = { MapId = "Map1", Carried = {} }
			expect(Inventory:GrantLessonClaim(player, "WardLesson")).toBeNil()
			local Map, mapPlayer = inventory("Map")
			expect(Map:GrantLessonClaim(mapPlayer, "WardLesson")).toBeNil()
			resetFlags()
		end)
		it("CreateItem records the origin tag only when given", function()
			local Inventory = inventory("Tavern")
			expect(Inventory:CreateItem(BELL).o).toBeNil()
			expect(Inventory:CreateItem(BELL, nil, nil, "intro").o).toBe("intro")
		end)
	end)

	describe("0.48 WP01 | world, HUD and zero economy (static)", function()
		local prologue = fs.readFile("src/server/Services/Tavern/PrologueService.luau")
		local practice = fs.readFile("src/server/Services/Tavern/PracticeLessonService.luau")
		local hud = fs.readFile("src/client/Controllers/Tavern/PrologueController.luau")
		it("physical interactions are server-checked prompts; the remote checks flag and rate limit", function()
			for _, source in { prologue, practice } do
				expect(string.find(source, "Prompts.create(", 1, true) ~= nil).toBe(true)
				expect(string.find(source, "Prompts.onTriggered(", 1, true) ~= nil).toBe(true)
				expect(string.find(source, 'FeatureFlags.isEnabled("Prologue048")', 1, true) ~= nil).toBe(true)
			end
			local handler = string.find(prologue, "local function onRequest", 1, true) :: number
			local gate = string.find(prologue, "if not enabled() or not DataService:GetData(player)", handler, true)
			local limit = string.find(prologue, "if not canRequest(player)", handler, true)
			expect(gate ~= nil and limit ~= nil and limit < (gate :: number)).toBe(true)
			-- the take is range-checked on the server
			expect(string.find(prologue, "MovementGuard.withinRange(player, handle.Position", 1, true) ~= nil).toBe(
				true
			)
		end)
		it("the forecourt never creates items, gold, XP or receipts itself (one bell via the owner)", function()
			for _, forbidden in { "CreateItem", "Deliver(", "AddGold", "AddXP", "ReceiptService", "Transact" } do
				expect(string.find(prologue, forbidden, 1, true)).toBeNil()
			end
			expect(string.find(prologue, "TutorialService:BankIntroBell(scene.player)", 1, true) ~= nil).toBe(true)
			-- a replay finishes without calling the bank
			local complete = string.find(prologue, "local function completeChannel", 1, true) :: number
			local replayEnd = string.find(prologue, 'endScene(scene, "replay")', complete, true) :: number
			local bank = string.find(prologue, "BankIntroBell", complete, true) :: number
			expect(replayEnd ~= nil and bank ~= nil and replayEnd < bank).toBe(true)
		end)
		it(
			"lessons pay nothing: no items or receipts; the Ward claim only outside replays; loaners are not items",
			function()
				for _, forbidden in { "CreateItem", "Deliver(", "AddGold", "AddXP", "ReceiptService", "Transact" } do
					expect(string.find(practice, forbidden, 1, true)).toBeNil()
				end
				local start = string.find(practice, "local function startWard", 1, true) :: number
				local guard = string.find(practice, "if not replay then", start, true) :: number
				local claim = string.find(practice, "GrantLessonClaim", start, true) :: number
				expect(guard ~= nil and claim ~= nil and guard < claim).toBe(true)
				expect(string.find(practice, 'TutorialService:Signal(player, "WardCaught")', 1, true) ~= nil).toBe(true)
				local gear = fs.readFile("src/server/Services/Common/GearService.luau")
				expect(string.find(gear, 'model:GetAttribute("WandTrialTarget") == true', 1, true) ~= nil).toBe(true)
				local context = fs.readFile("src/server/Spells/Context.luau")
				expect(string.find(context, "ctx.Gear:WandMultiplier(caster, humanoid)", 1, true) ~= nil).toBe(true)
				-- the practice pulse never touches health
				local combat = fs.readFile("src/server/Services/Common/CombatService.luau")
				local absorb = string.find(combat, "function CombatService:AbsorbPractice", 1, true) :: number
				local nextFn = string.find(combat, "\nfunction ", absorb + 10, true) :: number
				local body = string.sub(combat, absorb, nextFn)
				expect(string.find(body, "TakeDamage", 1, true)).toBeNil()
				expect(string.find(body, ".Health =", 1, true)).toBeNil()
			end
		)
		it("touch and accessibility: Ui buttons only, no ContextActionService; reduced motion respected", function()
			for _, path in
				{
					"src/client/Controllers/Tavern/PrologueController.luau",
					"src/client/Controllers/Common/TutorialController.luau",
				}
			do
				expect(string.find(fs.readFile(path), "ContextActionService", 1, true)).toBeNil()
			end
			expect(string.find(hud, '"ReducedMotion"', 1, true) ~= nil).toBe(true)
			expect(string.find(hud, "Ui.button(", 1, true) ~= nil).toBe(true)
			-- no purchase prompt anywhere in the opening (PX01-13)
			for _, source in { prologue, practice, hud } do
				for _, word in { "MarketplaceService", "PromptPurchase", "Robux" } do
					expect(string.find(source, word, 1, true)).toBeNil()
				end
			end
		end)
		it("the remotes sit under the Prologue marker", function()
			local net = fs.readFile("src/shared/Net.luau")
			local marker = string.find(net, "-- 0.48 Prologue (WP01)", 1, true) :: number
			local nextMarker = string.find(net, "-- 0.48 Guide (WP02", 1, true) :: number
			for _, remote in { '"RequestPrologue"', '"PrologueEvent"' } do
				local at = string.find(net, remote, 1, true) :: number
				expect(at > marker and at < nextMarker).toBe(true)
			end
		end)
	end)
end
