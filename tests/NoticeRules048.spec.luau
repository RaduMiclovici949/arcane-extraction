--!strict
-- 0.48 WP00 C-NOTE (PX08-46, PX02-69/70/76): central notification queue.
-- Critical and action notices show at once; ordinary ones queue by tier,
-- group by key, expire unshown, and info / ambient wait out combat.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local NoticeRules = Runtime.require("ReplicatedStorage/Shared/Util/NoticeRules")

	describe("NoticeRules048", function()
		it("maps toast kinds and valid meta to tiers; bad meta falls back", function()
			expect(NoticeRules.tier("bad", nil)).toBe("action")
			expect(NoticeRules.tier("good", nil)).toBe("reward")
			expect(NoticeRules.tier("legendary", nil)).toBe("reward")
			expect(NoticeRules.tier("info", nil)).toBe("info")
			expect(NoticeRules.tier("info", { priority = "critical" })).toBe("critical")
			expect(NoticeRules.tier("info", { priority = "nonsense" })).toBe("info")
			local n = NoticeRules.make("x", "info", { key = string.rep("k", 200), ttl = 0 / 0 }, 0)
			expect(n.key).toBe(nil)
			expect(n.expires).toBe(NoticeRules.TTL.info)
		end)

		it("critical and action notices show immediately; ordinary ones queue", function()
			local s = NoticeRules.new()
			expect(NoticeRules.push(s, NoticeRules.make("a", "info", { priority = "critical" }, 0), 0)).toBe("show")
			expect(NoticeRules.push(s, NoticeRules.make("b", "bad", nil, 0), 0)).toBe("show")
			expect(NoticeRules.push(s, NoticeRules.make("c", "good", nil, 0), 0)).toBe("queued")
			expect(#s.queue).toBe(1)
		end)

		it("groups the same key within the window into one notice with a count", function()
			local s = NoticeRules.new()
			NoticeRules.push(s, NoticeRules.make("+5 gold", "good", { key = "gold" }, 0), 0)
			expect(NoticeRules.push(s, NoticeRules.make("+7 gold", "good", { key = "gold" }, 1), 1)).toBe("grouped")
			expect(#s.queue).toBe(1)
			expect(NoticeRules.label(s.queue[1])).toBe("+7 gold (x2)")
			-- outside the window it is a new notice
			expect(NoticeRules.push(s, NoticeRules.make("+1 gold", "good", { key = "gold" }, 10), 10)).toBe("queued")
			expect(#s.queue).toBe(2)
		end)

		it("takes the highest tier first, respects the slot budget and drops stale ones", function()
			local s = NoticeRules.new()
			NoticeRules.push(s, NoticeRules.make("tip", "info", { priority = "ambient" }, 0), 0)
			NoticeRules.push(s, NoticeRules.make("loot", "good", nil, 0), 0)
			NoticeRules.push(s, NoticeRules.make("update", "info", nil, 0), 0)
			local shown = NoticeRules.take(s, 1, 2, false)
			expect(#shown).toBe(2)
			expect(shown[1].text).toBe("loot")
			expect(shown[2].text).toBe("update")
			-- the ambient tip expired (10 s) before a slot freed
			expect(#NoticeRules.take(s, 11, 3, false)).toBe(0)
			expect(#s.queue).toBe(0)
		end)

		it("holds info and ambient during combat but lets rewards through", function()
			local s = NoticeRules.new()
			NoticeRules.push(s, NoticeRules.make("update", "info", nil, 0), 0)
			NoticeRules.push(s, NoticeRules.make("loot", "good", nil, 0), 0)
			local shown = NoticeRules.take(s, 1, 3, true)
			expect(#shown).toBe(1)
			expect(shown[1].text).toBe("loot")
			expect(#s.queue).toBe(1)
			expect(NoticeRules.take(s, 2, 3, false)[1].text).toBe("update")
		end)

		it("cancels invalidated queued notices by key prefix and caps the queue", function()
			local s = NoticeRules.new()
			NoticeRules.push(s, NoticeRules.make("pending", "info", { key = "transfer:1" }, 0), 0)
			NoticeRules.push(s, NoticeRules.make("other", "info", { key = "quest:2" }, 0), 0)
			expect(NoticeRules.cancel(s, "transfer:")).toBe(1)
			expect(#s.queue).toBe(1)
			for i = 1, 30 do
				NoticeRules.push(s, NoticeRules.make(`n{i}`, "info", nil, i), i)
			end
			expect(#s.queue).toBe(NoticeRules.MAX_QUEUE)
		end)

		it("budgets fewer ordinary toasts on touch and small screens", function()
			expect(NoticeRules.budget(false, false)).toBe(3)
			expect(NoticeRules.budget(true, false)).toBe(2)
			expect(NoticeRules.budget(true, true)).toBe(1)
		end)
	end)
end
