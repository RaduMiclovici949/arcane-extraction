--!strict
-- Update 0.3 WP1: shared foundation (feature flags, seven rarities, regions
-- and the stable-ID crosswalk, the startup config validator, crime-policy
-- stub, ledger event contract, receipt ledger + ReceiptService, save v9).
-- "Regression | ..." = intended 0.3 behavior.

local Saves = require("./fixtures/Saves")
local Services = require("./lib/Services")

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

local function contains(list: { string }, fragment: string): boolean
	for _, line in list do
		if string.find(line, fragment, 1, true) then
			return true
		end
	end
	return false
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local Rarity = Runtime.require("ReplicatedStorage/Shared/Config/Rarity")
	local Regions = Runtime.require("ReplicatedStorage/Shared/Config/Regions")
	local Quests = Runtime.require("ReplicatedStorage/Shared/Config/Quests")
	local Buildings = Runtime.require("ReplicatedStorage/Shared/Config/Buildings")
	local StableIds = Runtime.require("ReplicatedStorage/Shared/Util/StableIds")
	local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")
	local CrimePolicy = Runtime.require("ServerScriptService/Server/Util/CrimePolicy")
	local LedgerEvents = Runtime.require("ServerScriptService/Server/Util/LedgerEvents")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")
	local SaveGuard = Runtime.require("ServerScriptService/Server/Util/SaveGuard")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")

	describe("Regression | feature flags fail closed and default safely", function()
		it("an unknown flag name is an error, not 'off'", function()
			local ok = pcall(FeatureFlags.isEnabled, "RetireFishnig")
			expect(ok).toBe(false)
		end)
		it("new high-risk systems default off; the approved fishing removal defaults on", function()
			for name, flag in Features.Flags do
				if name ~= "RetireFishing" then
					expect(flag.default).toBe(false)
				end
			end
			expect(FeatureFlags.isEnabled("RetireFishing")).toBe(true)
		end)
		it("retired config entries follow their flag both ways (rollback = flag off)", function()
			local quest = Quests.ById.FishingForDinner
			local pond = Buildings.ById.FishingPond
			expect(FeatureFlags.retired(quest)).toBe(true)
			expect(FeatureFlags.retired(pond)).toBe(true)
			expect(FeatureFlags.retired(Quests.ById.MayorsLedger)).toBe(false)
			FeatureFlags._set("RetireFishing", false)
			expect(FeatureFlags.retired(quest)).toBe(false)
			expect(FeatureFlags.retired(pond)).toBe(false)
			FeatureFlags._set("RetireFishing", nil)
			expect(FeatureFlags.retired(quest)).toBe(true)
		end)
	end)

	describe("Regression | seven rarities everywhere, 0.25 loot odds unchanged", function()
		it("the seven rarities in order, each with a color and a reveal", function()
			expect(table.concat(Rarity.Order, ",")).toBe("Common,Uncommon,Rare,Epic,Legendary,Mythical,Divine")
			for _, id in Rarity.Order do
				expect(Rarity.Colors[id] ~= nil and Rarity.Reveal[id] ~= nil).toBeTruthy()
			end
		end)
		it("Mythical and Divine have no default weight (no new loot until calibrated)", function()
			expect(Rarity.Weights.Mythical).toBe(0)
			expect(Rarity.Weights.Divine).toBe(0)
			expect(Rarity.Weights.Legendary).toBe(0.5)
		end)
		-- superseded by founder FD46-02 (0.46): the eight jackpot collectibles now
		-- roll at Config/Jackpots rates; the 0.25 weights of the other five
		-- rarities stay as they were (Completeness046 pins the new rule)
		it("Mythical and Divine valuables are only the eight FD46-02 Jackpot collectibles", function()
			local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
			local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
			local count = 0
			for containerType in LootTables.Containers do
				for _, id in LootRoll.possibleValuables(containerType) do
					local rarity = ItemRules.rarityOf(Items[id])
					if rarity == "Mythical" or rarity == "Divine" then
						expect(Items[id].theme).toBe("Jackpot")
					end
				end
			end
			-- FA-0.47-05: the 0.47 special items are Mythical / Divine too, but never
			-- a container roll (no theme); the Jackpot collectibles stay eight
			for _, template in Items do
				if template.kind == "Valuable" and (template.rarity == "Mythical" or template.rarity == "Divine") then
					if template.theme == "Jackpot" then
						count += 1
					else
						expect(template.theme).toBeNil()
					end
				end
			end
			expect(count).toBe(8)
		end)
	end)

	describe("Regression | regions and the stable-ID crosswalk", function()
		it("four regions, one per tier, with the approved level gates", function()
			local gates = {}
			for _, region in Regions.List do
				table.insert(gates, `{region.id}{region.tier}:{region.minLevel}`)
			end
			expect(table.concat(gates, ",")).toBe("H1:1,S2:10,M3:35,A4:60")
		end)
		it("all regions have runtime map IDs while expansion remains flagged off", function()
			expect(StableIds.region("Map1")).toBe("H")
			expect(StableIds.region("Map2")).toBeNil() -- pending: never inferred from a name
			expect(StableIds.region("Map3")).toBeNil()
			expect(Regions.ById.H.flag).toBeNil()
			for _, id in { "S", "M", "A" } do
				local region = Regions.ById[id]
				expect(StableIds.region(region.mapId)).toBe(id)
				expect(FeatureFlags.isEnabled(region.flag)).toBe(false)
			end
		end)
		it("retired ids stay valid history; unlisted ids are unchanged identities", function()
			expect(StableIds.status("quest", "FishingForDinner")).toBe("retired")
			expect(StableIds.isActive("quest", "FishingForDinner")).toBe(false)
			expect(StableIds.status("quest", "MayorsLedger")).toBe("identity")
			expect(StableIds.status("itemTheme", "Fish")).toBe("legacyOnly")
		end)
	end)

	describe("Regression | invalid configuration fails startup", function()
		local function broken(mutate: (any) -> ()): { string }
			local src = deepCopy(ConfigCheck.sources())
			mutate(src)
			return ConfigCheck.run(src)
		end
		it("the live configuration is valid", function()
			local problems = ConfigCheck.run(ConfigCheck.sources())
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
		end)
		it("dangling references and bad values are each reported", function()
			expect(contains(
				broken(function(s)
					s.Quests.List[1].task.item = "Quest_Nope"
				end),
				"unknown item Quest_Nope"
			)).toBe(true)
			expect(contains(
				broken(function(s)
					s.Items.Val_HexBag.rarity = "Ultra"
				end),
				"unknown rarity Ultra"
			)).toBe(true)
			expect(contains(
				broken(function(s)
					s.Rarity.Weights.Common = -1
				end),
				"Rarity.Weights: weight of Common"
			)).toBe(true)
			expect(contains(
				broken(function(s)
					s.Regions.List[2].flag = "RegionNope"
				end),
				"unknown feature flag RegionNope"
			)).toBe(true)
			expect(contains(
				broken(function(s)
					for _, entry in s.IdCrosswalk.Entries do
						if entry.kind == "quest" then
							entry.legacy = "NoSuchQuest"
							break
						end
					end
				end),
				"Crosswalk quest:NoSuchQuest: legacy id not found"
			)).toBe(true)
			expect(contains(
				broken(function(s)
					s.Shops.Tavern[1].templateId = "Gone"
				end),
				"Shop offer: unknown item Gone"
			)).toBe(true)
		end)
		it("ConfigCheckService fails Init (and so the boot) on any problem", function()
			local env = Services.engine(Runtime)
			local failing = {
				sources = function() end,
				run = function()
					return { "Item X: no kind" }
				end,
			}
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/ConfigCheckService",
				env,
				{ ConfigCheck = failing }
			)
			local ok, err = pcall(service.Init, service, {})
			expect(ok).toBe(false)
			expect(string.find(tostring(err), "Item X: no kind", 1, true) ~= nil).toBe(true)
			local good =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ConfigCheckService", env, {})
			expect((pcall(good.Init, good, {}))).toBe(true)
		end)
	end)

	describe("Regression | crime policy stub fails closed", function()
		it("unknown and not-yet-built actions are denied", function()
			expect(CrimePolicy.classify("Teleport", {}).allowed).toBe(false)
			expect(CrimePolicy.classify("Bribe", {}).allowed).toBe(false)
			expect(CrimePolicy.classify("Arrest", {}).allowed).toBe(false) -- WP5: built, but not for a non-officer
			expect(CrimePolicy.classify("Surrender", {}).allowed).toBe(false)
		end)
		it("0.25 rules expressed as data", function()
			expect(CrimePolicy.classify("BreakIn", {}).crime).toBe(true)
			expect(CrimePolicy.classify("SearchContainer", { restricted = false }).crime).toBe(false)
			expect(CrimePolicy.classify("SearchContainer", { restricted = true }).crime).toBe(true)
			expect(CrimePolicy.classify("AttackPlayer", { actorState = "Ghost", targetState = "Red" }).crime).toBe(
				false
			)
			-- superseded by the WP5 matrix: ghosts are protected, so this is refused
			expect(CrimePolicy.classify("AttackPlayer", { actorState = "Red", targetState = "Ghost" }).allowed).toBe(
				false
			)
		end)
	end)

	describe("Regression | ledger events match their contract", function()
		it("valid events pass; missing fields, NaN and unknown kinds don't", function()
			expect(LedgerEvents.validate({ kind = "GoldChanged", delta = 5, reason = "Sell" })).toBeNil()
			expect(LedgerEvents.validate({ kind = "GoldChanged", delta = 0 / 0, reason = "Sell" }) ~= nil).toBe(true)
			expect(LedgerEvents.validate({ kind = "ItemCreated", uid = "u", id = "x" }) ~= nil).toBe(true)
			expect(LedgerEvents.validate({ kind = "Teleported" }) ~= nil).toBe(true)
			expect(LedgerEvents.validate("GoldChanged") ~= nil).toBe(true)
		end)
	end)

	describe("Regression | receipt ledger", function()
		it("keys are bounded and well formed", function()
			expect(ReceiptLedger.validKey("quest:MayorsLedger:inst-7")).toBe(true)
			expect(ReceiptLedger.validKey("")).toBe(false)
			expect(ReceiptLedger.validKey("has space")).toBe(false)
			expect(ReceiptLedger.validKey(string.rep("a", 121))).toBe(false)
			expect(ReceiptLedger.validKey(7)).toBe(false)
		end)
		it("recording a key twice is an error", function()
			local receipts = {}
			ReceiptLedger.record(receipts, "k1", "Quest", 100)
			expect((pcall(ReceiptLedger.record, receipts, "k1", "Quest", 101))).toBe(false)
		end)
		it("pruning only drops old receipts, oldest first, and only above the soft cap", function()
			local receipts = {}
			local now = 1_800_000_000
			local old = now - ReceiptLedger.RetentionSeconds - 10
			for i = 1, ReceiptLedger.SoftCap do
				receipts[`recent{i}`] = { Kind = "X", At = now - i }
			end
			receipts.oldest = { Kind = "X", At = old - 5 }
			receipts.old = { Kind = "X", At = old }
			expect(ReceiptLedger.prune(receipts, now)).toBe(2)
			expect(receipts.oldest).toBeNil()
			-- only recent ones left: over the cap is allowed, never dropped
			receipts.extra = { Kind = "X", At = now }
			expect(ReceiptLedger.prune(receipts, now)).toBe(0)
			expect(receipts.recent1 ~= nil).toBe(true)
		end)
	end)

	describe("Regression | ReceiptService grants exactly once, all or nothing", function()
		local function setup(data: any?)
			local env = Services.engine(Runtime)
			local player = { Name = "p1", UserId = 1 }
			local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			service:Init({
				DataService = {
					GetData = function(_, p)
						return if p == player then data else nil
					end,
				},
			})
			return service, player
		end
		it("committed once; a retry is a duplicate and doesn't apply again", function()
			local data = Saves.ByVersion[9]()
			local service, player = setup(data)
			local gold = data.Gold
			local apply = function(d)
				d.Gold += 50
			end
			expect((service:Claim(player, "boss:HollowKing:enc-1", "Boss", apply))).toBe("committed")
			expect((service:Claim(player, "boss:HollowKing:enc-1", "Boss", apply))).toBe("duplicate")
			expect(data.Gold).toBe(gold + 50)
			expect(service:Has(player, "boss:HollowKing:enc-1")).toBe(true)
		end)
		it("an error after changing data restores the whole save and records nothing", function()
			local data = Saves.ByVersion[9]()
			local before = deepCopy(data)
			local service, player = setup(data)
			local outcome = service:Claim(player, "event:Starfall:inst-3", "Event", function(d)
				d.Gold += 999
				table.insert(d.Stash, { uid = "dup", id = "Val_HexBag", tier = 1 })
				error("injected failure after mutation")
			end)
			expect(outcome).toBe("rejected")
			expect(same(before, data)).toBe(true)
		end)
		it("a yielding apply is rejected and rolled back", function()
			local data = Saves.ByVersion[9]()
			local before = deepCopy(data)
			local service, player = setup(data)
			local outcome = service:Claim(player, "quest:X:1", "Quest", function(d)
				d.Gold += 1
				coroutine.yield()
			end)
			expect(outcome).toBe("rejected")
			expect(same(before, data)).toBe(true)
		end)
		it("not loaded or a bad key is rejected without running apply", function()
			local ran = false
			local service, player = setup(nil)
			expect((service:Claim(player, "k", "Quest", function()
				ran = true
			end))).toBe("rejected")
			local service2, player2 = setup(Saves.ByVersion[9]())
			expect((service2:Claim(player2, "bad key!", "Quest", function()
				ran = true
			end))).toBe("rejected")
			expect(ran).toBe(false)
		end)
	end)

	describe("Regression | save v9: receipts, unknown data preserved, newer refused", function()
		it("v8 migrates to v9 with an empty receipt ledger and nothing else changed", function()
			local save = Saves.ByVersion[8]()
			local before = deepCopy(save)
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			expect(type(save.Receipts)).toBe("table")
			-- later versions' additions (v10 Identity, v11 Expedition/Sigils/vault) aren't this test's subject
			save.DataVersion, save.Receipts, save.Identity = before.DataVersion, nil, nil
			save.Expedition, save.Sigils, save.StashSlots = nil, nil, before.StashSlots
			save.Contracts, save.Ascension, save.Onboarding, save.Entitlements, save.Storage = nil, nil, nil, nil, nil
			save.Progress, save.Trades, save.Extras, save.Property = nil, nil, nil, nil
			save.SettledRuns, save.Law, save.Spellbook, save.Conduct = nil, nil, nil, nil
			-- v26 adds house themes / decor / research queue, migrates the Alchemy Lab (FB.25)
			save.Crafting, save.Businesses, save.Estate = nil, nil, nil
			save.House, save.Research = before.House, before.Research
			-- v25 adds achievement counters inside Stats (Progression046 checks them)
			save.Stats = before.Stats
			-- v24 only adds inside tables cleared here (Sigils, Trades, Social)
			save.Settings, save.Recovery, save.Social = nil, nil, nil
			-- v27 adds four cosmetic slots inside Cosmetics (M12.9)
			save.Cosmetics = before.Cosmetics
			-- v28 adds the public study record (0.47A schools)
			save.Study = nil
			-- v30 adds the profession record (0.47 F professions)
			save.Professions = nil
			-- v34 adds the player-experience block (0.48 WP00)
			save.Experience = nil
			expect(same(before, save)).toBe(true)
		end)
		it("unknown fields and unknown item ids survive validation and migration", function()
			local save = Saves.ByVersion[8]()
			save.FutureThing = { keep = true }
			table.insert(save.Stash, { uid = "uid-x", id = "Val_FromTheFuture", tier = 1 })
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			SaveMigrations.run(save)
			expect(save.FutureThing.keep).toBe(true)
			expect(save.Stash[#save.Stash].id).toBe("Val_FromTheFuture")
		end)
		it("a save newer than this server is refused unchanged (no blind downgrade)", function()
			local save = Saves.ByVersion[9]()
			save.DataVersion = Data.Template.DataVersion + 1
			local before = deepCopy(save)
			expect(SaveGuard.check(save, Data.Template)).toBe("future")
			expect(same(before, save)).toBe(true)
		end)
		it("a v9 save missing Receipts is malformed", function()
			local save = Saves.ByVersion[9]()
			save.Receipts = nil
			expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
		end)
	end)
end
