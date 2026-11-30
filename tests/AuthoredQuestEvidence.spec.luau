--!strict

return function(Runtime: any, Test: any)
	local it, expect = Test.it, Test.expect
	local catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local rules = Runtime.require("ServerScriptService/Server/Util/AuthoredQuestEvidence")
	local service = Runtime.require("ServerScriptService/Server/Util/AuthoredQuestRuntime")

	it("offers only bound quests and settles the approved grant once after exact evidence", function()
		local player = { UserId = 123 }
		local data = { Quests = { Done = {} }, XP = 0 }
		local receipts = {}
		local allowed = false
		local runtime = service.new({
			Claim = function(_, _, key, _, apply)
				if receipts[key] then
					return "duplicate"
				end
				apply(data)
				receipts[key] = true
				return "committed"
			end,
		})
		local id = "SIDE.008"
		expect(runtime.issue(player, data, id, "accepted-1")).toBe(false)
		runtime.bind(id, {
			intake = function()
				return allowed
			end,
			grant = function(_, save)
				save.XP += 20
			end,
		})
		expect(runtime.issue(player, data, id, "accepted-1")).toBe(false)
		allowed = true
		expect(runtime.issue(player, data, id, "accepted-1")).toBe(true)
		expect(runtime.turnIn(player, data, id)).toBe(false)
		local def = catalog.Quests[id]
		for index, requirement in def.objective.requirements do
			local fields = {}
			for _, key in requirement.evidenceFields do
				fields[key] = true
			end
			expect(runtime.record(data, id, {
				characterId = 123,
				questInstanceId = runtime.instanceId(data, id),
				targetId = requirement.bindings.targetId,
				source = requirement.source,
				receiptId = "receipt-" .. tostring(index),
				at = os.time(),
				fields = fields,
			})).toBe(true)
		end
		allowed = false
		expect(runtime.turnIn(player, data, id)).toBe(false)
		allowed = true
		expect(runtime.turnIn(player, data, id)).toBe(true)
		expect(runtime.turnIn(player, data, id)).toBe(false)
		expect(runtime.issue(player, data, id, "accepted-2")).toBe(false)
		expect(data.XP).toBe(20)
	end)

	it("loads every authored quest with its exact evidence requirements", function()
		local count = 0
		for id, def in catalog.Quests do
			local instance = rules.new(123, id, "proof-1", 100)
			assert(instance, id)
			local completed, required = rules.progress(instance)
			expect(completed).toBe(0)
			expect(required).toBe(#def.objective.requirements)
			count += 1
		end
		expect(count).toBe(220)
	end)

	it("accepts a committed fact only for the correct player, quest instance and target, once", function()
		local def = catalog.Quests["SIDE.008"]
		local requirement = def.objective.requirements[1]
		local instance = rules.new(123, def.id, "instance-1", 100)
		local fields = {}
		for _, key in requirement.evidenceFields do
			fields[key] = true
		end
		local evidence = {
			characterId = 124,
			questInstanceId = "instance-1",
			targetId = requirement.bindings.targetId,
			source = requirement.source,
			receiptId = "receipt-1",
			at = 101,
			fields = fields,
		}
		expect(rules.record(instance, evidence)).toBe(false)
		evidence.characterId = 123
		evidence.questInstanceId = "wrong"
		expect(rules.record(instance, evidence)).toBe(false)
		evidence.questInstanceId = "instance-1"
		evidence.targetId = "wrong"
		expect(rules.record(instance, evidence)).toBe(false)
		evidence.targetId = requirement.bindings.targetId
		expect(rules.record(instance, evidence)).toBe(true)
		expect(rules.record(instance, evidence)).toBe(false)
		local completed = rules.progress(instance)
		expect(completed).toBe(1)
	end)
end
