--!strict
-- 0.47 Chapter G04 (lane G-endgame): expedition ladders, veteran contracts,
-- earned shard redemption, endgame equipment projects, quiet-server Watch.
-- Pins invariants (ids resolve, gates hold, rewards once, baseline boards
-- unchanged), never content counts that later chapters may grow.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Endgame = Runtime.require(Shared .. "Config/Endgame047")
	local Contracts = Runtime.require(Shared .. "Config/Contracts")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local DeepExpeditions = Runtime.require(Shared .. "Config/DeepExpeditions")
	local ExpeditionModifiers = Runtime.require(Shared .. "Config/ExpeditionModifiers")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Identity = Runtime.require(Shared .. "Config/Identity")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local GearProjects = Runtime.require(Shared .. "Config/GearProjects")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local ModifierRules = Runtime.require(Shared .. "Util/ModifierRules")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local EndgameRules = Runtime.require("ServerScriptService/Server/Util/EndgameRules")
	local ContractBoard = Runtime.require("ServerScriptService/Server/Util/ContractBoard")
	local FieldBoard = Runtime.require("ServerScriptService/Server/Util/AuthoredContractBoard")
	local DeepRoute = Runtime.require("ServerScriptService/Server/Util/DeepRoute")
	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Ladders047G.json"))
	local obligations = fs.readFile("docs/audits/0.47/OBLIGATIONS.md")

	-- a server time at which `modifier` is (or is not) active in its region
	local function timeWhen(ladder: any, active: boolean): number
		local base = 1796083200
		for step = 0, 2000 do
			local at = base + step * ExpeditionModifiers.WindowSeconds + 5
			if EndgameRules.modifierActive(ladder, at) == active then
				return at
			end
		end
		error("no window found")
	end

	---------------------------------------------------------------------------
	describe("0.47 G04 | expedition ladders resolve (GDE.Ladder.*)", function()
		it("every bible ladder exists with its name, rank gate, modifier, route, title and pool", function()
			expect(#Endgame.Ladders).toBe(#fixture)
			for _, row in fixture do
				local ladder = Endgame.ById[row.id]
				expect(`{row.id} {ladder ~= nil}`).toBe(`{row.id} true`)
				expect(ladder.name).toBe(row.name)
				expect(ladder.region).toBe(row.region)
				expect(ladder.ascensionMin).toBe(row.requirements.ascension_min)
				expect(row.requirements.normal_level_and_gear_admission).toBe(true)
				expect(ladder.modifier).toBe(row.modifiers[1])
				expect(ladder.titleName).toBe(row.reward.title)
				expect(ladder.pool).toBe(row.reward.pool)
				expect(ladder.additionalRolls).toBe(row.reward.additional_rolls)
				-- objective: "complete <route> with <n> distinct verified ... receipts and successful extraction"
				local route, n = string.match(row.objective, "complete (%S+) with (%d+) distinct verified")
				expect(ladder.route).toBe(route)
				expect(ladder.stagesNeeded).toBe(tonumber(n))
			end
		end)
		it("every modifier, route, pool and title id resolves at runtime", function()
			for _, ladder in Endgame.Ladders do
				local modifier = ExpeditionModifiers.ById[ladder.modifier]
				expect(`{ladder.id} modifier {modifier ~= nil and modifier.region == ladder.region}`).toBe(
					`{ladder.id} modifier true`
				)
				local route = DeepExpeditions.ById[ladder.route]
				expect(`{ladder.id} route {route ~= nil and route.region == ladder.region}`).toBe(
					`{ladder.id} route true`
				)
				expect(ladder.stagesNeeded <= #route.stages).toBe(true)
				expect(LootTables.Containers[route.stages[#route.stages].container] ~= nil).toBe(true)
				expect(`{ladder.id} pool {LootTables.DistrictPools[ladder.pool] ~= nil}`).toBe(`{ladder.id} pool true`)
				local title = Cosmetics[ladder.title]
				expect(title ~= nil and title.slot == "Title" and title.displayName == ladder.titleName).toBe(true)
				expect(Endgame.ByRoute[ladder.route]).toBe(ladder)
				-- the modifier really comes round in the schedule (announced before entry)
				expect(modifier.announcedBeforeEntry).toBe(true)
				timeWhen(ladder, true)
			end
		end)
		it("the Endgame047 flag is off by default and in the Gameplay profile; every Endgame key has text", function()
			expect(Features.Flags.Endgame047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Endgame047).toBe(true)
			for _, key in
				{
					"Endgame.WhySystemsOff",
					"Endgame.WhyRegionClosed",
					"Endgame.WhyRank",
					"Endgame.WhyLevel",
					"Endgame.WhyRoute",
					"Endgame.WhyNotExtracted",
					"Endgame.WhyDuty",
					"Endgame.WhyAdmission",
					"Endgame.WhyModifier",
					"Endgame.WhyStages",
					"Endgame.WhyAlreadyDone",
				}
			do
				expect(`{key} {Strings.en[key] ~= nil}`).toBe(`{key} true`)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G04 | ladder admission gates and verified completion", function()
		local ladder = Endgame.ById["GDE.Ladder.S.2"]
		local route = DeepExpeditions.ById[ladder.route]
		local function evidence(overrides: any): any
			local held = {}
			for index, stage in route.stages do
				held[stage.receipt] = index <= ladder.stagesNeeded
			end
			local e = {
				routeId = ladder.route,
				outcome = "Extracted",
				role = nil,
				ascensionRank = ladder.ascensionMin,
				admission = nil,
				modifierOn = true,
				startedAt = timeWhen(ladder, true),
				stageReceipts = held,
			}
			for k, v in overrides do
				e[k] = v
			end
			return e
		end
		it("a verified completion passes", function()
			local ok, why = EndgameRules.verifyLadder(ladder, route, evidence({}))
			expect(ok).toBe(true)
			expect(why).toBeNil()
		end)
		it("each gate refuses on its own", function()
			local cases = {
				{ { ascensionRank = ladder.ascensionMin - 1 }, "Endgame.WhyRank" },
				{ { admission = "gear too high" }, "Endgame.WhyAdmission" },
				{ { outcome = "Died" }, "Endgame.WhyNotExtracted" },
				{ { outcome = "Arrested" }, "Endgame.WhyNotExtracted" },
				{ { role = "Police" }, "Endgame.WhyDuty" },
				{ { modifierOn = false }, "Endgame.WhyModifier" },
				{ { startedAt = timeWhen(ladder, false) }, "Endgame.WhyModifier" },
				{ { routeId = "GDE.DeepRoute.S.1" }, "Endgame.WhyRoute" },
			}
			for _, case in cases do
				local ok, why = EndgameRules.verifyLadder(ladder, route, evidence(case[1]))
				expect(`{case[2]} {ok}`).toBe(`{case[2]} false`)
				expect(why).toBe(case[2])
			end
		end)
		it("a reward needs the distinct stage receipts really recorded", function()
			local held = {}
			held[route.stages[1].receipt] = true -- only one of the two needed
			local ok, why = EndgameRules.verifyLadder(ladder, route, evidence({ stageReceipts = held }))
			expect(ok).toBe(false)
			expect(why).toBe("Endgame.WhyStages")
			-- receipts of another route's stages never count
			local other = {}
			for _, stage in DeepExpeditions.ById["GDE.DeepRoute.S.3"].stages do
				other[stage.receipt] = true
			end
			expect((EndgameRules.verifyLadder(ladder, route, evidence({ stageReceipts = other })))).toBe(false)
		end)
		it("the board state locks by systems, region, rank and level", function()
			local base = { done = false, rank = 3, level = 100, regionOpen = true, regionMinLevel = 10, flagsOn = true }
			local function state(o: any): (string, string?)
				local f = table.clone(base)
				for k, v in o do
					f[k] = v
				end
				return EndgameRules.ladderState(ladder, f)
			end
			expect((state({}))).toBe("open")
			expect((state({ done = true, flagsOn = false }))).toBe("done")
			expect(select(2, state({ flagsOn = false }))).toBe("Endgame.WhySystemsOff")
			expect(select(2, state({ regionOpen = false }))).toBe("Endgame.WhyRegionClosed")
			expect(select(2, state({ rank = 1 }))).toBe("Endgame.WhyRank")
			expect(select(2, state({ level = 9 }))).toBe("Endgame.WhyLevel")
		end)
	end)

	---------------------------------------------------------------------------
	-- EndgameService with the real ReceiptService and fakes for the rest
	local function harness(save: any, flags: { [string]: boolean }?)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(7, fakes.Players)
		table.insert(fakes.Players.list, player)
		local on = flags
			or {
				Endgame047 = true,
				DeepExpeditions = true,
				AuthoredWorld = true,
				ExpeditionModifiers = true,
				Ascension = true,
				RegionSilverport = true,
			}
		local net = Services.net()
		local modules = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return on[name] == true
				end,
			},
		}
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
		local nextUid = 0
		local runStarted: any = nil
		local captures: { [string]: any } = {}
		local steps: { [string]: any } = {}
		local contract = { sources = {}, completed = {} }
		function contract:AddFactSource(fn)
			table.insert(self.sources, fn)
		end
		function contract:OnCompleted(fn)
			table.insert(self.completed, fn)
		end
		local deep = { callbacks = {} }
		function deep:OnRouteSettled(fn)
			table.insert(self.callbacks, fn)
		end
		local encounter = { callbacks = {} }
		function encounter:OnSucceeded(fn)
			table.insert(self.callbacks, fn)
		end
		local registry = {
			DataService = dataService,
			ReceiptService = Receipts,
			UnlockService = {
				Grant = function(_, _p, id: string)
					if save.Unlocks[id] then
						return false
					end
					save.Unlocks[id] = true
					return true
				end,
			},
			InventoryService = {
				CreateLoot = function(_, templateId: string)
					nextUid += 1
					return { uid = `L{nextUid}`, id = templateId }
				end,
				Deliver = function(_, _p, item)
					table.insert(save.Stash, item)
					return "Stash"
				end,
				OnEquippedChanged = function() end,
			},
			RaidService = {
				OnRunStarted = function(_, fn)
					runStarted = fn
				end,
				-- 0.47 H (OB-G-52): evidence capture + the ladder settlement step
				OnCapture = function(_, name: string, fn)
					captures[name] = fn
				end,
				OnSettle = function(_, name: string, fn)
					steps[name] = fn
				end,
			},
			ContractService = contract,
			ProgressionService = {
				GrantShards = function(_, p, key: string, amount: number)
					return Receipts:Claim(p, `shards:{key}`, "Reward", function(d)
						d.Entitlements.Balances.AetherShards = (d.Entitlements.Balances.AetherShards or 0) + amount
					end) == "committed"
				end,
			},
			ExpeditionService = {
				AdmissionMember = function()
					return { name = "P", level = save.Level, equippedTiers = table.clone(save.TestTiers), power = 0 }
				end,
				LossStreak = function() -- 0.47 H (OB-G-46)
					return save.TestStreak or 0
				end,
			},
			DeepExpeditionService = deep,
			EncounterService = encounter,
		}
		local Endgame = load("Common/EndgameService")
		Endgame:Init(registry)
		Endgame:Start()
		return {
			player = player,
			service = Endgame,
			receipts = Receipts,
			contract = contract,
			net = net,
			encounter = encounter,
			captures = captures,
			steps = steps,
			runStarted = function()
				runStarted(player)
			end,
		}
	end

	local function save(): any
		return {
			Level = 40,
			Ascension = { Rank = 2 },
			Unlocks = {},
			Receipts = {},
			Stash = {},
			Entitlements = { Balances = {} },
			TestTiers = { 2, 2 },
		}
	end

	describe("0.47 G04 | EndgameService pays a ladder once, only for a verified completion", function()
		local ladder = Endgame.ById["GDE.Ladder.S.2"]
		local route = DeepExpeditions.ById[ladder.route]
		local function record(h: any, runId: string, count: number)
			for index = 1, count do
				local key = DeepRoute.receiptKey(runId, route.stages[index].receipt)
				expect(h.receipts:Claim(h.player, key, DeepExpeditions.ReceiptKind, function() end)).toBe("committed")
			end
		end
		local function info(runId: string, overrides: any?): any
			local i = {
				runId = runId,
				routeId = ladder.route,
				startedAt = timeWhen(ladder, true),
				outcome = "Extracted",
				role = nil,
				ascensionRank = 2,
				mapId = "Silverport",
				paid = 3, -- never trusted
			}
			for k, v in overrides or {} do
				i[k] = v
			end
			return i
		end
		it("no stage receipts recorded = no reward, whatever the route info claims", function()
			local data = save()
			local h = harness(data)
			expect(h.service:EvaluateRoute(h.player, info("run-a"))).toBe("Endgame.WhyStages")
			expect(data.Unlocks[`Cosmetic_{ladder.title}`]).toBeNil()
			expect(data.Receipts[ladder.receipt]).toBeNil()
		end)
		it("a verified completion grants the title and one pool roll; a repeat pays nothing", function()
			local data = save()
			local h = harness(data)
			record(h, "run-b", 2)
			expect(h.service:EvaluateRoute(h.player, info("run-b"))).toBeNil()
			expect(data.Unlocks[`Cosmetic_{ladder.title}`]).toBe(true)
			expect(data.Receipts[ladder.receipt] ~= nil).toBe(true)
			local stash = #data.Stash
			-- the same run again, and a later run: nothing more
			expect(h.service:EvaluateRoute(h.player, info("run-b"))).toBe("Endgame.WhyAlreadyDone")
			record(h, "run-c", 2)
			expect(h.service:EvaluateRoute(h.player, info("run-c"))).toBe("Endgame.WhyAlreadyDone")
			-- even after the receipt was pruned, the owned title still guards it
			data.Receipts[ladder.receipt] = nil
			record(h, "run-d", 2)
			expect(h.service:EvaluateRoute(h.player, info("run-d"))).toBe("Endgame.WhyAlreadyDone")
			expect(#data.Stash).toBe(stash)
		end)
		-- 0.47 H (save v33, OB-G-52): the ladder is verified from the settlement
		-- record's evidence, so any server that settles the run pays it
		it(
			"OB-G-52: a ladder settles from the record's evidence on another server; bad evidence pays nothing",
			function()
				local data = save()
				local h = harness(data) -- a fresh server: no live tracker, no live route
				record(h, "run-x", 2)
				local function summary(evidence: any): any
					return {
						runId = "run-x",
						outcome = "Extracted",
						ascensionRank = 2,
						mapId = "Silverport",
						evidence = evidence,
					}
				end
				local deep = { RunId = "run-x", Route = ladder.route, StartedAt = timeWhen(ladder, true) }
				local tracker = {
					RunId = "run-x",
					MaxTier = 2,
					Observed = true,
					CleanBoss = 0,
					Downed = false,
					phaseActions = 0,
					survey = 0,
					dispatches = 0,
					repairs = 0,
				}
				-- fail closed: nothing, another run's route, malformed route, malformed or foreign tracker
				expect(h.service:SettleLadder(h.player, summary(nil))).toBe("Endgame.WhyRoute")
				expect(
					h.service:SettleLadder(
						h.player,
						summary({ Deep = { RunId = "run-y", Route = ladder.route, StartedAt = 1 } })
					)
				).toBe("Endgame.WhyRoute")
				expect(
					h.service:SettleLadder(h.player, summary({ Deep = { RunId = "run-x", Route = 5, StartedAt = 1 } }))
				).toBe("Endgame.WhyRoute")
				local foreign = table.clone(tracker)
				foreign.RunId = "run-y"
				expect(h.service:SettleLadder(h.player, summary({ Deep = deep, Endgame = foreign }))).toBe(
					"Endgame.WhyRoute"
				)
				local huge = table.clone(tracker)
				huge.survey = 10 ^ 6
				expect(h.service:SettleLadder(h.player, summary({ Deep = deep, Endgame = huge }))).toBe(
					"Endgame.WhyRoute"
				)
				-- the captured max tier is enforced: tier-3 gear seen during a tier-2 run
				local overgeared = table.clone(tracker)
				overgeared.MaxTier = 3
				expect(h.service:SettleLadder(h.player, summary({ Deep = deep, Endgame = overgeared }))).toBe(
					"Endgame.WhyAdmission"
				)
				expect(data.Unlocks[`Cosmetic_{ladder.title}`]).toBeNil()
				-- the real evidence pays once, through the registered settle step
				expect(h.steps.EndgameLadder ~= nil).toBe(true)
				h.steps.EndgameLadder(h.player, data, summary({ Deep = deep, Endgame = tracker }))
				expect(data.Unlocks[`Cosmetic_{ladder.title}`]).toBe(true)
				expect(h.service:SettleLadder(h.player, summary({ Deep = deep, Endgame = tracker }))).toBe(
					"Endgame.WhyAlreadyDone"
				)
				-- the capture of this server's tracker is numbers and flags only
				expect(h.captures.Endgame ~= nil).toBe(true)
				expect(h.captures.Endgame(h.player, data, { runId = "run-none" })).toBeNil()
			end
		)
		it("rank, gear admission, modifier window and flags gate the service too", function()
			local data = save()
			data.TestTiers = { 3 } -- tier-3 gear in a tier-2 region
			local h = harness(data)
			record(h, "run-e", 2)
			expect(h.service:EvaluateRoute(h.player, info("run-e"))).toBe("Endgame.WhyAdmission")
			data.TestTiers = { 2 }
			expect(h.service:EvaluateRoute(h.player, info("run-e", { ascensionRank = 1 }))).toBe("Endgame.WhyRank")
			expect(h.service:EvaluateRoute(h.player, info("run-e", { startedAt = timeWhen(ladder, false) }))).toBe(
				"Endgame.WhyModifier"
			)
			local off = harness(save(), { Endgame047 = true }) -- deep routes / modifiers off
			expect(off.service:EvaluateRoute(off.player, info("run-e"))).toBe("Endgame.WhySystemsOff")
			expect(data.Unlocks[`Cosmetic_{ladder.title}`]).toBeNil()
		end)
		it("the snapshot lists every ladder with its state; optional (nothing forced)", function()
			local data = save()
			local h = harness(data)
			local snapshot = h.service:Snapshot(h.player)
			expect(#snapshot.ladders).toBe(#Endgame.Ladders)
			for _, row in snapshot.ladders do
				local l = Endgame.ById[row.id]
				expect(row.state == "done" or row.state == "open" or row.state == "locked").toBe(true)
				if l.ascensionMin > 2 then
					expect(row.state).toBe("locked")
				end
				expect(row.modifierActive or row.modifierNextAt ~= nil).toBe(true)
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G04 | veteran contracts (bible R18 / D05)", function()
		it("the baseline contract templates are unchanged", function()
			local parts = {}
			for _, t in Contracts.List do
				if not t.veteran then
					table.insert(
						parts,
						`{t.id}|{t.category}|{t.kind}|{t.count}|{t.tier}|{t.reward.gold}|{t.reward.xp}|{t.mapId or ""}|{t.unlock or ""}|{t.minAscension or ""}`
					)
				end
			end
			expect(#parts).toBe(28)
			expect(ModifierRules.hash(table.concat(parts, ";"))).toBe(1773957367)
		end)
		it("veteran variants use existing kinds, the board categories and their baseline reward", function()
			local count = 0
			for _, t in Contracts.List do
				if t.veteran then
					count += 1
					expect(t.category == "Daily" or t.category == "Weekly").toBe(true)
					expect(t.kind == "ExtractRuns" or t.kind == "Kills" or t.kind == "ExtractItems").toBe(true)
					expect(t.condition ~= nil).toBe(true)
					expect(t.mapId).toBeNil()
					expect(t.unlock).toBeNil()
					local same = false
					for _, b in Contracts.List do
						if
							not b.veteran
							and b.category == t.category
							and b.kind == t.kind
							and b.reward.gold == t.reward.gold
							and b.reward.xp == t.reward.xp
						then
							same = true
						end
					end
					expect(`{t.id} {same}`).toBe(`{t.id} true`)
				end
			end
			expect(count).toBeAtLeast(1)
			-- every bible candidate ends: activated templates, an owned OPEN row, or never rewarded
			for _, candidate in Endgame.VeteranCandidates do
				if candidate.templates then
					for _, id in candidate.templates do
						expect(Contracts.ById[id] ~= nil and Contracts.ById[id].veteran).toBe(true)
					end
				elseif candidate.open then
					expect(`{candidate.id} {string.find(obligations, `| {candidate.open} |`, 1, true) ~= nil}`).toBe(
						`{candidate.id} true`
					)
				else
					expect(candidate.never).toBe(true)
				end
			end
		end)
		it("the legacy board never offers a veteran variant", function()
			for userId = 1, 40 do
				local state = ContractBoard.newState()
				for _, category in { "Daily", "Weekly" } do
					for _, id in ContractBoard.board(state, userId, category, 1796083200 + userId * 86400).Offers do
						expect(Contracts.ById[id].veteran).toBeNil()
					end
				end
			end
		end)
		it("authored boards: veteran variants only for veterans with the flag on; others see the same board", function()
			local quests = {
				SupportsOffer = function()
					return false
				end,
			}
			local function offers(data: any, category: string): string
				data.Contracts = { Active = {} }
				local ids = {}
				for _, offer in FieldBoard.board({ UserId = 5 } :: any, data, category, 1796083200, quests).offers do
					table.insert(ids, offer.id)
				end
				return table.concat(ids, ",")
			end
			local vet = Contracts.ById["W.Vet.LowGear.3"]
			FeatureFlags._set("Endgame047", false)
			expect(FieldBoard.veteranAllows({ Level = 100 }, vet)).toBe(false)
			local before = offers({ Level = 20 }, "Weekly")
			FeatureFlags._set("Endgame047", true)
			expect(offers({ Level = 20 }, "Weekly")).toBe(before)
			expect(FieldBoard.veteranAllows({ Level = 59 }, vet)).toBe(false)
			expect(FieldBoard.veteranAllows({ Level = 60 }, vet)).toBe(true)
			expect(FieldBoard.veteranAllows({ Level = 10, Ascension = { Rank = 1 } }, vet)).toBe(true)
			expect(FieldBoard.veteranAllows({ Level = 1 }, Contracts.ById["W.ExtractRuns.5"])).toBe(true)
			-- offer counts are unchanged for a veteran
			for _, category in { "Daily", "Weekly" } do
				local n = #string.split(offers({ Level = 100 }, category), ",")
				expect(n <= Contracts.Offers[category]).toBe(true)
			end
			FeatureFlags._set("Endgame047", nil)
		end)
		it("a veteran template counts only its qualified fact", function()
			local state = ContractBoard.newState()
			state.Active = {
				{ Id = "x1", Template = "W.Vet.LowGear.3", Progress = 0 },
				{ Id = "x2", Template = "W.ExtractRuns.5", Progress = 0 },
			}
			ContractBoard.progress(state, { ExtractRuns = 1 }, 0, nil)
			expect(state.Active[1].Progress).toBe(0)
			expect(state.Active[2].Progress).toBe(1)
			ContractBoard.progress(state, { ExtractRuns = 1, ["ExtractRuns:LowGear"] = 1 }, 0, nil)
			expect(state.Active[1].Progress).toBe(1)
		end)
		it("qualified facts: low-gear legal extraction, clean boss credit", function()
			local tracker = { runId = "r", maxTier = 1, observed = true, cleanBoss = 0, downed = false }
			local legal = { runId = "r", outcome = "Extracted", wasRed = false }
			expect(EndgameRules.runFacts(legal, tracker, 2)["ExtractRuns:LowGear"]).toBe(1)
			expect(EndgameRules.runFacts(legal, tracker, 1)["ExtractRuns:LowGear"]).toBeNil() -- no lower tier
			expect(
				EndgameRules.runFacts({ runId = "r", outcome = "Extracted", wasRed = true }, tracker, 2)["ExtractRuns:LowGear"]
			).toBeNil()
			expect(EndgameRules.runFacts({ runId = "r", outcome = "Died" }, tracker, 2)["ExtractRuns:LowGear"]).toBeNil()
			expect(EndgameRules.runFacts({ runId = "other", outcome = "Extracted" }, tracker, 2)["ExtractRuns:LowGear"]).toBeNil()
			expect(EndgameRules.runFacts(legal, nil, 2)["ExtractRuns:LowGear"]).toBeNil() -- not tracked here: fail closed
			tracker.maxTier = 2 -- swapped to region-tier gear mid-run
			expect(EndgameRules.runFacts(legal, tracker, 2)["ExtractRuns:LowGear"]).toBeNil()
			tracker.cleanBoss = 2
			expect(EndgameRules.runFacts(legal, tracker, 2)["Kills:BossClean"]).toBe(2)
		end)
		it("the service tracks gear and downs: low-gear entry, boss credit only before the first down", function()
			local data = save()
			data.TestTiers = { 1 }
			data.Run = { Id = "r1", Carried = {}, Brought = {} }
			local h = harness(data)
			local humanoid = { Died = Services.signal() }
			local character = {
				WaitForChild = function()
					return humanoid
				end,
			}
			h.runStarted() -- entry snapshot (tier 1 gear)
			local function facts(): any
				local out = {}
				for _, fn in h.contract.sources do
					for k, v in fn(h.player, data, { runId = "r1", outcome = "Extracted", mapId = "Silverport" }) do
						out[k] = v
					end
				end
				return out
			end
			expect(facts()["ExtractRuns:LowGear"]).toBe(1)
			for _, fn in h.encounter.callbacks do
				fn({ 7, 99 }, "boss")
			end
			expect(facts()["Kills:BossClean"]).toBe(1)
			h.player.CharacterAdded:Fire(character)
			humanoid.Died:Fire() -- died: later boss successes are not clean
			for _, fn in h.encounter.callbacks do
				fn({ 7 }, "boss")
			end
			expect(facts()["Kills:BossClean"]).toBe(1)
			-- a quiet server: the facts never needed another player to exist
			expect(#h.contract.sources).toBe(1)
		end)
		it("veteran contracts pay earned shards, capped per week; other contracts pay none", function()
			local data = save()
			local h = harness(data)
			expect(h.service:OnContractCompleted(h.player, "W.ExtractRuns.5")).toBe(false)
			local paid = 0
			for _ = 1, Endgame.Shards.ContractsPerWeek + 2 do
				if h.service:OnContractCompleted(h.player, "W.Vet.Duty.3") then
					paid += 1
				end
			end
			expect(paid).toBe(Endgame.Shards.ContractsPerWeek)
			expect(data.Entitlements.Balances.AetherShards).toBe(
				Endgame.Shards.ContractsPerWeek * Endgame.Shards.PerContract
			)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G04 | quiet-server Watch objectives", function()
		it("a solo duty shift satisfies every duty template; nothing reads another player", function()
			local summary =
				{ runId = "d", role = "Police", outcome = "Extracted", startedAt = 1000, settledAt = 1000 + 301 }
			local facts = EndgameRules.runFacts(summary, nil, 2)
			for _, t in Contracts.List do
				if t.condition == "Duty" then
					expect(facts[`{t.kind}:Duty`]).toBe(1)
					expect(t.mapId).toBeNil() -- police runs progress only map-free templates
				end
			end
			expect(
				EndgameRules.runFacts(
					{ runId = "d", role = "Police", outcome = "Extracted", startedAt = 1000, settledAt = 1100 },
					nil,
					2
				)["ExtractRuns:Duty"]
			).toBeNil()
			-- a police run gains no criminal-side or low-gear fact (issued loadout)
			expect(facts["ExtractRuns:LowGear"]).toBeNil()
			-- the conditions are player-free: no veteran template counts arrests or player kills
			for _, t in Contracts.List do
				if t.veteran then
					-- 0.47 G seams: EventAction / Survey / Dispatch / Repair are the
					-- player's own accepted records (tests/Seams047G)
					local own = {
						LowGear = true,
						BossClean = true,
						Duty = true,
						EventAction = true,
						Survey = true,
						Dispatch = true,
						Repair = true,
						Recovery = true, -- 0.47 H OB-G-46: the player's own run history
					}
					expect(`{t.id} {own[t.condition] == true}`).toBe(`{t.id} true`)
				end
			end
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G04 | shard redemption earnability", function()
		it("keeps the provisional bible prices", function()
			local bible =
				{ Common = 5, Uncommon = 15, Rare = 30, Epic = 60, Legendary = 120, Mythical = 250, Divine = 500 }
			for rarity, price in bible do
				expect(Identity.ShardCost[rarity]).toBe(price)
			end
		end)
		it("every lineage price is reachable from earned sources alone, deterministically", function()
			for _, row in EndgameRules.earnModel(10) do
				expect(row.weeksFresh >= row.weeksAtX).toBe(true)
				-- [DEFAULT] bound: at most a year of veteran contracts after Ascension X
				expect(`{row.rarity} {row.weeksAtX <= 52}`).toBe(`{row.rarity} true`)
			end
			-- the same inputs always give the same answer (no random redemption)
			local a, b = EndgameRules.earnModel(10), EndgameRules.earnModel(10)
			for i, row in a do
				expect(row.weeksAtX).toBe(b[i].weeksAtX)
			end
			expect(EndgameRules.fixedEarned(10)).toBeAtLeast(Identity.ShardCost.Legendary)
		end)
	end)

	---------------------------------------------------------------------------
	describe("0.47 G04 | endgame equipment projects", function()
		it("every bible project with a gear output has an upgrade route matching its recipe", function()
			local seen = {}
			for _, project in GearProjects.List do
				seen[project.id] = true
				local recipe = Crafting.Recipes[project.recipe]
				expect(`{project.id} {recipe ~= nil and recipe.output == project.output}`).toBe(`{project.id} true`)
				expect(recipe.quest).toBe(project.quest)
				expect(recipe.valuables[project.trophy]).toBe(project.trophyCount)
				local base, output = Items[project.base], Items[project.output]
				expect(base.kind).toBe(output.kind)
				expect(base.tier < output.tier).toBe(true)
				expect(base.bound).toBeNil()
			end
			for n = 1, 12 do
				local id = string.format("GDE.EndgameProject.%02d", n)
				local recipeOutput = nil
				for _, r in Crafting.Recipes do
					if r.output == string.format("GDE.Equipment.%04d", 47 + 4 * n) then
						recipeOutput = Items[r.output]
					end
				end
				local gear = recipeOutput
					and (recipeOutput.kind == "Wand" or recipeOutput.kind == "Armor" or recipeOutput.kind == "Trinket")
				if gear then
					expect(`{id} {seen[id] == true}`).toBe(`{id} true`)
				end
			end
		end)
	end)

	describe("0.47 G04 | ladder regions", function()
		it("every ladder region exists", function()
			for _, ladder in Endgame.Ladders do
				expect(Regions.ById[ladder.region] ~= nil).toBe(true)
			end
		end)
	end)
end
