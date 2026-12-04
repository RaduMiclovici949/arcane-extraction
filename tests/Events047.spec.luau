--!strict
-- 0.47 E03 world events: the 80 variants (28 existing + 40 district events +
-- 12 chains), phase data, chain predecessor rules, the instance state
-- machine (success / failure / cleanup), once-per-participant settlement,
-- no idle credit, quiet-server scaling, scheduler substitution and the
-- district-pool reward roll. Rules: Shared/Util/DistrictEvents047.

local fs = require("@lune/fs")
local serde = require("@lune/serde")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local Events = Runtime.require(Shared .. "Config/Events")
	local World = Runtime.require(Shared .. "Config/World")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Rules = Runtime.require(Shared .. "Util/DistrictEvents047")
	local EventScheduler = Runtime.require(Shared .. "Util/EventScheduler")
	local EventReward = Runtime.require("ServerScriptService/Server/Util/EventReward047")
	local Tuning = World.DistrictEvents
	local enemies = serde.decode("json", fs.readFile("content/0.4.2/catalog/enemies.json"))
	local catalogEvents = serde.decode("json", fs.readFile("content/0.4.2/catalog/events.json"))
	local enemyById: { [string]: any } = {}
	for _, enemy in enemies do
		enemyById[enemy.id] = enemy
	end

	local function emptyCtx(): any
		return { history = {}, running = {}, busySites = {}, weather = nil }
	end
	-- completes the current phase of `inst` with `userId` (ordered keys where needed)
	local function completePhase(inst: any, userId: number, now: number)
		local def = Events047.ById[inst.eventId]
		local phase = inst.phase
		local verb = def.phases[phase].verb
		for k = 1, inst.required do
			local key = if verb == "traversal" then `marker:{k}` else `t{phase}:{k}`
			local ok = Rules.commit(inst, userId, phase, key, now)
			expect(ok).toBe(true)
		end
	end
	local function completeAll(inst: any, userId: number, now: number)
		while inst.state == "Active" do
			completePhase(inst, userId, now)
		end
	end

	describe("0.47 E03 | world event variants", function()
		it("80 variants: the 28 existing EVn:region keys + 40 district events + 12 chains, ids unique", function()
			expect(#Events047.Existing).toBe(28)
			local district, chains = 0, 0
			for _, def in Events047.List do
				if def.chain then
					chains += 1
				else
					district += 1
				end
			end
			expect(district).toBe(40)
			expect(chains).toBe(12)
			local ids = Rules.allVariantIds()
			expect(#ids).toBe(80)
			local seen: { [string]: boolean } = {}
			for _, id in ids do
				expect(seen[id] == nil).toBe(true)
				seen[id] = true
			end
		end)

		it("existing variants normalize EVn:<region> to EVn.<region> and match the running catalog", function()
			local catalogKeys: { [string]: boolean } = {}
			for _, event in catalogEvents do
				for _, variant in event.variants do
					catalogKeys[`{event.id}:{variant.region}`] = true
				end
			end
			local count = 0
			for _, row in Events047.Existing do
				expect(Rules.runtimeId(row.source)).toBe(row.runtime)
				expect(string.find(row.runtime, "^EV%d+%.[HSMA]$") ~= nil).toBe(true)
				expect(catalogKeys[row.source]).toBe(true)
				expect(Events047.ById[row.runtime]).toBeNil() -- never a duplicate definition
				-- the legacy scheduler definition of that event exists (EV01..EV14)
				local code = string.format("EV%02d", tonumber(string.match(row.event, "%d+")) :: number)
				local found = false
				for _, def in Events.List do
					found = found or def.code == code
				end
				expect(found).toBe(true)
				count += 1
			end
			expect(count).toBe(28)
			expect(Rules.runtimeId("GDE.Event.H.D01")).toBeNil()
			expect(Rules.runtimeId("EV1:X")).toBeNil()
		end)

		it("every phase has a site in its region, a target and one of the eight verbs; each kind appears", function()
			local verbs: { [string]: boolean } = {}
			for _, verb in Rules.Verbs do
				verbs[verb] = true
				expect(Tuning.BaseRequired[verb] ~= nil).toBe(true)
			end
			for _, def in Events047.List do
				expect(#def.phases >= 2).toBe(true)
				local kindSeen = def.chain
				for _, phase in def.phases do
					expect(verbs[phase.verb]).toBe(true)
					local district = Rules.siteDistrict(phase.site)
					expect(district ~= nil and string.sub(district, 1, 1) == def.region).toBe(true)
					expect(type(phase.target) == "string" and #phase.target > 0).toBe(true)
					expect(#phase.objective > 0).toBe(true)
					kindSeen = kindSeen or phase.verb == def.kind
				end
				expect(`{def.id} {kindSeen}`).toBe(`{def.id} true`)
				expect(def.seconds >= 300).toBe(true)
			end
		end)

		it("reward pools exist, every encounter is its named same-region runtime type (no stand-in)", function()
			local Guards = Runtime.require(Shared .. "Config/Guards")
			local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
			for _, def in Events047.List do
				expect(LootTables.DistrictPools[def.rewardPool] ~= nil).toBe(true)
				if not def.chain then
					-- 0.47 E seams (OB-E-08): the candidate itself, never a pressure / habitat stand-in
					expect(def.encounter.enemy).toBe(def.encounter.candidate)
					local catalog = enemyById[def.encounter.enemy]
					if catalog then
						expect(catalog.region).toBe(def.region)
						expect(def.encounter.source).toBe("catalog")
					else
						expect(def.encounter.source).toBe("enemies047")
						expect(Guards[def.encounter.enemy] ~= nil and Guards[def.encounter.enemy].enemy047).toBe(true)
						expect(Enemies047.ById[def.encounter.enemy].region).toBe(def.region)
					end
				end
			end
		end)

		it("anomaly triggers name their region's anomaly weather; the flag is off by default", function()
			for _, def in Events047.List do
				if def.trigger == "anomaly" then
					expect(Rules.anomalyWeather(def.region, def.anomaly) ~= nil).toBe(true)
				end
			end
			expect(Features.Flags.WorldEvents047.default).toBe(false)
		end)
	end)

	describe("0.47 E03 | scheduling and chains", function()
		it("district events join the Minor track, chains the Major track, per region", function()
			for _, region in { "H", "S", "M", "A" } do
				local minor, major = 0, 0
				for _, def in Rules.schedulerDefs(region) do
					expect(def.enabled).toBe(true)
					if def.size == "Minor" then
						minor += 1
					else
						major += 1
						expect(def.minutes.min).toBe(25)
					end
				end
				expect(minor).toBe(10)
				expect(major).toBe(3)
			end
		end)

		it(
			"a chain starts only after BOTH predecessors resolved (success or failure); a start consumes them",
			function()
				for _, chain in Events047.List do
					if chain.chain then
						expect(#chain.predecessors).toBe(2)
						local ctx = emptyCtx()
						expect((Rules.ready(chain, ctx))).toBe(false)
						for _, id in chain.predecessors do
							local pred = Events047.ById[id]
							expect(pred.region).toBe(chain.region)
							expect(pred.chain).toBe(false)
						end
						Rules.recordOutcome(ctx.history, chain.predecessors[1], "success", 10)
						expect((Rules.ready(chain, ctx))).toBe(false)
						-- 0.47 E seams (OB-E-10): a failed predecessor also resolves it
						Rules.recordOutcome(ctx.history, chain.predecessors[2], "failure", 11)
						expect((Rules.ready(chain, ctx))).toBe(true)
						Rules.consume(ctx.history, chain)
						expect((Rules.ready(chain, ctx))).toBe(false)
					end
				end
			end
		)

		it("never a duplicate: a running event or a busy site blocks a start; anomaly needs its weather", function()
			local def = Events047.ById["GDE.Event.H.D02"]
			local ctx = emptyCtx()
			expect((Rules.ready(def, ctx))).toBe(true)
			ctx.running[def.id] = true
			expect((Rules.ready(def, ctx))).toBe(false)
			ctx.running = {}
			ctx.busySites[def.phases[2].site] = true
			expect((Rules.ready(def, ctx))).toBe(false)
			local anomaly = Events047.ById["GDE.Event.H.D01"]
			expect(anomaly.trigger).toBe("anomaly")
			local weather = Rules.anomalyWeather("H", anomaly.anomaly)
			local c2 = emptyCtx()
			expect((Rules.ready(anomaly, c2))).toBe(false)
			c2.weather = weather
			expect((Rules.ready(anomaly, c2))).toBe(true)
		end)

		it("EventScheduler.resolve keeps ready events, substitutes within the slot, else leaves it empty", function()
			local defs = Rules.schedulerDefs("H")
			local chainId = "GDE.Event.H.Chain.1"
			local slot = { id = `{chainId}:1:1`, eventId = chainId, size = "Major", startsAt = 100, endsAt = 1600 }
			local rng = Runtime.Random.new(4)
			-- planned and ready: unchanged
			local same = EventScheduler.resolve(slot, defs, function()
				return true
			end, rng)
			expect(same).toBe(slot)
			-- not ready and nothing else ready: no fake event
			expect(EventScheduler.resolve(slot, defs, function()
				return false
			end, rng)).toBeNil()
			-- not ready: another ready Major that fits replaces it, never past the slot
			local sub = EventScheduler.resolve(slot, defs, function(def: any)
				return def.id ~= chainId
			end, rng)
			expect(sub ~= nil).toBe(true)
			expect(sub.eventId ~= chainId).toBe(true)
			expect(sub.size).toBe("Major")
			expect(sub.startsAt).toBe(100)
			expect(sub.endsAt <= 1600).toBe(true)
			-- a Minor slot shorter than every substitute stays empty
			local short = { id = "x", eventId = "GDE.Event.H.D01", size = "Minor", startsAt = 0, endsAt = 60 }
			expect(EventScheduler.resolve(short, defs, function(def: any)
				return def.id ~= "GDE.Event.H.D01"
			end, rng)).toBeNil()
		end)

		it("with resolve, two majors never overlap over a 12 h plan", function()
			local defs = Rules.schedulerDefs("S")
			for _, def in Events.List do
				local copy = table.clone(def)
				copy.enabled = true
				table.insert(defs, copy)
			end
			local plan = EventScheduler.plan(11, 0, 12 * 3600, defs)
			local rng = Runtime.Random.new(2)
			local lastEnd = -1
			local majors = 0
			for _, planned in plan do
				local resolved = EventScheduler.resolve(planned, defs, function(def: any)
					return string.find(def.id, "Chain", 1, true) == nil -- chains locked
				end, rng)
				if resolved and resolved.size == "Major" then
					majors += 1
					expect(resolved.startsAt >= lastEnd).toBe(true)
					lastEnd = resolved.endsAt
				end
			end
			expect(majors > 0).toBe(true)
		end)
	end)

	describe("0.47 E03 | instance state machine", function()
		it("verified commits advance phases to success; the route is restored, then cleanup ends it", function()
			local def = Events047.ById["GDE.Event.H.D03"]
			local inst = Rules.start(def, "g1", 0, def.seconds, 1)
			expect(inst.state).toBe("Active")
			expect(inst.required).toBe(Rules.required(def.phases[1].verb, 1))
			completeAll(inst, 42, 10)
			expect(inst.state).toBe("Succeeded")
			local effects = Rules.aftermath(inst)
			expect(#effects).toBe(1)
			expect(effects[1].state).toBe("Restored")
			expect(effects[1].district).toBe("H.D03")
			expect(effects[1].seconds).toBe(Tuning.RouteRestoredSeconds)
			expect(Rules.tick(inst, 10 + Tuning.RouteRestoredSeconds - 1, 1)).toBeNil()
			expect(Rules.tick(inst, 10 + Tuning.RouteRestoredSeconds, 1)).toBe("ended")
			expect(inst.state).toBe("Ended")
		end)

		it(
			"timeout fails with a marked hazard for HazardSeconds; a chain's hazard stays in its second district",
			function()
				local def = Events047.ById["GDE.Event.S.D04"]
				local inst = Rules.start(def, "g2", 0, 100, 1)
				expect(Rules.tick(inst, 99, 1)).toBeNil()
				expect(Rules.tick(inst, 100, 1)).toBe("failure")
				expect(inst.reason).toBe("timeout")
				local effects = Rules.aftermath(inst)
				expect(#effects).toBe(1)
				expect(effects[1].state).toBe("Hazard")
				expect(effects[1].seconds).toBe(Tuning.HazardSeconds)
				expect(Rules.tick(inst, 100 + Tuning.HazardSeconds, 1)).toBe("ended")
				local chain = Events047.ById["GDE.Event.H.Chain.1"]
				local c = Rules.start(chain, "g3", 0, 50, 1)
				Rules.tick(c, 50, 1)
				local ce = Rules.aftermath(c)
				expect(ce[1].district).toBe(Rules.siteDistrict(chain.phases[2].site))
				-- a chain success restores both districts
				local ok = Rules.start(chain, "g4", 0, chain.seconds, 1)
				completeAll(ok, 7, 5)
				expect(#Rules.aftermath(ok)).toBe(2)
			end
		)

		it("an empty server fails after the grace and cleans up at once; close() stops without aftermath", function()
			local def = Events047.ById["GDE.Event.M.D01"]
			local inst = Rules.start(def, "g5", 0, def.seconds, 1)
			expect(Rules.tick(inst, 5, 0)).toBeNil()
			expect(Rules.tick(inst, 6, 1)).toBeNil() -- someone came back: the grace restarts
			expect(Rules.tick(inst, 7, 0)).toBeNil()
			expect(Rules.tick(inst, 7 + Tuning.EmptyGraceSeconds, 0)).toBe("failure")
			expect(inst.reason).toBe("empty")
			expect(#Rules.aftermath(inst)).toBe(0)
			expect(Rules.tick(inst, 8 + Tuning.EmptyGraceSeconds, 0)).toBe("ended")
			local closing = Rules.start(def, "g6", 0, def.seconds, 1)
			Rules.commit(closing, 9, 1, "t1:1", 3)
			expect(Rules.close(closing, 4)).toBe(true)
			expect(closing.reason).toBe("closed")
			expect(#Rules.aftermath(closing)).toBe(0)
			expect(Rules.commit(closing, 9, 1, "t1:2", 5)).toBe(false) -- stopped: no new credit
			local ids, rewarded = Rules.settle(closing)
			expect(#ids).toBe(1) -- the committed contribution still settles
			expect(rewarded).toBe(false)
		end)
	end)

	describe("0.47 E03 | contribution and settlement", function()
		it("settles once per eligible participant per instance, reward only on success", function()
			local def = Events047.ById["GDE.Event.H.D05"]
			local inst = Rules.start(def, "g7", 0, def.seconds, 2)
			expect(#(Rules.settle(inst))).toBe(0) -- still active: nothing yet
			local phase = inst.phase
			Rules.commit(inst, 5, phase, "t:a", 1)
			Rules.commit(inst, 3, phase, "t:b", 1)
			completeAll(inst, 5, 2)
			local ids, rewarded = Rules.settle(inst)
			expect(#ids).toBe(2)
			expect(ids[1]).toBe(3)
			expect(ids[2]).toBe(5) -- several actions, one entry
			expect(rewarded).toBe(true)
			local again = Rules.settle(inst)
			expect(#again).toBe(0)
			local failed = Rules.start(def, "g8", 0, 10, 1)
			Rules.commit(failed, 8, 1, "t:a", 1)
			Rules.tick(failed, 10, 1)
			local fids, frewarded = Rules.settle(failed)
			expect(#fids).toBe(1)
			expect(frewarded).toBe(false) -- no false success reward
		end)

		it(
			"no idle credit: presence for the whole event gives nothing; repeats and stale phases never count",
			function()
				local def = Events047.ById["GDE.Event.H.D04"]
				local inst = Rules.start(def, "g9", 0, def.seconds, 1)
				for t = 1, def.seconds do
					Rules.tick(inst, t, 3)
				end
				expect(inst.state).toBe("Failed")
				local ids = Rules.settle(inst)
				expect(#ids).toBe(0)
				local b = Rules.start(Events047.ById["GDE.Event.H.D02"], "g10", 0, def.seconds, 1)
				expect(Rules.commit(b, 1, 1, "marker:1", 1)).toBe(true) -- H.D02 opens with traversal
				expect(Rules.commit(b, 2, 1, "marker:1", 1)).toBe(false) -- each target once
				expect(Rules.commit(b, 1, 2, "y", 1)).toBe(false) -- not the current phase
				expect(Rules.commit(b, 0, 1, "marker:2", 1)).toBe(false)
				expect(Rules.commit(b, 1, 1, "marker:2", def.seconds)).toBe(false) -- after the end
				expect(Rules.commit(b, 1, 1, "marker:2", 2)).toBe(true)
			end
		)

		it("traversal markers count only in order; investigation lockout; purification needs two passes", function()
			local trav = Events047.ById["GDE.Event.H.D04"]
			local i = Rules.start(trav, "g11", 0, trav.seconds, 1)
			-- find the traversal phase and move to it
			local tphase = 0
			for k, phase in trav.phases do
				if phase.verb == "traversal" and tphase == 0 then
					tphase = k
				end
			end
			expect(tphase > 0).toBe(true)
			while i.phase < tphase do
				completePhase(i, 1, 1)
			end
			expect(Rules.commit(i, 1, tphase, "marker:2", 2)).toBe(false)
			expect(Rules.commit(i, 1, tphase, "marker:1", 2)).toBe(true)
			expect(Rules.commit(i, 1, tphase, "marker:3", 2)).toBe(false)
			expect(Rules.commit(i, 1, tphase, "marker:2", 2)).toBe(true)

			expect(Rules.lockedOut(i, 1, 3)).toBe(false)
			Rules.wrong(i, 1, 3)
			expect(Rules.lockedOut(i, 1, 3 + Tuning.WrongInspectLockout - 1)).toBe(true)
			expect(Rules.lockedOut(i, 1, 3 + Tuning.WrongInspectLockout)).toBe(false)

			local pur = Events047.ById["GDE.Event.H.D08"]
			local p = Rules.start(pur, "g12", 0, pur.seconds, 1)
			while pur.phases[p.phase].verb ~= "purification" do
				completePhase(p, 1, 1)
			end
			local before = p.done
			local ok1, _, stage1 = Rules.purifyPass(p, 4, p.phase, "node:1", 10)
			expect(ok1).toBe(true)
			expect(stage1).toBe("first")
			expect(p.done).toBe(before) -- contribution recorded, no progress yet
			expect(p.contributions[4]).toBe(1)
			expect((Rules.purifyPass(p, 4, p.phase, "node:1", 10 + Tuning.PurifyGap - 1))).toBe(false)
			local ok2, _, stage2 = Rules.purifyPass(p, 6, p.phase, "node:1", 10 + Tuning.PurifyGap)
			expect(ok2).toBe(true)
			expect(stage2).toBe("clean")
			expect(p.done).toBe(before + 1)
			expect((Rules.purifyPass(p, 6, p.phase, "node:1", 30))).toBe(false)
		end)

		it("quiet-server scaling: solo needs the base count; more players need more, capped", function()
			for verb, base in Tuning.BaseRequired do
				expect(Rules.required(verb, 1)).toBe(base)
				expect(Rules.required(verb, 0)).toBe(base)
				local many = Rules.required(verb, 20)
				expect(many <= base * Tuning.MaxScale).toBe(true)
				if verb == "investigation" or verb == "escort" then
					expect(many).toBe(base)
				else
					expect(many > base).toBe(true)
				end
			end
			-- a phase's count is fixed at its start; solo can finish every event
			for _, def in Events047.List do
				local inst = Rules.start(def, "solo", 0, def.seconds, 1)
				completeAll(inst, 1, 1)
				expect(inst.state).toBe("Succeeded")
			end
		end)

		it("the reward rolls the event's district pool through the existing loot path", function()
			local rng = Runtime.Random.new(9)
			local seen = 0
			for _, def in Events047.List do
				local id = EventReward.roll(def.rewardPool, rng, 1)
				if id then
					expect(Items[id] ~= nil).toBe(true)
					seen += 1
				end
			end
			expect(seen >= 40).toBe(true) -- RewardAttempts rolls: almost always an item
			local all = EventReward.forAll("GDE.Pool.H.D01.Work", { 1, 2, 3 }, rng, 1)
			for key in all do
				expect(key == "1" or key == "2" or key == "3").toBe(true)
			end
			expect(EventReward.roll("GDE.Pool.Nope", rng, 1)).toBeNil()
		end)
	end)
end
