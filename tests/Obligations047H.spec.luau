--!strict
-- 0.47 H obligations (docs/audits/0.47/H/OBLIGATIONS_H.md):
--   OB-G-46  save v33 recent run history, loss streak, intentional-death guard,
--            the veteran recovery contract fact
--   OB-G-52  run evidence in the settlement record (capture / read, fail closed);
--            the cross-server ladder settlement is in Endgame047G
--   OB-H-02  the boss reward reconciliation (tools/audit/BossReconcile047)
--   OB-G-24  the 5 regional relics bound to their B02 sources
--   OB-G-26  the journey finales stand at authored region sites
--   OB-G-63  the evolution ceremony site (IdentityService test in Identity047G)
--   OB-F-52  gathered sample quality is information only (calibrated + pinned)
--   OB-G-50  the Arcane Chronicle pacing model inside the bible target
-- Invariants, not counts.

local Saves = require("./fixtures/Saves")
local Services = require("./lib/Services")
local Reconcile = require("../tools/audit/BossReconcile047")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Data = Runtime.require(Shared .. "Config/Data")
	local Endgame = Runtime.require(Shared .. "Config/Endgame047")
	local Contracts = Runtime.require(Shared .. "Config/Contracts")
	local Season = Runtime.require(Shared .. "Config/Season")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Collections = Runtime.require(Shared .. "Config/Collections047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Finales = Runtime.require(Shared .. "Config/JourneyFinales047")
	local Acquisition = Runtime.require(Shared .. "Config/AcquisitionSources")
	local SpecialLoot = Runtime.require(Shared .. "Config/SpecialLoot047")
	local Gathering = Runtime.require(Shared .. "Config/Gathering047")
	local Rarity = Runtime.require(Shared .. "Config/Rarity")
	local Identity047 = Runtime.require(Shared .. "Config/Identity047")
	local CollectionRules = Runtime.require(Shared .. "Util/CollectionRules")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local RunHistory = Runtime.require(Server .. "Util/RunHistory")
	local DeathCause = Runtime.require(Server .. "Util/DeathCause")
	local EndgameRules = Runtime.require(Server .. "Util/EndgameRules")
	local SaveGuard = Runtime.require(Server .. "Util/SaveGuard")
	local SaveMigrations = Runtime.require(Server .. "Util/SaveMigrations")
	local ItemLedger = Runtime.require(Server .. "Util/ItemLedger")
	local GatherRules = Runtime.require(Server .. "Util/GatherRules")
	local LineageEvolution = Runtime.require(Server .. "Util/LineageEvolution")
	local fs = require("@lune/fs")

	local Recovery = Endgame.Recovery
	local T0 = 1790000000

	local function died(overrides: any?): any
		local s = {
			runId = "run-1",
			outcome = "Died",
			role = "Wizard",
			lossClass = "Hostile",
			lostReal = 2,
			startedAt = T0,
			settledAt = T0 + Recovery.MinLossSeconds,
		}
		for k, v in overrides or {} do
			s[k] = v
		end
		return s
	end

	---------------------------------------------------------------------------
	describe("0.47 H OB-G-46 | loss streak and the intentional-death guard", function()
		it("only a hostile death that took real gear, after the minimum time, counts", function()
			expect(RunHistory.countedLoss(died())).toBe(true)
			expect(RunHistory.countedLoss(died({ lossClass = "Self" }))).toBe(false) -- own spell
			expect(RunHistory.countedLoss(died({ lossClass = "Fall" }))).toBe(false) -- jumped
			expect(RunHistory.countedLoss(died({ lossClass = "Unknown" }))).toBe(false) -- reset / void
			local left = died()
			left.lossClass = nil
			expect(RunHistory.countedLoss(left)).toBe(false) -- left / old record
			expect(RunHistory.countedLoss(died({ lostReal = 0 }))).toBe(false) -- free kit only
			expect(RunHistory.countedLoss(died({ settledAt = T0 + Recovery.MinLossSeconds - 1 }))).toBe(false)
			local unproven = died()
			unproven.startedAt = nil
			expect(RunHistory.countedLoss(unproven)).toBe(false) -- no proof: fail closed
			expect(RunHistory.countedLoss(died({ role = "Police" }))).toBe(false)
			expect(RunHistory.countedLoss(died({ outcome = "Arrested" }))).toBe(false)
			expect(RunHistory.countedLoss(died({ outcome = "Extracted" }))).toBe(false)
		end)
		it("DeathCause.lossClass: only a recent hit by someone or something else is hostile", function()
			local now = 100
			expect(DeathCause.lossClass(nil, now, 7)).toBe("Unknown")
			expect(DeathCause.lossClass({ at = now - DeathCause.RecentSeconds - 1, cause = "Bandit" }, now, 7)).toBe(
				"Unknown"
			)
			expect(DeathCause.lossClass({ at = now, sourceUserId = 7, sourceName = "Me" }, now, 7)).toBe("Self")
			expect(DeathCause.lossClass({ at = now, cause = DeathCause.FallCause }, now, 7)).toBe("Fall")
			expect(DeathCause.lossClass({ at = now, cause = "" }, now, 7)).toBe("Unknown")
			expect(DeathCause.lossClass({ at = now, sourceUserId = 8, sourceName = "Rival" }, now, 7)).toBe("Hostile")
			expect(DeathCause.lossClass({ at = now, cause = "Bandit" }, now, 7)).toBe("Hostile")
		end)
		it("the history records a run once, keeps the newest entries, and the streak resets on extraction", function()
			local list = {}
			for i = 1, Recovery.HistoryKept + 3 do
				RunHistory.record(list, RunHistory.entry(died({ runId = `r{i}`, settledAt = T0 + 1000 * i }), 0))
			end
			RunHistory.record(list, RunHistory.entry(died({ runId = `r{Recovery.HistoryKept + 3}` }), 0)) -- retry
			expect(#list).toBe(Recovery.HistoryKept)
			expect(list[#list].R).toBe(`r{Recovery.HistoryKept + 3}`)
			local at = T0 + 1000 * (Recovery.HistoryKept + 4)
			expect(RunHistory.lossStreak(list, "next", at)).toBe(Recovery.HistoryKept)
			-- an extraction ends it; a safe return or an intentional death is neutral
			local mixed = {
				{ R = "a", O = "Died", At = T0, L = true },
				{ R = "b", O = "Extracted", At = T0 + 10 },
				{ R = "c", O = "Died", At = T0 + 20, L = true },
				{ R = "d", O = "Returned", At = T0 + 30 },
				{ R = "e", O = "Died", At = T0 + 40 }, -- not counted (guard)
				{ R = "f", O = "Died", At = T0 + 50, L = true },
			}
			expect(RunHistory.lossStreak(mixed, "g", T0 + 60)).toBe(2)
			-- the current run is skipped if already recorded (settle step order)
			table.insert(mixed, { R = "g", O = "Extracted", At = T0 + 70 })
			expect(RunHistory.lossStreak(mixed, "g", T0 + 70)).toBe(2)
			-- losses older than the window do not count
			expect(RunHistory.lossStreak(mixed, "h", T0 + 50 + Recovery.WindowSeconds + 1)).toBe(0)
			expect(RunHistory.lossStreak(nil, "x", T0)).toBe(0)
		end)
		it("the Recovery fact: an observed, tier-matched extraction after enough counted losses", function()
			local summary = { runId = "run-9", outcome = "Extracted", role = "Wizard", wasRed = false }
			local tracker = {
				runId = "run-9",
				maxTier = 2,
				observed = true,
				cleanBoss = 0,
				downed = false,
				phaseActions = {},
				survey = {},
				dispatches = {},
				repairs = {},
			}
			local need = Recovery.LossesNeeded
			expect(EndgameRules.runFacts(summary, tracker, 2, need)["ExtractRuns:Recovery"]).toBe(1)
			expect(EndgameRules.runFacts(summary, tracker, 2, need - 1)["ExtractRuns:Recovery"]).toBeNil()
			expect(EndgameRules.runFacts(summary, tracker, 2, nil)["ExtractRuns:Recovery"]).toBeNil()
			expect(EndgameRules.runFacts(summary, tracker, 1, need)["ExtractRuns:Recovery"]).toBeNil() -- overgeared
			local unobserved = table.clone(tracker)
			unobserved.observed = false
			expect(EndgameRules.runFacts(summary, unobserved, 2, need)["ExtractRuns:Recovery"]).toBeNil()
			local police = table.clone(summary)
			police.role = "Police"
			expect(EndgameRules.runFacts(police, tracker, 2, need)["ExtractRuns:Recovery"]).toBeNil()
			local lost = table.clone(summary)
			lost.outcome = "Died"
			expect(EndgameRules.runFacts(lost, tracker, 2, need)["ExtractRuns:Recovery"]).toBeNil()
			-- candidate 7 is a live veteran template on the Recovery condition
			local template = Contracts.ById[Endgame.VeteranCandidates[7].templates[1]]
			expect(template.veteran).toBe(true)
			expect(template.condition).toBe("Recovery")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H save v33 | Expedition.Recent and settlement evidence", function()
		it("v33 adds Expedition.Recent write-if-absent; the fixture and a migrated v32 pass SaveGuard", function()
			expect(Data.Template.DataVersion >= 33).toBe(true)
			expect(type(Data.Template.Expedition.Recent)).toBe("table")
			local old = Saves.ByVersion[32]()
			old.Expedition.Recent = nil
			SaveMigrations.run(old)
			expect(type(old.Expedition.Recent)).toBe("table")
			expect(#old.Expedition.Recent).toBe(0)
			local kept = Saves.ByVersion[33]()
			local before = #kept.Expedition.Recent
			kept.DataVersion = 32
			SaveMigrations.run(kept) -- an existing history is never replaced
			expect(#kept.Expedition.Recent).toBe(before)
			expect((SaveGuard.check(Saves.ByVersion[33](), Data.Template))).toBe("ok")
			expect((SaveGuard.check(old, Data.Template))).toBe("ok")
			-- the fixture's history is a real streak of 2 for its next run
			local v33 = Saves.ByVersion[33]()
			expect(RunHistory.lossStreak(v33.Expedition.Recent, "next", 1790002500)).toBe(2)
		end)
		it("SaveGuard refuses a malformed history entry or malformed evidence fields", function()
			local bad = Saves.ByVersion[33]()
			bad.Expedition.Recent[1].At = "soon"
			expect((SaveGuard.check(bad, Data.Template)) ~= "ok").toBe(true)
			local bad2 = Saves.ByVersion[33]()
			bad2.Settlements[#bad2.Settlements].LostReal = "two"
			expect((SaveGuard.check(bad2, Data.Template)) ~= "ok").toBe(true)
			local bad3 = Saves.ByVersion[33]()
			bad3.Settlements[#bad3.Settlements].Evidence = "all of it"
			expect((SaveGuard.check(bad3, Data.Template)) ~= "ok").toBe(true)
		end)
		it("captured tracker evidence is counts and flags; reading it fails closed", function()
			local tracker = {
				runId = "run-5",
				maxTier = 3,
				observed = true,
				cleanBoss = 1,
				downed = false,
				phaseActions = { a = true, b = true },
				survey = { p1 = true, p2 = true, p3 = true },
				dispatches = {},
				repairs = { j = true },
			}
			local raw = EndgameRules.captureTracker(tracker)
			for _, v in raw do
				expect(type(v) == "number" or type(v) == "boolean" or type(v) == "string").toBe(true)
			end
			local back = EndgameRules.readTracker(raw, "run-5") :: any
			expect(back.maxTier).toBe(3)
			expect(back.cleanBoss).toBe(1)
			-- the same facts come out of the record as from the live tracker
			local summary = { runId = "run-5", outcome = "Extracted", role = "Wizard", wasRed = false }
			local live = EndgameRules.runFacts(summary, tracker, 4, 0)
			local settled = EndgameRules.runFacts(summary, back, 4, 0)
			for fact, n in live do
				expect(settled[fact]).toBe(n)
			end
			for fact in settled do
				expect(live[fact] ~= nil).toBe(true)
			end
			expect(EndgameRules.readTracker(raw, "run-6")).toBeNil() -- another run
			expect(EndgameRules.readTracker(nil, "run-5")).toBeNil()
			local broken = table.clone(raw)
			broken.MaxTier = -1
			expect(EndgameRules.readTracker(broken, "run-5")).toBeNil()
			local flood = table.clone(raw)
			flood.survey = EndgameRules.EvidenceCountCap + 1
			expect(EndgameRules.readTracker(flood, "run-5")).toBeNil()
			expect(EndgameRules.readDeep({ RunId = "run-5", Route = "R", StartedAt = 5 }, "run-5").routeId).toBe("R")
			expect(EndgameRules.readDeep({ RunId = "run-5", Route = "R", StartedAt = 0 / 0 }, "run-5")).toBeNil()
			expect(EndgameRules.readDeep({ RunId = "run-4", Route = "R", StartedAt = 5 }, "run-5")).toBeNil()
		end)
		it("the deep route settles before the ladder step on every map server (Start order)", function()
			-- Loader starts modules in name order (StartAfter none here), each
			-- registering its settle step before it yields: the deep route's
			-- stage receipts exist when "EndgameLadder" verifies them
			expect("DeepExpeditionService" < "EndgameService").toBe(true)
			for _, path in
				{
					"src/server/Services/Map/DeepExpeditionService.luau",
					"src/server/Services/Common/EndgameService.luau",
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, "StartAfter", 1, true)).toBeNil()
				local start = assert(string.find(source, ":Start()", 1, true))
				local settle = assert(string.find(source, "RaidService:OnSettle(", start, true))
				local yield = string.find(source, "WaitForChild", start, true) or math.huge
				expect(settle < yield).toBe(true)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-H-02 | boss reward reconciliation", function()
		it("every boss reward has one source, distinct materials with crafting uses, challenge incentives", function()
			local report = Reconcile.build(Runtime)
			for _, finding in report.findings do
				print(`FINDING: {finding}`)
			end
			expect(#report.findings).toBe(0)
			expect(#report.bosses >= 16).toBe(true)
			local materials: { [string]: string } = {}
			for _, boss in report.bosses do
				local seen = {}
				for _, r in boss.rewards do
					seen[r.part] = true
					if r.part == "Core" or r.part == "Plate" then
						expect(materials[r.item]).toBeNil() -- distinct per boss
						materials[r.item] = boss.id
					end
				end
				for _, part in { "Focus", "Wardcoat", "Core", "Plate", "Trophy", "Seal", "Echo" } do
					expect(seen[part]).toBe(true)
				end
			end
		end)
		it("the checker fails closed: a second source or a foreign consumer is a finding", function()
			local function runtimeWith(name: string, value: any): any
				return {
					require = function(path: string)
						if path == `ReplicatedStorage/Shared/Config/{name}` then
							return value
						end
						return Runtime.require(path)
					end,
				}
			end
			local Pools = Runtime.require(Shared .. "Config/BossSignaturePools")
			local core = Pools[1].entries[3].item -- the first boss's Core Fragment
			-- a boss material dropped by an ordinary loot table
			local loot = { Extra = { { item = core, weight = 1 } } }
			local report = Reconcile.build(runtimeWith("LootTables", loot))
			local hit = false
			for _, f in report.findings do
				hit = hit or (string.find(f, core, 1, true) ~= nil and string.find(f, "LootTables", 1, true) ~= nil)
			end
			expect(hit).toBe(true)
			-- a recipe of another boss consuming it
			local Recipes = Runtime.require(Shared .. "Config/Recipes047F")
			local foreign = {
				List = { { id = "Fake", output = "X", boss = "Nobody", valuables = { [core] = 1 } } },
				LiveOutputs = {},
			}
			local merged = { List = table.clone(Recipes.List), LiveOutputs = Recipes.LiveOutputs }
			table.insert(merged.List, foreign.List[1])
			local report2 = Reconcile.build(runtimeWith("Recipes047F", merged))
			local hit2 = false
			for _, f in report2.findings do
				hit2 = hit2 or string.find(f, "consumed by Fake", 1, true) ~= nil
			end
			expect(hit2).toBe(true)
		end)
		it("the generated report is current (regen047 runs tools/audit/h047)", function()
			local doc = fs.readFile("docs/audits/0.47/H/BOSS_RECONCILIATION.md")
			local body = Reconcile.markdown(Reconcile.build(Runtime))
			expect(string.find(doc, body, 1, true) ~= nil).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-G-24 | the regional relics are bound", function()
		it("every relic collection entry has a live source; the five H relics roll at their bible chance", function()
			local five = {
				"GDE.Item.OswinsSilentClapper",
				"GDE.Item.TheKeyThatOpensYesterday",
				"GDE.Item.TheTideThatStoodStill",
				"GDE.Item.TheClocklessMillDial",
				"GDE.Item.TheLastStepofWinter",
			}
			for _, id in five do
				local row = SpecialLoot.ById[id]
				expect(row ~= nil).toBe(true)
				expect(Items[id] ~= nil and not Items[id].sourcePending).toBe(true)
				if row.path == "Cache" or row.path == "Event" then
					expect(row.chance).toBe(0.001)
				else
					expect(row.path).toBe("PuzzleCache")
				end
				local bound = false
				for _, source in Acquisition.Sources do
					if type(source) == "table" and source.item == id then
						expect(source.status).toBe("bound")
						bound = true
					end
				end
				expect(bound).toBe(true)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-G-26 | journey finales at authored sites", function()
		it("each journey has one finale at an authored site room of its own region, distinct look", function()
			local shapes, assets, colors = {}, {}, {}
			for _, journey in Collections.Journeys do
				local finale = Finales.ByJourney[journey.id]
				expect(finale ~= nil).toBe(true)
				local site = Exploration.SiteById[finale.site]
				expect(site ~= nil and site.region == finale.region).toBe(true)
				expect(string.sub(journey.id, -1)).toBe(finale.region)
				local room = false
				for _, r in site.rooms do
					room = room or (r.id == finale.room and typeof(r.at) == "Vector3")
				end
				expect(room).toBe(true)
				expect(Strings.en[finale.action] ~= nil and Strings.en[finale.done] ~= nil).toBe(true)
				expect(shapes[finale.shape]).toBeNil()
				expect(assets[finale.asset]).toBeNil()
				expect(colors[tostring(finale.color)]).toBeNil()
				shapes[finale.shape], assets[finale.asset], colors[tostring(finale.color)] = true, true, true
			end
		end)
		it("the finale opens only after the five facts and is the last fact of the journey", function()
			local journey = Collections.Journeys[1]
			local data: any =
				{ Unlocks = {}, Receipts = {}, Quests = { Done = {} }, Research = { Done = {} }, Grimoire = {} }
			expect(CollectionRules.finaleReady(data, journey)).toBe(false)
			expect(CollectionRules.journeyDone(data, journey)).toBe(false)
			data.Unlocks[CollectionRules.finaleMarker(journey.id)] = true -- a marker alone is not the journey
			expect(CollectionRules.journeyDone(data, journey)).toBe(false)
		end)
		it("JourneyFinaleService refuses with the flag off and away from a standing finale", function()
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(9, fakes.Players)
			local on = false
			local service = Services.load(Runtime, Server .. "Services/Map/JourneyFinaleService", env, {
				Net = Services.net(),
				FeatureFlags = {
					isEnabled = function()
						return on
					end,
				},
			})
			service:Init({})
			expect(service:Perform(player, "GDE.Legendary.H")).toBe("JourneyFinale.Off")
			on = true
			expect(service:Perform(player, "GDE.Legendary.H")).toBe("JourneyFinale.NotHere") -- nothing built
			expect(service:Perform(player, "GDE.Legendary.Nope")).toBe("JourneyFinale.NotHere")
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-G-63 | the evolution ceremony site", function()
		it("is the Tavern School Archive with a ceremony cue", function()
			local ceremony = Identity047.Evolution.Ceremony
			expect(ceremony.Place).toBe("Tavern")
			expect(ceremony.Station).toBe("SchoolArchive")
			expect(ceremony.Reach > 0 and ceremony.CueSeconds > 0).toBe(true)
			local tavernBuilder = fs.readFile("src/server/Services/Tavern/TavernBuilderService.luau")
			expect(string.find(tavernBuilder, `"{ceremony.Station}"`, 1, true) ~= nil).toBe(true)
			expect(LineageEvolution.atCeremony("Map", function()
				return true
			end)).toBe(false)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-F-52 | gathered sample quality is information only", function()
		it("the seeded qualities are W / F / P condition codes at their weights", function()
			local total, codes = 0, {}
			for _, q in Gathering.Qualities do
				expect(Rarity.ConditionByCode[q.code] ~= nil).toBe(true)
				total += q.weight
				codes[q.code] = q.weight
			end
			expect(codes.W ~= nil and codes.F ~= nil and codes.P ~= nil and codes.D == nil).toBe(true)
			local rng = Runtime.Random.new(47)
			local counts = { W = 0, F = 0, P = 0 }
			local n = 20000
			for _ = 1, n do
				local code = GatherRules.quality(rng)
				counts[code] += 1
			end
			for code, weight in codes do
				expect(math.abs(counts[code] / n - weight / total) < 0.02).toBe(true)
			end
		end)
		it("quality never changes a recipe, a sink or a price: inputs are taken by template", function()
			local node = Gathering.Nodes and Gathering.Nodes[1] or nil
			local id = if node then node.item else "GDE.Material.0038"
			expect(Items[id] ~= nil).toBe(true)
			local stash = {
				{ uid = "a", id = id, c = "P" },
				{ uid = "b", id = id, c = "W" },
				{ uid = "c", id = id, c = "F" },
			}
			local taken = ItemLedger.planTake(stash, { { templateId = id, count = 3 } })
			expect(taken ~= nil and #taken == 3).toBe(true)
			-- a gathered material has no merchant price, whatever its quality
			for _, item in stash do
				expect(ItemRules.sellPrice(item)).toBeNil()
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 H OB-G-50 | Arcane Chronicle pacing", function()
		it("the model of a regular free player reaches level 30 inside the bible target", function()
			local m = Endgame.ChroniclePacing
			-- the model stays inside what the game offers
			expect(m.DailyPerSession <= Contracts.Offers.Daily).toBe(true)
			expect(m.WeekliesPerWeek <= Contracts.Offers.Weekly).toBe(true)
			expect(m.ExpeditionsPerSession * Season.Xp.Expedition <= Season.ExpeditionDailyCap).toBe(true)
			expect(m.SessionsInSeason <= Season.Days).toBe(true)
			local weeks = Season.Days / 7
			local perSession = m.DailyPerSession * Season.Xp.DailyContract
				+ m.ExpeditionsPerSession * Season.Xp.Expedition
				+ m.WeekliesPerWeek * weeks * Season.Xp.WeeklyContract / m.SessionsInSeason
			local sessions = math.ceil(Season.Levels * Season.XpPerLevel / perSession)
			expect(sessions >= m.TargetSessions[1] and sessions <= m.TargetSessions[2]).toBe(true)
			expect(sessions <= m.SessionsInSeason).toBe(true)
			-- no paid skip: the season has no purchasable XP source
			for source in Season.Xp do
				expect(string.find(string.lower(source), "purchase", 1, true)).toBeNil()
			end
		end)
	end)
end
