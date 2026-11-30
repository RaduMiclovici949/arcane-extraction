--!strict
-- Update 0.3 WP6: cross-profile escrow (crash at every step, races,
-- conservation), market fees and limits, offline jobs and passive income,
-- property permissions, housing data. "Regression | ..." = intended 0.3.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Escrow = Runtime.require("ServerScriptService/Server/Util/Escrow")
	local EconomyRules = Runtime.require("ServerScriptService/Server/Util/EconomyRules")
	local Housing = Runtime.require("ReplicatedStorage/Shared/Config/Housing")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	local function world()
		return {
			seller = Escrow.newProfile(0, { "wand-1" }),
			alice = Escrow.newProfile(500, {}),
			bob = Escrow.newProfile(500, {}),
		}
	end
	local function goldTotal(store: any): number
		local total = 0
		for _, p in store do
			total += p.gold
			for _, held in p.held do
				total += held
			end
		end
		return total
	end

	describe("Regression | escrow: one owner per item, no gold created or lost", function()
		it("a full trade moves the item once and the gold once (fee leaves the economy)", function()
			local store = world()
			local trade = Escrow.list(store, "t1", "seller", "wand-1", 100, 6, 1000)
			expect(store.seller.reserved["wand-1"]).toBe("t1")
			expect(Escrow.reserve(trade, "alice", 10)).toBe(true)
			expect(Escrow.replay(store, trade, 10)).toBe("Settled")
			expect(store.alice.items["wand-1"]).toBe(true)
			expect(store.seller.items["wand-1"]).toBeNil()
			expect(store.seller.gold).toBe(94)
			expect(store.alice.gold).toBe(400)
			expect(goldTotal(store)).toBe(1000 - 6)
			expect((Escrow.audit(store, { "wand-1" }))).toBe(true)
		end)
		it("a crash after ANY step, then replay (any number of times), ends the same", function()
			local steps = { "list", "reserve", "hold", "deliver", "settle" }
			for crashAfter = 1, #steps do
				local store = world()
				local trade = Escrow.list(store, "t2", "seller", "wand-1", 100, 6, 1000)
				if crashAfter >= 2 then
					Escrow.reserve(trade, "alice", 10)
				end
				if crashAfter >= 3 then
					Escrow.holdGold(store, trade)
				end
				if crashAfter >= 4 then
					Escrow.deliver(store, trade)
				end
				if crashAfter >= 5 then
					Escrow.settle(store, trade)
				end
				-- the server restarts: replay from the journal, twice
				Escrow.replay(store, trade, 10)
				Escrow.replay(store, trade, 10)
				local ok, problem = Escrow.audit(store, { "wand-1" })
				if not ok then
					error(`crash after {steps[crashAfter]}: {problem}`)
				end
				if crashAfter >= 2 then
					expect(trade.state).toBe("Settled")
					expect(store.seller.gold).toBe(94)
					expect(store.alice.gold).toBe(400)
				else
					expect(trade.state).toBe("Listed") -- nobody bought it: still listed, not lost
				end
			end
		end)
		it("two buyers: the first claim wins, the second is refused and keeps its gold", function()
			local store = world()
			local trade = Escrow.list(store, "t3", "seller", "wand-1", 100, 6, 1000)
			expect(Escrow.reserve(trade, "alice", 10)).toBe(true)
			expect(Escrow.reserve(trade, "bob", 10)).toBe(false)
			Escrow.replay(store, trade, 10)
			expect(store.bob.gold).toBe(500)
			expect((Escrow.audit(store, { "wand-1" }))).toBe(true)
		end)
		it("a buyer without enough gold is aborted and the item is listed again; never negative gold", function()
			local store = world()
			store.alice.gold = 50
			local trade = Escrow.list(store, "t4", "seller", "wand-1", 100, 6, 1000)
			Escrow.reserve(trade, "alice", 10)
			expect(Escrow.replay(store, trade, 10)).toBe("Listed")
			expect(store.alice.gold).toBe(50)
			expect(Escrow.reserve(trade, "bob", 11)).toBe(true)
			expect(Escrow.replay(store, trade, 11)).toBe("Settled")
			expect(store.bob.items["wand-1"]).toBe(true)
		end)
		it("cancel or expiry only before a buyer; the reserved item can't be listed twice", function()
			local store = world()
			local trade = Escrow.list(store, "t5", "seller", "wand-1", 100, 6, 1000)
			local again = Escrow.list(store, "t6", "seller", "wand-1", 100, 6, 1000)
			expect(again).toBeNil()
			expect(Escrow.reserve(trade, "alice", 2000)).toBe(false) -- expired
			expect(Escrow.replay(store, trade, 2000)).toBe("Expired")
			expect(store.seller.reserved["wand-1"]).toBeNil()
			expect(store.seller.items["wand-1"]).toBe(true)
			local bought = Escrow.list(store, "t7", "seller", "wand-1", 100, 6, 5000)
			Escrow.reserve(bought, "alice", 2100)
			expect(Escrow.cancel(store, bought, "Cancelled")).toBe(false) -- too late to cancel
			expect(Escrow.list(store, "t8", "seller", "nope", 100, 6, 5000)).toBeNil()
			expect(Escrow.list(store, "t9", "seller", "wand-1", 0 / 0, 0, 5000)).toBeNil()
		end)
		it("the global market and direct trade stay disabled (no cross-profile proof yet)", function()
			expect(FeatureFlags.isEnabled("Market")).toBe(false)
		end)
	end)

	describe("Regression | market rules", function()
		it("level 5 + training, 3 free listings, 1% fee and 5% tax", function()
			expect(EconomyRules.canTrade(4, true)).toBe(false)
			expect(EconomyRules.canTrade(5, false)).toBe(false)
			expect(EconomyRules.canTrade(5, true)).toBe(true)
			expect(EconomyRules.canList(2)).toBe(true)
			expect(EconomyRules.canList(3)).toBe(false)
			local fee, tax, proceeds = EconomyRules.marketCosts(1000)
			expect(fee).toBe(10)
			expect(tax).toBe(50)
			expect(proceeds).toBe(950)
		end)
	end)

	describe("Regression | offline jobs and passive income can't be farmed", function()
		it("a job pays once, never early, and a clock going back doesn't pay", function()
			local job = EconomyRules.newJob(1000, 600)
			expect(EconomyRules.claimJob(job, 1500)).toBe(false)
			expect(EconomyRules.claimJob(job, 1600)).toBe(true)
			expect(EconomyRules.claimJob(job, 1700)).toBe(false)
			expect(EconomyRules.claimJob(EconomyRules.newJob(1000, 600), 900)).toBe(false)
		end)
		it("passive income is capped per collection and never negative", function()
			expect(EconomyRules.passiveIncome(100, 0, 3600, 500)).toBe(100)
			expect(EconomyRules.passiveIncome(100, 0, 3600 * 1000, 500)).toBe(500)
			expect(EconomyRules.passiveIncome(100, 5000, 0, 500)).toBe(0)
		end)
	end)

	describe("Regression | property and housing", function()
		it("visitors can look but never store, take or edit", function()
			for _, action in { "Withdraw", "Deposit", "Edit", "Sell" } do
				expect(EconomyRules.propertyAllows("Visitor", action)).toBe(false)
				expect(EconomyRules.propertyAllows("Owner", action)).toBe(true)
			end
			expect(EconomyRules.propertyAllows("Visitor", "View")).toBe(true)
		end)
		it("4 neighborhood tiers, 5 houses + the free Tavern room (A20), chests 10/20/35/50", function()
			expect(#Housing.Neighborhoods).toBe(4)
			expect(#Housing.Properties).toBe(6)
			expect(Housing.Properties[1].rent).toBe(0)
			expect(table.concat(Housing.ChestSizes, ",")).toBe("10,20,35,50")
		end)
	end)
end
