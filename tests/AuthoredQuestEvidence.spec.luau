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

	it("keeps the first qualifying extraction across retries and rejects pre-reset admissions", function()
		local proof = Runtime.require("ServerScriptService/Server/Util/AuthoredExtractionProof")
		local data = {
			Ascension = { Proofs = {}, ResetReceipts = { ["1"] = { rank = 1, at = 100 } } },
			Stats = { Extractions = 3 },
		}
		local record = {
			Id = "run-1",
			MapId = "Map1",
			Outcome = "Extracted",
			AscensionLineage = 1,
			AscensionRank = 1,
			StartedAt = 90,
			At = 110,
		}
		proof.capture(data, record)
		expect(data.Ascension.FirstReturn).toBeNil()
		record.StartedAt = 105
		proof.capture(data, record)
		record.Id = "run-2"
		proof.capture(data, record)
		local active = rules.new(123, "MAIN.038", "later-quest", 400)
		proof.attach(active, data)
		expect(active.receipts["run-1"]).toBe(true)
		expect(active.receipts["run-2"]).toBeNil()
		expect(rules.progress(active)).toBe(1)
	end)

	it("requires an owned parcel from the assigned physical source before its handoff", function()
		local Services = require("./lib/Services")
		local Roblox = require("@lune/roblox")
		local root = Roblox.Instance.new("Folder")
		local req = catalog.Quests["SIDE.005"].objective.requirements[1]
		local parts = {}
		for _, id in { req.handoff.item, req.handoff.recipient } do
			local p = Roblox.Instance.new("Part")
			p:SetAttribute("Anchor", id)
			p.Parent = root
			table.insert(parts, p)
		end
		local actions = {}
		local env = Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return parts
				end,
				GetInstanceAddedSignal = function()
					return Services.signal()
				end,
				AddTag = function() end,
			},
		})
		env.workspace = root
		env.__modules = {
			Prompts = {
				create = function(part)
					return part
				end,
				onTriggered = function(part, fn)
					actions[part:GetAttribute("Anchor")] = fn
				end,
			},
		}
		local field = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredFieldQuests", env)
		local active = rules.new(1, "SIDE.005", "parcel-trip", 1)
		local data = { Quests = { Authored = { ["SIDE.005"] = active } } }
		local player = { UserId = 1 }
		field.start({
			QuestService = {
				BindAuthored = function() end,
				RecordAuthored = function(_, _, _, evidence)
					return rules.record(active, evidence)
				end,
			},
			DataService = {
				GetData = function()
					return data
				end,
			},
			RaidService = {
				IsPolice = function()
					return false
				end,
			},
			Notify = { FireClient = function() end },
		})
		actions[req.handoff.recipient](player)
		expect(rules.progress(active)).toBe(0)
		actions[req.handoff.item]({ UserId = 2 })
		expect(active.custody[req.handoff.item]).toBeNil()
		actions[req.handoff.item](player)
		expect(active.custody[req.handoff.item].origin).toBe(req.handoff.item)
		actions[req.handoff.recipient](player)
		expect(active.custody[req.handoff.item]).toBeNil()
		expect(rules.progress(active)).toBe(1)
	end)

	it("preserves accepted authored contracts across rerolls and rejects stale offer ids", function()
		local board = Runtime.require("ServerScriptService/Server/Util/AuthoredContractBoard")
		local runtime = service.new({})
		local player = { UserId = 1 }
		local data = { Level = 100, Quests = { Done = {} }, Contracts = { Active = {} } }
		local bridge = {
			SupportsOffer = function(_, id)
				return id ~= "CONTRACT.026" and id ~= "CONTRACT.029"
			end,
			IssueOffer = function(_, p, offer)
				return runtime.issueOffer(p, data, offer)
			end,
		}
		for id, def in catalog.Quests do
			if def["repeat"] then
				runtime.bind(id, {
					intake = function()
						return true
					end,
					grant = function() end,
				})
			end
		end
		local first = board.board(player, data, "Daily", 500, bridge)
		expect(#first.offers).toBe(3)
		local selected = first.offers[1]
		expect(board.accept(player, data, selected.key, 500, bridge)).toBe(true)
		local retained = data.Contracts.Active[1].Id
		local rerolled = board.board(player, data, "Daily", 500, bridge, true)
		expect(#rerolled.offers).toBe(2)
		expect(board.accept(player, data, selected.key, 500, bridge)).toBe(false)
		expect(data.Contracts.Active[1].Id).toBe(retained)
		expect(board.board(player, data, "Daily", 501, bridge)).toBe(rerolled)
	end)

	it("keeps Career progress permanent and rotates Grand without sharing identical objectives", function()
		local board = Runtime.require("ServerScriptService/Server/Util/AuthoredContractBoard")
		local progress = Runtime.require("ServerScriptService/Server/Util/ContractBoard")
		local bridge = {
			SupportsOffer = function()
				return false
			end,
		}
		local player = { UserId = 1 }
		local data = { Level = 1, Quests = { Done = {} }, Contracts = { Active = {} } }
		local now = 100
		local grand = board.board(player, data, "Grand", now, bridge).offers[1]
		local career = board.board(player, data, "Career", now, bridge).offers[1]
		expect(board.accept(player, data, career.key, now, bridge)).toBe(true)
		expect(board.accept(player, data, grand.key, now, bridge)).toBe(false)
		progress.progress(data.Contracts, { ExtractRuns = 15 }, now, "Silverport")
		expect(data.Contracts.Active[1].Progress).toBe(0)
		progress.progress(data.Contracts, { ExtractRuns = 15 }, now, "Map1")
		local nextCycle = now + 60 * 86400
		progress.prune(data.Contracts, nextCycle)
		expect(data.Contracts.Active[1].Progress).toBe(15)
		expect(board.board(player, data, "Grand", nextCycle, bridge).offers[1].key == grand.key).toBe(false)
	end)

	it("registers an authoritative runtime binding for every catalogue quest", function()
		local Services = require("./lib/Services")
		local env = Services.engine(Runtime)
		env.__modules = { Prompts = {} }
		local field = Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredFieldQuests", env)
		local bindings = {}
		field.start({
			contractsEnabled = true,
			QuestService = {
				BindAuthored = function(_, id, binding)
					assert(not bindings[id], id .. " registered twice")
					bindings[id] = binding
				end,
			},
		})
		for id in catalog.Quests do
			assert(bindings[id], id .. " has no runtime binding")
		end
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
