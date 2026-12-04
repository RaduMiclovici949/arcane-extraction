--!strict
-- 0.47 E seams pass: the cross-lane obligations OB-E-02 / 04 / 05 / 06 / 08 /
-- 10 / 11 / 12 (docs/audits/0.47/OBLIGATIONS.md). Design note and Studio
-- script: docs/audits/0.47/E/SEAMS.md.

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox") :: any

local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Random = Runtime.Random
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local World = Runtime.require(Shared .. "Config/World")
	local Caravans = Runtime.require(Shared .. "Config/Caravans047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Bosses047 = Runtime.require(Shared .. "Config/Bosses047")
	local BossPools = Runtime.require(Shared .. "Config/BossPools")
	local Bestiary = Runtime.require(Shared .. "Config/Bestiary047")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Quests047 = Runtime.require(Shared .. "Config/Quests047")
	local Wildlife = Runtime.require(Shared .. "Config/Wildlife047")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local DistrictEvents = Runtime.require(Shared .. "Util/DistrictEvents047")
	local QuestRules = Runtime.require(Shared .. "Util/QuestRules047")
	local WildlifeRules = Runtime.require(Shared .. "Util/Wildlife047")
	local Details = Runtime.require(Shared .. "Util/GrimoireDetails")
	local EventLink = Runtime.require(Server .. "Util/EventLink047")
	local BossRules = Runtime.require(Server .. "Util/BossRules047")
	local BossJackpot = Runtime.require(Server .. "Util/BossJackpot")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")

	local function read(path: string): string
		return fs.readFile(path)
	end
	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end
	local INHERITED = { "H.B1", "H.B2", "S.B1", "S.B2", "M.B1", "M.B2", "A.B1", "A.B2" }

	describe("0.47 E seams | OB-E-02 event lifecycle wiring", function()
		it("escorts, hazards and wandering bosses name live events of their region", function()
			for _, caravan in Caravans.List do
				local def = Events047.ById[caravan.escortEvent]
				expect(def ~= nil and def.chain and def.region == caravan.region).toBe(true)
				expect(table.find(EventLink.Escort[caravan.escortEvent], caravan.id) ~= nil).toBe(true)
			end
			local contracts = 0
			for eventId, ids in EventLink.Hazards do
				expect(Events047.ById[eventId] ~= nil).toBe(true)
				contracts += #ids
			end
			expect(contracts).toBe(#Hazards.List)
			expect(contracts).toBe(16)
			local variants = 0
			for eventId, variantId in EventLink.Wander do
				local def = Events047.ById[eventId]
				expect(def ~= nil and def.chain).toBe(true)
				expect(def.region).toBe(Bosses047.WanderingById[variantId].region)
				variants += 1
			end
			expect(variants).toBe(4)
		end)

		it("lifecycle states map to start / stop / escort result / wander", function()
			local hazardEvent = Hazards.List[1].event
			expect(EventLink.actions(hazardEvent, "started").hazard).toBe("start")
			expect(EventLink.actions(hazardEvent, "phase").hazard).toBeNil()
			expect(EventLink.actions(hazardEvent, "success").hazard).toBe("stop")
			-- a failure keeps the hazard through the failure aftermath ("remains temporarily")
			expect(EventLink.actions(hazardEvent, "failure").hazard).toBeNil()
			expect(EventLink.actions(hazardEvent, "ended").hazard).toBe("stop")
			local escort = Caravans.List[1].escortEvent
			expect(EventLink.actions(escort, "success").escortResult).toBe(true)
			expect(EventLink.actions(escort, "failure").escortResult).toBe(false)
			expect(EventLink.actions(escort, "started").escortResult).toBeNil()
			expect(EventLink.actions("GDE.Event.H.Chain.2", "started").wander).toBe("GDE.Wandering.H")
			expect(EventLink.actions("GDE.Event.H.Chain.2", "phase").wander).toBeNil()
			expect(next(EventLink.actions("GDE.Event.H.D02", "started")) == nil).toBe(
				EventLink.Hazards["GDE.Event.H.D02"] == nil
			)
			-- the escort ends when the wagon reaches its last stop: an outcome can still land
			expect(EventLink.escortEndsAt(1000)).toBe(1000 - Caravans.DwellSeconds)
			local tripSeconds = 5 * Caravans.DwellSeconds + 4 * Caravans.LegSeconds
			expect(EventLink.escortEndsAt(tripSeconds) > 0).toBe(true)
			expect(EventLink.hazardEndsAt(hazardEvent, 100)).toBe(
				100 + Events047.ById[hazardEvent].seconds + World.DistrictEvents.HazardSeconds
			)
		end)

		it("the wiring lives in ONE Map service with optional dependencies, not in the lanes", function()
			local link = read("src/server/Services/Map/EventLinkService047.luau")
			for _, needle in
				{
					"OptionalDependencies",
					"WorldService:OnEvent047(onEvent)",
					"CaravanService:OnDeparture(onDeparture)",
					"WorldService:StartEvent047(",
					"NaturalHazardService:StartForEvent(",
					"NaturalHazardService:StopForEvent(",
					"CaravanService:OnEscortResult(",
					"EncounterService:TryStartWandering(",
				}
			do
				expect(`{needle} {has(link, needle)}`).toBe(`{needle} true`)
			end
			for _, lane in
				{
					"src/server/Services/Map/CaravanService.luau",
					"src/server/Services/Map/NaturalHazardService.luau",
					"src/server/Services/Map/EncounterService.luau",
					"src/server/Util/DistrictEventField047.luau",
				}
			do
				expect(`{lane} {has(read(lane), "OnEvent047(")}`).toBe(`{lane} false`)
			end
			-- StartEvent047 applies the scheduler's ready() rule (no force)
			local world = read("src/server/Services/Map/WorldService.luau")
			expect(has(world, "return start047(def, endsAt or (os.time() + def.seconds))")).toBe(true)
			expect(has(read("src/server/Services/Map/CaravanService.luau"), "endsAt = entry.trip.endsAt")).toBe(true)
		end)
	end)

	describe("0.47 E seams | OB-E-10 chain start = predecessors resolved, outcome state", function()
		it("a chain opens after a FAILED predecessor and its phase carries the failure", function()
			local chain = Events047.ById["GDE.Event.H.Chain.1"]
			local history = {}
			local ctx = { history = history, running = {}, busySites = {}, weather = nil }
			DistrictEvents.recordOutcome(history, chain.predecessors[1], "success", 1)
			expect((DistrictEvents.ready(chain, ctx))).toBe(false)
			DistrictEvents.recordOutcome(history, chain.predecessors[2], "failure", 2)
			expect((DistrictEvents.ready(chain, ctx))).toBe(true)
			local origins = DistrictEvents.origins(chain, history)
			expect(table.concat(origins, ",")).toBe("success,failure")
			local inst = DistrictEvents.start(chain, "g", 10, 2000, 1, origins)
			local base1 = DistrictEvents.required(chain.phases[1].verb, 1)
			local base2 = DistrictEvents.required(chain.phases[2].verb, 1)
			expect(inst.required).toBe(base1)
			for k = 1, inst.required do
				local key = if chain.phases[1].verb == "traversal" then `marker:{k}` else `t1:{k}`
				expect((DistrictEvents.commit(inst, 7, 1, key, 11))).toBe(true)
			end
			expect(inst.phase).toBe(2)
			expect(inst.required).toBe(base2 + World.DistrictEvents.ChainFailedExtra)
			DistrictEvents.consume(history, chain)
			expect((DistrictEvents.ready(chain, ctx))).toBe(false)
		end)

		it("a chain after two successes keeps the base counts; district events have no origins", function()
			local chain = Events047.ById["GDE.Event.S.Chain.2"]
			local history = {}
			DistrictEvents.recordOutcome(history, chain.predecessors[1], "success", 1)
			DistrictEvents.recordOutcome(history, chain.predecessors[2], "success", 2)
			local origins = DistrictEvents.origins(chain, history)
			expect(table.concat(origins, ",")).toBe("success,success")
			local inst = DistrictEvents.start(chain, "g", 10, 2000, 1, origins)
			expect(inst.required).toBe(DistrictEvents.required(chain.phases[1].verb, 1))
			expect(DistrictEvents.origins(Events047.ById["GDE.Event.H.D02"], history)).toBeNil()
			-- the runtime reads the origins before consuming them, and shows them
			local field = read("src/server/Util/DistrictEventField047.luau")
			expect(has(field, "hooks.origins(def)")).toBe(true)
			expect(has(field, 'folder:SetAttribute("Origins"')).toBe(true)
			expect(has(read("src/server/Services/Map/WorldService.luau"), "DistrictEvents.origins(def, history047)")).toBe(
				true
			)
		end)
	end)

	describe("0.47 E seams | OB-E-08 event encounters bind their named enemy", function()
		it("every candidate encounter is its own runtime type; no pressure / habitat stand-in", function()
			local source = read("src/shared/Config/Events047.luau")
			expect(has(source, "region-pressure")).toBe(false)
			expect(has(source, "bestiary-habitat")).toBe(false)
			local named = 0
			for _, def in Events047.List do
				if def.encounter then
					expect(def.encounter.enemy).toBe(def.encounter.candidate)
					if string.sub(def.encounter.candidate, 1, 10) == "GDE.Enemy." then
						expect(Guards[def.encounter.candidate] ~= nil).toBe(true)
						named += 1
					else
						expect(Catalog.Enemies[def.encounter.candidate] ~= nil).toBe(true)
					end
				end
			end
			expect(named).toBe(32)
			expect(
				-- 0.47 E closure (OB-E-14): the rule moved to Util/DefenseBinding047
				has(read("src/server/Util/DefenseBinding047.luau"), "if encounter and Guards[encounter.enemy] then")
			).toBe(true)
		end)
	end)

	describe("0.47 E seams | OB-E-04 quest finale branches have runtime types", function()
		it("every defeat mechanic resolves to a Guards type or a permanent boss; none left as a seam", function()
			local bossBranches = 0
			for _, def in Quests047.List do
				for _, seam in def.seams or {} do
					expect(has(seam, "no runtime enemy")).toBe(false)
				end
				for _, step in def.steps do
					for _, m in step.branches or { step } do
						expect(m.seam).toBeNil()
						if m.kind == "defeat" then
							if m.boss then
								bossBranches += 1
								expect(Bosses047.ById[m.enemyType] ~= nil).toBe(true)
								expect(m.enemyType).toBe(m.encounter)
							else
								expect(`{m.enemyType} {Guards[m.enemyType] ~= nil}`).toBe(`{m.enemyType} true`)
							end
						end
					end
				end
			end
			expect(bossBranches).toBe(6)
		end)

		it("a boss branch is offered only with Bosses047; every finale keeps a branch either way", function()
			for _, def in Quests047.List do
				for _, step in def.steps do
					if step.kind == "branch" then
						local off = QuestRules.branches(def, step, { bosses047 = false })
						local on = QuestRules.branches(def, step, { bosses047 = true })
						expect(#off >= 1).toBe(true)
						expect(#on).toBe(#step.branches)
						for _, branch in off do
							expect(branch.boss).toBeNil()
						end
					end
				end
			end
			local quest = read("src/server/Services/Map/DistrictQuestService.luau")
			expect(has(quest, "EncounterService:OnSucceeded(onBossDefeated)")).toBe(true)
			expect(
				has(
					read("src/server/Services/Map/EncounterService.luau"),
					"task.spawn(callback, eligible, entry.def.id)"
				)
			).toBe(true)
			expect(
				has(
					read("src/server/Services/Common/QuestService.luau"),
					'bosses047 = FeatureFlags.isEnabled("Bosses047")'
				)
			).toBe(true)
		end)
	end)

	describe("0.47 E seams | OB-E-05 wildlife", function()
		it("OB-E-13: all 32 wildlife habitats are built sites, each a Bestiary entry (v4 / 135)", function()
			for _, creature in Wildlife.List do
				expect(`{creature.id} {Exploration.SiteById[creature.habitat] ~= nil}`).toBe(`{creature.id} true`)
				expect(Grimoire.ChapterOf[`Enemy:{creature.id}`]).toBe("Bestiary")
			end
			expect(Grimoire.ById.Bestiary.version).toBeAtLeast(4)
			expect(Grimoire.ById.Bestiary.size).toBeAtLeast(135)
		end)
		it("32 non-damaging creatures: bible ids, four behaviors, observation anchors, rare variants", function()
			expect(#Wildlife.List).toBe(32)
			local behaviors: { [string]: number } = {}
			for _, creature in Wildlife.List do
				expect(creature.noDamage).toBe(true)
				expect(creature.anchor).toBe(creature.id .. ".observe")
				expect(string.sub(creature.habitat, 1, 14)).toBe(`GDE.Site.{creature.district}`)
				expect(Wildlife.Variants[creature.rare] ~= nil).toBe(true)
				expect(Strings.en[`Wildlife.Variant.{creature.rare}`] ~= nil).toBe(true)
				behaviors[creature.behavior] = (behaviors[creature.behavior] or 0) + 1
			end
			for _, kind in { "flee", "shy", "path", "anomaly" } do
				expect(behaviors[kind]).toBe(8)
			end
			-- no damage path at all: no humanoid, no combat, no enemy registration
			local service = read("src/server/Services/Map/WildlifeService.luau")
			for _, needle in
				{ "ApplyDamage", "CombatService", "AIService", 'Instance.new("Humanoid")', "MapTags.Guard" }
			do
				expect(`{needle} {has(service, needle)}`).toBe(`{needle} false`)
			end
		end)

		it("homes stand at the authored habitat site; an absent site fails closed (no fallback)", function()
			local placed, missing = 0, 0
			for _, creature in Wildlife.List do
				local site = Exploration.SiteById[creature.habitat]
				local home = WildlifeRules.home(creature)
				if site then
					placed += 1
					expect(home ~= nil).toBe(true)
					local flat = Vector3.new((home :: Vector3).X - site.at.X, 0, (home :: Vector3).Z - site.at.Z)
					-- outside the site footprint, within a short walk of its door
					expect(flat.Magnitude > site.size.Z / 2).toBe(true)
					expect(flat.Magnitude < site.size.Z / 2 + 40).toBe(true)
					expect(WildlifeRules.observeSpot(creature) ~= nil).toBe(true)
				else
					missing += 1
					expect(home).toBeNil()
					expect(WildlifeRules.observeSpot(creature)).toBeNil()
				end
			end
			expect(placed + missing).toBe(32)
			expect(placed >= 14).toBe(true)
			expect(has(read("src/server/Services/Map/WildlifeService.luau"), "fails closed")).toBe(true)
		end)

		it("behaviors: flee from a fast approach, shy, path loop, hidden in the anomaly weather", function()
			expect(WildlifeRules.scares("flee", 5, 30)).toBe(true)
			expect(WildlifeRules.scares("flee", 5, 4)).toBe(false) -- a slow approach is fine
			expect(WildlifeRules.scares("shy", 5, 30)).toBe(false)
			local away = WildlifeRules.fleeTo(Vector3.zero, Vector3.new(-5, 0, 0))
			expect(away.X > 0).toBe(true)
			local shy, anomaly
			for _, creature in Wildlife.List do
				if creature.behavior == "shy" then
					shy = creature
				elseif creature.behavior == "anomaly" and creature.region == "H" then
					anomaly = creature
				end
			end
			expect(WildlifeRules.hidden(shy, 3, nil)).toBe(true)
			expect(WildlifeRules.hidden(shy, 20, nil)).toBe(false)
			local weather = DistrictEvents.anomalyWeather("H", nil)
			expect(WildlifeRules.hidden(anomaly, 50, weather)).toBe(true)
			expect(WildlifeRules.hidden(anomaly, 50, "Clear")).toBe(false)
			local a, b = WildlifeRules.pathPoint(Vector3.zero, 1), WildlifeRules.pathPoint(Vector3.zero, 2)
			expect((a - b).Magnitude > 1).toBe(true)
			expect(WildlifeRules.rollRare(Random.new(1), true)).toBe(true)
		end)

		it("observation: visible and in range only; Bestiary credit once (one Grimoire entry)", function()
			expect(WildlifeRules.canObserve(true, 20)).toBe(true)
			expect(WildlifeRules.canObserve(false, 20)).toBe(false)
			expect(WildlifeRules.canObserve(true, Wildlife.ObserveRange + 1)).toBe(false)
			for _, creature in Wildlife.List do
				local key = WildlifeRules.entryKey(creature)
				local placed = Exploration.SiteById[creature.habitat] ~= nil
				expect(`{key} {Grimoire.ChapterOf[key]}`).toBe(`{key} {if placed then "Bestiary" else "nil"}`)
			end
			local service = read("src/server/Services/Map/WildlifeService.luau")
			expect(has(service, "GrimoireService:BestiaryObserved(player, entry.creature.id)")).toBe(true)
			expect(has(service, "GrimoireService:BestiaryVerified(player, entry.creature.id)")).toBe(true)
			expect(has(service, "Prompts.onTriggered(prompt, function(player)")).toBe(true)
			-- the page: habitat first, behavior and the rare variant once observed
			local key = "Enemy:GDE.Wildlife.H.1"
			expect(Details.title(key, "Catalogued")).toBe("Hearthmouse")
			local unknown = table.concat(Details.page(key, {}, {}).info, " | ")
			local seen = table.concat(Details.page(key, { [key] = true }, {}).info, " | ")
			expect(has(unknown, "Behavior")).toBe(false)
			expect(has(seen, "Behavior") and has(seen, "Ancient")).toBe(true)
		end)
	end)

	describe("0.47 E seams | OB-E-06 boss Bestiary entries live", function()
		it("all 16 boss entries are live Bestiary entries (v3) and EncounterService feeds them", function()
			local bosses = 0
			for _, entry in Bestiary.List do
				expect(entry.live).toBe(true)
				if entry.kind == "boss" then
					bosses += 1
					expect(Grimoire.ChapterOf[entry.key]).toBe("Bestiary")
				end
			end
			expect(bosses).toBe(16)
			local chapter = Grimoire.ById.Bestiary
			expect(chapter.version).toBeAtLeast(4)
			expect(chapter.size).toBe(#chapter.entries)
			local encounter = read("src/server/Services/Map/EncounterService.luau")
			expect(has(encounter, "GrimoireService:BestiaryObserved(player, def.id)")).toBe(true)
			expect(has(encounter, "GrimoireService:BestiaryVerified(player, entry.def.id)")).toBe(true)
			expect(has(encounter, "observed(info.source, entry.def)")).toBe(true)
		end)
	end)

	describe("0.47 E seams | OB-E-11 every permanent boss has a challenge", function()
		local HOOKED = {
			warning = true,
			hold = true,
			lure = true,
			turn = true,
			cover = true,
			match = true,
			sequence = true,
		}
		it("the 8 inherited bosses: three hooked verbs each; the 8 new: three mechanics", function()
			-- Util/AuthoredArena needs Players (not loadable here): read its stage table
			local source = read("src/server/Util/AuthoredArena.luau")
			for _, id in INHERITED do
				local escaped = string.gsub(id, "%.", "%%.")
				local body = string.match(source, `%["{escaped}"%] = encounter%((.-)%),\n`)
				expect(`{id} {body ~= nil}`).toBe(`{id} true`)
				local verbs = {}
				for verb in string.gmatch(body :: string, '{ "(%a+)"') do
					table.insert(verbs, verb)
				end
				expect(`{id} {#verbs}`).toBe(`{id} 3`)
				for phase, verb in verbs do
					expect(`{id}.{phase} {verb} {HOOKED[verb] == true}`).toBe(`{id}.{phase} {verb} true`)
				end
			end
			for _, boss in Bosses047.List do
				expect(#boss.phases).toBe(3)
				for _, phase in boss.phases do
					expect(phase.mechanic ~= nil).toBe(true)
				end
			end
			local arena = read("src/server/Util/AuthoredArena.luau")
			expect(has(arena, "hooks.mechanic(player, phase)")).toBe(true)
			expect(has(arena, "hooks.hit(player)")).toBe(true)
			local encounter = read("src/server/Services/Map/EncounterService.luau")
			expect(has(encounter, "bosses047On() and not def.variant and not def.quest and not event")).toBe(true)
			expect(has(encounter, "challengeHooks\n")).toBe(true)
		end)

		it("a solo receipt per phase without a hit passes; every challenge-only entry is reachable", function()
			local state = BossRules.newChallenge()
			for phase = 1, 3 do
				BossRules.recordMechanic(state, 1, phase)
			end
			BossRules.recordMechanic(state, 2, 1)
			BossRules.recordMechanic(state, 2, 2)
			BossRules.recordMechanic(state, 2, 3)
			BossRules.recordHit(state, 2)
			local passed = BossRules.challengers(state, { 1, 2 })
			expect(passed[1]).toBe(true)
			expect(passed[2]).toBeNil()
			local reachable = 0
			for _, pool in BossPools.Signature.List do
				local plain = BossJackpot.signatureWeights(pool.boss, false)
				local challenged = BossJackpot.signatureWeights(pool.boss, true)
				for _, entry in pool.entries do
					if entry.requiresChallenge then
						local function listed(list: { any }): boolean
							for _, row in list do
								if row.item == entry.item then
									return true
								end
							end
							return false
						end
						expect(`{pool.boss} {entry.excluded == nil and listed(challenged)}`).toBe(`{pool.boss} true`)
						expect(listed(plain)).toBe(false)
						reachable += 1
					end
				end
			end
			expect(reachable).toBe(16)
		end)
	end)

	describe("0.47 E seams | OB-E-12 live E sources are not sourcePending", function()
		it("the 112 boss items and the caravan stock with a template are Grimoire entries", function()
			local bossItems = 0
			local SpecialLoot = Runtime.require("ReplicatedStorage/Shared/Config/SpecialLoot047")
			for id, item in Items do
				-- the 16 Perfect Echoes are counted by tests/SpecialLoot047 (FA-0.47-05)
				if string.match(id, "^GDE%.Boss%.%d%d%d%d$") and not SpecialLoot.ById[id] then
					bossItems += 1
					expect(`{id} {item.sourcePending}`).toBe(`{id} nil`)
					expect(Grimoire.ChapterOf[id] ~= nil).toBe(true)
				end
			end
			expect(bossItems).toBe(112)
			local sold = 0
			for _, caravan in Caravans.List do
				for _, id in caravan.stock do
					local item = Items[id]
					if item then
						sold += 1
						expect(`{id} {item.sourcePending}`).toBe(`{id} nil`)
					end
				end
			end
			expect(sold >= 15).toBe(true)
			-- the version bumps (Chapter C rule), pinned
			expect(Grimoire.ById.Armory.version).toBeAtLeast(4)
			expect(Grimoire.ById.Artifacts.version).toBeAtLeast(6)
			expect(Grimoire.ById.Arcana.version).toBeAtLeast(6)
			for _, chapter in Grimoire.Chapters do
				expect(`{chapter.id} {#chapter.entries}`).toBe(`{chapter.id} {chapter.size}`)
			end
		end)
	end)
end
