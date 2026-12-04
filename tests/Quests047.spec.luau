--!strict
local Services = require("./lib/Services")

-- 0.47 D02: the quest framework and branch law. The 220 catalog quests stay
-- exactly as they are; the 180 new quests (Config/Quests047) resolve every
-- giver, prerequisite, site, item, fixture and enemy (or carry a recorded
-- seam); the branch law (legal and criminal converge on one proof and one
-- receipt, declining crime never locks a quest, civic work is legal-only);
-- one reward per receipt; squad credit; failure and recovery.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Catalog = Runtime.require("ServerScriptService/Server/Util/AuthoredCatalog")
	local AuthoredWorld = Runtime.loadFresh(
		"ServerScriptService/Server/Util/AuthoredWorld",
		Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return {}
				end,
				AddTag = function() end,
			},
		})
	)
	local Ledger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local CoopCredit = Runtime.require("ServerScriptService/Server/Util/CoopCredit")
	local QuestJournal = Runtime.require("ServerScriptService/Server/Util/QuestJournal")
	local Runtime047 = Runtime.require("ServerScriptService/Server/Util/Quests047Runtime")
	local Rules = Runtime.require(Shared .. "Util/QuestRules047")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Fixtures = Runtime.require(Shared .. "Config/Fixtures")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Features = Runtime.require(Shared .. "Config/Features")

	local function count(map: { [any]: any }): number
		local n = 0
		for _ in map do
			n += 1
		end
		return n
	end

	local function data(): any
		return { Quests = { Done = {}, Authored = {}, Active = {} }, Gold = 0, XP = 0 }
	end

	-- Commits every step of `def` for `instance` with a valid proof (first offered branch).
	local function proofFor(def: any, instance: any, step: any, branch: any?, extra: { [string]: any }?): any
		local fields: { [string]: any } = {}
		local kind = if branch and branch.kind then branch.kind else step.kind
		if step.kind == "recover" then
			if branch and branch.path == "criminal" then
				fields.buildingOpen, fields.red = true, true
			else
				fields.authorizationReceiptId = "permit-receipt"
			end
		elseif kind == "present" then
			fields.recordDone = true
		elseif kind == "extract" then
			fields.extracted, fields.regionId = true, def.region
		elseif kind == "defeat" then
			fields.encounterKilled = true
		elseif kind == "fixture" then
			fields.fixturesDone = true
		elseif kind == "route" then
			fields.routeDone = true
		elseif kind == "identify" then
			fields.identified = true
		end
		if step.converge then
			fields.convergenceId = step.converge
		end
		for key, value in extra or {} do
			fields[key] = value
		end
		return {
			characterId = instance.characterId,
			questInstanceId = instance.id,
			stepId = step.id,
			receiptId = `r-{step.id}-{if branch then branch.id else "x"}`,
			at = instance.acceptedAt,
			branchId = if branch then branch.id else nil,
			fields = fields,
		}
	end

	local function completeAll(def: any, instance: any, pick: ((any) -> any)?)
		for _, step in def.steps do
			local branch = nil
			if step.branches then
				local options = Rules.branches(def, step, nil)
				branch = if pick then pick(options) else options[1]
			end
			assert(Rules.record(def, instance, proofFor(def, instance, step, branch)), `step {step.id}`)
		end
	end

	describe("0.47 D02 | the 220 catalog quests are preserved", function()
		it("the catalog still holds exactly the 220 quests, 43 cooperative and the 5 branch-law quests", function()
			expect(count(Catalog.Quests)).toBe(220)
			local coop, branch = 0, 0
			for _, def in Catalog.Quests do
				if CoopCredit.isCooperative(def) then
					coop += 1
				end
				if def.objective.branchRule == "one_authorized_branch_proof" then
					branch += 1
					local paths = {}
					for _, option in def.branches do
						paths[option.path] = option.convergesTo
					end
					-- legal and criminal ("alternative") converge on the same proof
					expect(paths.legal ~= nil and paths.legal == paths.alternative).toBe(true)
				end
			end
			expect(coop).toBe(43)
			expect(branch).toBe(5)
		end)
		it("no new id collides with a catalog quest or a Config/Quests quest", function()
			local Legacy = Runtime.require(Shared .. "Config/Quests")
			for _, def in Quests047.List do
				expect(Catalog.Quests[def.id] == nil and Legacy.ById[def.id] == nil).toBe(true)
			end
		end)
	end)

	describe("0.47 D02 | every new quest resolves", function()
		it("180 quests: 160 district, 12 Path, 8 region; ids unique; every one live", function()
			expect(#Quests047.List).toBe(180)
			expect(count(Quests047.ById)).toBe(180)
			local kinds = {}
			for _, def in Quests047.List do
				kinds[def.kind] = (kinds[def.kind] or 0) + 1
				expect(def.blocked).toBeNil()
			end
			expect(kinds.District).toBe(120)
			expect(kinds.Finale).toBe(40)
			expect(kinds.Path).toBe(12)
			expect(kinds.Region).toBe(8)
		end)
		it("givers are bible NPC ids of the quest's district, with the district intake desk as fallback", function()
			for _, def in Quests047.List do
				local district = string.match(def.giver, "^GDE%.NPC%.([HSMA]%.D%d+)%.%d+$")
				expect(`{def.id} {district}`).toBe(`{def.id} {def.district}`)
				expect(type(def.giverName) == "string" and def.giverName ~= def.giver).toBe(true)
				expect(Catalog.ProvidersByAnchor[def.district .. ".public-intake"] ~= nil).toBe(true)
			end
		end)
		it("prerequisites, sites, permits, fixtures, enemies and civic records resolve", function()
			for _, def in Quests047.List do
				for _, id in def.prerequisites do
					expect(`{def.id} {Quests047.ById[id] ~= nil or Catalog.Quests[id] ~= nil}`).toBe(`{def.id} true`)
				end
				expect(def.reward.gold > 0 and def.reward.xp > 0).toBe(true)
				expect(Ledger.validKey(Rules.claimKey(def.id))).toBe(true)
				for _, step in def.steps do
					local district = Rules.districtOfSite(step.site)
					expect(`{step.id} {district ~= nil and AuthoredWorld.districtCenter(district) ~= nil}`).toBe(
						`{step.id} true`
					)
					expect(Catalog.Anchors[(district or "") .. ".route"] ~= nil).toBe(true)
					if step.evidence then
						local template = Items[step.evidence]
						expect(`{step.evidence} {template ~= nil and template.theme == "Quest"}`).toBe(
							`{step.evidence} true`
						)
					end
					if step.kind == "present" then
						expect(table.find(def.prerequisites, step.record) ~= nil).toBe(true)
					end
					local mechanics = step.branches or { step }
					for _, m in mechanics do
						if m.kind == "fixture" then
							expect(Fixtures.Kinds[m.fixture] ~= nil).toBe(true)
						elseif m.kind == "defeat" and not m.seam then
							local enemy = Catalog.Enemies[m.encounter]
							if enemy then
								expect(Guards[m.enemyType] ~= nil).toBe(true)
								expect(AuthoredWorld.enemyTypes[enemy.mechanic]).toBe(m.enemyType)
							else
								-- 0.47 E seams (OB-E-04): an E01 enemy is its own Guards type; a boss is itself
								expect(m.enemyType).toBe(m.encounter)
								expect(Guards[m.enemyType] ~= nil or m.boss == true).toBe(true)
							end
						end
						expect(type(m.verb) == "string" or step.kind == "recover").toBe(true)
						if m.id then
							expect(Ledger.validKey(Rules.methodKey(def.id, m.id))).toBe(true)
						end
					end
				end
			end
		end)
		it("the 83 bible permits are real Quest-theme items worth nothing", function()
			local permits = {}
			for _, def in Quests047.List do
				for _, step in def.steps do
					if step.evidence then
						permits[step.evidence] = true
					end
				end
			end
			expect(count(permits)).toBe(83)
			for id in permits do
				expect(Items[id].goldValue).toBe(0)
			end
		end)
		it("mechanics are differentiated: every district chain uses at least three step kinds", function()
			local byDistrict: { [string]: { [string]: boolean } } = {}
			local all = {}
			for _, def in Quests047.List do
				if def.kind == "District" or def.kind == "Finale" then
					byDistrict[def.district] = byDistrict[def.district] or {}
					for _, step in def.steps do
						local kinds = if step.branches then step.branches else { step }
						for _, m in kinds do
							local kind = m.kind or step.kind
							byDistrict[def.district][kind] = true
							all[kind] = true
						end
					end
				end
			end
			expect(count(byDistrict)).toBe(40)
			for district, kinds in byDistrict do
				expect(`{district} {count(kinds) >= 3}`).toBe(`{district} true`)
			end
			expect(count(all) >= 5).toBe(true)
		end)
		it("the flag is new and off by default, and switched on in the Gameplay profile", function()
			expect(Features.Flags.Quests047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Quests047).toBe(true)
		end)
	end)

	describe("0.47 D02 | branch law", function()
		it("every recover step offers a legal and a criminal branch converging on one proof", function()
			local recover = 0
			for _, def in Quests047.List do
				for _, step in def.steps do
					if step.kind == "recover" then
						recover += 1
						local paths = {}
						for _, branch in Rules.branches(def, step, nil) do
							paths[branch.path] = true
						end
						expect(paths.legal and paths.criminal).toBe(true)
						expect(step.converge).toBe(def.id .. ".proof")
					end
				end
			end
			expect(recover).toBe(40)
		end)
		it(
			"both branches give the same receipt; the criminal one needs the crime path, the legal one no crime",
			function()
				local def = Quests047.ById["GDE.Quest.H.D01.3"]
				local step = def.steps[1]
				local options = Rules.branches(def, step, nil)
				local legal = options[1].path == "legal" and options[1] or options[2]
				local criminal = options[1].path == "criminal" and options[1] or options[2]
				local done = { ["GDE.Quest.H.D01.2"] = 1 }
				for _, branch in { legal, criminal } do
					local save = data()
					save.Quests.Done = table.clone(done)
					local instance = Rules.new(7, def, "inst-" .. branch.id, 100)
					-- a criminal proof without the break-in / Red facts is refused
					if branch == criminal then
						expect(Rules.record(def, instance, proofFor(def, instance, step, branch, { red = false }))).toBe(
							false
						)
						expect(
							Rules.record(def, instance, proofFor(def, instance, step, branch, { buildingOpen = false }))
						).toBe(false)
					else
						-- the records desk serves no Red wizard
						expect(Rules.record(def, instance, proofFor(def, instance, step, branch, { red = true }))).toBe(
							false
						)
					end
					expect(Rules.record(def, instance, proofFor(def, instance, step, branch))).toBe(true)
					expect(instance.matched[step.id]).toBe(branch.id)
					expect(Rules.ready(def, instance)).toBe(true)
				end
				-- one claim key whichever branch was used
				expect(Rules.claimKey(def.id)).toBe("quest047:GDE.Quest.H.D01.3")
				-- a converged step cannot be committed again through the other branch
				local instance = Rules.new(7, def, "inst-both", 100)
				expect(Rules.record(def, instance, proofFor(def, instance, step, legal))).toBe(true)
				local second = proofFor(def, instance, step, criminal)
				second.receiptId = "another"
				expect(Rules.record(def, instance, second)).toBe(false)
			end
		)
		it("declining crime never locks out: a legal branch always remains, also for the Watch", function()
			for _, def in Quests047.List do
				for _, step in def.steps do
					if step.branches then
						for _, ctx in { {}, { police = true } } do
							local legal = false
							for _, branch in Rules.branches(def, step, ctx) do
								legal = legal or branch.path == "legal"
								expect(ctx.police == true and branch.path == "criminal").toBe(false)
							end
							expect(`{step.id} {legal}`).toBe(`{step.id} true`)
						end
					end
				end
			end
		end)
		it("civic deliveries and Path trials are legal-only: no criminal branch, nothing counts while Red", function()
			for _, def in Quests047.List do
				if def.kind == "Region" or def.kind == "Path" then
					expect(def.legalOnly).toBe(true)
					local instance = Rules.new(3, def, "legal-" .. def.id, 50)
					local step = def.steps[1]
					expect(Rules.record(def, instance, proofFor(def, instance, step, nil, { red = true }))).toBe(false)
					expect(Rules.record(def, instance, proofFor(def, instance, step, nil))).toBe(true)
				end
			end
			-- a civic record of a finale this character did not complete is refused
			local region = Quests047.ById["GDE.Quest.Region.H.1"]
			local instance = Rules.new(3, region, "civic", 50)
			expect(
				Rules.record(region, instance, proofFor(region, instance, region.steps[1], nil, { recordDone = false }))
			).toBe(false)
		end)
		it("finale branches converge on one proof; a branch without a runtime enemy is never offered", function()
			local seams, bosses = 0, 0
			for _, def in Quests047.List do
				if def.kind == "Finale" then
					local step = def.steps[1]
					expect(step.converge).toBe(def.id .. ".proof")
					for _, branch in step.branches do
						if branch.seam then
							seams += 1
							for _, offered in Rules.branches(def, step, nil) do
								expect(offered.id ~= branch.id).toBe(true)
							end
						end
						-- OB-E-04: a boss branch is offered only while Bosses047 is on
						if branch.boss then
							bosses += 1
							local off, on = false, false
							for _, offered in Rules.branches(def, step, nil) do
								off = off or offered.id == branch.id
							end
							for _, offered in Rules.branches(def, step, { bosses047 = true } :: any) do
								on = on or offered.id == branch.id
							end
							expect(`{branch.id} {off} {on}`).toBe(`{branch.id} false true`)
						end
					end
					-- a proof missing the convergence id is refused
					local instance = Rules.new(4, def, "fin", 10)
					local option = Rules.branches(def, step, nil)[1]
					local proof = proofFor(def, instance, step, option)
					proof.fields.convergenceId = nil
					expect(Rules.record(def, instance, proof)).toBe(false)
				end
			end
			-- OB-E-04 closed every enemy seam: GDE enemies and bosses map to runtime types
			expect(seams).toBe(0)
			expect(bosses).toBe(6)
		end)
	end)

	describe("0.47 D02 | availability", function()
		it("prerequisites, Path mastery and secret discovery gate the offer", function()
			local save = data()
			local second = Quests047.ById["GDE.Quest.H.D01.2"]
			expect(Rules.available(second, save, {})).toBe(false)
			save.Quests.Done["GDE.Quest.H.D01.1"] = 1
			expect(Rules.available(second, save, {})).toBe(true)
			local path = Quests047.ById["GDE.Quest.Path.Pyromancer"]
			save.Quests.Done[path.prerequisites[1]] = 1
			expect(Rules.available(path, save, { pathId = "Pyromancer", pathLevel = 24 })).toBe(false)
			expect(Rules.available(path, save, { pathId = "Cryomancer", pathLevel = 50 })).toBe(false)
			expect(Rules.available(path, save, { pathId = "Pyromancer", pathLevel = 25 })).toBe(true)
			local secret = Quests047.ById["GDE.Quest.H.D01.4"]
			save.Quests.Done["GDE.Quest.H.D01.3"] = 1
			local revealed = false
			local ctx = {
				secretRevealed = function()
					return revealed
				end,
			}
			expect(Rules.available(secret, save, ctx)).toBe(false)
			revealed = true
			expect(Rules.available(secret, save, ctx)).toBe(true)
		end)
	end)

	describe("0.47 D02 | one reward per receipt, permits, failure and recovery", function()
		local function runtimeWith(save: any, held: { [string]: boolean }): (any, { grants: number })
			local ledger = {}
			local counter = { grants = 0 }
			local runtime = Runtime047.new({
				Claim = function(_, _player, key, _kind, apply)
					if ledger[key] then
						return "duplicate"
					end
					apply(save)
					ledger[key] = true
					return "committed"
				end,
			}, {
				holds = function(_player, uid)
					return held[uid] == true
				end,
				grant = function(_player, target, def, permits)
					counter.grants += 1
					target.Gold += def.reward.gold
					for _, uid in permits do
						held[uid] = nil
					end
				end,
			})
			return runtime, counter
		end

		it("settles once: gold once, the permit consumed, the quest done; a repeat grants nothing", function()
			local save = data()
			local held = {}
			local runtime, counter = runtimeWith(save, held)
			local player = { UserId = 9 }
			local id = "GDE.Quest.H.D01.1"
			local def = Quests047.ById[id]
			expect(runtime.issue(player, save, id, "i-1", {})).toBe(true)
			expect(runtime.turnIn(player, save, id)).toBe("rejected") -- nothing done yet
			local instance = save.Quests.Authored[id]
			local step = def.steps[1]
			expect(runtime.record(save, id, proofFor(def, instance, step, nil))).toBe(true)
			held["permit-1"] = true
			runtime.holdEvidence(save, id, step.id, "permit-1")
			expect(runtime.turnIn(player, save, id)).toBe("committed")
			expect(counter.grants).toBe(1)
			expect(save.Gold).toBe(def.reward.gold)
			expect(held["permit-1"]).toBeNil()
			expect(save.Quests.Done[id] ~= nil).toBe(true)
			expect(save.Quests.Authored[id]).toBeNil()
			-- done: cannot be accepted or settled again
			expect(runtime.issue(player, save, id, "i-2", {})).toBe(false)
			expect(runtime.turnIn(player, save, id)).toBe("rejected")
			expect(counter.grants).toBe(1)
		end)
		it("a lost permit reopens its step instead of paying; recovering it again settles", function()
			local save = data()
			local held = {}
			local runtime, counter = runtimeWith(save, held)
			local player = { UserId = 9 }
			local id = "GDE.Quest.H.D01.1"
			local def = Quests047.ById[id]
			runtime.issue(player, save, id, "i-1", {})
			local instance = save.Quests.Authored[id]
			local step = def.steps[1]
			runtime.record(save, id, proofFor(def, instance, step, nil))
			runtime.holdEvidence(save, id, step.id, "lost-permit") -- never held: died with it
			expect(runtime.turnIn(player, save, id)).toBe("missing")
			expect(counter.grants).toBe(0)
			expect(instance.matched[step.id]).toBeNil()
			-- the same receipt cannot be replayed; a fresh retrieval counts
			expect(runtime.record(save, id, proofFor(def, instance, step, nil))).toBe(false)
			local retry = proofFor(def, instance, step, nil)
			retry.receiptId = "retry"
			expect(runtime.record(save, id, retry)).toBe(true)
			held["permit-2"] = true
			runtime.holdEvidence(save, id, step.id, "permit-2")
			expect(runtime.turnIn(player, save, id)).toBe("committed")
			expect(counter.grants).toBe(1)
		end)
		it("death loss reopens the step at once (lost) and abandon hands back the permits", function()
			local save = data()
			local runtime = runtimeWith(save, {})
			local player = { UserId = 9 }
			local id = "GDE.Quest.H.D01.1"
			local def = Quests047.ById[id]
			runtime.issue(player, save, id, "i-1", {})
			local instance = save.Quests.Authored[id]
			runtime.record(save, id, proofFor(def, instance, def.steps[1], nil))
			runtime.holdEvidence(save, id, def.steps[1].id, "p-9")
			local quest, step = runtime.lost(save, "p-9")
			expect(quest).toBe(id)
			expect(step).toBe(def.steps[1].id)
			runtime.holdEvidence(save, id, def.steps[1].id, "p-10")
			local permits = runtime.abandon(save, id)
			expect(permits and permits[1]).toBe("p-10")
			expect(save.Quests.Authored[id]).toBeNil()
			-- abandoning never locks the quest: it is offered again
			expect(runtime.issue(player, save, id, "i-3", {})).toBe(true)
		end)
		it("a receipt already claimed is never paid twice, even if the instance survived", function()
			local save = data()
			local held = {}
			local runtime, counter = runtimeWith(save, held)
			local player = { UserId = 9 }
			local id = "GDE.Quest.H.D02.1"
			local def = Quests047.ById[id]
			runtime.issue(player, save, id, "a", {})
			completeAll(def, save.Quests.Authored[id])
			for stepId in save.Quests.Authored[id].matched do
				held["k" .. stepId] = true
				runtime.holdEvidence(save, id, stepId, "k" .. stepId)
			end
			expect(runtime.turnIn(player, save, id)).toBe("committed")
			-- a stale copy of the instance comes back (e.g. a restored session)
			save.Quests.Done[id] = nil
			runtime.issue(player, save, id, "b", {})
			completeAll(def, save.Quests.Authored[id])
			for stepId in save.Quests.Authored[id].matched do
				held["k2" .. stepId] = true
				runtime.holdEvidence(save, id, stepId, "k2" .. stepId)
			end
			expect(runtime.turnIn(player, save, id)).toBe("duplicate")
			expect(counter.grants).toBe(1)
			expect(save.Quests.Done[id] ~= nil and save.Quests.Authored[id] == nil).toBe(true)
		end)
		it("steps commit in order, with the player's own instance and fresh receipts only", function()
			local def = Quests047.ById["GDE.Quest.Path.Pyromancer"]
			local instance = Rules.new(5, def, "p", 10)
			local late = proofFor(def, instance, def.steps[2], nil)
			expect(Rules.record(def, instance, late)).toBe(false) -- not the current step
			local other = proofFor(def, instance, def.steps[1], nil)
			other.characterId = 6
			expect(Rules.record(def, instance, other)).toBe(false) -- someone else's proof
			local early = proofFor(def, instance, def.steps[1], nil)
			early.at = 5
			expect(Rules.record(def, instance, early)).toBe(false) -- before acceptance
			expect(Rules.record(def, instance, proofFor(def, instance, def.steps[1], nil))).toBe(true)
			expect(Rules.record(def, instance, proofFor(def, instance, def.steps[1], nil))).toBe(false) -- once
		end)
		it("an extraction elsewhere does not count for a trial", function()
			local def = Quests047.ById["GDE.Quest.Path.Pyromancer"]
			local instance = Rules.new(5, def, "p", 10)
			for i = 1, #def.steps - 1 do
				Rules.record(def, instance, proofFor(def, instance, def.steps[i], nil))
			end
			local last = def.steps[#def.steps]
			expect(last.kind).toBe("extract")
			expect(Rules.record(def, instance, proofFor(def, instance, last, nil, { regionId = "S" }))).toBe(false)
			expect(Rules.record(def, instance, proofFor(def, instance, last, nil))).toBe(true)
		end)
		it("mechanic failures reset: decoy, wrong order, expired route, wrong candidate", function()
			local step = { count = 3, ordered = true }
			local state = { hits = {}, next = 1 }
			expect(Rules.fixtureHit(step, state, 1, false)).toBe("progress")
			expect(Rules.fixtureHit(step, state, 1, false)).toBe("progress") -- the same one again: no change
			expect(state.next).toBe(2)
			expect(Rules.fixtureHit(step, state, 3, false)).toBe("reset") -- out of order
			expect(state.next).toBe(1)
			expect(Rules.fixtureHit(step, state, 1, false)).toBe("progress")
			expect(Rules.fixtureHit(step, state, 4, true)).toBe("reset") -- the protected decoy
			for i = 1, 3 do
				expect(Rules.fixtureHit(step, state, i, false)).toBe(if i == 3 then "done" else "progress")
			end
			local route = { next = 1, startedAt = 0 }
			expect(Rules.routeReach({ count = 3 }, route, 2, 1)).toBe("ignored")
			expect(Rules.routeReach({ count = 3 }, route, 1, 1)).toBe("progress")
			expect(Rules.routeReach({ count = 3 }, route, 2, Rules.ROUTE_SECONDS + 1)).toBe("expired")
			for seed = 1, 50 do
				local answer = Rules.identifyAnswer(seed, 3)
				expect(answer >= 1 and answer <= 3).toBe(true)
			end
			expect(Rules.identifyAnswer(7, 3)).toBe(Rules.identifyAnswer(7, 3))
		end)
	end)

	describe("0.47 D02 | squad credit", function()
		it("district finales share a committed step with present squadmates who accepted it", function()
			local def = Quests047.ById["GDE.Quest.H.D02.4"]
			expect(def.cooperative).toBe(true)
			local owner = Rules.new(1, def, "own", 10)
			local mate = Rules.new(2, def, "mate", 5)
			local step = def.steps[1]
			local proof = proofFor(def, owner, step, Rules.branches(def, step, nil)[1])
			proof.at = 20
			expect(Rules.record(def, owner, proof)).toBe(true)
			local eligible = CoopCredit.eligible(1, proof.at, {
				{ userId = 2, alive = true, distance = 10, instance = mate },
				{ userId = 3, alive = true, distance = 10, instance = nil }, -- never accepted
				{ userId = 4, alive = false, distance = 10, instance = Rules.new(4, def, "dead", 5) },
			}, 80)
			expect(#eligible).toBe(1)
			local shared = CoopCredit.share(proof, eligible[1])
			expect(Rules.record(def, mate, shared)).toBe(true)
			expect(Rules.ready(def, mate)).toBe(true)
			-- the shared copy cannot be replayed
			expect(Rules.record(def, mate, shared)).toBe(false)
			-- district quests credit only the individual
			expect(Quests047.ById["GDE.Quest.H.D02.1"].cooperative).toBeNil()
		end)
	end)

	describe("0.47 D02 | journal", function()
		it("finished new quests appear once in the journal with the method used", function()
			local done = { ["GDE.Quest.H.D01.3"] = 50, ["MAIN.001"] = 40 }
			local entries = QuestJournal.entries(done, function(id)
				return if id == "GDE.Quest.H.D01.3" then "the concealed original" else nil
			end)
			expect(#entries).toBe(2)
			expect(entries[1].id).toBe("GDE.Quest.H.D01.3")
			expect(string.find(entries[1].text, "concealed original", 1, true) ~= nil).toBe(true)
			expect(entries[2].id).toBe("MAIN.001")
		end)
		it("journal rows carry the current step's label and a waypoint id, no duplicates", function()
			local def = Quests047.ById["GDE.Quest.H.D01.1"]
			local instance = Rules.new(9, def, "x", 1)
			local row = Rules.row(def, instance, 9)
			expect(row.nextLabel).toBe(def.steps[1].label)
			expect(row.nextAnchor).toBe(def.steps[1].id .. "@9")
			expect(row.remaining[def.steps[1].id]).toBe(def.steps[1].label)
			expect(row.giver).toBe(def.giverName)
		end)
	end)
end
