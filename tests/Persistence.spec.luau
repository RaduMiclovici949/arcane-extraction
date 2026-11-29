--!strict
-- Persistence, economy and run settlement (0.25 WP4): SaveGuard (refuse
-- saves this server must not touch), gold credit with the cap, and the
-- required settlement steps. "Regression | ..." = intended behavior.

local Saves = require("./fixtures/Saves")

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
		return a == b or (a ~= a and b ~= b)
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
	local SaveMigrations = Runtime.require("ServerScriptService/Server/Util/SaveMigrations")
	local Settlement = Runtime.require("ServerScriptService/Server/Util/Settlement")
	local current = Data.Template.DataVersion

	describe("Regression | saves this server must not touch are refused unchanged", function()
		it("a save from a future version is refused (0.2 stamped it down)", function()
			local save = Saves.ByVersion[current]()
			save.DataVersion = current + 1
			local before = deepCopy(save)
			local verdict = SaveGuard.check(save, Data.Template)
			expect(verdict).toBe("future")
			expect(same(before, save)).toBe(true)
		end)
		it("malformed saves are refused, never repaired silently", function()
			local cases = {
				function(s)
					s.Stash = "oops"
				end,
				function(s)
					s.Gold = 0 / 0
				end,
				function(s)
					s.Gold = -5
				end,
				function(s)
					s.Gold = math.huge
				end,
				function(s)
					s.Equipped = 7
				end,
				function(s)
					s.DataVersion = 2.5
				end,
				function(s)
					s.DataVersion = 0
				end,
				function(s)
					s.DataVersion = "7"
				end,
			}
			for _, corrupt in cases do
				local save = Saves.ByVersion[current]()
				corrupt(save)
				local before = deepCopy(save)
				expect(SaveGuard.check(save, Data.Template)).toBe("malformed")
				expect(same(before, save)).toBe(true)
			end
			expect(SaveGuard.check("not a table", Data.Template)).toBe("malformed")
		end)
		it("every historical fixture is accepted", function()
			for _, make in Saves.ByVersion do
				expect(SaveGuard.check(make(), Data.Template)).toBe("ok")
			end
		end)
		it("a save with no DataVersion is treated as v1, so every migration step runs (0.2 skipped them)", function()
			local save = Saves.ByVersion[1]()
			save.DataVersion = nil
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			SaveGuard.normalizeVersion(save)
			expect(save.DataVersion).toBe(1)
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(current)
			expect(save.Quests ~= nil and save.Level == 1 and save.Equipped.Wand == false).toBeTruthy()
		end)
		it("migrations run before Reconcile, so each step sees the old shape", function()
			-- a step that relies on a field being absent would be skipped if
			-- Reconcile filled it first; migrating first keeps them exercised
			local save = Saves.ByVersion[5]()
			expect(save.Level).toBeNil()
			SaveMigrations.run(save)
			expect(save.Level).toBe(1) -- set by the v5 -> v6 step, not Reconcile
		end)
	end)

	describe("Regression | gold credit reports what was actually added", function()
		it("under the cap everything is credited", function()
			local balance, credited = SaveGuard.credit(100, 50, 1000)
			expect(balance).toBe(150)
			expect(credited).toBe(50)
		end)
		it("at or near the cap the extra is reported, not silently dropped", function()
			local balance, credited = SaveGuard.credit(990, 50, 1000)
			expect(balance).toBe(1000)
			expect(credited).toBe(10)
			local full, none = SaveGuard.credit(1000, 50, 1000)
			expect(full).toBe(1000)
			expect(none).toBe(0)
		end)
	end)

	describe("Regression | required settlement steps", function()
		it("every step runs, in order, with the same arguments", function()
			local seen = {}
			local problems = Settlement.run({
				{
					name = "A",
					fn = function(player, data, summary)
						table.insert(seen, `A:{player}:{data.n}:{summary.outcome}`)
					end,
				},
				{
					name = "B",
					fn = function()
						table.insert(seen, "B")
					end,
				},
			}, "p1", { n = 7 }, { outcome = "Extracted" })
			expect(#problems).toBe(0)
			expect(table.concat(seen, ",")).toBe("A:p1:7:Extracted,B")
		end)
		it("a failing step is reported and doesn't stop the others", function()
			local ran = false
			local problems = Settlement.run({
				{
					name = "Broken",
					fn = function()
						error("boom")
					end,
				},
				{
					name = "After",
					fn = function()
						ran = true
					end,
				},
			})
			expect(ran).toBe(true)
			expect(#problems).toBe(1)
			expect(problems[1].step).toBe("Broken")
		end)
		it("a yielding step is reported", function()
			local problems = Settlement.run({
				{
					name = "Yields",
					fn = function()
						coroutine.yield()
					end,
				},
			})
			expect(#problems).toBe(1)
			expect(string.find(problems[1].problem, "yield", 1, true) ~= nil).toBeTruthy()
		end)
	end)
end
