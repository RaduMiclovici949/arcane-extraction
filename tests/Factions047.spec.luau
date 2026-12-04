--!strict
-- 0.47 D04 faction identities: the five accepted factions and their scores
-- survive untouched, the merchant alias, Scholars / Explorers earn from real
-- facts exactly once (receipts), regional standing is per region, and
-- standing never locks anything or takes anything away.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Factions = Runtime.require(Shared .. "Config/Factions")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Routes = Runtime.require(Shared .. "Config/ExtractionRoutes")
	local Runes = Runtime.require(Shared .. "Config/Runes")
	local Secrets = Runtime.require(Shared .. "Config/Secrets")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Trails = Runtime.require("ServerScriptService/Server/Config/TreasureTrails")
	local FactionCredit = Runtime.require("ServerScriptService/Server/Util/FactionCredit")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local ProgressRules = Runtime.require("ServerScriptService/Server/Util/ProgressRules")

	local ORIGINAL = { Watch = "Watch", HollowHand = "Criminal", Merchants = "Merchant" }
	ORIGINAL.VeiledExchange = "Veiled"
	ORIGINAL.GrandExchange = "Exchange"

	local conditional, secretRoute
	for _, route in Routes.List do
		if route.type == "conditional" and not conditional then
			conditional = route
		elseif route.type == "secret_route" and not secretRoute then
			secretRoute = route
		end
	end

	-- FactionService with the REAL ReceiptService and ProgressExtrasService
	-- (owners of Receipts / Extras.Reputation) over a v28 save.
	local function harness(flagOn: boolean?)
		FeatureFlags._set("ProgressExtras", true)
		FeatureFlags._set("Factions047", flagOn ~= false)
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local player = Services.player(47, fakes.Players)
		table.insert(fakes.Players.list, player)
		local data: any = Saves.ByVersion[28]()
		SaveMigrations.run(data)
		local granted: { string } = {}
		local settleSteps: { [string]: any } = {}
		local registry: any = {
			DataService = {
				GetData = function()
					return data
				end,
				OnLoaded = function() end,
				AddGold = function()
					return true
				end,
			},
			UnlockService = {
				Grant = function(_, _, unlockId: string)
					if data.Unlocks[unlockId] then
						return false
					end
					data.Unlocks[unlockId] = true
					table.insert(granted, unlockId)
					return true
				end,
			},
			RaidService = {
				OnSettle = function(_, name: string, fn: any)
					settleSteps[name] = fn
				end,
			},
		}
		local ledger = Services.load(Runtime, "ServerScriptService/Server/Util/LedgerEvents", env, {})
		local modules = { Net = net, FeatureFlags = FeatureFlags, LedgerEvents = ledger }
		registry.ReceiptService =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, modules)
		registry.ProgressExtrasService =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/ProgressExtrasService", env, modules)
		local service =
			Services.load(Runtime, "ServerScriptService/Server/Services/Common/FactionService", env, modules)
		registry.ReceiptService:Init(registry)
		registry.ProgressExtrasService:Init(registry)
		service:Init(registry)
		return { service = service, data = data, player = player, granted = granted, net = net }
	end

	local function done()
		FeatureFlags._set("ProgressExtras", nil)
		FeatureFlags._set("Factions047", nil)
	end

	-- A save holding one fact of every permanent kind.
	local function seedFacts(data: any)
		data.Research.Done = { "ThirdCircle" }
		data.Spellbook.Learned = { FrostBolt = 0 }
		data.Unlocks[Runes.UnlockPrefix .. Runes.List[1].id] = true
		data.Receipts["Study:FrostBolt"] = { Kind = "Study", At = 1 }
		data.Receipts["grimoire:Items:25:v1"] = { Kind = "Grimoire", At = 1 }
		data.Receipts[`trail:{Trails.Trails[1].id}`] = { Kind = Trails.ReceiptKind, At = 1 }
		data.Progress.Atlas["S.X5"] = 1 -- catalog secret (Silverport)
		data.Progress.Atlas["H.D01"] = 1 -- catalog district (Hollowmere)
		data.Progress.Atlas[Secrets.List[1].id] = 1 -- legacy Hollowmere secret
	end

	describe("0.47 D04 | faction identities merge", function()
		it("the five accepted ids, keys and thresholds are unchanged", function()
			local seen = {}
			for _, faction in Factions.List do
				seen[faction.id] = faction.key
			end
			for id, key in ORIGINAL do
				expect(`{id}={seen[id]}`).toBe(`{id}={key}`)
			end
			expect(#Factions.List).toBe(5)
			expect(table.concat(Factions.Thresholds, "/")).toBe("0/100/400/1000/2500/5000")
		end)

		it("GDE.Faction.Merchants is an alias of Merchants: 7 logical identities", function()
			expect(Factions.resolve("GDE.Faction.Merchants")).toBe("Merchants")
			expect(Factions.resolve("GDE.Faction.Scholars")).toBe("Scholars")
			expect(Factions.resolve("GDE.Faction.Explorers")).toBe("Explorers")
			expect(Factions.resolve("Watch")).toBe("Watch")
			expect(Factions.resolve("HollowHand")).toBe("HollowHand")
			expect(Factions.resolve("Guild")).toBeNil()
			local ids, keys = {}, {}
			for _, list in { Factions.List, Factions.List047 } do
				for _, faction in list do
					expect(ids[faction.id]).toBeNil()
					expect(keys[faction.key]).toBeNil()
					ids[faction.id], keys[faction.key] = true, true
				end
			end
			local count = 0
			for _ in ids do
				count += 1
			end
			expect(count).toBe(7)
			for _, runtimeId in Factions.Aliases do
				expect(ids[runtimeId]).toBe(true)
			end
		end)

		it("flag off by default, in the Gameplay profile; rewards are cosmetic titles only", function()
			expect(Features.Flags.Factions047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Factions047).toBe(true)
			for key, rewards in Factions.Rewards047 do
				expect(Factions.LazyKeys[key]).toBe(true)
				for _, reward in rewards do
					local id = string.gsub(reward.unlock, "^Cosmetic_", "")
					expect(`{reward.unlock} {Cosmetics[id] and Cosmetics[id].slot}`).toBe(`{reward.unlock} Title`)
				end
			end
		end)
	end)

	describe("0.47 D04 | lossless migration", function()
		it("every historical save keeps its faction scores through the migrations", function()
			for version = 18, 28 do
				local save = Saves.ByVersion[version]()
				local rep = save.Extras.Reputation
				rep.Watch, rep.Criminal, rep.Merchant = 1234, 77, 410
				if rep.Veiled ~= nil then
					rep.Veiled, rep.Exchange = 99, 2600
				end
				SaveMigrations.run(save)
				local after = save.Extras.Reputation
				expect(`v{version} {after.Watch} {after.Criminal} {after.Merchant}`).toBe(`v{version} 1234 77 410`)
				if version >= 25 then
					expect(`v{version} {after.Veiled} {after.Exchange}`).toBe(`v{version} 99 2600`)
				end
			end
		end)

		it("crediting the new identities leaves the five scores untouched", function()
			local h = harness()
			local rep = h.data.Extras.Reputation
			rep.Watch, rep.Criminal, rep.Merchant, rep.Veiled, rep.Exchange = 1234, 77, 410, 99, 2600
			seedFacts(h.data)
			h.service:Reconcile(h.player)
			expect(`{rep.Watch} {rep.Criminal} {rep.Merchant} {rep.Veiled} {rep.Exchange}`).toBe("1234 77 410 99 2600")
			expect(rep.Scholar > 0 and rep.Explorer > 0).toBe(true)
			done()
		end)
	end)

	describe("0.47 D04 | earning from real facts, once", function()
		it("reconcile credits every permanent fact once under its own receipt", function()
			local h = harness()
			seedFacts(h.data)
			local first = h.service:Reconcile(h.player)
			local rep = h.data.Extras.Reputation
			local g = Factions.Gain047
			expect(first).toBe(9)
			expect(rep.Scholar).toBe(g.Research + g.Tome + g.Rune + g.Study + g.Grimoire)
			expect(rep.Explorer).toBe(g.Secret * 2 + g.District + g.Trail)
			local r = Factions.Regional.Gain
			expect(rep.RegionH).toBe(r.Secret + r.District + r.Trail)
			expect(rep.RegionS).toBe(r.Secret)
			expect(h.data.Receipts["fac:research:ThirdCircle"].Kind).toBe("Faction")
			expect(h.data.Receipts["fac:atlas:S.X5"] ~= nil).toBe(true)
			-- again (a reload, another event): nothing more
			expect(h.service:Reconcile(h.player)).toBe(0)
			expect(rep.Scholar).toBe(g.Research + g.Tome + g.Rune + g.Study + g.Grimoire)
			-- a new fact earns only itself
			h.data.Progress.Atlas["M.X4"] = 1
			expect(h.service:Reconcile(h.player)).toBe(1)
			expect(rep.Explorer).toBe(g.Secret * 3 + g.District + g.Trail)
			expect(rep.RegionM).toBe(r.Secret)
			done()
		end)

		it("a deep expedition stage receipt credits Explorers once", function()
			local h = harness()
			local key = "deep:run-7:GDE.DeepRoute.S.1.2"
			h.service._onReceipt(h.player, { kind = "ReceiptCommitted", key = key, receiptKind = "DeepExpedition" })
			h.service._onReceipt(h.player, { kind = "ReceiptCommitted", key = key, receiptKind = "DeepExpedition" })
			local rep = h.data.Extras.Reputation
			expect(rep.Explorer).toBe(Factions.Gain047.DeepStage)
			expect(rep.RegionS).toBe(Factions.Regional.Gain.DeepStage)
			expect(h.data.Receipts["fac:" .. key].Kind).toBe("FactionRun")
			-- its own receipts never feed back
			h.service._onReceipt(
				h.player,
				{ kind = "ReceiptCommitted", key = "fac:" .. key, receiptKind = "FactionRun" }
			)
			expect(rep.Explorer).toBe(Factions.Gain047.DeepStage)
			done()
		end)

		it(
			"a settled extraction credits its region; a conditional route also credits Explorers; once per run",
			function()
				local h = harness()
				local rep = h.data.Extras.Reputation
				local mapId = Regions.ById[conditional.region].mapId
				local summary = { outcome = "Extracted", runId = "run-1", mapId = mapId, gateId = conditional.gate }
				h.service:Settle(h.player, h.data, summary)
				h.service:Settle(h.player, h.data, summary)
				local key = FactionCredit.regionKey(conditional.region)
				local r = Factions.Regional.Gain
				expect(rep[key]).toBe(r.Extract + r.Route)
				expect(rep.Explorer).toBe(Factions.Gain047.ConditionalRoute)
				-- standard extraction: regional only
				h.service:Settle(h.player, h.data, { outcome = "Extracted", runId = "run-2", mapId = mapId })
				expect(rep[key]).toBe(r.Extract * 2 + r.Route)
				expect(rep.Explorer).toBe(Factions.Gain047.ConditionalRoute)
				-- death / arrest: nothing
				h.service:Settle(h.player, h.data, { outcome = "Died", runId = "run-3", mapId = mapId })
				h.service:Settle(h.player, h.data, { outcome = "Arrested", runId = "run-4", mapId = mapId })
				expect(rep[key]).toBe(r.Extract * 2 + r.Route)
				expect(secretRoute ~= nil).toBe(true)
				local credit = FactionCredit.forRun({
					outcome = "Extracted",
					runId = "x",
					mapId = Regions.ById[secretRoute.region].mapId,
					gateId = secretRoute.gate,
				})
				expect(credit.source).toBe("SecretRoute")
				done()
			end
		)

		it("titles arrive at thresholds and are never taken back", function()
			local h = harness()
			local rep = h.data.Extras.Reputation
			rep.Scholar = 399
			h.data.Progress.Atlas = {}
			h.data.Research.Done = {}
			h.data.Spellbook.Learned = { FrostBolt = 0 } -- +10 -> 409
			h.service:Reconcile(h.player)
			expect(table.find(h.granted, "Cosmetic_TitleCollegiumWitness") ~= nil).toBe(true)
			rep.Scholar = 0 -- even if a score ever fell, the title stays
			h.service:Reconcile(h.player)
			expect(h.data.Unlocks.Cosmetic_TitleCollegiumWitness).toBe(true)
			done()
		end)

		it("flag off: nothing is credited", function()
			local h = harness(false)
			seedFacts(h.data)
			expect(h.service:Reconcile(h.player)).toBe(0)
			h.service:Settle(h.player, h.data, { outcome = "Extracted", runId = "r", mapId = "Map1" })
			expect(h.data.Extras.Reputation.Scholar).toBeNil()
			expect(h.data.Extras.Reputation.RegionH).toBeNil()
			done()
		end)
	end)

	describe("0.47 D04 | regional independence and no lockout", function()
		it("a fact only moves its own region", function()
			local rep: { [string]: number } = {}
			for _, region in Regions.List do
				local credit = FactionCredit.forRun({
					outcome = "Extracted",
					runId = `r{region.id}`,
					mapId = region.mapId,
				})
				expect(credit.region).toBe(region.id)
				FactionCredit.apply(rep, credit)
				for _, other in Regions.List do
					local expected = if other.tier <= region.tier then Factions.Regional.Gain.Extract else nil
					expect(`{other.id} {rep[FactionCredit.regionKey(other.id)]}`).toBe(`{other.id} {expected}`)
				end
			end
			expect(Factions.regionalStanding(0)).toBe(1)
			expect(Factions.regionalStanding(20)).toBe(2)
			expect(Factions.regionalStanding(120)).toBe(4)
		end)

		it("rival outcomes never cost the new identities or regions anything", function()
			-- an arrest lowers Hollow Hand (0.46 rule) and nothing else
			local delta = ProgressRules.reputation({ outcome = "Arrested", gold = 0 }, true)
			for key in delta do
				expect(key).toBe("Criminal")
			end
			-- Explorer / Scholar / regional credits never subtract
			local h = harness()
			local rep = h.data.Extras.Reputation
			rep.Watch, rep.Criminal = 0, 5000 -- a committed rival
			seedFacts(h.data)
			h.service:Reconcile(h.player)
			expect(rep.Scholar > 0 and rep.Explorer > 0).toBe(true)
			expect(rep.Watch).toBe(0)
			for _, credit in FactionCredit.facts(h.data) do
				expect(credit.points >= 0 and credit.regionPoints >= 0).toBe(true)
			end
			done()
		end)

		it("no access lockout: standing is never read outside display, credit and titles", function()
			local fs = require("@lune/fs")
			local allowed = {
				["src/server/Services/Common/FactionService.luau"] = true,
				["src/server/Util/FactionCredit.luau"] = true,
				["src/client/Util/MenuSections046.luau"] = true,
				["src/shared/Config/Factions.luau"] = true,
			}
			local found = {}
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" and not allowed[path] then
						local source = fs.readFile(path)
						if
							string.find(source, "Reputation%.Scholar")
							or string.find(source, "Reputation%.Explorer")
							or string.find(source, "Reputation%.Region")
							or string.find(source, "Rep_Scholar")
							or string.find(source, "Rep_Explorer")
						then
							table.insert(found, path)
						end
					end
				end
			end
			scan("src")
			expect(table.concat(found, ", ")).toBe("")
		end)
	end)
end
