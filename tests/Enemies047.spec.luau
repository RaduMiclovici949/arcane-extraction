--!strict
-- 0.47 E01: the 32 bible enemies (Config/Enemies047 -> Config/Guards types,
-- server/Enemies/Families handlers, Util/EnemyFamilies rules), their rare
-- variants, habitats, district-pool drops, and the 80-entry Bestiary journal
-- (Config/Bestiary047 -> Config/Grimoire, Util/GrimoireDetails).

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox") :: any
local Services = require("./lib/Services")

local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Random = Runtime.Random
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local Bestiary = Runtime.require(Shared .. "Config/Bestiary047")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Behavior = Runtime.require(Shared .. "Config/EnemyBehavior")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local SpellPatterns = Runtime.require(Shared .. "Util/SpellPatterns")
	local Details = Runtime.require(Shared .. "Util/GrimoireDetails")
	local Rules = Runtime.require(Server .. "EnemyFamilies")
	local LootRoll = Runtime.require(Server .. "LootRoll")
	local Catalog = Runtime.require(Server .. "AuthoredCatalog")
	local World = Runtime.loadFresh(
		Server .. "AuthoredWorld",
		Services.engine(Runtime, {
			CollectionService = {
				GetTagged = function()
					return {}
				end,
				AddTag = function() end,
			},
		})
	)
	local families = fs.readFile("src/server/Enemies/Families.luau")
	local ai = fs.readFile("src/server/Services/Map/AIService.luau")

	local FAMILY_COUNTS = { caster = 10, guardian = 8, skirmisher = 4, ambusher = 4, hunter = 4, pack = 2 }
	-- bible stats_candidate by region
	local TIER_STATS = { H = { 95, 10 }, S = { 150, 14 }, M = { 230, 19 }, A = { 340, 25 } }

	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end

	-- A frame like the runtime's: enemy at the origin facing -Z, target 8 ahead.
	local function frameOf(anchor: string): CFrame
		local origin = if anchor == "Target" then Vector3.new(0, 0, -8) else Vector3.zero
		return SpellPatterns.frame(origin, Vector3.new(0, 0, -1))
	end

	-- Center of a shape in its frame (offset + half its reach along its heading).
	local function centerOf(shape: any, frame: CFrame): Vector3
		local offset = shape.offset or { 0, 0 }
		local local0 = Vector3.new(offset[1], 0, -offset[2])
		local reach = if shape.shape == "Line"
			then (shape.length or 0) / 2
			elseif shape.shape == "Sector" then (shape.radius or 0) / 2
			else 0
		local a = math.rad(shape.angle or 0)
		local heading = Vector3.new(math.sin(a), 0, -math.cos(a))
		return frame:PointToWorldSpace(local0 + heading * reach)
	end

	describe("0.47 E01 | the 32 bible enemies are runtime enemies", function()
		it("32 enemies GDE.Enemy.01-32 in the bible's six behavior families", function()
			expect(#Enemies047.List).toBe(32)
			local counts: { [string]: number } = {}
			for i, enemy in Enemies047.List do
				expect(enemy.id).toBe(string.format("GDE.Enemy.%02d", i))
				counts[enemy.family] = (counts[enemy.family] or 0) + 1
			end
			for family, n in FAMILY_COUNTS do
				expect(`{family} {counts[family]}`).toBe(`{family} {n}`)
			end
		end)
		it("every enemy is a Config/Guards type with the bible numbers and a valid config", function()
			for _, enemy in Enemies047.List do
				local def = Guards[enemy.id]
				expect(def ~= nil and def.enemy047 == true).toBe(true)
				expect(def.family).toBe(enemy.family)
				expect(def.health).toBe(enemy.stats.hp)
				expect(def.damage).toBe(enemy.stats.damage)
				expect(def.leashRange).toBe(enemy.stats.leash)
				expect(def.attackCooldown).toBe(enemy.stats.cooldown)
				expect(def.telegraph.windup).toBe(enemy.stats.telegraph)
				expect(def.aggroRange <= def.leashRange).toBe(true)
				expect(`{enemy.id} {Rules.validate(enemy)}`).toBe(`{enemy.id} nil`)
				local tier = TIER_STATS[enemy.region]
				expect(enemy.stats.hp).toBe(tier[1])
				expect(enemy.stats.damage).toBe(tier[2])
				expect(enemy.stats.telegraph >= Behavior.MinWindup).toBe(true)
			end
		end)
	end)

	describe("0.47 E01 | each family has its own action handler (not reskins)", function()
		it("six handlers, each with a different body, and AIService hands 047 guards to them", function()
			local bodies: { [string]: string } = {}
			for _, family in Rules.Families do
				local start = string.find(families, `\n\t{family} = function(fam: Fam, ctx: Ctx)`, 1, true)
				expect(`{family} {start ~= nil}`).toBe(`{family} true`)
				local stop = string.find(families, "\n\tend,", start :: number, true)
				bodies[family] = string.sub(families, start :: number, stop :: number)
			end
			for a, bodyA in bodies do
				for b, bodyB in bodies do
					if a ~= b then
						local stripA = string.gsub(bodyA, a, "")
						local stripB = string.gsub(bodyB, b, "")
						expect(`{a}/{b} {stripA == stripB}`).toBe(`{a}/{b} false`)
					end
				end
			end
			expect(has(ai, "Families.think(guard, now)")).toBe(true)
			expect(has(ai, "Families.attach(guard, opts.pack)")).toBe(true)
		end)
		it("family data carries each family's own mechanic", function()
			local F = Enemies047.Families
			expect(F.guardian.frontal < 1 and F.guardian.guardRadius ~= nil).toBe(true)
			expect(F.ambusher.hidden).toBe(true)
			expect(F.skirmisher.retreat ~= nil).toBe(true)
			expect(F.hunter.trackStep ~= nil).toBe(true)
			expect(F.pack.packSize >= 2 and F.pack.alone < 1 and F.pack.alone > 0).toBe(true)
			expect(Guards["GDE.Enemy.05"].attack).toBe("Ranged") -- casters keep their distance
			for _, enemy in Enemies047.List do
				if enemy.family == "hunter" then
					expect((enemy.pattern.track or 0) > 0 or enemy.pattern.dash == true).toBe(true)
				end
			end
		end)
	end)

	describe("0.47 E01 | every enemy has a tell, an attack and a counter window", function()
		it("each attack resolves to telegraphed strikes, with a dodgeable spot and a recovery", function()
			for _, enemy in Enemies047.List do
				expect(#enemy.counter > 0 and #enemy.attack > 0).toBe(true)
				local recover = enemy.pattern.recover or Enemies047.Families[enemy.family].recover
				expect(recover > 0).toBe(true)
				for seed = 1, 6 do
					local plan = Rules.resolve(enemy.pattern, Random.new(seed))
					expect(#plan.strikes >= 1).toBe(true)
					expect(SpellPatterns.validate(plan.strikes)).toBeNil()
					local frame = frameOf(plan.anchor)
					-- somewhere within 16 studs is never struck (the attack can be dodged)
					local free = false
					for x = -16, 16, 2 do
						for z = -16, 16, 2 do
							if #Rules.struck(plan.strikes, frame, Vector3.new(x, 0, z)) == 0 then
								free = true
							end
						end
					end
					expect(`{enemy.id} {free}`).toBe(`{enemy.id} true`)
					-- marked safe areas are really safe from their own wave
					for k, safe in plan.safe do
						local point = centerOf(safe, frame)
						for i, strike in plan.strikes do
							local sameWave = if (safe :: any).at ~= nil then strike.at == (safe :: any).at else i == k
							if sameWave then
								expect(`{enemy.id} safe {k} {SpellPatterns.contains(strike, frame, point)}`).toBe(
									`{enemy.id} safe {k} false`
								)
							end
						end
					end
				end
			end
		end)
		it("the recovery window is the counter: exposed, more damage taken", function()
			expect(Rules.damageFactor({ phase = "Recover" })).toBe(Enemies047.Exposed)
			expect(Enemies047.Exposed > 1).toBe(true)
			expect(Rules.damageFactor({ phase = "Engage" })).toBe(1)
			expect(Rules.state({ phase = "Recover", hasTarget = true })).toBe("Recover")
			expect(Behavior.States.Recover.icon ~= "").toBe(true)
		end)
		it("counters from the bible map to mechanics: interrupt -> interruptible, cover -> line of sight", function()
			for _, enemy in Enemies047.List do
				local counter = string.lower(enemy.counter)
				expect(`{enemy.id} {has(counter, "interrupt")}`).toBe(
					`{enemy.id} {enemy.pattern.interruptible == true}`
				)
				if string.find(counter, "%f[%a]cover%f[%A]") then
					expect(`{enemy.id} sight {enemy.pattern.sight}`).toBe(`{enemy.id} sight true`)
				end
			end
			expect(Rules.interrupts(12, 100, 0.12)).toBe(true)
			expect(Rules.interrupts(11, 100, 0.12)).toBe(false)
		end)
		it("guardians take less from the front; the client draws Pattern tells", function()
			expect(Rules.frontal(Vector3.zero, Vector3.new(0, 0, -1), Vector3.new(0, 0, -10))).toBe(true)
			expect(Rules.frontal(Vector3.zero, Vector3.new(0, 0, -1), Vector3.new(0, 0, 10))).toBe(false)
			expect(Rules.damageFactor({ phase = "Engage", frontal = true, frontalFactor = 0.6 })).toBe(0.6)
			local client = fs.readFile("src/client/Controllers/Map/EnemyIntentController.luau")
			expect(has(client, 'kind == "Pattern"')).toBe(true)
			expect(has(families, 'kind = "Pattern"')).toBe(true)
		end)
	end)

	describe("0.47 E01 | habitats and kill drops", function()
		it("every enemy has a habitat post outside its authored site; no site = not placed", function()
			for _, enemy in Enemies047.List do
				expect(enemy.habitat).toBe(`GDE.Site.{enemy.district}.6`)
				local center = World.districtCenter(enemy.district)
				expect(`{enemy.id} {center ~= nil}`).toBe(`{enemy.id} true`)
				local site = Exploration.SiteById[enemy.habitat]
				expect(`{enemy.id} {site ~= nil}`).toBe(`{enemy.id} true`)
				local at = Rules.spawnPoint(site)
				expect(at ~= nil).toBe(true)
				local d = Vector3.new(at.X - site.at.X, 0, at.Z - site.at.Z).Magnitude
				expect(d > site.size.Z / 2).toBe(true) -- outside the building
				expect(Rules.spawnPoint(nil)).toBeNil() -- fails closed (OB-E-03)
				expect(Regions.ById[enemy.region] ~= nil).toBe(true)
			end
		end)
		it("drops roll the bible reward pool through the district pool path", function()
			for i, enemy in Enemies047.List do
				local pool = LootTables.DistrictPools[enemy.pool]
				expect(`{enemy.pool} {pool ~= nil}`).toBe(`{enemy.pool} true`)
				local tier = Regions.ById[enemy.region].tier
				local fromPool = false
				local allowed: { [string]: boolean } = {}
				for _, entry in pool.items do
					allowed[typeof(entry) == "table" and entry.id or entry] = true
				end
				for seed = 1, 120 do
					for _, id in LootRoll.roll("SupplyCrate", Random.new(i * 1000 + seed), 0, 0, nil, tier, enemy.pool) do
						if allowed[id] then
							fromPool = true
						end
					end
				end
				if #pool.items > 0 then
					expect(`{enemy.pool} {fromPool}`).toBe(`{enemy.pool} true`)
				end
			end
			expect(
				has(ai, 'LootRoll.roll(if rare then "HouseChest" else "SupplyCrate", rng, 0, 0, nil, tier, bible.pool)')
			).toBe(true)
		end)
	end)

	describe("0.47 E01 | rare variants (Elite_Profiles_4)", function()
		it("four profiles with the bible modifiers, only the enemy's listed ones", function()
			expect(#Enemies047.Elites).toBe(4)
			local E = Enemies047.EliteById
			expect(E["GDE.Elite.Warded"].hpPct).toBe(15)
			expect(E["GDE.Elite.Roving"].speedPct).toBe(10)
			expect(E["GDE.Elite.Resonant"].damagePct).toBe(8)
			expect(E["GDE.Elite.Ancient"].hpPct).toBe(20)
			for _, enemy in Enemies047.List do
				expect(#enemy.rare).toBe(2)
				if enemy.family == "guardian" then
					expect(table.concat(enemy.rare, ",")).toBe("GDE.Elite.Warded,GDE.Elite.Resonant")
				end
				for _, id in enemy.rare do
					expect(E[id] ~= nil).toBe(true)
					expect(Strings.en[`AI.Enemy047Elite.{E[id].key}`] ~= nil).toBe(true)
				end
			end
		end)
		it("the roll: rare, only listed profiles, Studio force only for a listed one", function()
			local rare = { "GDE.Elite.Warded", "GDE.Elite.Resonant" }
			local rng = Random.new(7)
			local hits = 0
			for _ = 1, 4000 do
				local id = Rules.rollElite(rng, rare, Enemies047.EliteChance, nil)
				if id then
					hits += 1
					expect(table.find(rare, id) ~= nil).toBe(true)
				end
			end
			expect(hits > 4000 * Enemies047.EliteChance * 0.5 and hits < 4000 * Enemies047.EliteChance * 1.5).toBe(true)
			expect(Rules.rollElite(rng, rare, 1, "GDE.Elite.Roving")).toBeNil()
			expect(Rules.rollElite(rng, rare, 0, "GDE.Elite.Warded")).toBe("GDE.Elite.Warded")
		end)
		it("modifiers and mechanics: hp / speed / damage, Warded shield, Ancient slow strong attack", function()
			local w = Rules.eliteMods("GDE.Elite.Warded")
			expect(w.hp).toBeNear(1.15, 1e-9)
			expect(Rules.eliteMods("GDE.Elite.Roving").speed).toBeNear(1.1, 1e-9)
			expect(Rules.eliteMods("GDE.Elite.Resonant").damage).toBeNear(1.08, 1e-9)
			local a = Rules.eliteMods("GDE.Elite.Ancient")
			expect(a.hp).toBeNear(1.2, 1e-9)
			expect(a.windup > 1 and a.recover > 1 and a.damage > 1).toBe(true)
			expect(Rules.eliteMods(nil).hp).toBe(1)
			-- Warded: closed shield blocks most damage; after its attack the recovery is open
			expect(Rules.damageFactor({ phase = "Engage", shielded = true })).toBe(Enemies047.WardedShield)
			expect(Rules.damageFactor({ phase = "Recover", shielded = true })).toBe(Enemies047.Exposed)
			expect(Enemies047.ResonantPulse.every).toBe(8) -- bible: one warned pulse per 8 seconds
			expect(has(families, "Enemies047.WardedOpen")).toBe(true)
			expect(has(families, "Enemies047.RovingTurn")).toBe(true)
		end)
	end)

	describe("0.47 E01 | patrol, leash, reset and solo play (pure rules)", function()
		it("three route anchors in the habitat, 2 s dwell, then the next anchor", function()
			local post = Vector3.new(100, 0, 50)
			local route = Rules.route(post, Enemies047.Patrol.radius, 0)
			expect(#route).toBe(3)
			for _, anchor in route do
				expect((anchor - post).Magnitude).toBeNear(Enemies047.Patrol.radius, 1e-6)
			end
			expect(Enemies047.Patrol.dwell).toBe(2)
			local p = { index = 1 }
			local goal, p1 = Rules.patrol(p, post, route, 0, 2, 3)
			expect(goal).toBe(route[1])
			expect(p1.dwellUntil).toBeNil()
			local _, p2 = Rules.patrol(p1, route[1], route, 10, 2, 3)
			expect(p2.dwellUntil).toBe(12)
			local g3, p3 = Rules.patrol(p2, route[1], route, 11.99, 2, 3)
			expect(p3.index).toBe(1)
			expect(g3).toBe(route[1])
			local g4, p4 = Rules.patrol(p3, route[1], route, 12, 2, 3)
			expect(p4.index).toBe(2)
			expect(g4).toBe(route[2])
			local _, p5 = Rules.patrol({ index = 3, dwellUntil = 0 }, route[3], route, 1, 2, 3)
			expect(p5.index).toBe(1)
		end)
		it("no pursuit beyond the leash", function()
			local post = Vector3.zero
			expect(Rules.outOfLeash(post, Vector3.zero, Vector3.new(34, 0, 0), 34)).toBe(false)
			expect(Rules.outOfLeash(post, Vector3.zero, Vector3.new(35, 0, 0), 34)).toBe(true)
			expect(Rules.outOfLeash(post, Vector3.new(34 + Enemies047.LeashSlack + 1, 0, 0), nil, 34)).toBe(true)
			expect(Rules.outOfLeash(post, Vector3.new(20, 0, 0), nil, 34)).toBe(false)
			expect(Rules.state({ phase = "Return" })).toBe("Leash")
			expect(Rules.state({ phase = "Patrol" })).toBe("Patrol")
			expect(Rules.state({ phase = "Hidden" })).toBe("Idle") -- an ambusher shows nothing
			expect(Rules.state({ phase = "Engage", hasTarget = true })).toBe("Chase")
			expect(Rules.state({ phase = "Tell", hasTarget = true })).toBe("Telegraph")
		end)
		it("full reset clears uncommitted contribution, never settled claims; a defeat settles once", function()
			local ledger = Rules.ledger()
			Rules.contribute(ledger, "a", 10)
			Rules.contribute(ledger, "b", 5)
			Rules.contribute(ledger, "c", 0 / 0)
			Rules.reset(ledger)
			expect(next(ledger.pending)).toBeNil()
			Rules.contribute(ledger, "c", 3)
			local settled = Rules.commit(ledger)
			expect(#settled).toBe(1)
			expect(settled[1]).toBe("c")
			Rules.reset(ledger)
			expect(ledger.settled.c).toBe(true) -- a reset never touches a settled claim
			Rules.contribute(ledger, "c", 9)
			expect(#Rules.commit(ledger)).toBe(0) -- never twice
			expect(has(families, "Rules.reset(guard.ledger)")).toBe(true)
			expect(has(ai, "EnemyFamilies.commit(guard.ledger)")).toBe(true)
		end)
		it("quiet server: a lone pack member still takes its turn; packs agree on one attacker", function()
			expect(Rules.packToken({ { key = "solo", alive = true, lastAttack = 5 } })).toBe("solo")
			local members = {
				{ key = "a", alive = true, lastAttack = 10 },
				{ key = "b", alive = false, lastAttack = 1 },
				{ key = "c", alive = true, lastAttack = 4 },
			}
			expect(Rules.packToken(members)).toBe("c")
			expect(Rules.packToken({ { key = "a", alive = false, lastAttack = 0 } })).toBeNil()
			expect(Rules.separated(Vector3.zero, { Vector3.new(30, 0, 0) }, 16)).toBe(true)
			expect(Rules.separated(Vector3.zero, { Vector3.new(10, 0, 0) }, 16)).toBe(false)
			expect(Rules.separated(Vector3.zero, {}, 16)).toBe(true)
			-- every family attacks a single target (no minimum party anywhere)
			for _, enemy in Enemies047.List do
				expect(Enemies047.Families[enemy.family].range > 0).toBe(true)
			end
		end)
		it("guardians hold their ground, skirmishers fall back", function()
			local p = Rules.guardPoint(Vector3.zero, Vector3.new(40, 0, 0), 14)
			expect(p.X).toBeNear(14, 1e-6)
			local r = Rules.retreatPoint(Vector3.new(5, 0, 0), Vector3.zero, 14)
			expect(r.X).toBeNear(19, 1e-6)
		end)
	end)

	describe("0.47 E01 | Bestiary journal (Bestiary_80)", function()
		it("80 unique entries: 32 catalog enemies, 32 new enemies, 16 bosses; no combat stats", function()
			expect(#Bestiary.List).toBe(80)
			local kinds = { enemy = 0, boss = 0 }
			local allowed = {
				id = true,
				subject = true,
				key = true,
				kind = true,
				name = true,
				lore = true,
				habitat = true,
				district = true,
				tell = true,
				counter = true,
				live = true,
			}
			for _, entry in Bestiary.List do
				kinds[entry.kind] += 1
				expect(entry.key).toBe(`Enemy:{entry.subject}`)
				for field in entry do
					expect(`{entry.id}.{field} {allowed[field] == true}`).toBe(`{entry.id}.{field} true`)
				end
				expect(#entry.lore > 0 and #entry.counter > 0 and #entry.habitat > 0).toBe(true)
			end
			expect(kinds.enemy).toBe(64)
			expect(kinds.boss).toBe(16)
			for id in Catalog.Enemies do
				expect(`{id} {Bestiary.BySubject[id] ~= nil}`).toBe(`{id} true`)
			end
			for _, enemy in Enemies047.List do
				expect(Bestiary.BySubject[enemy.id] ~= nil).toBe(true)
			end
		end)
		it("live entries are Bestiary chapter entries (v2); bosses wait for the bosses lane", function()
			local chapter = Grimoire.ById.Bestiary
			expect(chapter.version).toBe(2)
			expect(chapter.size).toBe(#chapter.entries)
			for _, entry in Bestiary.List do
				expect(`{entry.key} {Grimoire.ChapterOf[entry.key]}`).toBe(
					`{entry.key} {if entry.live then "Bestiary" else "nil"}`
				)
				expect(entry.live).toBe(entry.kind == "enemy")
			end
		end)
		it(
			"observed shows lore + habitat + tell; full counter notes only after a verified defeat; never stats",
			function()
				local key = "Enemy:GDE.Enemy.01"
				local unknown = Details.page(key, {}, {})
				local seen = Details.page(key, { [key] = false }, {})
				local done = Details.page(key, { [key] = true }, {})
				expect(seen.title).toBe("Barley Wight")
				local u, s, d =
					table.concat(unknown.info, " | "), table.concat(seen.info, " | "), table.concat(done.info, " | ")
				expect(has(u, "scarecrow")).toBe(false)
				expect(has(s, "scarecrow") and has(s, "Habitat:") and has(s, "Tell:")).toBe(true)
				expect(has(s, "unmarked row")).toBe(false)
				expect(has(d, "unmarked row")).toBe(true)
				for _, text in { u, s, d } do
					expect(has(text, "Health")).toBe(false)
					expect(has(text, "hits for")).toBe(false)
				end
				expect(Details.title("Enemy:H.E1", "Discovered")).toBe("Thicket Cutpurse")
				local catalog = Details.page("Enemy:H.E1", { ["Enemy:H.E1"] = true }, {})
				expect(catalog.chapter).toBe("Bestiary")
			end
		)
		it("GrimoireService: observed and verified-contribution hooks, and the bosses seam", function()
			local grimoire = fs.readFile("src/server/Services/Common/GrimoireService.luau")
			expect(has(grimoire, "AIService:OnObserved")).toBe(true)
			expect(has(grimoire, "AIService:OnDefeated")).toBe(true)
			expect(has(grimoire, "function GrimoireService:BestiaryObserved")).toBe(true)
			expect(has(grimoire, "function GrimoireService:BestiaryVerified")).toBe(true)
		end)
	end)

	describe("0.47 E01 | flag and strings", function()
		it("Enemies047 defaults off and is in the Gameplay profile", function()
			expect(Features.Flags.Enemies047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Enemies047).toBe(true)
			expect(has(ai, 'FeatureFlags.isEnabled("Enemies047")')).toBe(true)
		end)
		it("every dynamic string key exists", function()
			for _, enemy in Enemies047.List do
				for _, variant in enemy.pattern.variants or {} do
					expect(Strings.en[`AI.Enemy047Symbol.{variant.label}`] ~= nil).toBe(true)
				end
			end
		end)
	end)
end
