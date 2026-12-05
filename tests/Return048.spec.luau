--!strict
-- 0.48 WP11 Return and retention (PX07-41..59; Bible §27 / §28). Pure rules
-- (ReturnRules, Config/Return048, Config/UpdateNotes048) and the real
-- ReturnService under the Lune service harness: the recap is built only from
-- owner facts, pending claims come before suggestions, absence tiers and the
-- preference adapt it, the previous goal is restored or its reason given, the
-- keepsake is offered only when eligible and claimed once, the login cycle
-- pauses instead of resetting, no string pressures or shames, and flag off
-- is inert.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local task = require("@lune/task")
	local Config = Runtime.require("ReplicatedStorage/Shared/Config/Return048")
	local UpdateNotes = Runtime.require("ReplicatedStorage/Shared/Config/UpdateNotes048")
	local ReturnRules = Runtime.require("ReplicatedStorage/Shared/Util/ReturnRules")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local Settings = Runtime.require("ReplicatedStorage/Shared/Config/Settings")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local Progression03 = Runtime.require("ReplicatedStorage/Shared/Config/Progression03")
	local Season = Runtime.require("ReplicatedStorage/Shared/Config/Season")
	local PlayerConfig = Runtime.require("ReplicatedStorage/Shared/Config/Player")
	local Regions = Runtime.require("ReplicatedStorage/Shared/Config/Regions")
	local GuideRules = Runtime.require("ReplicatedStorage/Shared/Util/GuideRules")
	local ProgressRules = Runtime.require("ServerScriptService/Server/Util/ProgressRules")
	local ContractBoard = Runtime.require("ServerScriptService/Server/Util/ContractBoard")
	local Readiness = Runtime.require("ServerScriptService/Server/Util/Readiness048")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")

	local DAY = 86400

	local function facts(extra: { [string]: any }?): any
		local f: any = {
			absence = 2 * DAY,
			priorPlay = true,
			pref = "Full",
			settlementPending = false,
			inbox = 0,
			login = nil,
			keepsake = false,
			goal = nil,
			crafts = {},
			research = false,
			garden = 0,
			study = false,
			business = nil,
			contracts = 0,
			readiness = nil,
			rested = nil,
			notes = {},
			lessons = false,
			motivations = {},
			lastRecap = false,
		}
		for key, value in extra or {} do
			f[key] = value
		end
		return f
	end

	local function ids(list: { any }): string
		local out = {}
		for _, entry in list do
			table.insert(out, entry.id)
		end
		return table.concat(out, ",")
	end

	describe("0.48 WP11 | ReturnRules", function()
		it("absence tiers: none below 12 h or for a new profile; Returning when the length is unknown", function()
			expect(ReturnRules.tier(nil, false)).toBeNil()
			expect(ReturnRules.tier(nil, true)).toBe("Returning")
			expect(ReturnRules.tier(3600, true)).toBeNil()
			expect(ReturnRules.tier(DAY, true)).toBe("Day")
			expect(ReturnRules.tier(8 * DAY, true)).toBe("Week")
			expect(ReturnRules.tier(31 * DAY, true)).toBe("Month")
			expect(ReturnRules.tier(100 * DAY, false)).toBe("Months")
			expect(ReturnRules.tier(0 / 0, true)).toBe("Returning")
		end)

		it("prior play is read from the save, never guessed", function()
			local veteran = Saves.ByVersion[Data.Template.DataVersion]()
			expect(ReturnRules.priorPlay(veteran)).toBe(true)
			expect(ReturnRules.priorPlay({ Level = 1, Stats = { Raids = 0 }, Onboarding = {} })).toBe(false)
			expect(ReturnRules.priorPlay({ Level = 1, Onboarding = { Tutorial = { SkippedAt = 5 } } })).toBe(true)
			expect(ReturnRules.priorPlay(nil)).toBe(false)
		end)

		it("pending claims come before the goal, finished work and every suggestion (PX07-43)", function()
			local recap = ReturnRules.build(facts({
				absence = 40 * DAY,
				settlementPending = true,
				inbox = 2,
				login = { day = 3, gold = 100 },
				keepsake = true,
				goal = { id = "Goal", group = "Goal", key = "Return.Goal.Changed" },
				crafts = { "Workshop" },
				research = true,
				notes = { "Guide" },
				motivations = { "Social" },
			}))
			expect(recap ~= nil).toBe(true)
			expect(recap.critical.id).toBe("Settlement")
			-- at most three prominent ordinary entries plus the critical claim (Bible §27)
			expect(#recap.entries).toBe(Config.MaxProminent)
			expect(ids(recap.entries)).toBe("Inbox,Login,Keepsake")
			-- everything else is on demand, still in priority order
			expect(ids(recap.more)).toBe("Goal,Craft.Workshop,Research,Note.Guide,Refresher,Way.Social")
			local last = 0
			for _, entry in recap.entries do
				expect(ReturnRules.rank(entry) >= last).toBe(true)
				last = ReturnRules.rank(entry)
			end
			for _, entry in recap.more do
				expect(ReturnRules.rank(entry) >= ReturnRules.rank(recap.entries[#recap.entries])).toBe(true)
			end
		end)

		it("built only from facts: no facts, no card (no dummy entries, PX07-41 / PX07-49)", function()
			expect(ReturnRules.build(facts())).toBeNil()
			-- a refresher alone is optional information, never a reason for a card
			expect(ReturnRules.build(facts({ absence = 3 * DAY, motivations = { "Social" } }))).toBeNil()
			-- a short absence or a new profile gets nothing, whatever is pending
			expect(ReturnRules.build(facts({ absence = 3600, inbox = 3 }))).toBeNil()
			local fresh = facts({ priorPlay = false, inbox = 3 })
			fresh.absence = nil
			expect(ReturnRules.build(fresh)).toBeNil()
			fresh.priorPlay = true -- the same pending claim for a profile that played before
			expect(ReturnRules.build(fresh).tier).toBe("Returning")
		end)

		it("absence tiers adapt the optional information (PX07-48)", function()
			local base = { notes = { "Guide" }, readiness = { key = "Return.Ready.Match", args = { name = "H" } } }
			local function prominent(absence: number?): string
				local f = facts(base)
				f.absence = absence
				local recap = ReturnRules.build(f)
				return if recap then ids(recap.entries) else "none"
			end
			expect(prominent(DAY)).toBe("none") -- one day: only real claims and the goal
			expect(prominent(8 * DAY)).toBe("Ready") -- a week: relevant status
			expect(prominent(40 * DAY)).toBe("Ready,Note.Guide,Refresher") -- a month: changes + optional practice
			local months = ReturnRules.build(facts({ absence = 120 * DAY, motivations = { "Mastery" } }))
			expect(ids(months.entries)).toBe("Refresher,Way.Mastery") -- guided reacquaintance
			-- the one-day recap still has the status on demand
			local day = ReturnRules.build(facts({ absence = DAY, inbox = 1, readiness = base.readiness }))
			expect(ids(day.entries)).toBe("Inbox")
			expect(string.find(ids(day.more), "Ready", 1, true) ~= nil).toBe(true)
		end)

		it("the preference: Brief keeps claims and the goal, Off shows no card", function()
			local f = facts({ absence = 40 * DAY, inbox = 1, research = true, notes = { "Guide" } })
			f.pref = "Brief"
			local brief = ReturnRules.build(f)
			expect(ids(brief.entries)).toBe("Inbox")
			f.pref = "Off"
			expect(ReturnRules.build(f)).toBeNil()
		end)

		it("restores the pinned goal, or says why it is unavailable (PX07-42)", function()
			local active = ReturnRules.goal(
				{ name = "Fireball", state = "active", steps = { { text = "Reach level 5", done = false } } },
				"",
				{}
			)
			expect(active.key).toBe("Return.Goal.Pin")
			expect(active.args.step).toBe("Reach level 5")
			local expired = ReturnRules.goal(
				{ name = "Old Relic", state = "expired", why = "It is no longer offered." },
				"",
				{}
			)
			expect(expired.key).toBe("Return.Goal.PinUnavailable")
			expect(expired.args.why).toBe("It is no longer offered.")
			expect(ReturnRules.goal({ name = "Fireball", state = "done" }, "", {}).key).toBe("Return.Goal.PinDone")
			-- no pin: the previous guide primary
			local snapshot = {
				primary = { key = "Quest.Board", title = "Take a quest" },
				all = {},
				locked = { { key = "Expedition.Silverport", title = "Silverport", why = "Needs level 10." } },
			}
			expect(ReturnRules.goal(nil, "Quest.Board", snapshot).key).toBe("Return.Goal.Continue")
			local locked = ReturnRules.goal(nil, "Expedition.Silverport", snapshot)
			expect(locked.key).toBe("Return.Goal.Unavailable")
			expect(locked.args.why).toBe("Needs level 10.")
			expect(ReturnRules.goal(nil, "Home.Garden", snapshot).key).toBe("Return.Goal.Changed")
			expect(ReturnRules.goal(nil, "", snapshot)).toBeNil()
			expect(ReturnRules.goal(nil, nil, nil)).toBeNil()
		end)

		it("equipment readiness reuses Recovery's readiness model (PX07-47)", function()
			local region = Regions.ByMapId.Map1
			local function model(tiers: { number }, kitDue: boolean): any
				return Readiness.build({
					mapId = "Map1",
					region = region,
					equippedTiers = tiers,
					kitDue = kitDue,
					flags = {},
				})
			end
			expect(ReturnRules.readiness(model({}, true)).key).toBe("Recovery.Ready.NoGearKit")
			expect(ReturnRules.readiness(model({ 1 }, true)).key).toBe("Recovery.Ready.KitGap")
			local ok = ReturnRules.readiness(model({ region.tier }, false))
			expect(ok.key).toBe("Return.Ready.Match")
			expect(ok.args.name).toBe(model({ 1 }, false).name)
			local refused = model({ 1 }, false)
			refused.admitted = false
			expect(ReturnRules.readiness(refused)).toBeNil()
		end)

		it("update notes: live, relevant, unseen, capped; every note has truthful text (PX07-46)", function()
			local all = function()
				return true
			end
			local none = function()
				return false
			end
			local relevance = { any = true, hasRuns = true, houseOwned = false, hasLearned = true, hasGrimoire = true }
			local shown = ReturnRules.notes(UpdateNotes.List, all, relevance, {}, 99)
			for _, id in shown do
				expect(relevance[UpdateNotes.ById[id].when]).toBe(true)
			end
			expect(table.find(shown, "Professions")).toBeNil() -- no house: not relevant
			expect(#ReturnRules.notes(UpdateNotes.List, none, relevance, {}, 99)).toBe(0) -- Release: nothing live
			expect(table.find(ReturnRules.notes(UpdateNotes.List, all, relevance, { Guide = true }, 99), "Guide")).toBeNil()
			expect(#ReturnRules.notes(UpdateNotes.List, all, relevance, {}, 2)).toBe(2)
			for _, note in UpdateNotes.List do
				expect(Strings.en[`Return.Note.{note.id}`] ~= nil).toBe(true)
				for _, flag in note.flags do
					expect(Features.Flags[flag] ~= nil).toBe(true)
				end
			end
			-- noteFacts read the save
			local veteran = Saves.ByVersion[Data.Template.DataVersion]()
			local f = ReturnRules.noteFacts(veteran)
			expect(f.hasRuns and f.hasLearned and f.hasGrimoire and f.hasStash).toBe(true)
		end)

		it("veteran ways to play list live features only (PX07-59)", function()
			local only = function(flag: string): boolean
				return flag == "Professions047"
			end
			local list = ReturnRules.motivations(Config.Motivations, only, { grimoireNear = true })
			expect(table.concat(list, ",")).toBe("CollectionNear,Professions,Social")
			local plain = ReturnRules.motivations(Config.Motivations, only, {})
			expect(table.concat(plain, ",")).toBe("Collection,Professions,Social")
			for _, row in Config.Motivations do
				expect(Strings.en[`Return.Way.{row.id}`] ~= nil).toBe(true)
			end
		end)

		it("RequestRecap actions are validated", function()
			expect(ReturnRules.request("Open", nil)).toBe("Open")
			expect(ReturnRules.request("Dismiss", nil)).toBe("Dismiss")
			expect(ReturnRules.request("Keepsake", nil)).toBe("Keepsake")
			expect(ReturnRules.request("Grant", nil)).toBeNil()
			expect(ReturnRules.request("Open", "x")).toBeNil()
			expect(ReturnRules.request(5, nil)).toBeNil()
			expect(ReturnRules.request(string.rep("a", 40), nil)).toBeNil()
		end)
	end)

	describe("0.48 WP11 | engagement ethics (PX07-51..58)", function()
		it("the login cycle is seven days and pauses on missed days instead of resetting (PX07-51)", function()
			expect(#Progression03.LoginCycle).toBe(7)
			local day = 20000
			-- claimed day 3 of the cycle, then away for a month: the next claim is day 4
			local gold, newDay, index = ProgressRules.login(day, 3, (day + 30) * DAY + 10)
			expect(index).toBe(4)
			expect(gold).toBe(Progression03.LoginCycle[4])
			expect(newDay).toBe(day + 30)
			-- the next calendar day continues too
			expect(select(3, ProgressRules.login(day, 3, (day + 1) * DAY))).toBe(4)
			-- once a day
			expect((ProgressRules.login(day, 3, day * DAY + 500))).toBeNil()
			-- the cycle wraps after day 7, never below day 1
			expect(select(3, ProgressRules.login(day, 7, (day + 5) * DAY))).toBe(1)
		end)

		it("rested XP fills while away, drains only while playing, never expires (PX07-52)", function()
			local away = Progression03.RestedAwayHours * 3600
			expect(ProgressRules.restedAfter(0, 1000, 1000 + away)).toBe(Progression03.RestedActiveSeconds)
			expect(ProgressRules.restedAfter(0, 1000, 1000 + away - 1)).toBe(0)
			-- a long absence never takes rested time away
			expect(ProgressRules.restedAfter(900, 1000, 1000 + 400 * DAY)).toBe(Progression03.RestedActiveSeconds)
			expect(ProgressRules.restedAfter(1200, 1000, 1001)).toBe(1200)
			expect(ProgressRules.restedTick(60, 30)).toBe(30)
			local text = Strings.en["Return.Status.Rested"]
			expect(string.find(text, "no rush", 1, true) ~= nil).toBe(true)
		end)

		it("season progress comes from ordinary play, with no paid level skip (PX07-53)", function()
			expect(Season.Xp.Expedition > 0 and Season.Xp.DailyContract > 0 and Season.Xp.WeeklyContract > 0).toBe(true)
			for key in Season do
				expect(string.find(string.lower(tostring(key)), "skip", 1, true)).toBeNil()
			end
		end)

		it("contracts are optional: an expired one leaves the board with no penalty (PX07-54)", function()
			local state = ContractBoard.newState()
			state.Active = { { Id = "Daily-1-1", Template = "D.Kills.5", Progress = 0, Expires = 100 } }
			local before = table.clone(state)
			expect(ContractBoard.prune(state, 99)).toBe(0)
			expect(ContractBoard.prune(state, 100)).toBe(1)
			expect(#state.Active).toBe(0)
			expect(state.Next).toBe(before.Next)
			for key in state do
				expect(key == "Boards" or key == "Active" or key == "Next").toBe(true)
			end
		end)

		it("no player text pressures, shames or fakes urgency (PX07-56 / PX07-58)", function()
			local offenders = {}
			for key, value in Strings.en do
				local phrase = ReturnRules.urgent(value)
				if phrase then
					table.insert(offenders, `{key}: {phrase}`)
				end
			end
			table.sort(offenders)
			expect(table.concat(offenders, "\n")).toBe("")
			expect(ReturnRules.urgent("Last chance! Don't miss it")).toBe("last chance")
			-- the Return copy itself: no deadline words at all
			for key, value in Strings.en do
				if string.sub(key, 1, 7) == "Return." then
					local lower = string.lower(value)
					for _, word in { "hurry", "expires soon", "limited", "streak", "missed you" } do
						expect(string.find(lower, word, 1, true)).toBeNil()
					end
				end
			end
		end)

		it("the recap preference is a whitelisted setting behind Return048", function()
			local pref = Settings.Prefs.ReturnRecap
			expect(pref.default).toBe("Full")
			expect(pref.flag).toBe("Return048")
			expect(table.concat(pref.options, ",")).toBe("Full,Brief,Off")
			expect(Features.Flags.Return048.default).toBe(false)
		end)

		it("save: Experience.Return.Notes is optional and validated (no version bump)", function()
			local save = Saves.ByVersion[Data.Template.DataVersion]()
			SaveMigrations.run(save)
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			save.Experience.Return.Notes = { Guide = true }
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			save.Experience.Return.Notes = { Guide = "yes" }
			expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
			expect(Data.Template.DataVersion).toBeAtLeast(34) -- Notes added no version (v35 = Entry048)
		end)
	end)

	---------------------------------------------------------------------------
	-- The real ReturnService under the harness
	---------------------------------------------------------------------------

	local function harness(opts: { flags: { [string]: boolean }?, place: string?, pref: string? }?)
		local options = opts or {}
		local flags = options.flags or { Return048 = true, ProgressExtras = true, Prologue048 = true }
		local data = Saves.ByVersion[Data.Template.DataVersion]()
		SaveMigrations.run(data)
		-- nothing pending unless a test says so: today's gift claimed, the till just emptied
		data.Extras.Login = { LastDay = math.floor(os.time() / DAY), Cycle = 1 }
		data.Businesses.LastCollected = os.time()
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(4811, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local state: any = {
			pending = false,
			eligible = false,
			claims = 0,
			guide = nil,
			equipped = { Spells = {} },
			registered = nil,
			invalidated = 0,
		}
		for _, grant in PlayerConfig.FreeClaims.StarterKit.items do
			if grant.equipKind == "Spell" then
				state.equipped.Spells[grant.equipIndex or 1] = { uid = "u", id = grant.templateId, tier = 1 }
			else
				state.equipped[grant.equipKind] = { uid = "u", id = grant.templateId, tier = 1 }
			end
		end
		local loaded, releasing = {}, {}
		local DataService = {
			GetData = function(_, who)
				return if who == player then data else nil
			end,
			OnLoaded = function(_, callback)
				table.insert(loaded, callback)
			end,
			OnReleasing = function(_, callback)
				table.insert(releasing, callback)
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
			},
			TutorialService = {
				InTutorial = function()
					return false
				end,
				KeepsakeEligible = function()
					return state.eligible
				end,
				ClaimKeepsake = function()
					if not state.eligible then
						return "rejected"
					end
					state.claims += 1
					state.eligible = false
					return "committed"
				end,
			},
			SpellbookService = {
				GetStarter = function()
					return "Fire"
				end,
			},
			InventoryService = {
				GetEquipped = function()
					return state.equipped
				end,
				GetStash = function()
					return data.Stash
				end,
			},
			ExpeditionService = {
				LossStreak = function()
					return 0
				end,
				AdmissionMember = function()
					return { equippedTiers = { 1, 1 } }
				end,
			},
			QueueService = {
				Admission = function(_, _who, mapId: string)
					if mapId == "Map1" then
						return nil, nil
					end
					return "Not yet.", "Level"
				end,
				PoliceAdmission = function()
					return "Not yet.", "Level"
				end,
			},
			HubBountyService = {
				Rows = function()
					return {}
				end,
			},
			QuestService = {
				GuideSummary = function()
					return nil
				end,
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
					return nil
				end,
			},
			SettingsService = {
				Get = function()
					return { ReturnRecap = options.pref or "Full" }
				end,
			},
			AdventureGuideService = {
				Snapshot = function()
					return state.guide
				end,
				RegisterSource = function(_, name, source)
					state.registered = { name = name, source = source }
				end,
				Invalidate = function()
					state.invalidated += 1
				end,
			},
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
		local Service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReturnService", env, modules)
		Service.LoadDelay = 0
		Service:Init(registry)
		Service:Start()
		local function fire(action: any, arg: any?)
			net.get("RequestRecap").OnServerEvent:Fire(player, action, arg)
		end
		local function sent(remote: string): { any }
			local out = {}
			for _, entry in net.sent do
				if entry.remote == remote then
					table.insert(out, entry.args[1])
				end
			end
			return out
		end
		local function load()
			for _, callback in loaded do
				callback(player, data)
			end
			task.wait(0.05)
		end
		local function leave()
			for _, callback in releasing do
				callback(player, data)
			end
		end
		return Service, data, player, state, net, fire, sent, load, leave
	end

	local function texts(snapshot: any): string
		local out = {}
		if snapshot.critical then
			table.insert(out, snapshot.critical.text)
		end
		for _, list in { snapshot.entries or {}, snapshot.more or {} } do
			for _, entry in list do
				table.insert(out, entry.text)
			end
		end
		return table.concat(out, "\n")
	end

	describe("0.48 WP11 | ReturnService", function()
		it("flag off: inert. No recap, no guide row, the saved record untouched", function()
			local Service, data, player, state, net, fire, _, load, leave = harness({ flags = {} })
			local lastSeen = os.time() - 40 * DAY
			data.Experience.Return.LastSeen = lastSeen
			data.Recovery.Inbox = { { uid = "r1", id = "Wand_Oak", tier = 1 } }
			load()
			fire("Open")
			fire("Keepsake")
			leave()
			expect(#net.sent).toBe(0)
			expect(state.registered).toBeNil()
			expect(Service:Recap(player)).toBeNil()
			expect(data.Experience.Return.LastSeen).toBe(lastSeen)
			expect(data.Experience.Return.Notes).toBeNil()
		end)

		it("a returning player gets one recap from real facts, claims first, no notice storm", function()
			local Service, data, player, state, _, _, sent, load = harness()
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			data.Recovery.Inbox = { { uid = "r1", id = "Wand_Oak", tier = 1 } }
			data.Extras.Login = { LastDay = math.floor(os.time() / DAY) - 2, Cycle = 2 }
			data.Crafting = data.Crafting or {}
			data.Crafting.Jobs = { Workshop = { Recipe = "X", EndsAt = 1 } }
			state.pending = true
			load()
			local snapshots = sent("RecapSnapshot")
			expect(#snapshots).toBe(1)
			local recap = snapshots[1]
			expect(recap.tier).toBe("Day")
			expect(recap.critical.id).toBe("Settlement")
			expect(ids(recap.entries)).toBe("Inbox,Login,Craft.Workshop")
			expect(recap.entries[1].action).toBe("Inbox")
			expect(recap.entries[2].text).toBe(
				`Today's login gift is ready: day 3 of 7, {Progression03.LoginCycle[3]} gold. Missed days never reset the cycle.`
			)
			-- a read model: text only, no facts or scores
			expect(recap.facts).toBeNil()
			expect(recap.entries[1].key).toBeNil()
			expect(#sent("Notify")).toBe(0)
			expect(data.Experience.Return.RecapAt > 0).toBe(true)
			expect(os.time() - data.Experience.Return.LastSeen < 5).toBe(true)
			-- a quick rejoin is not a return: no second recap
			load()
			expect(#sent("RecapSnapshot")).toBe(1)
			expect(Service:Recap(player)).toBeNil()
		end)

		it("nothing pending after a day away: no card at all", function()
			local _, data, _, _, _, _, sent, load = harness()
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			data.Extras.Login = { LastDay = math.floor(os.time() / DAY), Cycle = 2 } -- already claimed today
			load()
			expect(#sent("RecapSnapshot")).toBe(0)
		end)

		it("a brand-new profile gets no recap and never a backlog of update notes later", function()
			local _, data, _, _, _, _, sent, load, leave = harness({
				flags = { Return048 = true, Guide048 = true, Recovery048 = true },
			})
			data.Experience.Return = { LastSeen = 0, RecapAt = 0 }
			data.Level = 1
			data.Stats.Raids = 0
			data.Onboarding = {}
			load()
			expect(#sent("RecapSnapshot")).toBe(0)
			expect(data.Experience.Return.Notes.Guide).toBe(true)
			expect(data.Experience.Return.Notes.Recap).toBe(true)
			leave()
			expect(os.time() - data.Experience.Return.LastSeen < 5).toBe(true)
		end)

		it("update notes show once to a returning veteran, only for live features", function()
			local _, data, _, _, _, fire, sent, load = harness({
				flags = { Return048 = true, Guide048 = true, Targeting048 = true },
			})
			data.Experience.Return.LastSeen = os.time() - 40 * DAY
			load()
			local first = sent("RecapSnapshot")[1]
			local all = texts(first)
			expect(string.find(all, Strings.en["Return.Note.Guide"], 1, true) ~= nil).toBe(true)
			expect(string.find(all, Strings.en["Return.Note.Targeting"], 1, true) ~= nil).toBe(true)
			expect(string.find(all, Strings.en["Return.Note.Recap"], 1, true)).toBeNil() -- Recovery048 off
			expect(data.Experience.Return.Notes.Guide).toBe(true)
			-- Open repeats this session's notes
			fire("Open")
			local again = sent("RecapSnapshot")
			expect(string.find(texts(again[#again]), Strings.en["Return.Note.Guide"], 1, true) ~= nil).toBe(true)
			-- a later return: never again
			data.Experience.Return.LastSeen = os.time() - 40 * DAY
			load()
			local later = sent("RecapSnapshot")
			expect(string.find(texts(later[#later]), Strings.en["Return.Note.Guide"], 1, true)).toBeNil()
		end)

		it("restores the pinned goal or explains why it is unavailable", function()
			local _, data, _, state, _, _, sent, load = harness({ flags = { Return048 = true, Guide048 = true } })
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			state.guide = {
				primary = nil,
				all = {},
				locked = {},
				ambitions = { { name = "Fireball", state = "expired", why = "That item is no longer offered." } },
			}
			load()
			local recap = sent("RecapSnapshot")[1]
			expect(recap.entries[1].id).toBe("Goal")
			expect(recap.entries[1].text).toBe(
				"Your goal Fireball is not available right now: That item is no longer offered. The guide card has other options."
			)
		end)

		it("restores the previous guide primary saved before this session", function()
			local _, data, _, state, _, _, sent, load = harness({ flags = { Return048 = true, Guide048 = true } })
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			data.Experience.Guide.Pins = {}
			data.Experience.Guide.Primary = "Expedition.Silverport"
			state.guide = {
				primary = { key = "Quest.Board", title = "Take a quest" },
				all = {},
				locked = { { key = "Expedition.Silverport", title = "Silverport", why = "Needs level 10." } },
				ambitions = {},
			}
			load()
			local recap = sent("RecapSnapshot")[1]
			expect(recap.entries[1].text).toBe(
				"Your last plan, Silverport, is not available right now: Needs level 10. The guide card has other options."
			)
		end)

		it("the keepsake is offered only when eligible and claimed once (ED-0.48-05)", function()
			local _, data, _, state, _, fire, sent, load = harness()
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			load()
			expect(#sent("RecapSnapshot")).toBe(0) -- not eligible: no offer, nothing else waiting
			fire("Keepsake")
			expect(state.claims).toBe(0)
			expect(sent("Notify")[1]).toBe(Strings.en["Return.Keepsake.NotNow"])
			state.eligible = true
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			load()
			local offer = sent("RecapSnapshot")
			expect(offer[#offer].entries[1].action).toBe("Keepsake")
			fire("Keepsake")
			expect(state.claims).toBe(1)
			expect(state.invalidated).toBe(1)
			local after = sent("RecapSnapshot")
			expect(after[#after].empty).toBe(Strings.en["Return.Empty"]) -- nothing left: an honest empty answer
			fire("Keepsake")
			expect(state.claims).toBe(1)
		end)

		it("registers a valid keepsake row with the Adventure Guide", function()
			local _, _, player, state = harness()
			expect(state.registered.name).toBe("Return")
			for _, row in state.registered.source.rows do
				expect(GuideRules.validate(row)).toBeNil()
				expect(Strings.en[`Guide.Act.{row.key}.Title`] ~= nil).toBe(true)
			end
			state.eligible = true
			expect(state.registered.source.facts(player).keepsakeEligible).toBe(true)
		end)

		it("Dismiss stamps RecapAt; Open answers on demand; Brief / Off preferences; maps get nothing", function()
			local _, data, _, _, _, fire, sent, load = harness({ pref = "Off" })
			data.Experience.Return.LastSeen = os.time() - 2 * DAY
			data.Recovery.Inbox = { { uid = "r1", id = "Wand_Oak", tier = 1 } }
			load()
			expect(#sent("RecapSnapshot")).toBe(0) -- Off
			data.Experience.Return.RecapAt = 0
			fire("Dismiss")
			expect(data.Experience.Return.RecapAt > 0).toBe(true)
			fire("Open")
			expect(sent("RecapSnapshot")[1].empty).toBe(Strings.en["Return.Empty"])
			fire("Grant")
			fire("Open", "extra")
			expect(#sent("RecapSnapshot")).toBe(1)
			local _, mapData, _, _, _, mapFire, mapSent, mapLoad = harness({ place = "Map" })
			mapData.Experience.Return.LastSeen = os.time() - 40 * DAY
			mapData.Recovery.Inbox = { { uid = "r1", id = "Wand_Oak", tier = 1 } }
			mapLoad()
			mapFire("Open")
			expect(#mapSent("RecapSnapshot")).toBe(0)
		end)
	end)
end
