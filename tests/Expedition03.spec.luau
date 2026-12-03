--!strict
-- Update 0.3 WP3: admission, the expedition record (beginner protection,
-- reentry cooldown), Restoration Sigils, 8 s extraction, vault 50, save v11.
-- "Regression | ..." = intended 0.3 behavior.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Admission = Runtime.require("ServerScriptService/Server/Util/Admission")
	local SigilRules = Runtime.require("ServerScriptService/Server/Util/SigilRules")
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local Expedition = Runtime.require("ReplicatedStorage/Shared/Config/Expedition")
	local Maps = Runtime.require("ReplicatedStorage/Shared/Config/Maps")
	local Regions = Runtime.require("ReplicatedStorage/Shared/Config/Regions")
	local Data = Runtime.require("ReplicatedStorage/Shared/Config/Data")

	local hollowmere = Regions.ById.H
	local function member(overrides: { [string]: any }?): any
		local m: any = { name = "Ada", level = 1, equippedTiers = { 1, 1 }, power = 2 }
		for k, v in overrides or {} do
			m[k] = v
		end
		return m
	end
	local function target(overrides: { [string]: any }?): any
		local t: any = { mapId = "Map1", region = hollowmere, regionOpen = true, now = 10_000 }
		for k, v in overrides or {} do
			t[k] = v
		end
		return t
	end

	describe("Regression | admission (region, level, tier, reentry)", function()
		it("a ready member is admitted", function()
			expect(Admission.check(member(), target())).toBeNil()
		end)
		it("closed or unbound regions refuse everyone", function()
			expect(Admission.check(member(), target({ regionOpen = false })) ~= nil).toBe(true)
			expect(Admission.check(member(), target({ region = false })) ~= nil).toBe(true)
		end)
		it("wizard level gate", function()
			local silverport = Regions.ById.S
			local reason = Admission.check(member({ level = 9 }), target({ region = silverport }))
			expect(reason ~= nil and string.find(reason, "level 10", 1, true) ~= nil).toBe(true)
			expect(Admission.check(member({ level = 10 }), target({ region = silverport }))).toBeNil()
		end)
		it("higher-tier gear may be owned but not deployed (A03)", function()
			local reason = Admission.check(member({ equippedTiers = { 1, 2 } }), target())
			expect(reason ~= nil and string.find(reason, "tier 2", 1, true) ~= nil).toBe(true)
		end)
		it("120 s same-map reentry cooldown after a settled run (A14)", function()
			local recent = member({ lastMapId = "Map1", lastSettledAt = 10_000 - 119 })
			expect(Admission.check(recent, target()) ~= nil).toBe(true)
			local ok = member({ lastMapId = "Map1", lastSettledAt = 10_000 - 120 })
			expect(Admission.check(ok, target())).toBeNil()
			local otherMap = member({ lastMapId = "Map2", lastSettledAt = 10_000 - 1 })
			expect(Admission.check(otherMap, target())).toBeNil()
		end)
		it("a squad is matched by its strongest member", function()
			expect(Admission.squadPower({ member({ power = 2 }), member({ power = 7 }), member({ power = 4 }) })).toBe(
				7
			)
		end)
		it("beginner protection: the first five meaningful runs; instant empty returns don't count (A13)", function()
			expect(Admission.isBeginner(4)).toBe(true)
			expect(Admission.isBeginner(5)).toBe(false)
			expect(Admission.isMeaningful("Returned", 5, 0)).toBe(false)
			expect(Admission.isMeaningful("Extracted", 5, 0)).toBe(false)
			expect(Admission.isMeaningful("Extracted", 5, 1)).toBe(true)
			expect(Admission.isMeaningful("Died", 5, 0)).toBe(true)
			expect(Admission.isMeaningful("Returned", 60, 0)).toBe(true)
		end)
	end)

	describe("Regression | expedition rules from the founder decisions", function()
		it("extraction takes 8 seconds (F07), 20 players with 4 police (A12)", function()
			expect(Maps.ChannelSeconds).toBe(8)
			expect(Expedition.ExtractionSeconds).toBe(8)
			expect(Expedition.MaxPlayers).toBe(20)
			expect(Expedition.PoliceCap).toBe(4)
		end)
		it("Personal Vault is 50 slots; the v11 migration raises smaller stashes, never shrinks", function()
			expect(Data.Template.StashSlots).toBe(50)
			local small = Saves.ByVersion[10]()
			small.StashSlots = 30
			SaveMigrations.run(small)
			expect(small.StashSlots).toBe(50)
			local big = Saves.ByVersion[10]()
			big.StashSlots = 80
			SaveMigrations.run(big)
			expect(big.StashSlots).toBe(80)
			expect(big.Expedition.Completed).toBe(0)
			expect(big.Sigils.Credits).toBe(0)
		end)
	end)

	describe("Regression | Restoration Sigil rules (A11)", function()
		local function value(item: any): number
			return ({ a = 500, b = 400, c = 300, d = 900, k = 50 } :: any)[item.uid] or 0
		end
		local snapshot = {
			{ uid = "a", id = "X" },
			{ uid = "b", id = "X" },
			{ uid = "c", id = "X" },
			{ uid = "k", id = "Kit", bound = true },
		}
		it("restores only brought items that were lost on death, never bound ones", function()
			local lost = { { uid = "a" }, { uid = "c" }, { uid = "k" }, { uid = "found-in-run" } }
			local result = SigilRules.restorable(snapshot, lost, 10_000, value)
			local uids = {}
			for _, item in result do
				table.insert(uids, item.uid)
			end
			expect(table.concat(uids, ",")).toBe("a,c")
		end)
		it("an item dropped or traded before death (not in the lost list) is not restored", function()
			local result = SigilRules.restorable(snapshot, { { uid = "a" } }, 10_000, value)
			expect(#result).toBe(1)
			expect(result[1].uid).toBe("a")
		end)
		it("coverage is value-based, most valuable first, deterministic", function()
			local lost = { { uid = "a" }, { uid = "b" }, { uid = "c" } }
			local result = SigilRules.restorable(snapshot, lost, 750, value)
			-- a (500) fits; b (400) doesn't; c (300) doesn't (250 left)
			expect(#result).toBe(1)
			expect(result[1].uid).toBe("a")
			local wider = SigilRules.restorable(snapshot, lost, 800, value)
			expect(#wider).toBe(2) -- a 500 + c 300
		end)
	end)

	describe("Regression | SigilService: one credit per covered run, restore on death only", function()
		local function world(data: any)
			local env = Services.engine(Runtime)
			local stashAdds = {}
			local service = Services.load(Runtime, "ServerScriptService/Server/Services/Common/SigilService", env, {
				Net = {
					get = function()
						return { FireClient = function() end, OnServerEvent = Services.signal() }
					end,
				},
			})
			local player = Services.player(3, nil)
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
				RaidService = {},
				InventoryService = {
					Deliver = function(_, _, item, source)
						expect(source).toBe("Restoration Sigil") -- restored items always land (FB.14)
						table.insert(data.Stash, item)
						table.insert(stashAdds, item.uid)
						return "Stash"
					end,
				},
			})
			return service, player, stashAdds
		end
		local function covered(): any
			local data = Saves.ByVersion[11]()
			data.Stash = {}
			data.Sigils = {
				Credits = 2,
				Armed = true,
				RunId = "run-9",
				Items = {
					{ uid = "w1", id = "Wand_Oak", tier = 1 },
					{ uid = "v1", id = "Val_HexBag", tier = 1, c = "F" },
				},
			}
			return data
		end
		it("death: consumes one credit and restores the lost brought items with their uids", function()
			local data = covered()
			local service, player, adds = world(data)
			service:Settle(
				player,
				data,
				{ runId = "run-9", outcome = "Died", items = { { uid = "w1" }, { uid = "v1" } } }
			)
			expect(data.Sigils.Credits).toBe(1)
			expect(data.Sigils.Armed).toBe(false)
			expect(data.Sigils.RunId).toBe("")
			table.sort(adds)
			expect(table.concat(adds, ",")).toBe("v1,w1")
		end)
		it("extraction: the credit is still consumed, nothing is restored", function()
			local data = covered()
			local service, player, adds = world(data)
			service:Settle(player, data, { runId = "run-9", outcome = "Extracted", items = {} })
			expect(data.Sigils.Credits).toBe(1)
			expect(#adds).toBe(0)
		end)
		it("a second settlement of the same run (retry) restores nothing more", function()
			local data = covered()
			local service, player, adds = world(data)
			local summary = { runId = "run-9", outcome = "Died", items = { { uid = "w1" } } }
			service:Settle(player, data, summary)
			service:Settle(player, data, summary)
			expect(data.Sigils.Credits).toBe(1)
			expect(#adds).toBe(1)
		end)
		it("an uncovered run is untouched; an item already owned again isn't duplicated", function()
			local data = covered()
			local service, player, adds = world(data)
			service:Settle(player, data, { runId = "other", outcome = "Died", items = { { uid = "w1" } } })
			expect(data.Sigils.Credits).toBe(2)
			table.insert(data.Stash, { uid = "w1", id = "Wand_Oak", tier = 1 })
			service:Settle(player, data, { runId = "run-9", outcome = "Died", items = { { uid = "w1" } } })
			expect(#adds).toBe(0)
		end)
	end)

	describe("Regression | expedition record (settlement step)", function()
		local function world(data: any)
			local env = Services.engine(Runtime)
			local step: any
			local service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ExpeditionService", env, {})
			local player = Services.player(4, nil)
			service:Init({
				DataService = {
					GetData = function()
						return data
					end,
					OnLoaded = function() end,
				},
				RaidService = {
					OnSettle = function(_, _, fn)
						step = fn
					end,
				},
				InventoryService = {
					GetGearScore = function()
						return 3
					end,
				},
			})
			service:Start()
			return service, player, step
		end
		it("meaningful runs count toward beginner protection and stamp the reentry cooldown", function()
			local data = Saves.ByVersion[11]()
			data.Expedition = { Completed = 4, LastMapId = "", LastSettledAt = 0 }
			local service, player, step = world(data)
			expect(service:IsBeginner(player)).toBe(true)
			step(player, data, { outcome = "Died", mapId = "Map1", items = {}, startedAt = os.time() - 10 })
			expect(data.Expedition.Completed).toBe(5)
			expect(data.Expedition.LastMapId).toBe("Map1")
			expect(data.Expedition.LastSettledAt > 0).toBe(true)
			expect(service:IsBeginner(player)).toBe(false)
			local facts = service:AdmissionMember(player)
			expect(facts.lastMapId).toBe("Map1")
			expect(facts.power).toBe(3)
		end)
		it("an instant empty return or a police run doesn't count", function()
			local data = Saves.ByVersion[11]()
			data.Expedition = { Completed = 0, LastMapId = "", LastSettledAt = 0 }
			local _, player, step = world(data)
			step(player, data, { outcome = "Returned", mapId = "Map1", items = {}, startedAt = os.time() })
			expect(data.Expedition.Completed).toBe(0)
			step(player, data, { outcome = "Died", mapId = "Map1", items = {}, role = "Police" })
			expect(data.Expedition.Completed).toBe(0)
		end)
	end)
end
