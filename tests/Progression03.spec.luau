--!strict
-- Update 0.3 WP7: contract board (F05), Ascension preview / dry run /
-- staging (A18), F01 post-Ascension extraction proof, ContractService
-- settlement + exactly-once payout, save v12.
-- "Regression | ..." = intended 0.3 behavior.

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Contracts = Runtime.require("ReplicatedStorage/Shared/Config/Contracts")
	local ContractBoard = Runtime.require("ServerScriptService/Server/Util/ContractBoard")
	local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	local DAY = 24 * 3600
	local now = 2_000_000_000

	describe("Regression | contract board (F05)", function()
		it("3 daily and 5 weekly offers, stable across reconnects, no duplicates", function()
			local state = ContractBoard.newState()
			local daily = ContractBoard.board(state, 42, "Daily", now)
			local weekly = ContractBoard.board(state, 42, "Weekly", now)
			expect(#daily.Offers).toBe(3)
			expect(#weekly.Offers).toBe(5)
			local seen = {}
			for _, id in weekly.Offers do
				expect(seen[id]).toBeNil()
				seen[id] = true
			end
			local fresh = ContractBoard.newState() -- e.g. another server, same day
			expect(table.concat(ContractBoard.board(fresh, 42, "Daily", now).Offers, ",")).toBe(
				table.concat(daily.Offers, ",")
			)
		end)
		it("one free reroll per category per cycle; later ones cost gold; only unaccepted offers change", function()
			local state = ContractBoard.newState()
			local board = ContractBoard.board(state, 7, "Daily", now)
			local accepted = board.Offers[1]
			local instance = ContractBoard.accept(state, 7, accepted, now)
			expect(instance ~= nil).toBe(true)
			local _, first = ContractBoard.reroll(state, 7, "Daily", now)
			local _, second = ContractBoard.reroll(state, 7, "Daily", now)
			expect(first).toBe(0)
			expect(second).toBe(Contracts.RerollGoldPerTier)
			expect(#state.Active).toBe(1) -- the accepted contract is untouched
			expect(state.Active[1].Template).toBe(accepted)
			-- next day: a new free reroll
			ContractBoard.board(state, 7, "Daily", now + DAY)
			local _, nextDay = ContractBoard.reroll(state, 7, "Daily", now + DAY)
			expect(nextDay).toBe(0)
		end)
		it("an accepted contract never comes back on a reroll in the same cycle (found in Studio)", function()
			local state = ContractBoard.newState()
			local board = ContractBoard.board(state, 5, "Daily", now)
			local accepted = board.Offers[1]
			ContractBoard.accept(state, 5, accepted, now)
			for _ = 1, 20 do
				ContractBoard.reroll(state, 5, "Daily", now)
				expect(table.find(state.Boards.Daily.Offers, accepted)).toBeNil()
				expect((ContractBoard.accept(state, 5, accepted, now))).toBeNil()
			end
			-- next cycle it can be offered again
			local nextBoard = ContractBoard.board(state, 5, "Daily", now + DAY)
			expect(nextBoard.Accepted).toBeNil()
		end)
		it("at most 5 active across categories; only offers on the board can be accepted", function()
			local state = ContractBoard.newState()
			expect((ContractBoard.accept(state, 1, "W.Kills.60X", now))).toBeNil()
			local count = 0
			for _, category in { "Daily", "Weekly" } do
				for _, id in table.clone(ContractBoard.board(state, 1, category, now).Offers) do
					if ContractBoard.accept(state, 1, id, now) then
						count += 1
					end
				end
			end
			expect(count).toBe(5)
			expect(#state.Active).toBe(5)
		end)
		it("progress completes once; expiry removes without penalty", function()
			local state = ContractBoard.newState()
			local board = ContractBoard.board(state, 3, "Daily", now)
			local instance = ContractBoard.accept(state, 3, board.Offers[1], now)
			local template = Contracts.ById[instance.Template]
			local facts = { [template.kind] = template.count }
			local done = ContractBoard.progress(state, facts, now)
			expect(#done).toBe(1)
			expect(#ContractBoard.progress(state, facts, now)).toBe(0) -- never completes twice
			expect(ContractBoard.receiptKey(instance)).toBe(`contract:{instance.Id}`)
			local other = ContractBoard.newState()
			local b = ContractBoard.board(other, 3, "Daily", now)
			ContractBoard.accept(other, 3, b.Offers[1], now)
			expect(ContractBoard.prune(other, now + 2 * DAY)).toBe(1)
		end)
	end)

	describe("Regression | ContractService pays a completed contract exactly once", function()
		it("settlement progress -> one receipt-guarded payout, retries pay nothing more", function()
			FeatureFlags._set("Contracts", true)
			local data = Saves.ByVersion[12]()
			data.Gold = 0
			data.Receipts = {}
			local env = Services.engine(Runtime)
			local player = Services.player(9, nil)
			local registry: any = {
				DataService = {
					GetData = function()
						return data
					end,
					AddGold = function(_, _, amount)
						data.Gold += amount
						return true, amount
					end,
				},
			}
			local receipts =
				Services.load(Runtime, "ServerScriptService/Server/Services/Common/ReceiptService", env, {})
			receipts:Init(registry)
			registry.ReceiptService = receipts
			local net = {
				get = function()
					return { FireClient = function() end, OnServerEvent = Services.signal() }
				end,
			}
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/ContractService",
				env,
				{ Net = net, FeatureFlags = FeatureFlags }
			)
			service:Init(registry)
			-- a known board for this cycle (deterministic test)
			local runsId = "D.ExtractRuns.1"
			data.Contracts.Boards.Daily =
				{ Cycle = ContractBoard.cycleOf("Daily", os.time()), Offers = { runsId }, Rerolls = 0 }
			expect(ContractBoard.accept(data.Contracts, 9, runsId, os.time()) ~= nil).toBe(true)
			local summary = { outcome = "Extracted", items = {} }
			service:Settle(player, data, summary)
			service:Settle(player, data, summary) -- a retry / second run: nothing more
			expect(data.Gold).toBe(Contracts.ById[runsId].reward.gold)
			expect(#data.Contracts.Active).toBe(0)
			FeatureFlags._set("Contracts", nil)
		end)
	end)

	describe("Regression | Ascension (preview, dry run, staging, F01)", function()
		local function ready(): any
			local data = Saves.ByVersion[12]()
			data.Level = 100
			data.Gold = 5000
			data.Settlements = {}
			data.Run = nil
			return data
		end
		it("bonuses per rank (A18): +1 pp HP/MP and +2% XP, capped at rank 10", function()
			local b = Ascension.bonuses(3)
			expect(b.maxHealthPct).toBeNear(0.03, 1e-9)
			expect(b.xpBonus).toBeNear(0.06, 1e-9)
			expect(Ascension.bonuses(99).xpBonus).toBeNear(0.20, 1e-9)
		end)
		it("blocked below level 100, in a run, with pending settlements or listings; only rank I is enabled", function()
			local data = ready()
			expect(Ascension.blocked(data, 0)).toBeNil()
			expect(Ascension.blocked(data, 1) ~= nil).toBe(true)
			data.Level = 99
			expect(Ascension.blocked(data, 0) ~= nil).toBe(true)
			data.Level = 100
			data.Run = { Id = "r" }
			expect(Ascension.blocked(data, 0) ~= nil).toBe(true)
			data.Run = nil
			data.Ascension.Rank = 10 -- 0.46 FD42.52.b: ranks I-X enabled
			expect(Ascension.blocked(data, 0)).toBe("no further rank is enabled yet")
		end)
		it("the preview is exact; the dry run resets only the reset groups", function()
			local data = ready()
			local preview = Ascension.preview(data)
			expect(preview.lose.Gold).toBe(5000)
			expect(preview.nextRank).toBe(1)
			local copy = table.clone(data)
			copy.Equipped = table.clone(data.Equipped)
			copy.Equipped.Spells = table.clone(data.Equipped.Spells)
			copy.House = table.clone(data.House)
			copy.Ascension = table.clone(data.Ascension)
			Ascension.apply(copy, now)
			expect(copy.Gold).toBe(0)
			expect(copy.Level).toBe(1)
			expect(#copy.Stash).toBe(0)
			expect(copy.Ascension.Rank).toBe(1)
			expect(copy.Ascension.Lineage).toBe(1)
			expect(copy.Identity).toBe(data.Identity) -- preserved untouched
			expect(copy.Grimoire).toBe(data.Grimoire)
			expect(copy.Receipts).toBe(data.Receipts)
			expect(data.Gold).toBe(5000) -- the real save is untouched by a dry run
		end)
		it("F01: first eligible extraction after reaching a rank, once; pre-reset admissions don't count", function()
			local record = { Rank = 1, Lineage = 1, AscendedAt = 0, Proofs = {} }
			expect(Ascension.recordProof(record, 0, 0, "Extracted", "old-run", now)).toBe(false) -- admitted before the reset
			expect(Ascension.recordProof(record, 1, 1, "Died", "r1", now)).toBe(false)
			expect(Ascension.recordProof(record, 1, 1, "Extracted", "r2", now)).toBe(true)
			expect(Ascension.recordProof(record, 1, 1, "Extracted", "r3", now)).toBe(false) -- only the first
			expect(record.Proofs["1"].RunId).toBe("r2")
			local fresh = { Rank = 0, Lineage = 0, AscendedAt = 0, Proofs = {} }
			expect(Ascension.recordProof(fresh, 0, 0, "Extracted", "r", now)).toBe(false) -- no rank yet
		end)
	end)
end
