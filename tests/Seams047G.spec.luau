--!strict
-- 0.47 Chapter G seams (lane G-seams): the G-owned rows that crossed lanes.
--   OB-G-51  whole Grimoire -> earned Aether Shards once (GrimoireService)
--   OB-G-42..45  veteran candidates 3-6 from the owners' accepted records
--            (EndgameService run tracker; ActivityAwardService:OnTracked,
--            ExplorationService:OnSurveyPoint, QuestService:OnAuthoredRecorded,
--            FixtureService:OnUsed, LedgerEvents receipts)
--   OB-G-27  collection achievements on inspect badges and the Chronicle
--   OB-G-25  earned display plaques on the house trophy wall
--   de-duplication: one rule / one key format per fact.
-- Pins invariants, never content counts.

local fs = require("@lune/fs")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Endgame = Runtime.require(Shared .. "Config/Endgame047")
	local Contracts = Runtime.require(Shared .. "Config/Contracts")
	local Progression = Runtime.require(Shared .. "Config/Progression")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Collections = Runtime.require(Shared .. "Config/Collections047")
	local Achievements = Runtime.require(Shared .. "Config/Achievements")
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local DeepExpeditions = Runtime.require(Shared .. "Config/DeepExpeditions")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local GrimoireRules = Runtime.require(Shared .. "Util/GrimoireRules")
	local CollectionRules = Runtime.require(Shared .. "Util/CollectionRules")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local EndgameRules = Runtime.require("ServerScriptService/Server/Util/EndgameRules")
	local ContractBoard = Runtime.require("ServerScriptService/Server/Util/ContractBoard")
	local DeepRoute = Runtime.require("ServerScriptService/Server/Util/DeepRoute")
	local AchievementBadges = Runtime.require("ServerScriptService/Server/Util/AchievementBadges")

	local function allMarkers(except: string?): { [string]: boolean }
		local unlocks: { [string]: boolean } = {}
		for _, chapter in Grimoire.Chapters do
			if chapter.id ~= except then
				for _, milestone in Grimoire.Milestones do
					unlocks[GrimoireRules.markerId(chapter.id, milestone.pct)] = true
				end
			end
		end
		return unlocks
	end

	---------------------------------------------------------------------------
	describe("0.47 G seams | OB-G-51 whole Grimoire pays its Aether Shards once", function()
		it("complete only when every chapter's 100 % milestone is paid", function()
			expect(#Grimoire.Chapters).toBeAtLeast(1)
			expect(GrimoireRules.complete({})).toBe(false)
			expect(GrimoireRules.complete(nil)).toBe(false)
			local last = Grimoire.Chapters[#Grimoire.Chapters].id
			expect(GrimoireRules.complete(allMarkers(last))).toBe(false) -- one chapter short
			local partial = allMarkers()
			partial[GrimoireRules.markerId(last, 100)] = nil -- 75 % of the last chapter
			expect(GrimoireRules.complete(partial)).toBe(false)
			expect(GrimoireRules.complete(allMarkers())).toBe(true)
			-- the marker can never be a chapter milestone marker
			for _, chapter in Grimoire.Chapters do
				for _, milestone in Grimoire.Milestones do
					expect(GrimoireRules.markerId(chapter.id, milestone.pct) ~= GrimoireRules.CompleteMarker).toBe(true)
				end
			end
		end)

		local function harness(save: any)
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(7, fakes.Players)
			table.insert(fakes.Players.list, player)
			local net = Services.net()
			local modules = { Net = net }
			local dataService = {
				GetData = function(_, p)
					return if p == player then save else nil
				end,
				OnLoaded = function() end,
			}
			local function load(path: string): any
				return Services.load(Runtime, `ServerScriptService/Server/Services/{path}`, env, modules)
			end
			local Receipts = load("Common/ReceiptService")
			Receipts:Init({ DataService = dataService })
			local unlocks = {
				Grant = function(_, _p, id: string)
					if save.Unlocks[id] then
						return false
					end
					save.Unlocks[id] = true
					return true
				end,
			}
			local purchase = {
				AddEarnedShards = function(d: any, amount: number)
					d.Entitlements.Balances.AetherShards = (d.Entitlements.Balances.AetherShards or 0) + amount
				end,
			}
			local ProgressionService = load("Common/ProgressionService")
			ProgressionService:Init({
				DataService = dataService,
				UnlockService = unlocks,
				ReceiptService = Receipts,
				PurchaseService = purchase,
			})
			local GrimoireService = load("Common/GrimoireService")
			GrimoireService:Init({
				DataService = dataService,
				ProgressionService = ProgressionService,
				ReceiptService = Receipts,
				UnlockService = unlocks,
			})
			return { player = player, grimoire = GrimoireService, net = net }
		end

		it("paid once through one receipt + marker, never on partial completion", function()
			local last = Grimoire.Chapters[#Grimoire.Chapters].id
			local save = {
				Level = 50,
				Unlocks = allMarkers(last),
				Receipts = {},
				Entitlements = { Balances = {} },
			}
			local h = harness(save)
			expect(h.grimoire:PayComplete(h.player)).toBe(false) -- 8 of 9 chapters
			expect(save.Entitlements.Balances.AetherShards).toBeNil()
			for _, milestone in Grimoire.Milestones do
				save.Unlocks[GrimoireRules.markerId(last, milestone.pct)] = true
			end
			expect(h.grimoire:PayComplete(h.player)).toBe(true)
			expect(save.Entitlements.Balances.AetherShards).toBe(Progression.ShardsGrimoireComplete)
			expect(save.Unlocks[GrimoireRules.CompleteMarker]).toBe(true)
			expect(save.Receipts[`shards:{GrimoireRules.CompleteShardKey}`] ~= nil).toBe(true)
			expect(h.grimoire:PayComplete(h.player)).toBe(false)
			-- a pruned receipt still never pays twice (the durable marker)
			save.Receipts[`shards:{GrimoireRules.CompleteShardKey}`] = nil
			expect(h.grimoire:PayComplete(h.player)).toBe(false)
			expect(save.Entitlements.Balances.AetherShards).toBe(Progression.ShardsGrimoireComplete)
		end)

		it("the earned shard model counts the Grimoire as a career source", function()
			expect(EndgameRules.fixedEarned(10, true)).toBe(
				EndgameRules.fixedEarned(10) + Progression.ShardsGrimoireComplete
			)
			for _, row in EndgameRules.earnModel(10) do
				expect(row.weeksComplete <= row.weeksAtX).toBe(true)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G seams | OB-G-42..45 veteran candidates 3-6", function()
		it("every bible candidate 3-6 is activated by a conditioned template on the existing boards", function()
			local want = { [3] = "EventAction", [4] = "Survey", [5] = "Dispatch", [6] = "Repair" }
			for _, candidate in Endgame.VeteranCandidates do
				local condition = want[candidate.id]
				if condition then
					expect(candidate.open).toBeNil()
					expect(#candidate.templates).toBeAtLeast(1)
					for _, id in candidate.templates do
						local t = Contracts.ById[id]
						expect(`{id} {t ~= nil and t.veteran == true and t.condition == condition}`).toBe(`{id} true`)
						expect(t.kind).toBe("ExtractRuns")
						expect(t.mapId).toBeNil()
					end
				end
			end
			-- candidate 7: activated by 0.47 H (save v33, OB-G-46, tests/Obligations047H);
			-- candidate 8 never rewarded
			expect(Endgame.VeteranCandidates[7].open).toBeNil()
			expect(Contracts.ById[Endgame.VeteranCandidates[7].templates[1]].condition).toBe("Recovery")
			expect(Endgame.VeteranCandidates[8].never).toBe(true)
		end)

		it("classifies only verified proof fields of authored steps", function()
			local function fact(source: string, fields: any): (string?, string?)
				return EndgameRules.questFact("CONTRACT.005", { source = source, fields = fields })
			end
			expect((fact("survey.record", { surveyPointId = "H.D02.A1" }))).toBe("survey")
			expect((fact("survey.record", {}))).toBeNil()
			expect((fact("handoff.commit", { provenance = "H.D05.A", recipientId = "S.D01.B", itemUid = "u1" }))).toBe(
				"dispatch"
			)
			expect((fact("handoff.commit", { provenance = "H.D05.A", itemUid = "u1" }))).toBeNil() -- no recipient
			expect((fact("handoff.commit", { recipientId = "S.D01.B", itemUid = "u1" }))).toBeNil() -- no provenance
			expect((fact("fixture.restore", { fixtureId = "H.D03.F", completedRevision = 2 }))).toBe("repair")
			expect((fact("craft.complete", { jobId = "j1" }))).toBe("repair")
			expect((fact("job.claim", { priorReceiptId = "r1" }))).toBe("repair")
			expect((fact("inspection.confirm", { recordId = "x" }))).toBeNil()
			expect((EndgameRules.questFact("X", nil))).toBeNil()
		end)

		it("event sources are world / district events, never boss encounters", function()
			expect(EndgameRules.isEventSource(Events047.List[1].id)).toBe(true)
			expect(EndgameRules.isEventSource("EV3")).toBe(true)
			expect(EndgameRules.isEventSource("EB.EV14.H")).toBe(false)
			expect(EndgameRules.isEventSource("H.B1")).toBe(false)
			expect(EndgameRules.isRepairReceipt("MaterialSink")).toBe(true)
			expect(EndgameRules.isRepairReceipt("Restoration")).toBe(true)
			expect(EndgameRules.isRepairReceipt("Reward")).toBe(false)
		end)

		it("qualified facts need the run's own records and an extraction", function()
			local function tracker(): any
				return {
					runId = "r",
					maxTier = 3,
					observed = true,
					cleanBoss = 0,
					downed = false,
					phaseActions = { g1 = true },
					survey = { a = true, b = true, c = true },
					dispatches = { d = true },
					repairs = { f = true },
				}
			end
			local extracted = { runId = "r", outcome = "Extracted", wasRed = false }
			local facts = EndgameRules.runFacts(extracted, tracker(), 3)
			for _, key in { "EventAction", "Survey", "Dispatch", "Repair" } do
				expect(`{key} {facts[`ExtractRuns:{key}`]}`).toBe(`{key} 1`)
			end
			for _, summary in
				{
					{ runId = "r", outcome = "Died" },
					{ runId = "r", outcome = "Arrested" },
					{ runId = "other", outcome = "Extracted" },
					{ runId = "r", outcome = "Extracted", role = "Police", startedAt = 0, settledAt = 1 },
				}
			do
				local none = EndgameRules.runFacts(summary, tracker(), 3)
				for _, key in { "EventAction", "Survey", "Dispatch", "Repair" } do
					expect(none[`ExtractRuns:{key}`]).toBeNil()
				end
			end
			expect(EndgameRules.runFacts(extracted, nil, 3)["ExtractRuns:EventAction"]).toBeNil() -- fail closed
			local short = tracker()
			short.survey = { a = true, b = true }
			expect(EndgameRules.runFacts(extracted, short, 3)["ExtractRuns:Survey"]).toBeNil()
			expect(Endgame.Veteran.SurveyMinPoints).toBe(3)
			-- a legal dispatch: the run never turned Red
			local red = EndgameRules.runFacts({ runId = "r", outcome = "Extracted", wasRed = true }, tracker(), 3)
			expect(red["ExtractRuns:Dispatch"]).toBeNil()
			expect(red["ExtractRuns:Repair"]).toBe(1)
			-- attendance alone (no accepted record) earns nothing
			local idle = tracker()
			idle.phaseActions, idle.survey, idle.dispatches, idle.repairs = nil, nil, nil, nil
			local nothing = EndgameRules.runFacts(extracted, idle, 3)
			for _, key in { "EventAction", "Survey", "Dispatch", "Repair" } do
				expect(nothing[`ExtractRuns:{key}`]).toBeNil()
			end
		end)

		it("a conditioned template counts only its qualified fact", function()
			local state = ContractBoard.newState()
			state.Active = {
				{ Id = "x1", Template = "W.Vet.Event.1", Progress = 0 },
				{ Id = "x2", Template = "D.Vet.Survey.1", Progress = 0 },
			}
			ContractBoard.progress(state, { ExtractRuns = 1 }, 0, nil)
			expect(state.Active[1].Progress).toBe(0)
			expect(state.Active[2].Progress).toBe(0)
			ContractBoard.progress(state, { ExtractRuns = 1, ["ExtractRuns:EventAction"] = 1 }, 0, nil)
			expect(state.Active[1].Progress).toBe(1)
			expect(state.Active[2].Progress).toBe(0)
		end)

		-- EndgameService with fakes of the owners' hooks
		local function harness(save: any)
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(7, fakes.Players)
			table.insert(fakes.Players.list, player)
			local on = { Endgame047 = true }
			local net = Services.net()
			local sinks: { (Player?, any) -> () } = {}
			local modules = {
				Net = net,
				FeatureFlags = {
					isEnabled = function(name: string)
						return on[name] == true
					end,
				},
				LedgerEvents = {
					subscribe = function(fn)
						table.insert(sinks, fn)
						return function() end
					end,
				},
			}
			local inRun = true
			local function hook(): any
				local h = { callbacks = {} }
				return h
			end
			local awards, exploration, quests, fixtures = hook(), hook(), hook(), hook()
			function awards:OnTracked(fn)
				table.insert(self.callbacks, fn)
			end
			function exploration:OnSurveyPoint(fn)
				table.insert(self.callbacks, fn)
			end
			function quests:OnAuthoredRecorded(fn)
				table.insert(self.callbacks, fn)
			end
			function fixtures:OnUsed(fn)
				table.insert(self.callbacks, fn)
			end
			local contract = { sources = {} }
			function contract:AddFactSource(fn)
				table.insert(self.sources, fn)
			end
			function contract:OnCompleted() end
			local registry = {
				DataService = {
					GetData = function(_, p)
						return if p == player then save else nil
					end,
					OnLoaded = function() end,
				},
				ReceiptService = {},
				UnlockService = {},
				InventoryService = { OnEquippedChanged = function() end },
				RaidService = {
					OnRunStarted = function() end,
					IsInRun = function()
						return inRun
					end,
					OnCapture = function() end, -- 0.47 H (OB-G-52)
					OnSettle = function() end,
				},
				ContractService = contract,
				ProgressionService = {},
				ExpeditionService = {
					AdmissionMember = function()
						return { name = "P", level = save.Level, equippedTiers = { 3 }, power = 0 }
					end,
					LossStreak = function() -- 0.47 H (OB-G-46)
						return 0
					end,
				},
				ActivityAwardService = awards,
				ExplorationService = exploration,
				QuestService = quests,
				FixtureService = fixtures,
			}
			local service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/EndgameService", env, modules)
			service:Init(registry)
			service:Start()
			local function fire(h: any, ...)
				for _, fn in h.callbacks do
					fn(...)
				end
			end
			return {
				player = player,
				service = service,
				awards = function(...)
					fire(awards, player, ...)
				end,
				survey = function(...)
					fire(exploration, player, ...)
				end,
				quest = function(...)
					fire(quests, player, ...)
				end,
				fixture = function(...)
					fire(fixtures, player, ...)
				end,
				receipt = function(key: string, kind: string)
					for _, fn in sinks do
						fn(player, { kind = "ReceiptCommitted", key = key, receiptKind = kind })
					end
				end,
				setInRun = function(value: boolean)
					inRun = value
				end,
				facts = function(summary: any): any
					local out = {}
					for _, fn in contract.sources do
						for k, v in fn(player, save, summary) do
							out[k] = v
						end
					end
					return out
				end,
			}
		end

		it("the service records each owner's accepted records for this run only", function()
			local save = { Level = 70, Ascension = { Rank = 0 }, Run = { Id = "r1", Carried = {}, Brought = {} } }
			local h = harness(save)
			local summary = { runId = "r1", outcome = "Extracted", wasRed = false, mapId = "Map1" }
			expect(h.facts(summary)["ExtractRuns:EventAction"]).toBeNil()
			h.awards("boss-guid", "EB.EV14.H") -- a boss encounter is not an event phase action
			expect(h.facts(summary)["ExtractRuns:EventAction"]).toBeNil()
			h.awards("event-guid", Events047.List[1].id)
			expect(h.facts(summary)["ExtractRuns:EventAction"]).toBe(1)
			-- survey: two trail sites + one authored survey anchor, repeats ignored
			h.survey("GDE.Site.H.D01.1")
			h.survey("GDE.Site.H.D01.1")
			h.survey("GDE.Site.H.D01.5")
			expect(h.facts(summary)["ExtractRuns:Survey"]).toBeNil()
			h.quest("CONTRACT.011", { source = "survey.record", fields = { surveyPointId = "H.D02.S3" } })
			expect(h.facts(summary)["ExtractRuns:Survey"]).toBe(1)
			-- dispatch: provenance and recipient
			h.quest("CONTRACT.005", { source = "handoff.commit", fields = { provenance = "p", itemUid = "u" } })
			expect(h.facts(summary)["ExtractRuns:Dispatch"]).toBeNil()
			h.quest(
				"CONTRACT.005",
				{ source = "handoff.commit", fields = { provenance = "p", recipientId = "r", itemUid = "u" } }
			)
			expect(h.facts(summary)["ExtractRuns:Dispatch"]).toBe(1)
			-- repair: a fixture step that is not the last one does not count
			local attributes: { [string]: any } = { Broken = true }
			local part = {
				GetAttribute = function(_, name)
					return attributes[name]
				end,
				GetFullName = function()
					return "Workspace.Bridge.Fixture"
				end,
			}
			h.fixture("Restore", part)
			h.fixture("Illuminate", part)
			expect(h.facts(summary)["ExtractRuns:Repair"]).toBeNil()
			h.receipt("reward:x", "Reward")
			expect(h.facts(summary)["ExtractRuns:Repair"]).toBeNil()
			attributes.Broken = false -- made whole
			h.fixture("Restore", part)
			expect(h.facts(summary)["ExtractRuns:Repair"]).toBe(1)
			expect(EndgameRules.size(h.service:Tracker(h.player).repairs)).toBe(1)
			h.receipt("sink:GDE.Sink.H.D02:20000", "MaterialSink")
			expect(EndgameRules.size(h.service:Tracker(h.player).repairs)).toBe(2)
			-- outside a run nothing is recorded; a new run starts empty
			save.Run = { Id = "r2", Carried = {}, Brought = {} }
			h.setInRun(false)
			h.awards("event-guid-2", Events047.List[1].id)
			h.receipt("sink:GDE.Sink.H.D02:20001", "MaterialSink")
			local second = { runId = "r2", outcome = "Extracted", wasRed = false, mapId = "Map1" }
			local facts = h.facts(second)
			for _, key in { "EventAction", "Survey", "Dispatch", "Repair" } do
				expect(facts[`ExtractRuns:{key}`]).toBeNil()
			end
			h.setInRun(true)
			h.awards("event-guid-3", "EV2")
			expect(h.facts(second)["ExtractRuns:EventAction"]).toBe(1)
			expect(h.facts(second)["ExtractRuns:Survey"]).toBeNil() -- r1's points stay with r1
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G seams | OB-G-27 collection achievements on badges and the Chronicle", function()
		local live: any = nil
		for _, achievement in Collections.Achievements do
			if not achievement.blocked then
				live = achievement
				break
			end
		end
		local function save(): any
			return {
				Progress = { Achievements = { [Achievements.List[1].id] = 100 } },
				Unlocks = { [CollectionRules.achievementMarker(live.id)] = true },
				Receipts = { [CollectionRules.achievementReceipt(live.id)] = { Kind = "Collection", At = 1234 } },
			}
		end
		it("earned completion achievements are read from their permanent markers", function()
			local earned = CollectionRules.earnedAchievements(save())
			expect(#earned).toBe(1)
			expect(earned[1].id).toBe(live.id)
			expect(earned[1].displayName).toBe(live.displayName)
			expect(earned[1].at).toBe(1234)
			local pruned = save()
			pruned.Receipts = {}
			expect(CollectionRules.earnedAchievements(pruned)[1].at).toBeNil() -- still earned
			expect(#CollectionRules.earnedAchievements({ Unlocks = {} })).toBe(0)
			for _, achievement in Collections.Achievements do
				if achievement.blocked then -- the blocked Fish achievements never list
					local data = { Unlocks = { [CollectionRules.achievementMarker(achievement.id)] = true } }
					expect(#CollectionRules.earnedAchievements(data)).toBe(0)
				end
			end
		end)
		it("inspect badges: the baseline first, then the collection achievements, never twice", function()
			FeatureFlags._set("Collections047", false)
			local off = AchievementBadges.list(save())
			expect(#off).toBe(1)
			expect(off[1]).toBe(Achievements.List[1].id)
			FeatureFlags._set("Collections047", true)
			local on = AchievementBadges.list(save())
			expect(#on).toBe(2)
			expect(on[1]).toBe(Achievements.List[1].id)
			expect(on[2]).toBe(live.id)
			local seen = {}
			for _, id in on do
				expect(seen[id]).toBeNil()
				seen[id] = true
			end
			FeatureFlags._set("Collections047", nil)
			-- the ids never overlap, so a name lookup is unambiguous
			for _, achievement in Collections.Achievements do
				expect(Achievements.ById[achievement.id]).toBeNil()
			end
		end)
		it("every reader uses the one rule (inspect card, AchievementService, Chronicle)", function()
			local social = fs.readFile("src/server/Services/Common/SocialService.luau")
			local service = fs.readFile("src/server/Services/Common/AchievementService.luau")
			local extras = fs.readFile("src/server/Services/Common/ProgressExtrasService.luau")
			local client = fs.readFile("src/client/Controllers/Common/SocialController.luau")
			local tabs = fs.readFile("src/client/Util/MenuTabs.luau")
			expect(string.find(social, "Util.AchievementBadges", 1, true) ~= nil).toBe(true)
			expect(string.find(service, "AchievementService.badges = AchievementBadges.list", 1, true) ~= nil).toBe(
				true
			)
			expect(string.find(extras, "CollectionRules.earnedAchievements(data)", 1, true) ~= nil).toBe(true)
			expect(string.find(client, "Collections047.AchievementById[id]", 1, true) ~= nil).toBe(true)
			expect(string.find(tabs, "s.collectionAchievements", 1, true) ~= nil).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G seams | OB-G-25 display plaques on the trophy wall", function()
		it("a plaque for each owned Plaque_* / Trophy_Grimoire* unlock, never an item", function()
			expect(#CollectionRules.displayPlaques({ Unlocks = {} })).toBe(0)
			local unlocks: { [string]: boolean } = { Cosmetic_TitleFoo = true, Furniture_Bar = true }
			local expected = 0
			for _, collection in Collections.Collections do
				unlocks[CollectionRules.plaqueId(collection.id)] = true
				if not collection.blocked then
					expected += 1
				end
			end
			local chapter = Grimoire.Chapters[1]
			unlocks[GrimoireRules.trophyId(chapter.id)] = true
			expected += 1
			local plaques = CollectionRules.displayPlaques({ Unlocks = unlocks })
			expect(#plaques).toBe(expected)
			local ids = {}
			for _, plaque in plaques do
				ids[plaque.id] = plaque
				expect(type(plaque.label) == "string" and #plaque.label > 0).toBe(true)
				expect(plaque.kind == "Collection" or plaque.kind == "Grimoire").toBe(true)
			end
			expect(ids[GrimoireRules.trophyId(chapter.id)].kind).toBe("Grimoire")
			expect(ids.Cosmetic_TitleFoo).toBeNil()
			for _, collection in Collections.Collections do
				local plaque = ids[CollectionRules.plaqueId(collection.id)]
				if collection.blocked then
					expect(plaque).toBeNil() -- Fish (FA-0.47-09)
				else
					expect(plaque.label).toBe(collection.name)
				end
			end
		end)
		it("the house draws them beside the trophy wall from the permanent unlocks", function()
			local house = fs.readFile("src/server/Services/Neighborhood/HouseService.luau")
			expect(string.find(house, "CollectionRules.displayPlaques(data)", 1, true) ~= nil).toBe(true)
			expect(string.find(house, '"PlaqueWall"', 1, true) ~= nil).toBe(true)
			for _, key in { "House.PlaqueHeader", "House.PlaqueMore", "Collections.PlaqueGrimoire" } do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G seams | one owner per fact across the G lanes", function()
		it("the deep route stage receipt key has one format (Config/DeepExpeditions.ReceiptPrefix)", function()
			local key = DeepRoute.receiptKey("run-1", "GDE.DeepRoute.H.1.1.receipt")
			expect(string.sub(key, 1, #DeepExpeditions.ReceiptPrefix)).toBe(DeepExpeditions.ReceiptPrefix)
			local route = DeepExpeditions.ById["GDE.DeepRoute.H.1"]
			local final = route.stages[#route.stages].receipt
			expect(
				CollectionRules.deepCompleted(
					{ [DeepRoute.receiptKey("run-9", final)] = { Kind = "DeepExpedition" } },
					route.id
				)
			).toBe(true)
			for _, path in { "src/shared/Util/CollectionRules.luau", "src/server/Util/FactionCredit.luau" } do
				expect(`{path} {string.find(fs.readFile(path), '"deep:"', 1, true) == nil}`).toBe(`{path} true`)
			end
		end)
		it("the G lanes' one-time receipt keys and markers never collide", function()
			local keys = {
				`shards:{GrimoireRules.CompleteShardKey}`,
				`shards:{EndgameRules.shardKey(1, 1)}`,
				Endgame.Ladders[1].receipt,
				CollectionRules.milestoneReceipt("C", 25),
				CollectionRules.achievementReceipt("A"),
				CollectionRules.journeyReceipt("J"),
				GrimoireRules.receiptKey(Grimoire.Chapters[1], 100),
			}
			local prefixes = {}
			for _, key in keys do
				local prefix = string.match(key, "^(%a+:%a*)") :: string
				expect(`{key} {prefixes[prefix] == nil}`).toBe(`{key} true`)
				prefixes[prefix] = true
			end
			local markers = {
				GrimoireRules.CompleteMarker,
				CollectionRules.achievementMarker("A"),
				CollectionRules.journeyMarker("J"),
				CollectionRules.milestoneMarker("C", 25),
				CollectionRules.plaqueId("C"),
				GrimoireRules.markerId(Grimoire.Chapters[1].id, 25),
			}
			local seen = {}
			for _, marker in markers do
				expect(seen[marker]).toBeNil()
				seen[marker] = true
			end
		end)
	end)
end
