--!strict
-- Update 0.3 WP4: world clock, weather, eclipse window (F04), event
-- scheduler, contribution ledger (F02/F03), NPC schedules, secrets.
-- "Regression | ..." = intended 0.3 behavior.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local World = Runtime.require("ReplicatedStorage/Shared/Config/World")
	local Events = Runtime.require("ReplicatedStorage/Shared/Config/Events")
	local WorldClock = Runtime.require("ReplicatedStorage/Shared/Util/WorldClock")
	local EventScheduler = Runtime.require("ReplicatedStorage/Shared/Util/EventScheduler")
	local Schedule = Runtime.require("ReplicatedStorage/Shared/Util/Schedule")
	local NpcSchedules = Runtime.require("ReplicatedStorage/Shared/Config/NpcSchedules")
	local Contribution = Runtime.require("ServerScriptService/Server/Util/Contribution")

	-- every definition enabled, to test the scheduler's rules on the full roster
	local function allEnabled(): { any }
		local defs = {}
		for _, def in Events.List do
			table.insert(
				defs,
				{ id = def.id, size = def.size, weight = def.weight, minutes = def.minutes, enabled = true }
			)
		end
		return defs
	end

	describe("Regression | event scheduler cadence (seeded, many seeds)", function()
		it(
			"minor gaps 8-15 min, major gaps 25-45 min (or waiting for the running major), never two majors at once",
			function()
				for seed = 1, 60 do
					local plan = EventScheduler.plan(seed, 0, 24 * 3600, allEnabled())
					local lastMinor, lastMajorStart, lastMajorEnd = 0, 0, -math.huge
					local ids = {}
					for _, instance in plan do
						expect(ids[instance.id]).toBeNil()
						ids[instance.id] = true
						local length = instance.endsAt - instance.startsAt
						if instance.size == "Minor" then
							local gap = instance.startsAt - lastMinor
							expect(gap).toBeAtLeast(8 * 60 - 1e-6)
							expect(gap).toBeAtMost(15 * 60 + 1e-6)
							expect(length).toBeAtLeast(4 * 60 - 1e-6)
							expect(length).toBeAtMost(6 * 60 + 1e-6)
							lastMinor = instance.startsAt
						else
							expect(instance.startsAt).toBeAtLeast(lastMajorEnd) -- max 1 major
							local gap = instance.startsAt - lastMajorStart
							expect(gap).toBeAtLeast(25 * 60 - 1e-6)
							expect(length).toBeAtLeast(8 * 60 - 1e-6)
							expect(length).toBeAtMost(12 * 60 + 1e-6)
							lastMajorStart, lastMajorEnd = instance.startsAt, instance.endsAt
						end
					end
				end
			end
		)
		it("the same seed gives the same plan; disabled events are never scheduled", function()
			local a = EventScheduler.plan(7, 0, 6 * 3600, Events.List)
			local b = EventScheduler.plan(7, 0, 6 * 3600, Events.List)
			expect(#a).toBe(#b)
			expect(#a > 0).toBe(true)
			for i, instance in a do
				expect(instance.id).toBe(b[i].id)
				expect(Events.ById[instance.eventId].enabled).toBe(true)
			end
		end)
		it("no enabled events -> no fake events", function()
			expect(#EventScheduler.plan(1, 0, 3600, {})).toBe(0)
		end)
		it("the 14 approved events exist; Hollow King is one event with regional variants (F06)", function()
			expect(#Events.List).toBe(14)
			local king = Events.ById.HollowKing
			expect(king.code).toBe("EV14")
			expect(table.find(king.variants, "EB.EV14.M") ~= nil).toBe(true)
		end)
	end)

	describe("Regression | contribution claims (F02/F03)", function()
		it("only authorized actions count, frozen at close, disconnected players stay eligible", function()
			local ledger = Contribution.new("FairyMigration:1:3")
			expect(Contribution.record(ledger, 11)).toBe(true)
			expect(Contribution.record(ledger, 22, 2)).toBe(true)
			expect(Contribution.record(ledger, 33, 0 / 0)).toBe(false)
			expect(#Contribution.eligible(ledger)).toBe(0) -- not closed yet
			Contribution.close(ledger)
			expect(Contribution.record(ledger, 44)).toBe(false) -- late
			local eligible = Contribution.eligible(ledger)
			expect(table.concat(eligible, ",")).toBe("11,22")
			expect(Contribution.receiptKey(ledger)).toBe("event:FairyMigration:1:3")
		end)
		it("encounters pay only on terminal success", function()
			local failed = Contribution.new("boss:1")
			Contribution.record(failed, 1)
			Contribution.close(failed, false)
			expect(#Contribution.eligible(failed, true)).toBe(0)
			local won = Contribution.new("boss:2")
			Contribution.record(won, 1)
			Contribution.close(won, true)
			expect(#Contribution.eligible(won, true)).toBe(1)
		end)
	end)

	describe("Regression | world clock, weather and the eclipse window (F04)", function()
		it("0.46 M10.1: a 20-minute day, 12 minutes of daylight and 8 of night", function()
			expect(WorldClock.hhmm(0)).toBe("06:00")
			local day = World.DayLengthMinutes * 60
			expect(day).toBe(1200)
			expect(WorldClock.hhmm(6 * 60)).toBe("12:00")
			expect(WorldClock.hhmm(12 * 60)).toBe("18:00")
			expect(WorldClock.hhmm(16 * 60)).toBe("00:00")
			expect(WorldClock.hhmm(day)).toBe("06:00")
			expect(WorldClock.isNight(16 * 60)).toBe(true) -- 00:00
			expect(WorldClock.isNight(6 * 60)).toBe(false) -- 12:00
		end)
		it("weather is deterministic, from the configured list, and only says when it changes", function()
			local ids = {}
			for _, w in World.Weather do
				ids[w.id] = true
			end
			for t = 0, 24 * 3600, 600 do
				local a, nextAt = WorldClock.weather(t, 5)
				local b = WorldClock.weather(t, 5)
				expect(a).toBe(b)
				expect(ids[a]).toBe(true)
				expect(nextAt > t).toBe(true)
			end
		end)
		it("eclipse windows recur with a stable id and a countdown before they open", function()
			local cycle = World.Eclipse.CycleMinutes * 60
			local offset = World.Eclipse.OffsetMinutes * 60
			local before = WorldClock.eclipse(offset - 10)
			expect(before.open).toBe(false)
			expect(before.startsAt).toBe(offset)
			local inside = WorldClock.eclipse(offset + 5)
			expect(inside.open).toBe(true)
			expect(inside.id).toBe(before.id)
			local after = WorldClock.eclipse(offset + World.Eclipse.WindowMinutes * 60 + 1)
			expect(after.open).toBe(false)
			expect(after.id).toBe(inside.id + 1)
			expect(after.startsAt).toBe(offset + cycle)
		end)
	end)

	describe("Regression | NPC schedules", function()
		it("the row in effect is the last at or before the time, wrapping midnight", function()
			local rows = NpcSchedules.ByNpc.Pip
			expect(Schedule.at(rows, "13:00").activity).toBe("Trade")
			expect(Schedule.at(rows, "23:30").activity).toBe("Fence")
			expect(Schedule.at(rows, "03:00").activity).toBe("Fence") -- still yesterday's last row
			expect(Schedule.at(rows, "06:00").activity).toBe("Sleep")
			expect(Schedule.at({}, "06:00")).toBeNil()
		end)
	end)
end
