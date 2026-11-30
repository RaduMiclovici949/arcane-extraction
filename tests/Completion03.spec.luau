--!strict
-- 0.3 completion phase: arrest outcome (real RaidService), and the further
-- completion systems added to this file as they land.
-- "Regression | ..." = intended 0.3 behavior.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect

	-- A real RaidService with a fake inventory that keeps items in `data`.
	local function raidWorld(data: any)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(31, fakes.Players)
		table.insert(fakes.Players.list, player)
		local ended = {}
		local inventory = {
			MovePackedIntoBag = function()
				for _, item in data.Packed do
					table.insert(data.Run.Carried, item)
				end
				data.Packed = {}
			end,
			ConfiscateRunItems = function(_, _, keep)
				local taken = {}
				for i = #data.Run.Carried, 1, -1 do
					if not keep[data.Run.Carried[i].uid] then
						table.insert(taken, table.remove(data.Run.Carried, i))
					end
				end
				return taken
			end,
			MoveBagToStash = function()
				local moved = data.Run.Carried
				data.Run.Carried = {}
				for _, item in moved do
					table.insert(data.Stash, item)
				end
				return moved
			end,
			LoseRunItems = function()
				local lost = data.Run.Carried
				data.Run.Carried = {}
				return lost
			end,
			Refresh = function() end,
			OnInventoryLoaded = function() end,
		}
		local raid = Services.load(Runtime, "ServerScriptService/Server/Services/Common/RaidService", env, {
			Net = Services.net(),
		})
		raid:Init({
			DataService = {
				GetData = function(_, p)
					return if p == player then data else nil
				end,
				AddGold = function(_, _, amount)
					data.Gold += amount
					return true, amount
				end,
				OnLoaded = function() end,
				OnReleasing = function() end,
				SaveNow = function() end,
			},
			InventoryService = inventory,
			TravelService = {},
		})
		raid:OnRunEnded(function(_, summary)
			table.insert(ended, summary)
		end)
		return raid, player, ended
	end

	describe("Regression | arrest outcome (no prison)", function()
		it("brought items are kept, loot and coins are confiscated, the run ends once", function()
			local data = Saves.ByVersion[14]()
			data.Run = nil
			data.Stash = {}
			data.Gold = 0
			data.Packed = { { uid = "brought-1", id = "Val_HexBag", tier = 1, c = "F" } }
			local raid, player = raidWorld(data)
			expect(raid:StartRun(player, "Map1")).toBe(true)
			expect(data.Run.Brought[1]).toBe("brought-1")
			table.insert(data.Run.Carried, { uid = "loot-1", id = "Val_SilverChalice", tier = 1, c = "F" })
			raid:MarkRed(player)
			raid:AddCarriedGold(player, 120)
			local summary = raid:Arrest(player, "arrested by an officer")
			expect(summary.outcome).toBe("Arrested")
			expect(#data.Stash).toBe(1)
			expect(data.Stash[1].uid).toBe("brought-1")
			expect(#summary.items).toBe(1)
			expect(summary.items[1].uid).toBe("loot-1")
			expect(data.Gold).toBe(0) -- carried coins confiscated
			expect(data.Run).toBeNil()
			expect(raid:Arrest(player, "again")).toBeNil() -- one terminal outcome
			expect(raid:Die(player, "again")).toBeNil()
		end)
		it("only Red runs can be arrested", function()
			local data = Saves.ByVersion[14]()
			data.Run = nil
			data.Packed = {}
			local raid, player = raidWorld(data)
			raid:StartRun(player, "Map1")
			expect(raid:Arrest(player, "ghost")).toBeNil()
			expect(data.Run ~= nil).toBe(true)
		end)
	end)

	describe("Regression | Soulbound Pouch, Eternal Vault, presets (StorageRules)", function()
		local StorageRules = Runtime.require("ServerScriptService/Server/Util/StorageRules")
		local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
		it("the pouch takes small valuables and scrolls, never gear; 1 free slot, max 4", function()
			expect((StorageRules.canPouch({ uid = "a", id = "Val_HexBag" }))).toBe(true)
			expect((StorageRules.canPouch({ uid = "b", id = "Scroll_MinorHeal" }))).toBe(true)
			expect((StorageRules.canPouch({ uid = "c", id = "Armor_ApprenticeRobe" }))).toBe(false)
			expect(StorageRules.pouchCapacity(0)).toBe(1)
			expect(StorageRules.pouchCapacity(9)).toBe(4)
		end)
		it("the Eternal Vault refuses free-kit (bound) items", function()
			expect((StorageRules.canEternal({ uid = "a", id = "Armor_ApprenticeRobe" }))).toBe(true)
			expect((StorageRules.canEternal({ uid = "b", id = "Armor_ApprenticeRobe", bound = true }))).toBe(false)
			expect((StorageRules.canEternal({ uid = "c", id = "Scroll_MinorHeal" }))).toBe(false)
		end)
		it("arrest confiscates pouch items found during the run only", function()
			local pouch = { { uid = "old", id = "X" }, { uid = "brought", id = "X" }, { uid = "found", id = "X" } }
			local taken = StorageRules.pouchConfiscated(pouch, { brought = true }, { old = true })
			expect(table.concat(taken, ",")).toBe("found")
		end)
		it("a preset re-equips owned items once each and lists the missing ones", function()
			local stash = { { uid = "r1", id = "Armor_ApprenticeRobe" }, { uid = "t1", id = "Tome_FrostBolt" } }
			local plan, missing = StorageRules.planPreset(stash, {
				Spells = { "Tome_FrostBolt", "Tome_FrostBolt" },
				Armor = "Armor_ApprenticeRobe",
				Bag = "",
				Wand = "Wand_Nope",
				Trinket = "",
			})
			expect(#plan).toBe(2)
			expect(table.concat(missing, ",")).toBe("Wand_Nope,Tome_FrostBolt")
		end)
		it("slots already holding the wanted item aren't reported missing (found in Studio)", function()
			local plan, missing = StorageRules.planPreset({}, {
				Spells = { "Tome_FrostBolt" },
				Armor = "Armor_ApprenticeRobe",
				Bag = "",
				Wand = "",
				Trinket = "",
			}, {
				Spells = { { uid = "s", id = "Tome_FrostBolt" } },
				Armor = { uid = "r", id = "Armor_ApprenticeRobe" },
			})
			expect(#plan).toBe(0)
			expect(#missing).toBe(0)
		end)
		it("the ledger audit sees an item in both the stash and the Eternal Vault as a duplicate", function()
			local data = Saves.ByVersion[15]()
			table.insert(data.Stash, { uid = "dup", id = "Val_HexBag", tier = 1 })
			data.Storage.Eternal = { { uid = "dup", id = "Val_HexBag", tier = 1 } }
			local report = ItemLedger.audit(data)
			expect(report.ok).toBe(false)
			expect(report.duplicates[1].uid).toBe("dup")
		end)
	end)

	describe("Regression | boss encounters (F02)", function()
		local EncounterRules = Runtime.require("ServerScriptService/Server/Util/EncounterRules")
		local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")
		it("three beats by health", function()
			expect(EncounterRules.phase(1)).toBe(1)
			expect(EncounterRules.phase(0.6)).toBe(2)
			expect(EncounterRules.phase(0.2)).toBe(3)
			expect(EncounterRules.phase(0 / 0)).toBe(1)
		end)
		it("a wipe clears that attempt's credit but keeps the instance and its receipt key", function()
			local instance = EncounterRules.new("H.B1:job:1")
			local key = EncounterRules.receiptKey(instance)
			Contribution.record(instance.ledger, 1, 500) -- attempt 1: only player 1
			EncounterRules.wipe(instance)
			expect(instance.attempt).toBe(2)
			Contribution.record(instance.ledger, 2, 300) -- attempt 2: only player 2
			local eligible = EncounterRules.succeed(instance)
			expect(table.concat(eligible, ",")).toBe("2")
			expect(EncounterRules.receiptKey(instance)).toBe(key)
			expect(#EncounterRules.succeed(instance)).toBe(0) -- settles once
		end)
		it("idle presence never counts", function()
			local instance = EncounterRules.new("H.B1:job:2")
			expect(#EncounterRules.succeed(instance)).toBe(0)
		end)
	end)

	describe("Regression | scheduled NPC decisions", function()
		local NpcRoutine = Runtime.require("ServerScriptService/Server/Util/NpcRoutine")
		local rows = {
			{ at = "06:00", activity = "Sleep", anchor = "A.home" },
			{ at = "12:00", activity = "Trade", anchor = "A.route.work" },
		}
		local routes = { { id = "A.route.work", points = { "A.home", "A.road", "A.work" } } }
		it("walks to the current row's anchor; a route resolves to its last point", function()
			local d = NpcRoutine.decide(rows, "13:00", { ["A.work"] = true }, false, nil, routes)
			expect(d.anchor).toBe("A.work")
			expect(d.activity).toBe("Trade")
		end)
		it("an unbound anchor fails closed (stays put)", function()
			local d = NpcRoutine.decide(rows, "07:00", {}, false, nil, routes)
			expect(d.anchor).toBeNil()
		end)
		it("danger: shelter if bound, else cower in place", function()
			expect(NpcRoutine.decide(rows, "13:00", { shelter = true }, true, "shelter", routes).anchor).toBe("shelter")
			local d = NpcRoutine.decide(rows, "13:00", { ["A.work"] = true }, true, "shelter", routes)
			expect(d.anchor).toBeNil()
			expect(d.activity).toBe("cower")
		end)
	end)
end
