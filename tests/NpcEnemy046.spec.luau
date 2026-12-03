--!strict
-- 0.46 WP16 NPC + enemy batch: WS.53 (visible states, telegraphs), WS.56
-- (ranks by tactics + hazard combos), FD42.14 (route networks, local
-- pathfinding, recovery), WS.28 (only NPCs near players simulate), WS.29
-- (danger response priority), GC.B.18 (hub bounty board), GC.B.23 (Watch
-- issued kit).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local V = Runtime.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Behavior = Runtime.require(Shared .. "Config/EnemyBehavior")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local Watch = Runtime.require(Shared .. "Config/Watch")
	local EnemyTactics = Runtime.require(Server .. "EnemyTactics")
	local RouteNetwork = Runtime.require(Server .. "RouteNetwork")
	local NpcSimulation = Runtime.require(Server .. "NpcSimulation")
	local DangerResponse = Runtime.require(Server .. "DangerResponse")
	local HubBounties = Runtime.require(Server .. "HubBounties")

	local function src(path: string): string
		return fs.readFile(path)
	end
	local function has(source: string, needle: string): boolean
		return string.find(source, needle, 1, true) ~= nil
	end

	describe("0.46 WP16 | WS.53 shared enemy state machine with visible states", function()
		it(
			"one priority order: telegraph > flee > retreat > cover > attack/chase > investigate > leash > idle",
			function()
				local S = EnemyTactics.state
				expect(S({ windingUp = true, hasTarget = true, diverted = true })).toBe("Telegraph")
				expect(S({ flees = true, threatened = true })).toBe("Flee")
				expect(S({ flees = true })).toBe("Idle")
				expect(S({ retreating = true, hasTarget = true })).toBe("Retreat")
				expect(S({ inCover = true, hasTarget = true })).toBe("Cover")
				expect(S({ hasTarget = true, inRange = true, diverted = true })).toBe("Attack")
				expect(S({ hasTarget = true })).toBe("Chase")
				expect(S({ diverted = true, awayFromPost = true })).toBe("Investigate")
				expect(S({ awayFromPost = true })).toBe("Leash")
				expect(S({})).toBe("Idle")
			end
		)
		it("every visible state has a glyph, a shape and a word (never colour alone)", function()
			local seen: { [string]: boolean } = {}
			for id, look in Behavior.States do
				if id ~= "Idle" then
					expect(look.icon ~= "").toBe(true)
					expect(look.label ~= "").toBe(true)
					expect(look.shape ~= nil).toBe(true)
					local key = `{look.icon}|{look.shape}`
					-- Chase and Attack share the "hunting" badge on purpose; the word differs
					if not seen[key] then
						seen[key] = true
					else
						expect(id == "Attack" or id == "Chase").toBe(true)
					end
				end
			end
			expect(Behavior.States.Investigate.icon).toBe("?")
			expect(Behavior.States.Chase.icon).toBe("!")
		end)
		it("every attack of every enemy has a telegraph window of at least the accessibility floor", function()
			for _, def in Guards do
				for _, kind in { "Melee", "Ranged", "Special" } do
					local tele = EnemyTactics.telegraph(def, kind)
					expect(tele.windup >= Behavior.MinWindup).toBe(true)
					expect(tele.radius > 0 or kind == "Melee").toBe(true)
				end
			end
			expect(EnemyTactics.telegraph(Guards.MineGolem, "Melee").windup).toBe(0.7)
			expect(EnemyTactics.telegraph({ attackRange = 5, telegraph = { windup = 0.05 } }, "Melee").windup).toBe(
				Behavior.MinWindup
			)
		end)
		it("a telegraphed hit lands only if the target stays in the marker", function()
			local def = { attackRange = 5 }
			local melee = EnemyTactics.telegraph(def, "Melee")
			local o = V.new(0, 0, 0)
			expect(EnemyTactics.landed("Melee", def, melee, o, o, V.new(6, 3, 0))).toBe(true) -- reach + grace, height ignored
			expect(EnemyTactics.landed("Melee", def, melee, o, o, V.new(7, 0, 0))).toBe(false)
			local ranged = EnemyTactics.telegraph(def, "Ranged")
			local marked = V.new(20, 0, 0)
			expect(EnemyTactics.landed("Ranged", def, ranged, o, marked, V.new(23, 0, 0))).toBe(true)
			expect(EnemyTactics.landed("Ranged", def, ranged, o, marked, V.new(20, 0, ranged.radius + 1))).toBe(false)
		end)
		it("AIService replicates the state and telegraphs every attack (server windup + client marker)", function()
			local ai = src("src/server/Services/Map/AIService.luau")
			expect(has(ai, 'guard.model:SetAttribute("AIState", state)')).toBe(true)
			expect(has(ai, "EnemyTactics.state(")).toBe(true)
			expect(has(ai, "task.delay(tele.windup")).toBe(true)
			for _, kind in { '"Melee"', '"Ranged"', '"Special"' } do
				expect(has(ai, `telegraphed(guard, {kind}`)).toBe(true)
			end
			-- no direct, untelegraphed hit calls left in think()
			local _, direct = string.gsub(ai, "Attacks%.melee%(", "")
			expect(direct).toBe(1)
			expect(has(src("src/server/Enemies/Attacks.luau"), 'Net.get("EnemyTelegraph")')).toBe(true)
			local client = src("src/client/Controllers/Map/EnemyIntentController.luau")
			expect(has(client, '"AIState"')).toBe(true)
			expect(has(client, 'Net.get("EnemyTelegraph").OnClientEvent')).toBe(true)
		end)
	end)

	describe("0.46 WP16 | WS.56 rank rises through tactics and hazard combos", function()
		it("ranks add tactics, filtered by what the enemy can do", function()
			local melee = { attackRange = 5, rank = 3 }
			local ranged = { attackRange = 40, attack = "Ranged", rank = 3 }
			expect(EnemyTactics.traits({ attackRange = 5 }).CallAllies).toBeNil()
			expect(EnemyTactics.traits({ attackRange = 5, rank = 2 }).CallAllies).toBe(true)
			expect(EnemyTactics.traits(melee).Flank).toBe(true)
			expect(EnemyTactics.traits(melee).Kite).toBeNil()
			expect(EnemyTactics.traits(ranged).Kite).toBe(true)
			expect(EnemyTactics.traits(ranged).Flank).toBeNil()
			expect(EnemyTactics.traits(ranged).Cover).toBeNil()
			expect(EnemyTactics.traits(ranged, true).Cover).toBe(true) -- elite spawn = one rank up
			expect(EnemyTactics.rankOf({ attackRange = 1, rank = 4 }, true)).toBe(#Behavior.Ranks)
			expect(next(EnemyTactics.traits(Guards.GoldenGoblin))).toBeNil() -- never attacks: no tactics
		end)
		it("higher ranks strictly add tactics (never only stats)", function()
			local previous = -1
			for _, rank in Behavior.Ranks do
				expect(#rank.traits > previous).toBe(true)
				previous = #rank.traits
				for _, trait in rank.traits do
					expect(Behavior.TraitAttacks[trait] ~= nil).toBe(true)
				end
			end
		end)
		it("every enemy's rank, hazard and combo data resolves", function()
			for name, def in Guards do
				local rank = def.rank or 1
				expect(rank >= 1 and rank <= #Behavior.Ranks).toBe(true)
				if def.hazard then
					expect(Behavior.Hazards[def.hazard.kind] ~= nil).toBe(true)
					-- a hazard only matters with the Hazard trait
					expect(EnemyTactics.traits(def).Hazard).toBe(true)
					if def.hazard.on == "Bomb" then
						expect(def.bomb ~= nil).toBe(true)
					elseif def.hazard.on == "Special" then
						expect(def.hex ~= nil or def.entangle ~= nil).toBe(true)
					end
				end
				expect(name ~= "").toBe(true)
			end
			for _, hazard in Behavior.Hazards do
				expect(hazard.status == nil or Statuses[hazard.status] ~= nil).toBe(true)
			end
			for _, combo in Behavior.Combos do
				expect(Behavior.Hazards[combo.hazard] ~= nil).toBe(true)
				expect(combo.status == nil or Statuses[combo.status] ~= nil).toBe(true)
				expect(combo.damage ~= nil or combo.status ~= nil).toBe(true)
			end
		end)
		it("combos compose across enemies: the Chief's embers + the Brute's knockback = Scorched", function()
			expect(Guards.BanditChief.hazard.kind).toBe("Embers")
			expect(EnemyTactics.traits(Guards.BanditBrute).Combo).toBe(true)
			local zones = { { kind = "Embers", position = V.new(0, 0, 0), radius = 7, endsAt = 10 } }
			local kinds = EnemyTactics.hazardKindsAt(zones, V.new(3, 2, 0), 5)
			local trigger = EnemyTactics.trigger("Melee", Guards.BanditBrute.knockback)
			expect(trigger).toBe("Knockback")
			expect(EnemyTactics.combo(kinds, trigger).id).toBe("Scorched")
			expect(#EnemyTactics.hazardKindsAt(zones, V.new(3, 0, 0), 11)).toBe(0) -- expired
			expect(EnemyTactics.combo({ "Mire" }, "Ranged").id).toBe("Pinned")
			expect(EnemyTactics.combo({}, "Ranged")).toBeNil()
			expect(EnemyTactics.trigger("Melee", nil)).toBe("Melee")
		end)
		it("tactics move to sensible spots", function()
			local enemy, target = V.new(10, 0, 0), V.new(0, 0, 0)
			local p = EnemyTactics.flankPoint(enemy, target, 1, 90, 4)
			expect((p - target).Magnitude).toBeNear(4, 0.01)
			expect(math.abs(p.Z)).toBeNear(4, 0.01) -- swung to the side
			expect(EnemyTactics.rangedMove(5, 40, false)).toBe("Back")
			expect(EnemyTactics.rangedMove(39, 40, false)).toBe("Forward")
			expect(EnemyTactics.rangedMove(25, 40, false)).toBe("Hold")
			expect(EnemyTactics.rangedMove(25, 40, true)).toBe("Strafe")
			local s = EnemyTactics.strafePoint(enemy, target, 1, 8)
			expect((s - enemy).Magnitude).toBeNear(8, 0.01)
			local spots = EnemyTactics.coverCandidates(enemy, target, 10, 8)
			expect(#spots).toBe(8)
			expect((spots[1] - target).Magnitude >= (spots[8] - target).Magnitude).toBe(true)
			local traits = { RetreatHeal = true, Cover = true }
			expect(EnemyTactics.shouldRetreat(traits, 0.3, 100, -math.huge)).toBe(true)
			expect(EnemyTactics.shouldRetreat(traits, 0.3, 100, 90)).toBe(false) -- cooldown
			expect(EnemyTactics.shouldRetreat({}, 0.1, 100, -math.huge)).toBe(false)
			expect(EnemyTactics.shouldCover(traits, 0.6, 100, -math.huge)).toBe(false)
		end)
		it("AIService uses the traits and hazards", function()
			local ai = src("src/server/Services/Map/AIService.luau")
			for _, needle in
				{
					"guard.traits.CallAllies",
					"guard.traits.Flank",
					"guard.traits.Kite",
					"EnemyTactics.shouldRetreat(",
					"EnemyTactics.shouldCover(",
					"leaveHazard(guard",
					"Attacks.combo(",
					"tickHazards(now)",
					'SetAttribute("EnemyRank"',
				}
			do
				expect(has(ai, needle)).toBe(true)
			end
		end)
	end)

	describe("0.46 WP16 | FD42.14 reusable route networks with local pathfinding", function()
		local positions = {
			A = V.new(0, 0, 0),
			B = V.new(10, 0, 0),
			C = V.new(20, 0, 0),
			D = V.new(10, 0, 10),
			E = V.new(500, 0, 500),
		}
		it("routes share nodes; the shortest node path crosses routes", function()
			local g = RouteNetwork.fromRoutes({ { "A", "B", "C" }, { "D", "B" }, { "A", "Missing" } }, positions)
			local path = RouteNetwork.path(g, "D", "C")
			expect(table.concat(path, ",")).toBe("D,B,C")
			expect(table.concat(RouteNetwork.path(g, "A", "A"), ",")).toBe("A")
			expect(g.nodes.Missing).toBeNil() -- a route with an unbound point is skipped
		end)
		it("an off-route anchor joins its nearest node; far ones stay apart", function()
			local g = RouteNetwork.fromRoutes({ { "A", "B" } }, positions)
			RouteNetwork.attach(g, "C", positions.C)
			RouteNetwork.attach(g, "E", positions.E)
			expect(table.concat(RouteNetwork.path(g, "A", "C"), ",")).toBe("A,B,C")
			expect(RouteNetwork.path(g, "A", "E")).toBeNil()
			expect(RouteNetwork.nearest(g, V.new(11, 0, 1))).toBe("B")
		end)
		it("loose waypoints link to their nearest neighbours", function()
			local g =
				RouteNetwork.fromPoints({ V.new(0, 0, 0), V.new(30, 0, 0), V.new(60, 0, 0), V.new(900, 0, 0) }, 2, 100)
			expect(table.concat(RouteNetwork.path(g, "P1", "P3"), ",") ~= "").toBe(true)
			expect(RouteNetwork.path(g, "P1", "P4")).toBeNil()
			expect(RouteNetwork.legTimeout(16, 8) > 2).toBe(true)
		end)
		it("NPC bodies walk legs with PathfindingService, recover, and fall back", function()
			local nav = src("src/server/Enemies/Navigator.luau")
			expect(has(nav, "PathfindingService:CreatePath")).toBe(true)
			expect(has(nav, "path.Blocked:Connect")).toBe(true)
			expect(has(nav, 'nav.status = "direct"')).toBe(true)
			expect(has(nav, "nav.humanoid.Jump = true")).toBe(true)
			local npc = src("src/server/Services/Common/NpcService.luau")
			expect(has(npc, "RouteNetwork.fromRoutes(")).toBe(true)
			expect(has(npc, "Navigator.go(npc.nav")).toBe(true)
			expect(has(src("src/server/Services/Map/TownsfolkService.luau"), "RouteNetwork.fromPoints(")).toBe(true)
		end)
	end)

	describe("0.46 WP16 | WS.28 only NPCs near players simulate", function()
		it("active near players, with hysteresis; dormant otherwise", function()
			local npc = V.new(0, 0, 0)
			expect(NpcSimulation.mode(npc, { V.new(100, 0, 0) }, nil)).toBe("Active")
			expect(NpcSimulation.mode(npc, { V.new(180, 0, 0) }, "Dormant")).toBe("Dormant")
			expect(NpcSimulation.mode(npc, { V.new(180, 0, 0) }, "Active")).toBe("Active") -- hysteresis
			expect(NpcSimulation.mode(npc, { V.new(250, 0, 0) }, "Active")).toBe("Dormant")
			expect(NpcSimulation.mode(npc, {}, "Active")).toBe("Dormant")
		end)
		it("dormant NPCs advance logically, never popping into view", function()
			local here, there = V.new(0, 0, 0), V.new(1000, 0, 0)
			expect(NpcSimulation.logicalStep(here, there, {})).toBe(there)
			expect(NpcSimulation.logicalStep(here, there, { V.new(1050, 0, 0) })).toBeNil() -- target seen
			expect(NpcSimulation.logicalStep(here, there, { V.new(50, 0, 0) })).toBeNil() -- origin seen
			expect(NpcSimulation.logicalStep(here, here, {})).toBeNil() -- already there
			expect(NpcSimulation.logicalStep(here, nil, {})).toBeNil()
			local occ = NpcSimulation.occupancy({ a = "Mill", b = "Mill", c = "Inn" })
			expect(occ.Mill).toBe(2)
			expect(occ.Inn).toBe(1)
		end)
		it("both NPC services skip simulation for dormant NPCs", function()
			for _, path in
				{ "src/server/Services/Common/NpcService.luau", "src/server/Services/Map/TownsfolkService.luau" }
			do
				local source = src(path)
				expect(has(source, "NpcSimulation.mode(")).toBe(true)
				expect(has(source, "NpcSimulation.logicalStep(")).toBe(true)
				expect(has(source, '"Simulated"')).toBe(true)
			end
		end)
	end)

	describe("0.46 WP16 | WS.29 danger response priority", function()
		it("shelter/flee > observe/report > investigate > routine", function()
			local R = DangerResponse.resolve
			expect(R({}).action).toBe("Routine")
			expect(R({ heard = true }).action).toBe("Investigate")
			expect(R({ heard = true, witnessed = true, watchedFor = 0 }).action).toBe("Observe")
			expect(R({ heard = true, witnessed = true, watchedFor = DangerResponse.WatchSeconds }).action).toBe(
				"Report"
			)
			expect(R({ threat = true, witnessed = true, heard = true }).action).toBe("Flee")
			expect(R({ threat = true, shelter = true, witnessed = true }).action).toBe("Shelter")
			expect(R({ shelter = true }).action).toBe("Routine") -- a shelter alone is no danger
			local P = DangerResponse.Priority
			expect(P.Shelter > P.Report and P.Report > P.Investigate and P.Investigate > P.Routine).toBe(true)
			expect(R({ threat = true }).priority).toBe(P.Flee)
		end)
		it("townsfolk and scheduled NPCs use the resolver; noises reach them", function()
			expect(has(src("src/server/Services/Map/TownsfolkService.luau"), "DangerResponse.resolve(")).toBe(true)
			expect(has(src("src/server/Services/Common/NpcService.luau"), "DangerResponse.resolve(")).toBe(true)
			local noise = src("src/server/Services/Map/NoiseService.luau")
			expect(has(noise, "TownsfolkService:Hear(position, radius)")).toBe(true)
			expect(has(noise, "NpcService:Hear(position, radius)")).toBe(true)
		end)
	end)

	describe("0.46 WP16 | GC.B.18 hub bounty board by district only", function()
		it("posts districts with count + highest level, never anything else", function()
			local entry = HubBounties.encode("Hollowmere", {
				{ district = "NorthWest", count = 2, level = 3 },
				{ district = "Alice's house", count = 1, level = 5 },
				{ district = "SouthEast", count = 0, level = 2 },
			}, 100)
			expect(#entry.rows).toBe(1)
			expect(entry.rows[1].d).toBe("NorthWest")
			expect(HubBounties.encode("Nowhere", { { district = "NorthWest", count = 1, level = 1 } }, 100)).toBeNil()
			expect(HubBounties.encode("Hollowmere", {}, 100)).toBeNil()
		end)
		it("merges every server's entries; stale and forged ones are dropped", function()
			local now = 1000
			local rows = HubBounties.aggregate({
				{ r = "Hollowmere", at = now - 10, rows = { { d = "NorthWest", c = 2, l = 2 } } },
				{ r = "Hollowmere", at = now - 20, rows = { { d = "NorthWest", c = 1, l = 4 } } },
				{ r = "Silverport", at = now, rows = { { d = "SouthEast", c = 1, l = 1 } } },
				{ r = "Hollowmere", at = now - 500, rows = { { d = "SouthWest", c = 9, l = 5 } } }, -- stale
				{ r = "Hollowmere", at = now, rows = { { d = "PlayerName", c = 1, l = 5 } } }, -- forged
				{ r = "Hollowmere", at = now, rows = { { d = "NorthEast", c = 1, l = 99 } } }, -- out of range
				"junk",
			}, now)
			expect(#rows).toBe(2)
			expect(rows[1].region).toBe("Hollowmere")
			expect(rows[1].district).toBe("NorthWest")
			expect(rows[1].count).toBe(3)
			expect(rows[1].level).toBe(4)
			for _, row in rows do
				local keys = 0
				for _ in row do
					keys += 1
				end
				expect(keys).toBe(4) -- region, district, count, level: nothing else
			end
		end)
		it(
			"cross-server via MemoryStore, quiet Studio fallback, and a board at the Tavern and the Watch post",
			function()
				local service = src("src/server/Services/Common/HubBountyService.luau")
				expect(has(service, "MemoryStoreService:GetSortedMap")).toBe(true)
				expect(has(service, "RunService:IsStudio()")).toBe(true)
				expect(has(service, "pcall(")).toBe(true)
				expect(has(service, 'Net.get("RequestHubBounties").OnServerEvent')).toBe(true)
				expect(has(service, "MapTags.ConstablePost")).toBe(true)
				expect(has(src("src/server/Services/Tavern/TavernBuilderService.luau"), '"Bounties"')).toBe(true)
				expect(has(src("src/client/Controllers/Common/BountyHubController.luau"), 'stations:window("Bounties"')).toBe(
					true
				)
			end
		)
	end)

	describe("0.46 WP16 | GC.B.23 Watch issued kit (cosmetic only)", function()
		it("every rank renders a kit that grows with rank", function()
			local previous = 0
			for _, rank in Watch.Ranks do
				local kit = Watch.IssuedKit[rank.cosmetic]
				expect(kit ~= nil).toBe(true)
				expect(#kit > previous).toBe(true)
				previous = #kit
			end
		end)
		it("kit pieces carry looks only (no stat field anywhere)", function()
			local allowed =
				{ name = true, attach = true, size = true, offset = true, color = true, material = true, shape = true }
			for _, kit in Watch.IssuedKit do
				for _, piece in kit do
					for key in piece do
						expect(allowed[key]).toBe(true)
					end
				end
			end
			local client = src("src/client/Controllers/Map/WatchKitController.luau")
			expect(has(client, '"WatchRankCosmetic"')).toBe(true)
			expect(has(client, '"Police"')).toBe(true)
			expect(has(client, "part.Massless = true")).toBe(true)
			-- no server combat code reads the kit
			for _, path in
				{ "src/server/Services/Common/CombatService.luau", "src/server/Services/Common/GearService.luau" }
			do
				expect(has(src(path), "IssuedKit")).toBe(false)
			end
		end)
	end)
end
