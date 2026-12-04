--!strict
-- 0.47 G-dual: the dual-identity secondary lineage is live (founder A2 + A3 +
-- D04; OB-G-64 / 65 / 66). Pins invariants:
--   * save v32 Identity.Secondary: v31 -> v32 keeps everything, SaveGuard
--     refuses a malformed value and a future save;
--   * RequestSetSecondary through the real IdentityService: every refusal path
--     (types, range, flag, hub / run / travel lock, unowned, pending, same
--     family, active lineage, rank IV) and the mock early access at rank IV;
--   * primary at 100 %, secondary x0.5 once, within the caps (GearService);
--   * every secondary raises EffectivePower by a bounded amount, snapshots
--     without one are exactly the v1 proxy; the admission power reads it;
--   * a secondary that stops being valid after a primary change is cleared
--     with a notice, never replaced;
--   * the early access is a MOCK entitlement only (no real product path).

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

local function deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = deepCopy(child)
	end
	return copy
end

local function always(): () -> boolean
	return function()
		return true
	end
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local ServerUtil = "ServerScriptService/Server/Util/"
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Paths = Runtime.require(Shared .. "Config/Paths")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local Products = Runtime.require(Shared .. "Config/Products")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Identity047 = Runtime.require(Shared .. "Config/Identity047")
	local Data = Runtime.require(Shared .. "Config/Data")
	local Modifiers = Runtime.require(Shared .. "Util/Modifiers")
	local IdentityStats = Runtime.require(Shared .. "Util/IdentityStats")
	local EffectivePower = Runtime.require(Shared .. "Util/EffectivePower")
	local DualLineage = Runtime.require(Shared .. "Util/DualLineage")
	local SaveMigrations = Runtime.require(ServerUtil .. "SaveMigrations")
	local SaveGuard = Runtime.require(ServerUtil .. "SaveGuard")
	local IdentityRules = Runtime.require(ServerUtil .. "IdentityRules")

	---------------------------------------------------------------------------
	describe("0.47 G-dual | save v32 Identity.Secondary", function()
		it("v31 -> v32 keeps the identity and adds an empty secondary", function()
			local save = Saves.ByVersion[31]()
			local before = deepCopy(save.Identity)
			SaveMigrations.run(save)
			expect(Data.Template.DataVersion).toBeAtLeast(32)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			expect(save.Identity.Secondary).toBe("")
			for key, value in before do
				expect(`{key} {deepCopy(save.Identity[key]) ~= nil}`).toBe(`{key} true`)
				if type(value) ~= "table" then
					expect(save.Identity[key]).toBe(value)
				end
			end
			expect(save.Extras.MasteryChoice.Fireball).toBe("GDE.Mastery.Fireball.B")
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			-- write-if-absent: a chosen secondary survives a re-run
			local chosen = Saves.ByVersion[32]()
			SaveMigrations.run(chosen)
			expect(chosen.Identity.Secondary).toBe("Northerner")
			expect(SaveGuard.check(chosen, Data.Template)).toBe("ok")
		end)
		it("SaveGuard refuses a malformed secondary and a future save", function()
			local bad = Saves.ByVersion[32]()
			bad.Identity.Secondary = 7
			expect(SaveGuard.check(bad, Data.Template)).toBe("malformed")
			local tableValue = Saves.ByVersion[32]()
			tableValue.Identity.Secondary = { "Northerner" }
			expect(SaveGuard.check(tableValue, Data.Template)).toBe("malformed")
			local future = Saves.ByVersion[32]()
			future.DataVersion = Data.Template.DataVersion + 1
			expect(SaveGuard.check(future, Data.Template)).toBe("future")
			-- an unknown id is a string: accepted by the guard, never applied, and
			-- cleared with a notice on load (IdentityService test below)
			local unknown = Saves.ByVersion[32]()
			unknown.Identity.Secondary = "NotALineage"
			expect(SaveGuard.check(unknown, Data.Template)).toBe("ok")
			expect(DualLineage.active(unknown.Identity, 10, true)).toBeNil()
		end)
	end)

	---------------------------------------------------------------------------
	-- The real IdentityService (+ real ReceiptService, PurchaseService, GearService)
	---------------------------------------------------------------------------
	local ON = { Identities = true, Identity047 = true, DualLineage047 = true }

	local function world(opts: { flags: { [string]: boolean }?, rank: number?, archive: { any }? }?)
		local o = opts or {}
		local flags = table.clone(o.flags or ON)
		local data = deepCopy(Data.Template)
		data.Identity.Lineage = "Ashborn" -- Fire
		data.Identity.Path = "Pyromancer"
		data.Identity.PathChosen = true
		data.Identity.Archive = deepCopy(o.archive or { { Lineage = "Northerner" }, { Lineage = "Emberkin" } })
		data.Ascension.Rank = o.rank or 5
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(31, fakes.Players)
		table.insert(fakes.Players.list, player)
		local net = Services.net()
		local state = { inRun = false, travelling = false, place = "Tavern" }
		local flagModule = {
			isEnabled = function(name: string)
				return flags[name] == true
			end,
		}
		local loaded: { (Player, any) -> () } = {}
		local DataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			SaveAndWait = function(_, _, _, accept)
				return accept(data)
			end,
			OnLoaded = function(_, callback)
				table.insert(loaded, callback)
			end,
		}
		local Receipts = Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
		Receipts:Init({ DataService = DataService })
		local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/IdentityService", env, {
			Net = net,
			FeatureFlags = flagModule,
			RateLimit = { new = always },
			PlaceInfo = {
				kind = function()
					return state.place
				end,
			},
			-- 0.47 H (OB-G-63): the player stands at the Tavern School Archive
			StationReach = {
				nearest = function(_player, stationType: string)
					return if stationType == "SchoolArchive" then { Position = 0 } else nil
				end,
			},
		})
		local registry: any = {
			DataService = DataService,
			ReceiptService = Receipts,
			RaidService = {
				OnSettle = function() end,
				OnRunEnded = function() end,
				IsInRun = function()
					return state.inRun
				end,
				IsPolice = function()
					return false
				end,
			},
			TravelService = {
				IsTraveling = function()
					return state.travelling
				end,
			},
			UnlockService = {
				Grant = function()
					return true
				end,
			},
		}
		service:Init(registry)
		registry.IdentityService = service
		service:Start()
		for _, callback in loaded do
			callback(player, data)
		end
		local function set(index: any)
			net.get("RequestSetSecondary").OnServerEvent:Fire(player, index)
		end
		local function notices(): { string }
			local list = {}
			for _, sent in net.sent do
				if sent.remote == "Notify" then
					table.insert(list, sent.args[1])
				end
			end
			return list
		end
		local function lastNotice(): string?
			local list = notices()
			return list[#list]
		end
		return {
			service = service,
			data = data,
			player = player,
			net = net,
			state = state,
			flags = flags,
			set = set,
			notices = notices,
			lastNotice = lastNotice,
			registry = registry,
			env = env,
			Receipts = Receipts,
		}
	end

	local function has(text: string?, fragment: string): boolean
		return text ~= nil and string.find(text, fragment, 1, true) ~= nil
	end

	describe("0.47 G-dual | RequestSetSecondary (types -> range -> rate -> state -> rules)", function()
		it("rank V sets a saved archive entry of another family; nil and 0 clear it", function()
			local w = world()
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			expect(has(w.lastNotice(), "Northerner is now your secondary lineage (50%")).toBe(true)
			local snap = w.net.sent[#w.net.sent]
			expect(snap.remote).toBe("IdentitySnapshot")
			expect(snap.args[1].dual.secondary).toBe("Northerner")
			expect(#snap.args[1].dual.preview).toBeAtLeast(2)
			expect(snap.args[1].dual.powerFactor > 1).toBe(true)
			w.set(nil)
			expect(w.data.Identity.Secondary).toBe("")
			w.set(1)
			w.set(0)
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "no longer your secondary")).toBe(true)
		end)
		it("malformed or out-of-range arguments change nothing", function()
			local w = world()
			for _, bad in { "1", 1.5, 0 / 0, math.huge, -1, 65, true, { 1 } } do
				w.set(bad)
				expect(w.data.Identity.Secondary).toBe("")
			end
		end)
		it("flag off: no handler, nothing applied, a saved choice is kept", function()
			local w = world({ flags = { Identities = true, Identity047 = true } })
			w.data.Identity.Secondary = "Northerner"
			w.set(1)
			w.set(0)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			for _, modifier in w.service:GetModifiers(w.player) do
				expect(string.sub(modifier.source, 1, 6) ~= "race2:").toBe(true)
			end
			expect(w.service:GetPowerIdentity(w.player).secondary).toBeNil()
		end)
		it("refused during a run, while travelling and outside the hub", function()
			local w = world()
			w.state.inRun = true
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "not during a run")).toBe(true)
			w.state.inRun = false
			w.state.travelling = true
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("")
			w.state.travelling = false
			w.state.place = "Map"
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("")
			-- clearing is locked the same way
			w.state.place = "Neighborhood"
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			w.state.inRun = true
			w.set(0)
			expect(w.data.Identity.Secondary).toBe("Northerner")
		end)
		it("a non-owned slot, a pending claim and the same family are refused", function()
			local w = world({
				archive = {
					{ Lineage = "Northerner" },
					{ Lineage = "Emberkin" },
					{ Lineage = "Hillfolk", Pending = true },
				},
			})
			w.set(4) -- no such slot
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "saved lineage of your Essence Archive")).toBe(true)
			w.set(3) -- pending
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "pending archive claim")).toBe(true)
			w.set(2) -- Emberkin = Fire, like Ashborn
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "shares your active lineage's family")).toBe(true)
			-- the rules agree: the active lineage itself is never a secondary
			expect(DualLineage.problem(w.data.Identity, "Ashborn", 5, false)).toBe("same")
			expect(DualLineage.problem(w.data.Identity, "Hillfolk", 5, false)).toBe("unowned")
		end)
		it("rank IV is refused without the entitlement and accepted with the mock early access", function()
			local w = world({ rank = 4 })
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "needs Ascension rank 5")).toBe(true)
			w.data.Entitlements.Owned[Identity047.Dual.EarlyAccessEntitlement] = 1
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
		end)
	end)

	describe("0.47 G-dual | 100 % / 50 % applied once, within the caps", function()
		it("GetModifiers: the primary exactly as single, the secondary x0.5 once", function()
			local w = world()
			local single = w.service:GetModifiers(w.player)
			w.set(1)
			local dual = w.service:GetModifiers(w.player)
			expect(#dual).toBe(#single + #IdentityStats.modifiers("Northerner", nil, nil))
			for i, modifier in single do
				expect(dual[i].source).toBe(modifier.source)
				expect(dual[i].stat).toBe(modifier.stat)
				expect(dual[i].value).toBe(modifier.value) -- 100 %
			end
			local seen: { [string]: number } = {}
			for _, modifier in dual do
				if modifier.source == "race2:Northerner" then
					seen[modifier.stat] = (seen[modifier.stat] or 0) + 1
				end
			end
			for _, base in IdentityStats.modifiers("Northerner", nil, nil) do
				expect(seen[base.stat]).toBe(1)
			end
			local _, problems = Modifiers.combine(dual, GearStats.Rules, StatCaps.Caps)
			expect(#problems).toBe(0)
		end)
		it("GearService (real) applies it through the shared caps", function()
			local w = world({ archive = { { Lineage = "Worldroot" } } }) -- Earth Divine: +10 % max health at x0.5
			w.data.Entitlements.Owned.MaxHealth5 = 2 -- +10 % paid, +2 % rank V: the cap must hold
			local Gear = Services.load(Runtime, "ServerScriptService/Server/Services/Common/GearService", w.env, {
				Net = w.net,
				FeatureFlags = {
					isEnabled = function()
						return false
					end,
				},
			})
			Gear:Init({
				InventoryService = {
					GetEquipped = function()
						return w.data.Equipped
					end,
				},
				RaidService = {
					IsPolice = function()
						return false
					end,
				},
				IdentityService = w.service,
				DataService = w.registry.DataService,
			})
			local equipped = { Spells = {}, Armor = false, Bag = false, Wand = false, Trinket = false }
			local before = Gear:PreviewWith(w.player, equipped).stats
			w.set(1)
			local after = Gear:PreviewWith(w.player, equipped).stats
			expect(after.earthDamage).toBeNear(0.09, 1e-9) -- 0.18 x 0.5
			expect(after.maxHealthPct).toBeAtMost(StatCaps.Caps.maxHealthPct.max)
			expect(after.maxHealthPct).toBeAtLeast(before.maxHealthPct)
			expect(after.fireDamage).toBe(before.fireDamage) -- the primary is unchanged
		end)
		it("for all 2058 pairs: primary 100 %, secondary x0.5 once, every capped stat inside its cap", function()
			for _, pair in DualLineage.pairs() do
				local list = DualLineage.modifiers(pair[1], pair[2], "Battlemage", 50)
				local primary = IdentityStats.modifiers(pair[1], "Battlemage", 50)
				for i, modifier in primary do
					expect(list[i].value).toBe(modifier.value)
				end
				local combined, problems = Modifiers.combine(list, GearStats.Rules, StatCaps.Caps)
				expect(#problems).toBe(0)
				for stat, cap in StatCaps.Caps do
					if cap.max and combined[stat] then
						expect(combined[stat]).toBeAtMost(cap.max)
					end
				end
			end
			-- D04: a binary (Flag) effect is disabled on a secondary, never halved
			expect(DualLineage.mode("ignoreShield")).toBe("disabled")
		end)
	end)

	describe("0.47 G-dual | EffectivePower counts both lineages (OB-G-65)", function()
		-- the v1 proxy exactly as before 0.47 G-dual (no secondary)
		local function proxy(lineage: string?, path: string?, level: number?): number
			local totals: { [string]: number } = {}
			for _, modifier in IdentityStats.modifiers(lineage, path, level) do
				totals[modifier.stat] = (totals[modifier.stat] or 0) + modifier.value
			end
			local best = 0
			for _, stat in StatCaps.ElementStat do
				best = math.max(best, (totals[stat] or 0) + (totals.damageBonus or 0))
			end
			local offense = 1 + math.min(best, StatCaps.DamageAdditiveCap)
			local defense = 1 + math.min(totals.maxHealthPct or 0, StatCaps.Caps.maxHealthPct.max)
			return math.sqrt(offense * defense)
		end
		local equipped = {
			Armor = { uid = "a", id = "Armor_BattlemageCoat", tier = 2 },
			Bag = false,
			Wand = { uid = "w", id = "Wand_Frostbite", tier = 2 },
			Trinket = false,
			Spells = {},
		}

		it("without a secondary every snapshot is exactly the v1 proxy (bit for bit)", function()
			for _, lineage in Lineages.List do
				for _, path in Paths.List do
					for _, level in { 1, 25, 50 } do
						local identity = { lineage = lineage.id, path = path.id, pathLevel = level }
						local snap = EffectivePower.snapshot(equipped, identity)
						expect(snap.identity).toBe(proxy(lineage.id, path.id, level))
						expect(snap.dual).toBeNil()
						expect(string.find(snap.fingerprint, "+", 1, true)).toBeNil()
						expect(EffectivePower.power(snap.gearScore, identity)).toBe(snap.power)
					end
				end
			end
		end)
		it("every one of the 2058 secondaries raises identity and power by a bounded amount", function()
			local low, high = math.huge, 0
			for _, pair in DualLineage.pairs() do
				local single =
					EffectivePower.snapshot(equipped, { lineage = pair[1], path = "Pyromancer", pathLevel = 50 })
				local dual = EffectivePower.snapshot(
					equipped,
					{ lineage = pair[1], secondary = pair[2], path = "Pyromancer", pathLevel = 50 }
				)
				local factor = EffectivePower.dualFactor(pair[1], pair[2])
				expect(`{pair[1]}+{pair[2]} {dual.identity > single.identity}`).toBe(`{pair[1]}+{pair[2]} true`)
				expect(dual.power > single.power).toBe(true)
				expect(dual.dual).toBe(factor)
				expect(dual.identity).toBeNear(single.identity * factor, 1e-12)
				low = math.min(low, factor)
				high = math.max(high, factor)
			end
			-- documented calibration (Config/Identity047.Dual): +1.6 % .. +17 %, never above +25 %
			expect(low).toBeAtLeast(1.01)
			expect(high).toBeAtMost(1 + Identity047.Dual.ScoreWeight * Identity047.Dual.ScoreShareCap)
			-- an off-element utility secondary counts too (Shadow noise, Light healing)
			expect(EffectivePower.dualFactor("Ashborn", "Duskwalker") > 1).toBe(true)
			expect(EffectivePower.dualFactor("Ashborn", "Dawnfolk") > 1).toBe(true)
			-- an invalid pair adds nothing
			expect(EffectivePower.dualFactor("Ashborn", "Emberkin")).toBe(1)
			expect(EffectivePower.dualFactor("Ashborn", nil)).toBe(1)
		end)
		it("the admission power reads the new score (ExpeditionService)", function()
			local w = world()
			local Expedition =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ExpeditionService", w.env, {})
			Expedition:Init({
				DataService = w.registry.DataService,
				RaidService = { OnSettle = function() end },
				InventoryService = {
					GetGearScore = function()
						return 4
					end,
				},
				IdentityService = w.service,
			})
			local single = Expedition:AdmissionMember(w.player).power
			w.set(1)
			local dual = Expedition:AdmissionMember(w.player).power
			expect(single).toBe(EffectivePower.power(4, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 1 }))
			expect(dual > single).toBe(true)
			-- identities off: exactly the gear score, as before
			w.flags.Identities = false
			expect(Expedition:AdmissionMember(w.player).power).toBe(4)
		end)
	end)

	describe("0.47 G-dual | re-checked on every primary change, cleared with a notice", function()
		it("switching to the secondary or into its family clears it; nothing else is picked", function()
			local w = world({
				archive = { { Lineage = "Northerner" }, { Lineage = "Snowkin" }, { Lineage = "Hillfolk" } },
			})
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			-- the primary becomes Snowkin (Frost): same family as Northerner
			expect(w.service:Switch(w.player, { lineage = 2 })).toBe(true)
			expect(w.data.Identity.Lineage).toBe("Snowkin")
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "shares your active lineage's family")).toBe(true)
			-- set Hillfolk, then make it the primary: cleared, not replaced
			w.set(3)
			expect(w.data.Identity.Secondary).toBe("Hillfolk")
			expect(w.service:Switch(w.player, { lineage = 3 })).toBe(true)
			expect(w.data.Identity.Lineage).toBe("Hillfolk")
			expect(w.data.Identity.Secondary).toBe("")
			expect(has(w.lastNotice(), "it is now your active lineage")).toBe(true)
		end)
		it("an evolution re-checks it and keeps a valid secondary", function()
			local w = world({ archive = { { Lineage = "Northerner" } } })
			w.set(1)
			w.net.get("RequestLineageEvolve").OnServerEvent:Fire(w.player, "Emberkin")
			expect(w.data.Identity.Lineage).toBe("Emberkin")
			expect(w.data.Identity.Secondary).toBe("Northerner")
			expect(w.service:GetModifiers(w.player)[1].source).toBe("race:Emberkin")
		end)
		it("an archive resolve that replaces its slot clears it", function()
			local w = world({ archive = { { Lineage = "Northerner" }, { Lineage = "Hillfolk", Pending = true } } })
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			w.net.get("RequestArchiveResolve").OnServerEvent:Fire(w.player, 1) -- Hillfolk replaces Northerner
			expect(IdentityRules.ownsLineage(w.data.Identity, "Northerner")).toBe(false)
			expect(w.data.Identity.Secondary).toBe("")
			local cleared = false
			for _, text in w.notices() do
				cleared = cleared or has(text, "no longer a saved entry")
			end
			expect(cleared).toBe(true)
		end)
		it("on load an unknown or invalid saved secondary is cleared with a notice", function()
			for _, bad in { "NotALineage", "Emberkin" } do
				local w = world({ archive = { { Lineage = "Emberkin" } } })
				w.data.Identity.Secondary = bad
				-- reload through the real OnLoaded path
				local again =
					Services.load(Runtime, "ServerScriptService/Server/Services/Common/IdentityService", w.env, {
						Net = w.net,
						FeatureFlags = {
							isEnabled = function(name: string)
								return ON[name] == true
							end,
						},
						RateLimit = { new = always },
					})
				local onLoaded: any
				local registry = table.clone(w.registry)
				registry.DataService = table.clone(w.registry.DataService)
				registry.DataService.OnLoaded = function(_, callback)
					onLoaded = callback
				end
				again:Init(registry)
				again:Start()
				onLoaded(w.player, w.data)
				expect(w.data.Identity.Secondary).toBe("")
				expect(has(w.lastNotice(), "was cleared")).toBe(true)
			end
		end)
	end)

	describe("0.47 G-dual | premium early access is MOCK only (OB-G-66)", function()
		it("exactly one product mentions dual / secondary: a mock entitlement with no power", function()
			expect(Identity047.Dual.PaidEarlyAccess).toBe("mock")
			local found = {}
			for _, product in Products.List do
				local text = string.lower(`{product.sku} {product.grants}`)
				if string.find(text, "dual", 1, true) or string.find(text, "secondary", 1, true) then
					table.insert(found, product)
				end
			end
			expect(#found).toBe(1)
			local product = found[1]
			expect(product.sku).toBe("DualEarlyAccess")
			expect(product.grants).toBe(Identity047.Dual.EarlyAccessEntitlement)
			expect(product.kind).toBe("Entitlement")
			expect(product.cap).toBe(1)
			expect(product.power).toBeNil()
			expect((product :: any).productId).toBeNil() -- no Roblox product id: mock only
			expect(Features.Flags.Monetization.default).toBe(false)
			expect(Features.Flags.DualLineage047.default).toBe(false)
			expect(Features.Profiles.Gameplay.DualLineage047).toBe(true)
			expect(Features.Profiles.Gameplay.Monetization).toBe(false)
		end)
		it("the mock purchase removes only the rank gate (Monetization flag; refused at rank V)", function()
			local w = world({ rank = 4 })
			local Purchase =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/PurchaseService", w.env, {
					FeatureFlags = {
						isEnabled = function(name: string)
							return w.flags[name] == true
						end,
					},
					Net = w.net,
				})
			w.registry.IdentityService = w.service
			Purchase:Init(w.registry)
			-- Monetization off: rejected, nothing owned
			expect(Purchase:MockPurchase(w.player, "DualEarlyAccess", "mock-dual-0")).toBe("Rejected")
			expect(w.data.Entitlements.Owned.DualEarlyAccess).toBeNil()
			w.flags.Monetization = true
			local power = EffectivePower.power(4, w.service:GetPowerIdentity(w.player))
			expect(Purchase:MockPurchase(w.player, "DualEarlyAccess", "mock-dual-1")).toBe("Granted")
			expect(w.data.Entitlements.Owned.DualEarlyAccess).toBe(1)
			-- the entitlement alone adds no score and no stat
			expect(EffectivePower.power(4, w.service:GetPowerIdentity(w.player))).toBe(power)
			-- a replayed receipt or a second one never grants it again (the
			-- precheck refuses an owned entitlement before the receipt ledger)
			expect(Purchase:MockPurchase(w.player, "DualEarlyAccess", "mock-dual-1") ~= "Granted").toBe(true)
			expect(Purchase:MockPurchase(w.player, "DualEarlyAccess", "mock-dual-2")).toBe("Rejected")
			expect(w.data.Entitlements.Owned.DualEarlyAccess).toBe(1)
			w.set(1)
			expect(w.data.Identity.Secondary).toBe("Northerner")
			-- rank V already has it free: not sold
			local free = world({
				rank = 5,
				flags = { Identities = true, Identity047 = true, DualLineage047 = true, Monetization = true },
			})
			expect(free.service:CanBuyEarlyAccess(free.player) ~= nil).toBe(true)
		end)
	end)
end
