--!strict
-- Update 0.45 Phase A security fixes (Codex RISK_REGISTER AE-SEC-002..006;
-- AE-SEC-001 travel evidence is in Corrective2.spec next to the H01 tests).
-- Each test was written against 54b4e8b first and failed there.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")
local fs = require("@lune/fs")

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end

local function same(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-002 nested save records are validated before use", function()
		local function verdictOf(mutate: (any) -> ()): string
			local save = Saves.ByVersion[20]()
			mutate(save)
			return (SaveGuard.check(save, Data.Template))
		end
		it("every historical fixture (v1-v20, both v19 shapes, mid-run) still passes", function()
			for version, make in Saves.ByVersion do
				local verdict, why = SaveGuard.check(make(), Data.Template)
				if verdict ~= "ok" then
					error(`v{version}: {verdict} {why}`)
				end
			end
			expect((SaveGuard.check(Saves.v7MidRun(), Data.Template))).toBe("ok")
			expect((SaveGuard.check(Saves.securityV19(), Data.Template))).toBe("ok")
		end)
		local cases: { { any } } = {
			{
				"settlement record without Done",
				function(s)
					s.Settlements = { { Id = "r", Outcome = "Extracted" } }
				end,
			},
			{
				"settlement list holding a string",
				function(s)
					s.Settlements = { "r" }
				end,
			},
			{
				"settlement list with holes / string keys",
				function(s)
					s.Settlements = { x = { Id = "r", Outcome = "Extracted", Done = {} } }
				end,
			},
			{
				"receipt with a string time",
				function(s)
					s.Receipts = { k = { Kind = "Quest", At = "yesterday" } }
				end,
			},
			{
				"receipt with a NaN time",
				function(s)
					s.Receipts = { k = { Kind = "Quest", At = 0 / 0 } }
				end,
			},
			{
				"run with a numeric id",
				function(s)
					s.Run = { Id = 5, MapId = "Map1", Carried = {} }
				end,
			},
			{
				"run that isn't a table",
				function(s)
					s.Run = "Map1"
				end,
			},
			{
				"active quest entry that isn't a record",
				function(s)
					s.Quests.Active = { "MayorsLedger" }
				end,
			},
			{
				"nested template field of the wrong type",
				function(s)
					s.Identity.Lineage = 5
				end,
			},
			{
				"infinite material count",
				function(s)
					s.Materials.Cloth = math.huge
				end,
			},
			{
				"equipped slot set to true",
				function(s)
					s.Equipped.Armor = true
				end,
			},
			{
				"bounty history with a string time",
				function(s)
					s.Law.BountyPairs["1:2"] = "now"
				end,
			},
			{
				"settled run id that isn't a string",
				function(s)
					s.SettledRuns = { 7 }
				end,
			},
			{
				"quest completion time that isn't a number",
				function(s)
					s.Quests.Done = { MayorsLedger = true }
				end,
			},
		}
		for _, case in cases do
			it(`refuses: {case[1]}`, function()
				expect(verdictOf(case[2])).toBe("malformed")
			end)
		end
		it("allowed shapes: equipped item tables, pending settlement records, extra optional fields", function()
			expect(verdictOf(function(s)
				s.Settlements = { { Id = "r", Outcome = "Died", Done = { Progression = true }, Future = 1 } }
				s.Run = { Id = "r2", MapId = "Map1", Carried = {}, IsRed = true, NewField = "x" }
			end)).toBe("ok")
		end)
		it("a refused save is not changed by the check", function()
			local save = Saves.ByVersion[20]()
			save.Settlements = { { Id = "r" } }
			local before = deepCopy(save)
			SaveGuard.check(save, Data.Template)
			expect(same(before, save)).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | 0.45 integration: both historical v19 saves reach the same v20", function()
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
		local function migrated(save: any): any
			expect((SaveGuard.check(save, Data.Template))).toBe("ok")
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			return save
		end

		it("the security fields are required from v20 (current version 22 since 0.46)", function()
			expect(Data.Template.DataVersion).toBeAtLeast(29)
			expect(SaveGuard.REQUIRED_SINCE.SettledRuns).toBe(20)
			expect(SaveGuard.REQUIRED_SINCE.Law).toBe(20)
		end)

		it("a world v19 save (no SettledRuns / Law) is accepted and gains empty ones", function()
			local save = Saves.ByVersion[19]()
			expect(save.SettledRuns).toBeNil()
			migrated(save)
			expect(#save.SettledRuns).toBe(0)
			expect(next(save.Law.BountyPairs)).toBeNil()
			expect(save.Quests.Done.RiverDelivery).toBe(1790000900)
		end)

		it("a security v19 save keeps its settled runs and bounty history and gains River Delivery", function()
			local save = migrated(Saves.securityV19())
			expect(save.SettledRuns[1]).toBe("Map1:1790001000")
			expect(save.Law.BountyPairs["7:8"]).toBe(1790001500)
			expect(save.Quests.Done.FishingForDinner).toBe(1790000900)
			expect(save.Quests.Done.RiverDelivery).toBe(1790000900)
		end)

		it("never overwrites an existing River Delivery completion or invents one", function()
			local save = Saves.securityV19()
			save.Quests.Done.RiverDelivery = 1790005000
			expect(migrated(save).Quests.Done.RiverDelivery).toBe(1790005000)
			local plain = Saves.securityV19()
			plain.Quests.Done.FishingForDinner = nil
			expect(migrated(plain).Quests.Done.RiverDelivery).toBeNil()
		end)

		it("v18 and older saves migrate through both steps to the same shape", function()
			local old = Saves.ByVersion[18]()
			old.Quests.Done.FishingForDinner = 1790000900
			migrated(old)
			local world = migrated(Saves.ByVersion[19]())
			local security = migrated(Saves.securityV19())
			for _, save in { old, world, security } do
				expect(type(save.SettledRuns)).toBe("table")
				expect(type(save.Law.BountyPairs)).toBe("table")
				expect(save.Quests.Done.RiverDelivery).toBe(1790000900)
			end
		end)

		it("a v20 save without the security fields is refused, a v21 save is future", function()
			local damaged = Saves.ByVersion[20]()
			damaged.SettledRuns = nil
			expect((SaveGuard.check(damaged, Data.Template))).toBe("malformed")
			local future = Saves.ByVersion[20]()
			future.DataVersion = Data.Template.DataVersion + 1
			expect((SaveGuard.check(future, Data.Template))).toBe("future")
		end)

		it("migrating twice changes nothing (replay after a failed save)", function()
			local save = migrated(Saves.securityV19())
			save.DataVersion = 19
			SaveMigrations.run(save)
			expect(#save.SettledRuns).toBe(1)
			expect(save.Law.BountyPairs["7:8"]).toBe(1790001500)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-003 receipt history is bounded and not deep-copied", function()
		local function receiptService(data: any)
			local env = Services.engine(Runtime)
			local player = { Name = "p1", UserId = 1 }
			local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
			})
			return service, player
		end
		it(
			"a family at its budget with only recent receipts refuses new claims (no growth, nothing dropped)",
			function()
				local data = Saves.ByVersion[20]()
				local now = os.time()
				local budget = ReceiptLedger.budget("Login")
				for i = 1, budget do
					data.Receipts[`login:{i}`] = { Kind = "Login", At = now }
				end
				local service, player = receiptService(data)
				local before = deepCopy(data)
				local ran = false
				local outcome = service:Claim(player, "login:999999", "Login", function()
					ran = true
				end)
				expect(outcome).toBe("rejected")
				expect(ran).toBe(false)
				expect(same(before, data)).toBe(true)
				-- other families are unaffected
				expect((service:Claim(player, "quest:Q:1", "Quest", function() end))).toBe("committed")
			end
		)
		it("expired receipts of a full family are pruned to make room; recent ones are kept", function()
			local receipts = {}
			local now = 10_000_000_000
			local budget = ReceiptLedger.budget("Event")
			for i = 1, budget do
				local old = i <= 3
				receipts[`event:{i}`] =
					{ Kind = "Event", At = if old then now - ReceiptLedger.RetentionSeconds - i else now }
			end
			expect(ReceiptLedger.admit(receipts, "Event", now)).toBe(true)
			expect(ReceiptLedger.count(receipts)).toBe(budget - 1) -- one expired dropped, the oldest
			expect(receipts["event:3"]).toBeNil()
			expect(receipts["event:4"] ~= nil).toBe(true)
		end)
		it("the ledger has a hard cap across families", function()
			local receipts = {}
			local now = 10_000_000_000
			for i = 1, ReceiptLedger.HardCap do
				receipts[`x:{i}`] = { Kind = `K{i % 50}`, At = now }
			end
			expect(ReceiptLedger.admit(receipts, "Quest", now)).toBe(false)
			expect(ReceiptLedger.count(receipts)).toBe(ReceiptLedger.HardCap)
		end)
		it("a rolled-back claim restores receipts without deep-copying them", function()
			local data = Saves.ByVersion[20]()
			local now = os.time()
			for i = 1, 50 do
				data.Receipts[`quest:Q:{i}`] = { Kind = "Quest", At = now }
			end
			local original = data.Receipts["quest:Q:1"]
			local service, player = receiptService(data)
			local outcome = service:Claim(player, "quest:Q:new", "Quest", function(d)
				d.Gold += 5
				error("injected")
			end)
			expect(outcome).toBe("rejected")
			expect(rawequal(data.Receipts["quest:Q:1"], original)).toBe(true) -- same record, not a copy
			expect(data.Receipts["quest:Q:new"]).toBeNil()
			expect(ReceiptLedger.count(data.Receipts)).toBe(51)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-004 repeat-bounty suppression survives a server restart", function()
		it("history saved in the officer's profile still suppresses after reload", function()
			local officer = Saves.ByVersion[20]()
			local now = 1_790_000_000
			officer.Law.BountyPairs = {}
			expect(LawRules.bounty(7, 8, 2, now, officer.Law.BountyPairs)).toBe(100)
			local reloaded = deepCopy(officer) -- a new server loads the saved copy
			expect(LawRules.bounty(7, 8, 2, now + 3600, reloaded.Law.BountyPairs)).toBe(0)
			expect(LawRules.bounty(7, 8, 2, now + 24 * 3600, reloaded.Law.BountyPairs)).toBe(100)
		end)
		it("the history is bounded: expired pairs dropped, then the oldest", function()
			local now = 1_790_000_000
			local history = { old = now - 24 * 3600 }
			for i = 1, LawRules.MaxBountyPairs + 5 do
				history[`1:{i}`] = now - i
			end
			LawRules.trimBountyHistory(history, now)
			expect(history.old).toBeNil()
			local n = 0
			for _ in history do
				n += 1
			end
			expect(n).toBe(LawRules.MaxBountyPairs)
			expect(history["1:1"] ~= nil).toBe(true) -- newest kept
			expect(history[`1:{LawRules.MaxBountyPairs + 5}`]).toBeNil()
		end)
		it("DownedService keeps no process-local bounty table; it uses the officer's save", function()
			local source = fs.readFile("src/server/Services/Map/DownedService.luau")
			expect(string.find(source, "bountyHistory", 1, true)).toBeNil()
			expect(string.find(source, "data.Law.BountyPairs", 1, true) ~= nil).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-005 purchase result matches the committed state", function()
		it("a rolled-back mock purchase reports Rejected, not Granted, and grants nothing", function()
			FeatureFlags._set("Monetization", true)
			local data = Saves.ByVersion[20]()
			data.Sigils.Credits = 0
			local before = deepCopy(data)
			local env = Services.engine(Runtime)
			local player = Services.player(21, nil)
			local registry: any = {
				DataService = {
					GetData = function()
						return data
					end,
				},
				SigilService = {
					AddCredits = function()
						return false -- the owner refuses: the claim rolls back
					end,
				},
			}
			local receipts =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			receipts:Init(registry)
			registry.ReceiptService = receipts
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/PurchaseService",
				env,
				{ FeatureFlags = FeatureFlags }
			)
			service:Init(registry)
			local result = service:MockPurchase(player, "SigilPack3", "mock-rb-1")
			FeatureFlags._set("Monetization", nil)
			expect(result).toBe("Rejected")
			expect(same(before, data)).toBe(true)
			expect(player:GetAttribute("SpellSlotsPaid")).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | AE-SEC-006 CI runs with least privilege and pinned actions", function()
		local workflow = fs.readFile(".github/workflows/checks.yml")
		it("the workflow token is read-only", function()
			expect(string.find(workflow, "\npermissions:\n  contents: read\n", 1, true) ~= nil).toBe(true)
		end)
		it("every external action is pinned to a full commit SHA", function()
			local count = 0
			for ref in string.gmatch(workflow, "uses:%s*([^\n]+)") do
				count += 1
				local sha = string.match(ref, "@(%x+)%s*$")
				if not sha or #sha ~= 40 then
					error(`unpinned action: {ref}`)
				end
			end
			expect(count > 0).toBe(true)
		end)
		it("checkout does not persist credentials", function()
			expect(string.find(workflow, "persist-credentials: false", 1, true) ~= nil).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | 0.45 v20: every kind of earned data survives, failures change nothing", function()
		local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")

		-- A world v19 save with the data the 0.4 branch added (CareerDone,
		-- cleansed items) and long-lived rights (entitlements, identity,
		-- progress, mastery, quest/contract progress).
		local function richWorldV19(): any
			local save = Saves.ByVersion[19]()
			save.Contracts.CareerDone = { ["C.Career.Ledger"] = true }
			save.Contracts.Active =
				{ { Id = "contract:1", Template = "D.Kills.5", Progress = 3, Expires = 1790009000 } }
			table.insert(save.Stash, { uid = "uid-cursed-1", id = "Wand_Oak", tier = 1, cleansed = true })
			save.Entitlements.Owned = { ArchmageClub = true }
			save.Entitlements.Balances = { AetherShards = 120 }
			save.Identity.PathXP = 340
			save.Progress.Achievements.Arrested = 1790000800
			save.Quests.Active[1].Progress = 2
			return save
		end
		local KEPT = { "Contracts", "Entitlements", "Identity", "Progress", "Ascension", "Storage", "Receipts" }

		it(
			"CareerDone, cleansed items, entitlements, identity, progress and quest progress are kept exactly",
			function()
				local save = richWorldV19()
				local before = deepCopy(save)
				expect((SaveGuard.check(save, Data.Template))).toBe("ok")
				expect((SaveMigrations.runAtomic(save))).toBe(true)
				expect(save.DataVersion).toBeAtLeast(29)
				for _, field in KEPT do
					local value = save[field]
					if field == "Identity" then
						-- v23 (0.46) only adds empty Paths / Archive / Tickets; v32 (0.47
						-- G-dual) only adds an empty Secondary; v35 (0.48 Entry048) marks a
						-- character with a lineage as created (Creation = "Done")
						value = table.clone(value)
						expect(value.Tickets).toBe(0)
						expect(value.Secondary).toBe("")
						expect(value.Creation).toBe(if before.Identity.Lineage ~= "" then "Done" else "Awaken")
						value.Paths, value.Archive, value.Tickets, value.Secondary, value.Creation =
							nil, nil, nil, nil, nil
					end
					expect(same(before[field], value)).toBe(true)
				end
				-- v33 (0.47 H OB-G-46) only adds an empty Expedition.Recent
				local expedition = table.clone(save.Expedition)
				expect(#expedition.Recent).toBe(0)
				expedition.Recent = nil
				expect(same(before.Expedition, expedition)).toBe(true)
				expect(same(before.Stash, save.Stash)).toBe(true)
				expect(same(before.Quests.Active, save.Quests.Active)).toBe(true)
				expect(save.Contracts.CareerDone["C.Career.Ledger"]).toBe(true)
				expect((SaveGuard.check(save, Data.Template))).toBe("ok")
			end
		)

		it("an ambiguous v19 save holding parts of both histories keeps everything it has", function()
			local save = richWorldV19()
			save.Law = { BountyPairs = { ["3:4"] = 1790002000 } } -- security data, no SettledRuns
			expect((SaveGuard.check(save, Data.Template))).toBe("ok")
			expect((SaveMigrations.runAtomic(save))).toBe(true)
			expect(save.Law.BountyPairs["3:4"]).toBe(1790002000)
			expect(#save.SettledRuns).toBe(0)
			expect(save.Quests.Done.RiverDelivery).toBe(1790000900)
		end)

		it("damaged security data in a v19 save is refused (quarantined), not repaired or dropped", function()
			local bad = Saves.securityV19()
			bad.SettledRuns = { 123 }
			expect((SaveGuard.check(bad, Data.Template))).toBe("malformed")
			local badPairs = Saves.securityV19()
			badPairs.Law.BountyPairs["1:2"] = "soon"
			expect((SaveGuard.check(badPairs, Data.Template))).toBe("malformed")
		end)

		it("an interrupted migration (a step errors) leaves the save exactly as loaded; a retry succeeds", function()
			local save = richWorldV19()
			local before = deepCopy(save)
			local steps = table.clone(SaveMigrations.Steps)
			steps[#steps - 6] = function(data: any)
				data.SettledRuns = {} -- partial change first ...
				error("simulated crash in the v19 -> v20 step")
			end
			local ok, err = SaveMigrations.runAtomic(save, steps)
			expect(ok).toBe(false)
			expect(string.find(err :: string, "simulated crash", 1, true) ~= nil).toBe(true)
			expect(same(before, save)).toBe(true)
			expect(save.DataVersion).toBe(19)
			expect((SaveMigrations.runAtomic(save))).toBe(true)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
		end)
	end)

	---------------------------------------------------------------------------
	describe("Regression | 0.45 R6.5 receipt capacity never blocks a long-lived player", function()
		-- Simulates `days` of play: `perDay` claims of `kind` with unique keys.
		local function simulate(kind: string, prefix: string, perDay: number, days: number): (number, number)
			local receipts = {}
			local start = 1790000000
			local refused, peak = 0, 0
			for day = 0, days - 1 do
				for i = 1, perDay do
					local now = start + day * 86400 + i * math.floor(86400 / (perDay + 1))
					if ReceiptLedger.admit(receipts, kind, now) then
						ReceiptLedger.record(receipts, `{prefix}:{day}:{i}`, kind, now)
					else
						refused += 1
					end
				end
				peak = math.max(peak, ReceiptLedger.count(receipts))
			end
			return refused, peak
		end

		it("a year of a Minor event every 8 minutes for 8 hours a day never refuses an event reward", function()
			local refused, peak = simulate("Event", "event", 60 + 13, 365)
			expect(refused).toBe(0)
			expect(peak <= ReceiptLedger.budget("Event")).toBe(true) -- bounded (pruning is lazy, at the budget)
			local activity = simulate("WorldEvent", "activity", 73, 365)
			expect(activity).toBe(0)
		end)

		it("a year of heavy boss / encounter farming (40 a day) never refuses a reward", function()
			expect((simulate("Boss", "boss", 40, 365))).toBe(0)
			expect((simulate("Encounter", "activity", 40, 365))).toBe(0)
		end)

		it("every permanent quest plus 90 days of authored contracts fits the AuthoredQuest budget", function()
			local receipts = {}
			local now = 1790000000
			for i = 1, 220 do
				expect(ReceiptLedger.admit(receipts, "AuthoredQuest", now)).toBe(true)
				ReceiptLedger.record(receipts, `quest:{i}`, "AuthoredQuest", now)
			end
			for i = 1, 90 * 8 do -- 3 daily + 5 weekly offers' worth every day, all completed
				expect(ReceiptLedger.admit(receipts, "AuthoredQuest", now + i * 600)).toBe(true)
				ReceiptLedger.record(receipts, `contract:{i}`, "AuthoredQuest", now + i * 600)
			end
		end)

		it("short retention only for instance families: recent and permanent receipts are never pruned", function()
			expect(ReceiptLedger.retention("Event")).toBe(7 * 86400)
			expect(ReceiptLedger.retention("Purchase")).toBe(ReceiptLedger.RetentionSeconds)
			expect(ReceiptLedger.retention("AuthoredQuest")).toBe(ReceiptLedger.RetentionSeconds)
			expect(ReceiptLedger.retention("Secret")).toBe(ReceiptLedger.RetentionSeconds)
			local now = 1790000000
			local receipts = {}
			local budget = ReceiptLedger.budget("Event")
			for i = 1, budget do -- all within the last 6 days
				receipts[`event:{i}`] = { Kind = "Event", At = now - 6 * 86400 }
			end
			receipts["purchase:old"] = { Kind = "Purchase", At = now - 30 * 86400 }
			expect(ReceiptLedger.admit(receipts, "Event", now)).toBe(false) -- refuse, don't drop recent ones
			expect(ReceiptLedger.count(receipts)).toBe(budget + 1)
			expect(receipts["purchase:old"] ~= nil).toBe(true)
		end)
	end)
end
