--!strict
-- 0.48 WP12 analytics (PX08-01..40; Bible §32). Pure rules (AnalyticsRules,
-- Config/Analytics048) and the real ExperienceAnalyticsService under the Lune
-- service harness: only verified server facts emit, dedupe per session, the
-- privacy whitelist rejects extra fields, an AnalyticsService failure never
-- reaches the caller, Studio is silent unless the debug attribute is set,
-- funnel step order, and flag off is inert.

local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local task = require("@lune/task")
	local fs = require("@lune/fs")
	local Config = Runtime.require("ReplicatedStorage/Shared/Config/Analytics048")
	local Rules = Runtime.require("ReplicatedStorage/Shared/Util/AnalyticsRules")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Recovery = Runtime.require("ReplicatedStorage/Shared/Config/Recovery048")
	local Prologue = Runtime.require("ReplicatedStorage/Shared/Config/Prologue048")

	describe("0.48 WP12 | Config/Analytics048 schema", function()
		it("every CSV event is mapped to a server hook with a denominator and at most three fields", function()
			for _, name in
				{
					"JoinReady",
					"FirstMove",
					"FirstSpell",
					"FirstCombatVictory",
					"FirstLoot",
					"FirstExtract",
					"TavernReturn",
					"GoalSelected",
					"IndependentActivityStarted",
					"IndependentActivityCompleted",
					"HintShown",
					"FeatureUse",
					"RecoveryOffered",
					"RecoverySucceeded",
					"UIActionFailed",
					"ReturnResumed",
					"SessionEnd",
				}
			do
				expect(Config.Events[name] ~= nil).toBe(true)
			end
			for name, event in Config.Events do
				expect(#event.fields <= Config.MaxFields).toBe(true)
				expect(type(event.denominator) == "string" and #event.denominator > 10).toBe(true)
				expect(type(event.hook) == "string" and #event.hook > 5).toBe(true)
				expect(#event.req > 0).toBe(true)
				expect(event.dedupe == "once" or event.dedupe == "key").toBe(true)
				for _, key in event.fields do
					expect(Config.Fields[key] ~= nil).toBe(true)
				end
				if event.api ~= "Custom" then
					expect(type(event.step) == "number").toBe(true)
				end
				for _, before in event.after or {} do
					expect(Config.Events[before].step ~= nil and Config.Events[before].step < event.step).toBe(true)
				end
				expect(Rules.denominator(name)).toBe(event.denominator)
			end
		end)
		it("onboarding steps are unique and ordered from join to safe return", function()
			local byStep = {}
			for name, event in Config.Events do
				if event.api == "Onboarding" then
					expect(byStep[event.step]).toBeNil()
					byStep[event.step] = name
				end
			end
			expect(byStep[1]).toBe("JoinReady")
			expect(byStep[4]).toBe("FirstSpell")
			expect(byStep[5]).toBe("FirstHit")
			expect(byStep[9]).toBe("FirstExtract")
			expect(byStep[14]).toBe("TavernReturn")
			for step = 1, 14 do
				expect(byStep[step] ~= nil).toBe(true)
			end
		end)
		it("privacy: no personal-data field exists in any vocabulary", function()
			for _, forbidden in
				{ "userId", "name", "displayName", "chat", "position", "age", "date", "item", "uid", "text" }
			do
				expect(Config.Fields[forbidden]).toBeNil()
			end
		end)
		it("every Recovery friction kind and every prologue milestone is accounted for", function()
			for kind in Recovery.Friction do
				expect(Config.Fields.reason[kind]).toBe(true)
				local known = Config.Classification.Technical[kind]
					or Config.Classification.IntendedDifficulty[kind]
					or Config.Classification.Choice[kind]
					or Config.Classification.UnclearIfRepeated[kind]
				expect(known == true).toBe(true)
			end
			for _, milestone in Prologue.Milestones do
				expect(Config.Fields.stage[milestone]).toBe(true)
			end
		end)
		it("the flag exists, defaults off and is the only gate", function()
			expect(Features.Flags.Analytics048 ~= nil).toBe(true)
			expect(Features.Flags.Analytics048.default).toBe(false)
			expect(Config.Flag).toBe("Analytics048")
		end)
		it("no remote: clients can never report an analytics event", function()
			local source = fs.readFile("src/server/Services/Common/ExperienceAnalyticsService.luau")
			expect(string.find(source, "OnServerEvent", 1, true)).toBeNil()
			expect(string.find(source, "Net.get", 1, true)).toBeNil()
			local net = fs.readFile("src/shared/Net.luau")
			local marker = string.find(net, "-- 0.48 Analytics (WP12)", 1, true)
			expect(marker ~= nil).toBe(true)
		end)
	end)

	describe("0.48 WP12 | AnalyticsRules", function()
		it("payload keeps the event's field order and rejects extra / unknown / out-of-vocabulary fields", function()
			local payload = Rules.payload("SessionEnd", { elapsed = "0-10s", result = "SafeStop", cohort = "New" })
			expect(payload ~= nil).toBe(true)
			expect(payload[1].key).toBe("result")
			expect(payload[2].key).toBe("cohort")
			expect(payload[3].key).toBe("elapsed")
			local none, why = Rules.payload("SessionEnd", { result = "SafeStop", userId = "123" })
			expect(none).toBeNil()
			expect(why).toBe("field:userId")
			local bad, why2 = Rules.payload("SessionEnd", { result = "Bored" })
			expect(bad).toBeNil()
			expect(why2).toBe("value:result")
			expect((Rules.payload("NoSuchEvent", {}))).toBeNil()
			expect((Rules.payload("SessionEnd", { result = 5 }))).toBeNil()
			-- omitted optional fields are fine (fewer custom fields)
			expect(#(Rules.payload("RecoveryOffered", { reason = "Defeated" }) :: any)).toBe(1)
		end)
		it("dedupe: once per session, or once per caller key", function()
			local seen = {}
			expect(Rules.firstTime(seen, Rules.dedupeKey("FirstSpell", "x"))).toBe(true)
			expect(Rules.firstTime(seen, Rules.dedupeKey("FirstSpell", "y"))).toBe(false)
			expect(Rules.firstTime(seen, Rules.dedupeKey("FeatureUse", "Loot.First:use"))).toBe(true)
			expect(Rules.firstTime(seen, Rules.dedupeKey("FeatureUse", "Craft.Recipe:use"))).toBe(true)
			expect(Rules.firstTime(seen, Rules.dedupeKey("FeatureUse", "Loot.First:use"))).toBe(false)
		end)
		it("funnel order: a hit needs an accepted cast in this session, resume needs the recap", function()
			local logged = {}
			expect(Rules.stepAllowed(logged, "FirstHit")).toBe(false)
			expect(Rules.stepAllowed(logged, "FirstSpell")).toBe(true)
			logged.FirstSpell = true
			expect(Rules.stepAllowed(logged, "FirstHit")).toBe(true)
			expect(Rules.stepAllowed(logged, "FirstCombatVictory")).toBe(false)
			expect(Rules.stepAllowed(logged, "ReturnResumed")).toBe(false)
			-- legitimate alternative branches may skip steps
			expect(Rules.stepAllowed({}, "AdventureStarted")).toBe(true)
		end)
		it("rate cap per minute and per session", function()
			local rate = Rules.newRate(0)
			for _ = 1, Config.RatePerMinute do
				expect(Rules.allow(rate, 1)).toBe(true)
			end
			expect(Rules.allow(rate, 2)).toBe(false)
			expect(Rules.allow(rate, 61)).toBe(true)
			rate.total = Config.SessionCap
			expect(Rules.allow(rate, 500)).toBe(false)
		end)
		it("buckets, values, streaks and nth are bounded", function()
			expect(Rules.bucket(5)).toBe("0-10s")
			expect(Rules.bucket(29.9)).toBe("10-30s")
			expect(Rules.bucket(130)).toBe("90-135s")
			expect(Rules.bucket(240)).toBe("3-5m")
			expect(Rules.bucket(99999)).toBe("60m+")
			expect(Rules.bucket(-1)).toBeNil()
			expect(Rules.bucket(0 / 0)).toBeNil()
			expect(Rules.value(99999)).toBe(Config.MaxValueSeconds)
			expect(Rules.value(0 / 0)).toBe(0)
			expect(Rules.streak(0)).toBeNil()
			expect(Rules.streak(2)).toBe("2")
			expect(Rules.streak(7)).toBe("3+")
			expect(Rules.nth(1)).toBe("First")
			expect(Rules.nth(2)).toBe("Second")
			expect(Rules.nth(9)).toBe("Later")
			expect(Rules.family("Craft.Recipe")).toBe("Craft")
		end)
		it("frustration classes stay distinct; a single rule refusal is not frustration", function()
			expect(Rules.classify("Disconnected", 1)).toBe("Technical")
			expect(Rules.classify("Defeated", 1)).toBe("IntendedDifficulty")
			expect(Rules.classify("LeftWhileRed", 1)).toBe("Choice")
			expect(Rules.classify("TutorialSkipped", 1)).toBe("Choice")
			expect(Rules.classify("DiscoveryStruggle", 1)).toBe("Unclear")
			expect(Rules.classify("AdmissionRefused", 1)).toBeNil()
			expect(Rules.classify("AdmissionRefused", Config.RepeatAfter)).toBe("Unclear")
			expect(Rules.classify("Whatever", 9)).toBeNil()
		end)
		it("cohorts", function()
			expect(Rules.cohort({ extractions = 0 })).toBe("New")
			expect(Rules.cohort({ extractions = 3, inTutorial = true })).toBe("New")
			expect(Rules.cohort({ extractions = 1, beginner = true })).toBe("Early")
			expect(Rules.cohort({ extractions = 9 })).toBe("Established")
			expect(Rules.cohort({ extractions = 9, returning = true })).toBe("Returning")
		end)
		it("mature cohorts: a window is read only after it fully elapsed (+ buffer)", function()
			expect(Rules.matureAt(100, "D7")).toBe(100 + 7 + Config.MatureBufferDays)
			expect(Rules.isMature(100, 107, "D7")).toBe(false)
			expect(Rules.isMature(100, 108, "D7")).toBe(true)
			expect(Rules.isMature(100, 200, "D30")).toBe(true)
			expect(Rules.matureAt(100, "D2")).toBeNil()
		end)
		it("rates carry a Wilson interval and small samples are descriptive only", function()
			local small = Rules.rate(3, 6)
			expect(small.descriptive).toBe(true)
			expect(small.rate).toBe(0.5)
			expect(small.low < 0.5 and small.high > 0.5).toBe(true)
			local large = Rules.rate(70, 100)
			expect(large.descriptive).toBe(false)
			expect(large.low).toBeNear(0.604, 0.01)
			expect(large.high).toBeNear(0.781, 0.01)
			expect(Rules.rate(0, 0).rate).toBeNil()
			expect(Rules.rate(5, 2).descriptive).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	-- The real ExperienceAnalyticsService under the harness
	---------------------------------------------------------------------------

	type Opts = {
		flags: { [string]: boolean }?,
		studio: boolean?,
		debugAttr: boolean?,
		failing: boolean?,
		extractions: number?,
		place: string?,
		inTutorial: boolean?,
	}

	local function harness(opts: Opts?)
		local options: Opts = opts or {}
		local flags = options.flags or { Analytics048 = true }
		local calls: { any } = {}
		local function log(kind: string)
			return function(_, ...)
				if options.failing then
					error("AnalyticsService is down")
				end
				table.insert(calls, { kind = kind, args = { ... } })
			end
		end
		local analytics = {
			LogCustomEvent = log("Custom"),
			LogFunnelStepEvent = log("Funnel"),
			LogOnboardingFunnelStepEvent = log("Onboarding"),
		}
		local env, fakes = Services.engine(Runtime, {
			AnalyticsService = analytics,
			RunService = {
				IsStudio = function()
					return options.studio == true
				end,
			},
		})
		local closeCallbacks: { () -> () } = {}
		rawset(env.game, "BindToClose", function(_, callback)
			table.insert(closeCallbacks, callback)
		end)
		env.workspace.GetAttribute = function(_, name: string)
			if name == Config.StudioDebugAttribute then
				return options.debugAttr == true
			end
			return nil
		end
		local player = Services.player(4812, fakes.Players)
		table.insert(fakes.Players.list, player)
		local data: any = {
			Stats = { Extractions = options.extractions or 0, Raids = 0 },
			Expedition = { Completed = 0, LastSettledAt = 0 },
			Run = nil,
		}
		local hooks: { [string]: (...any) -> () } = {}
		local function ownerFake(name: string, methods: { string }, extra: { [string]: any }?): any
			local o: any = {}
			for _, method in methods do
				o[method] = function(_, callback)
					hooks[`{name}.{method}`] = callback
				end
			end
			for key, value in extra or {} do
				o[key] = value
			end
			return o
		end
		local state = { streak = 0, pending = false, red = false, inTutorial = options.inTutorial == true }
		local loaded, releasing = {}, {}
		local registry: any = {
			DataService = {
				GetData = function(_, who)
					return if who == player then data else nil
				end,
				OnLoaded = function(_, callback)
					table.insert(loaded, callback)
				end,
				OnReleasing = function(_, callback)
					table.insert(releasing, callback)
				end,
			},
			RaidService = ownerFake("RaidService", { "OnRunStarted", "OnRunEnded" }, {
				HasPendingSettlement = function()
					return state.pending
				end,
				IsRed = function()
					return state.red
				end,
			}),
			TutorialService = ownerFake("TutorialService", { "OnMilestone" }, {
				InTutorial = function()
					return state.inTutorial
				end,
				PrologueStage = function()
					return if state.inTutorial then "Fight" else nil
				end,
			}),
			RecoveryService = ownerFake("RecoveryService", { "OnFriction" }),
			AdventureGuideService = ownerFake("AdventureGuideService", { "OnGuideEvent" }),
			DiscoveryService = ownerFake("DiscoveryService", { "OnMarked" }),
			ReturnService = ownerFake("ReturnService", { "OnRecap" }),
			SpellService = ownerFake("SpellService", { "OnCastAccepted" }),
			CombatService = ownerFake("CombatService", { "OnDamaged" }),
			LootService = ownerFake("LootService", { "OnFound" }),
			ContractService = ownerFake("ContractService", { "OnCompleted" }),
			SpellbookService = ownerFake("SpellbookService", { "OnSchoolChosen" }),
			ExpeditionService = {
				LossStreak = function()
					return state.streak
				end,
				IsBeginner = function()
					return (data.Stats.Extractions or 0) < 5
				end,
			},
		}
		local modules = {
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
		}
		local Service = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/ExperienceAnalyticsService",
			env,
			modules
		)
		Service.MoveSamples = 0
		Service:Init(registry)
		Service:Start()
		local function fire(hook: string, ...: any)
			local callback = hooks[hook]
			assert(callback, `no hook {hook}`)
			callback(...)
		end
		local function load()
			for _, callback in loaded do
				callback(player, data)
			end
		end
		local function leave()
			for _, callback in releasing do
				callback(player, data)
			end
		end
		local function names(kind: string?): { string }
			local out = {}
			for _, call in calls do
				if kind == nil or call.kind == kind then
					table.insert(out, if call.kind == "Custom" then call.args[2] else call.args[3] or call.args[2])
				end
			end
			return out
		end
		return {
			Service = Service,
			player = player,
			data = data,
			state = state,
			calls = calls,
			fire = fire,
			load = load,
			leave = leave,
			names = names,
			hooks = hooks,
			env = env,
			close = function()
				for _, callback in closeCallbacks do
					callback()
				end
			end,
		}
	end

	local function has(list: { string }, value: string): boolean
		return table.find(list, value) ~= nil
	end

	local function count(list: { string }, value: string): number
		local n = 0
		for _, v in list do
			if v == value then
				n += 1
			end
		end
		return n
	end

	describe("0.48 WP12 | ExperienceAnalyticsService", function()
		it("flag off: inert. No hook handler sends anything", function()
			local h = harness({ flags = {} })
			h.load()
			h.fire("TutorialService.OnMilestone", h.player, "Join", { stage = "Fight" })
			h.fire("SpellService.OnCastAccepted", h.player, "Fireball")
			h.fire("RecoveryService.OnFriction", h.player, "Defeated", "Gameplay")
			h.leave()
			expect(#h.calls).toBe(0)
			expect(#h.Service.recent).toBe(0)
		end)

		it("opening funnel: verified milestones become ordered onboarding steps, once each", function()
			local h = harness()
			h.load()
			h.fire("TutorialService.OnMilestone", h.player, "Join", { stage = "Fight", sinceJoin = 2 })
			h.fire("TutorialService.OnMilestone", h.player, "Control", { sinceJoin = 4 })
			h.fire("TutorialService.OnMilestone", h.player, "CastAccepted", { sinceJoin = 20 })
			h.fire("TutorialService.OnMilestone", h.player, "CastAccepted", { sinceJoin = 22 })
			h.fire("SpellService.OnCastAccepted", h.player, "Fireball")
			h.fire("TutorialService.OnMilestone", h.player, "Hit", { sinceJoin = 25 })
			h.fire("TutorialService.OnMilestone", h.player, "Victory", { sinceJoin = 40 })
			h.fire("TutorialService.OnMilestone", h.player, "BellTaken", { sinceJoin = 70 })
			h.fire("TutorialService.OnMilestone", h.player, "GateStart", { sinceJoin = 90 })
			h.fire("TutorialService.OnMilestone", h.player, "GateComplete", { outcome = "committed", sinceJoin = 99 })
			local steps = {}
			for _, call in h.calls do
				expect(call.kind).toBe("Onboarding")
				table.insert(steps, call.args[2])
			end
			-- 1 join, 2 control, 4 spell, 5 hit, 6 victory, 7 loot, 8 gate, 9 extract, 10 opening ended
			expect(table.concat(steps, ",")).toBe("1,2,4,5,6,7,8,9,10")
			local onboarding = h.names("Onboarding")
			expect(count(onboarding, "FirstSpell")).toBe(1)
			-- the elapsed field comes from the owner's own join clock
			local spell = h.calls[3]
			expect(spell.args[3]).toBe("FirstSpell")
			expect(spell.args[4].CustomField01).toBe("elapsed:10-30s")
			expect(spell.args[4].CustomField02).toBe("sinceControl:0-10s")
		end)

		it("only verified facts: a rejected bank, a replay or a hit before any cast never emits", function()
			local h = harness()
			h.load()
			h.fire("TutorialService.OnMilestone", h.player, "Hit", {})
			h.fire("TutorialService.OnMilestone", h.player, "Victory", {})
			h.fire("TutorialService.OnMilestone", h.player, "GateComplete", { outcome = "rejected" })
			h.fire("TutorialService.OnMilestone", h.player, "CastAccepted", { replay = true })
			h.fire("TutorialService.OnMilestone", h.player, "NotAMilestone", {})
			local onboarding = h.names("Onboarding")
			expect(has(onboarding, "FirstHit")).toBe(false)
			expect(has(onboarding, "FirstCombatVictory")).toBe(false)
			expect(has(onboarding, "FirstExtract")).toBe(false)
			expect(has(onboarding, "FirstSpell")).toBe(false)
			-- a player hit is not a first hit on a creature
			h.fire("SpellService.OnCastAccepted", h.player, "Fireball")
			local other = Services.player(9, nil)
			local character = {}
			other.Character = character
			table.insert(h.env.game:GetService("Players").list, other)
			h.fire("CombatService.OnDamaged", { Parent = character }, { source = h.player, amount = 5 })
			expect(has(h.names("Onboarding"), "FirstHit")).toBe(false)
			h.fire("CombatService.OnDamaged", { Parent = {} }, { source = h.player, amount = 5 })
			expect(has(h.names("Onboarding"), "FirstHit")).toBe(true)
			-- loot while Red is not legitimate first loot
			h.state.red = true
			h.fire("LootService.OnFound", h.player, {}, {})
			expect(has(h.names("Onboarding"), "FirstLoot")).toBe(false)
			h.state.red = false
			h.fire("LootService.OnFound", h.player, {}, {})
			expect(has(h.names("Onboarding"), "FirstLoot")).toBe(true)
		end)

		it("onboarding funnel only for the New cohort; established players never log it", function()
			local h = harness({ extractions = 12 })
			h.load()
			h.fire("TutorialService.OnMilestone", h.player, "Join", { stage = "Fight" })
			h.fire("SpellService.OnCastAccepted", h.player, "Fireball")
			expect(#h.names("Onboarding")).toBe(0)
		end)

		it("first ordinary adventure: start, authoritative extraction settlement, safe Tavern return", function()
			local h = harness({ place = "Map" })
			h.load()
			h.data.Stats.Raids = 1
			h.data.Run = { StartedAt = os.time() + 1, Role = nil }
			h.fire("RaidService.OnRunStarted", h.player)
			-- a death settles nothing successful
			h.fire("RaidService.OnRunEnded", h.player, { outcome = "Died", runId = "r0" })
			expect(has(h.names("Onboarding"), "FirstExtract")).toBe(false)
			h.data.Stats.Extractions = 1
			h.fire("RaidService.OnRunEnded", h.player, { outcome = "Extracted", runId = "r1" })
			local onboarding = h.names("Onboarding")
			expect(has(onboarding, "AdventureStarted")).toBe(true)
			expect(has(onboarding, "FirstExtract")).toBe(true)
			expect(has(onboarding, "AdventureCompleted")).toBe(true)
			local custom = h.names("Custom")
			expect(has(custom, "IndependentActivityStarted")).toBe(true)
			expect(has(custom, "IndependentActivityCompleted")).toBe(true)
			-- the hub load afterwards (another server): confirmed safe return
			local hub = harness({ extractions = 1 })
			hub.data.Expedition.LastSettledAt = os.time() - 30
			hub.load()
			expect(has(hub.names("Onboarding"), "TavernReturn")).toBe(true)
			-- pending settlement = not confirmed
			local pending = harness({ extractions = 1 })
			pending.data.Expedition.LastSettledAt = os.time() - 30
			pending.state.pending = true
			pending.load()
			expect(has(pending.names("Onboarding"), "TavernReturn")).toBe(false)
		end)

		it("a map arrival re-firing OnRunStarted is not a second start", function()
			local h = harness({ place = "Map" })
			h.load()
			h.data.Run = { StartedAt = os.time() - 120 }
			h.fire("RaidService.OnRunStarted", h.player)
			expect(has(h.names("Onboarding"), "AdventureStarted")).toBe(false)
		end)

		it("dedupe per session: repeated facts send once; another feature is its own first use", function()
			local h = harness({ extractions = 8 })
			h.load()
			for _ = 1, 4 do
				h.fire("DiscoveryService.OnMarked", h.player, "Craft.Recipe", "use")
				h.fire(
					"AdventureGuideService.OnGuideEvent",
					h.player,
					"Shown",
					{ key = "Craft.A", category = "Artisan" }
				)
			end
			local custom = h.names("Custom")
			expect(count(custom, "FeatureUse")).toBe(1)
			expect(count(custom, "GuideEvent")).toBe(1)
			-- a different feature of the same family is its own first use
			h.fire("DiscoveryService.OnMarked", h.player, "Craft.Other", "use")
			expect(count(h.names("Custom"), "FeatureUse")).toBe(2)
		end)

		it("frustration and interface friction: classes distinct, rule refusals Single then Repeated", function()
			local h = harness({ extractions = 8 })
			h.load()
			h.fire("RecoveryService.OnFriction", h.player, "Disconnected", "Technical")
			h.fire("RecoveryService.OnFriction", h.player, "Defeated", "Gameplay")
			for _ = 1, Config.RepeatAfter do
				h.fire("RecoveryService.OnFriction", h.player, "AdmissionRefused", "Rule")
			end
			local classes, failures = {}, {}
			for _, call in h.calls do
				if call.args[2] == "FrustrationClassified" then
					table.insert(classes, call.args[4].CustomField01)
				elseif call.args[2] == "UIActionFailed" then
					table.insert(failures, call.args[4].CustomField02)
				end
			end
			expect(table.concat(classes, ",")).toBe("result:Technical,result:IntendedDifficulty,result:Unclear")
			expect(table.concat(failures, ",")).toBe("result:Single,result:Repeated")
			expect(has(h.names("Custom"), "RecoveryOffered")).toBe(true)
		end)

		it("recovery after failure: an extraction right after losses counts once per run", function()
			local h = harness({ extractions = 8 })
			h.load()
			h.state.streak = 2
			h.fire("RaidService.OnRunEnded", h.player, { outcome = "Extracted", runId = "r9" })
			h.fire("RaidService.OnRunEnded", h.player, { outcome = "Extracted", runId = "r9" })
			expect(count(h.names("Custom"), "RecoverySucceeded")).toBe(1)
			h.state.streak = 0
			h.fire("RaidService.OnRunEnded", h.player, { outcome = "Extracted", runId = "r10" })
			expect(count(h.names("Custom"), "RecoverySucceeded")).toBe(1)
		end)

		it("return funnel: shown -> claimed -> resumed; resumed never without a recap", function()
			local none = harness({ extractions = 8 })
			none.load()
			none.fire("RaidService.OnRunStarted", none.player)
			none.data.Run = { StartedAt = os.time() + 1 }
			none.fire("RaidService.OnRunStarted", none.player)
			expect(#none.names("Funnel")).toBe(0)
			local h = harness({ extractions = 8 })
			h.load()
			h.fire("ReturnService.OnRecap", h.player, "Shown", { tier = "Week" })
			h.fire("ReturnService.OnRecap", h.player, "Claimed", { tier = "Week" })
			h.fire("AdventureGuideService.OnGuideEvent", h.player, "Accepted", { key = "Exp", category = "Expedition" })
			h.data.Run = { StartedAt = os.time() + 1 }
			h.fire("RaidService.OnRunStarted", h.player)
			local steps = {}
			for _, call in h.calls do
				if call.kind == "Funnel" then
					expect(call.args[2]).toBe("Return048")
					expect(type(call.args[3])).toBe("string")
					table.insert(steps, call.args[4])
				end
			end
			expect(table.concat(steps, ",")).toBe("1,2,3")
		end)

		it("privacy: an out-of-vocabulary value from an owner is dropped, never sent", function()
			local h = harness({ extractions = 8 })
			h.load()
			h.fire("AdventureGuideService.OnGuideEvent", h.player, "Shown", { key = "x", category = "Player123" })
			-- unknown category maps to Other; an unknown family is rejected outright
			h.fire("DiscoveryService.OnMarked", h.player, "Nobody.Knows", "use")
			for _, call in h.calls do
				for _, arg in call.args do
					if type(arg) == "table" then
						for _, value in arg do
							expect(string.find(tostring(value), "Player123", 1, true)).toBeNil()
						end
					end
				end
			end
			expect(count(h.names("Custom"), "FeatureUse")).toBe(0)
			expect(count(h.names("Custom"), "GuideEvent")).toBe(1)
			-- direct Emit with an extra field is refused
			expect(h.Service:Emit(h.player, "SessionEnd", { result = "SafeStop", name = "Bob" })).toBe(false)
		end)

		it("an AnalyticsService failure never reaches the owner that fired the hook", function()
			local h = harness({ failing = true })
			h.load()
			local ok = pcall(function()
				h.fire("TutorialService.OnMilestone", h.player, "Join", { stage = "Fight" })
				h.fire("SpellService.OnCastAccepted", h.player, "Fireball")
				h.fire("RecoveryService.OnFriction", h.player, "Defeated", "Gameplay")
				h.fire("DiscoveryService.OnMarked", h.player, 42, nil)
				h.fire("AdventureGuideService.OnGuideEvent", h.player, "Shown", nil)
				h.fire("CombatService.OnDamaged", nil, nil)
				h.leave()
			end)
			expect(ok).toBe(true)
			expect(#h.calls).toBe(0)
			-- the events were still accepted locally (the send itself failed)
			expect(#h.Service.recent > 0).toBe(true)
		end)

		it("Studio: silent by default; with the debug attribute, printed and buffered, never sent", function()
			local quiet = harness({ studio = true })
			quiet.load()
			quiet.fire("SpellService.OnCastAccepted", quiet.player, "Fireball")
			expect(#quiet.calls).toBe(0)
			expect(#quiet.Service.recent).toBe(0)
			local loud = harness({ studio = true, debugAttr = true })
			loud.load()
			loud.fire("SpellService.OnCastAccepted", loud.player, "Fireball")
			expect(#loud.calls).toBe(0)
			expect(#loud.Service.recent >= 2).toBe(true)
			expect(loud.Service.recent[2].name).toBe("FirstSpell")
		end)

		it("session end: safe stop in a hub, tutorial abandonment stage, server close", function()
			local h = harness({ inTutorial = true })
			h.load()
			h.fire("TutorialService.OnMilestone", h.player, "Victory", {})
			h.leave()
			local stageLeft, ended
			for _, call in h.calls do
				if call.args[2] == "TutorialStageLeft" then
					stageLeft = call.args[4]
				elseif call.args[2] == "SessionEnd" then
					ended = call.args[4]
				end
			end
			expect(stageLeft.CustomField01).toBe("stage:Victory")
			expect(ended.CustomField01).toBe("result:Unknown")
			local safe = harness({ extractions = 4 })
			safe.load()
			safe.leave()
			expect(safe.calls[1].args[4].CustomField01).toBe("result:SafeStop")
			local mid = harness({ extractions = 4, place = "Map" })
			mid.load()
			mid.leave()
			expect(mid.calls[1].args[4].CustomField01).toBe("result:Unknown")
			local shutdown = harness({ extractions = 4 })
			shutdown.load()
			shutdown.close()
			shutdown.leave()
			expect(shutdown.calls[1].args[4].CustomField01).toBe("result:ServerClose")
		end)

		it("owner hooks exist on the owners and are fire-and-forget (no subscriber is read)", function()
			for path, hook in
				{
					["src/server/Services/Common/AdventureGuideService.luau"] = "function AdventureGuideService:OnGuideEvent(",
					["src/server/Services/Common/DiscoveryService.luau"] = "function DiscoveryService:OnMarked(",
					["src/server/Services/Common/ReturnService.luau"] = "function ReturnService:OnRecap(",
					["src/server/Services/Common/TutorialService.luau"] = "function TutorialService:OnMilestone(",
					["src/server/Services/Common/RecoveryService.luau"] = "function RecoveryService:OnFriction(",
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, hook, 1, true) ~= nil).toBe(true)
				expect(string.find(source, "task.spawn(callback", 1, true) ~= nil).toBe(true)
			end
		end)

		it("rate cap: a flood of distinct facts is capped per minute", function()
			local h = harness({ extractions = 8 })
			h.load()
			for i = 1, Config.RatePerMinute + 10 do
				h.fire("RecoveryService.OnFriction", h.player, "Defeated", "Gameplay")
				local _ = i
			end
			expect(#h.calls <= Config.RatePerMinute).toBe(true)
		end)

		it("first move: server-observed displacement after control, teleports re-anchor", function()
			local h = harness()
			h.Service.MoveSamples = 60
			h.Service.MoveSampleSeconds = 0.01
			local root: any = { Position = Runtime.Vector3.new(0, 0, 0) }
			h.player.Character = {
				FindFirstChild = function()
					return root
				end,
			}
			h.load()
			task.wait(0.03)
			root.Position = Runtime.Vector3.new(500, 0, 0) -- a server teleport: re-anchors
			task.wait(0.03)
			expect(has(h.names("Onboarding"), "FirstMove")).toBe(false)
			root.Position = Runtime.Vector3.new(507, 0, 0)
			task.wait(0.05)
			expect(has(h.names("Onboarding"), "FirstMove")).toBe(true)
		end)
	end)
end
