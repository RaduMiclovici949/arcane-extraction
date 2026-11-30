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
end
