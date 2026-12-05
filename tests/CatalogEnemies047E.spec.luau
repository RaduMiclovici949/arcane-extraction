--!strict
-- 0.47 E closure OB-E-29: the 32 inherited catalog enemies (H.E1..A.E8) each
-- run a behavior binding of their own (Config/Enemies047.Catalog -> a
-- server/Enemies/Families handler) on their unchanged Config/Guards type:
-- the bible telegraph as a shaped tell, the bible counter as a counter window.
-- Same checks as tests/Enemies047.spec.luau; ids, stats, pools, Bestiary and
-- spawn bindings unchanged; flag Enemies047 off = the 0.46 behavior.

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
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local SpellPatterns = Runtime.require(Shared .. "Util/SpellPatterns")
	local Rules = Runtime.require(Server .. "EnemyFamilies")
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
	local world = fs.readFile("src/server/Util/AuthoredWorld.luau")

	-- [DEFAULT] (0.47 autonomous design): catalog role -> the E01 family that runs it
	local ROLE_FAMILY = {
		ambush = { ambusher = true },
		patrol = { guardian = true },
		pressure = { skirmisher = true },
		caster = { caster = true },
		armor = { guardian = true },
		control = { caster = true },
		flee = { fleer = true },
		elite = { guardian = true, caster = true },
	}

	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end

	local function frameOf(anchor: string): CFrame
		local origin = if anchor == "Target" then Vector3.new(0, 0, -8) else Vector3.zero
		return SpellPatterns.frame(origin, Vector3.new(0, 0, -1))
	end

	local function point(frame: CFrame, offset: { number }): Vector3
		return frame:PointToWorldSpace(Vector3.new(offset[1], 0, -offset[2]))
	end

	-- Center of a shape in its frame (offset + half its reach along its heading).
	local function centerOf(shape: any, frame: CFrame): Vector3
		local offset = shape.offset or { 0, 0 }
		local reach = if shape.shape == "Line"
			then (shape.length or 0) / 2
			elseif shape.shape == "Sector" then (shape.radius or 0) / 2
			else 0
		local a = math.rad(shape.angle or 0)
		return frame:PointToWorldSpace(
			Vector3.new(offset[1], 0, -offset[2]) + Vector3.new(math.sin(a), 0, -math.cos(a)) * reach
		)
	end

	-- A stable text of a pattern (to prove no two bindings are the same attack).
	local function canon(v: any): string
		if type(v) ~= "table" then
			return tostring(v)
		end
		local keys = {}
		for k in v do
			table.insert(keys, tostring(k))
		end
		table.sort(keys)
		local out = {}
		for _, k in keys do
			local value = v[k]
			if value == nil then
				value = v[tonumber(k)]
			end
			table.insert(out, `{k}={canon(value)}`)
		end
		return "{" .. table.concat(out, ",") .. "}"
	end

	local function ids(): { string }
		local out = {}
		for id in Catalog.Enemies do
			table.insert(out, id)
		end
		table.sort(out)
		return out
	end

	describe("OB-E-29 | every catalog enemy has its own behavior binding", function()
		it("32 bindings, one per catalog enemy, with the catalog's id, tell, counter and pool", function()
			expect(#Enemies047.Catalog).toBe(32)
			local catalogIds = ids()
			expect(#catalogIds).toBe(32)
			for _, id in catalogIds do
				local rec = Catalog.Enemies[id]
				local binding = Enemies047.CatalogById[id]
				expect(`{id} {binding ~= nil}`).toBe(`{id} true`)
				expect(binding.name).toBe(rec.name)
				expect(binding.region).toBe(rec.region)
				expect(binding.habitat).toBe(rec.habitat)
				expect(binding.mechanic).toBe(rec.mechanic)
				expect(binding.telegraph).toBe(rec.telegraph)
				expect(binding.counter).toBe(rec.counter)
				expect(binding.pool).toBe(rec.dropPool)
				expect(`{id} {Rules.validateBinding(binding)}`).toBe(`{id} nil`)
				expect(`{id} {binding.family} {ROLE_FAMILY[rec.mechanic][binding.family] == true}`).toBe(
					`{id} {binding.family} true`
				)
			end
		end)
		it("each binding's family has a handler of its own; the new fleer family too", function()
			for _, family in Rules.Families do
				expect(`{family} {has(families, `\n\t{family} = function(fam: Fam, ctx: Ctx)`)}`).toBe(`{family} true`)
				expect(Enemies047.Families[family] ~= nil).toBe(true)
			end
			expect(table.find(Rules.Families, "fleer") ~= nil).toBe(true)
			expect(Enemies047.Families.fleer.flees).toBe(true)
			for _, binding in Enemies047.Catalog do
				expect(table.find(Rules.Families, binding.family) ~= nil).toBe(true)
			end
		end)
		it("no reskins: the 32 attacks are pairwise different, and no role's four share one", function()
			local seen: { [string]: string } = {}
			for _, binding in Enemies047.Catalog do
				local key = canon(binding.pattern)
				expect(`{binding.id} {seen[key] or "-"}`).toBe(`{binding.id} -`)
				seen[key] = binding.id
			end
		end)
	end)

	describe("OB-E-29 | ids, stats, pools, Bestiary and spawns are unchanged", function()
		it("the binding runs on its Config/Guards type's numbers", function()
			for _, binding in Enemies047.Catalog do
				local typeName = World.enemyTypes[binding.mechanic]
				local def = Guards[typeName]
				expect(`{binding.id} {def ~= nil}`).toBe(`{binding.id} true`)
				expect(def.enemy047 == nil and def.family == nil).toBe(true) -- the shared type is untouched
				local enemy = Rules.catalogEnemy(binding, def)
				expect(enemy.id).toBe(binding.id)
				expect(enemy.family).toBe(binding.family)
				expect(enemy.stats.hp).toBe(def.health)
				expect(enemy.stats.damage).toBe(def.damage)
				expect(enemy.stats.cooldown).toBe(def.attackCooldown)
				expect(enemy.stats.leash).toBe(def.leashRange)
				expect(enemy.walkSpeed).toBe(def.walkSpeed)
				expect(enemy.pool).toBe(binding.pool)
				expect(#enemy.rare).toBe(0) -- rare variants stay a GDE.Enemy feature
				expect(enemy.stats.telegraph >= Enemies047.CatalogWindup).toBe(true)
				expect(enemy.stats.telegraph >= Behavior.MinWindup).toBe(true)
				expect(Guards[binding.id]).toBeNil() -- no new Guards type: the id stays the AuthoredEnemyId
			end
			expect(#Enemies047.List).toBe(32) -- the GDE.Enemy list is unchanged
		end)
		it("Bestiary keys, catalog spawn attributes and drop path are the 0.46 ones", function()
			for _, binding in Enemies047.Catalog do
				local entry = Bestiary.BySubject[binding.id]
				expect(`{binding.id} {entry and entry.key}`).toBe(`{binding.id} Enemy:{binding.id}`)
				expect(Grimoire.ChapterOf[`Enemy:{binding.id}`]).toBe("Bestiary")
			end
			for _, needle in
				{
					'spawn:SetAttribute("EnemyType", enemyType)',
					'spawn:SetAttribute("AuthoredEnemyId", id)',
					'spawn:SetAttribute("AuthoredLootPool", enemy.dropPool)',
					'spawn:SetAttribute("AuthoredTelegraph", enemy.telegraph)',
				}
			do
				expect(`{needle} {has(world, needle)}`).toBe(`{needle} true`)
			end
			-- drops: still the catalog pool path (no Enemies047.ById entry for a catalog type)
			expect(has(ai, "local bible = Enemies047.ById[guard.typeName]")).toBe(true)
			expect(has(ai, "enemy.dropPool,")).toBe(true)
			expect(has(ai, 'model:SetAttribute("AuthoredEnemyId", authoredId)')).toBe(true)
		end)
	end)

	describe("OB-E-29 | each attack is a shaped tell with a dodge and a counter window", function()
		it("every binding resolves to telegraphed strikes, a never-struck spot, safe areas and a recovery", function()
			for _, binding in Enemies047.Catalog do
				local family = Enemies047.Families[binding.family]
				local recover = binding.pattern.recover or family.recover
				expect(recover > 0).toBe(true)
				for seed = 1, 6 do
					local plan = Rules.resolve(binding.pattern, Random.new(seed))
					expect(`{binding.id} {#plan.strikes >= 1}`).toBe(`{binding.id} true`)
					expect(SpellPatterns.validate(plan.strikes)).toBeNil()
					local frame = frameOf(plan.anchor)
					local free = false
					for x = -16, 16, 2 do
						for z = -16, 16, 2 do
							if #Rules.struck(plan.strikes, frame, Vector3.new(x, 0, z)) == 0 then
								free = true
							end
						end
					end
					expect(`{binding.id} {free}`).toBe(`{binding.id} true`)
					-- marked safe areas (and a fleer's catch areas) are never struck: by their
					-- own wave for lanes, by any strike otherwise
					for k, safe in plan.safe do
						local p = centerOf(safe, frame)
						for _, strike in plan.strikes do
							if (safe :: any).at == nil or strike.at == (safe :: any).at then
								expect(`{binding.id} safe {k} {SpellPatterns.contains(strike, frame, p)}`).toBe(
									`{binding.id} safe {k} false`
								)
							end
						end
					end
				end
			end
		end)
		it("the recovery is the counter window: exposed, more damage taken", function()
			expect(Rules.damageFactor({ phase = "Recover" })).toBe(Enemies047.Exposed)
			expect(Enemies047.Exposed > 1).toBe(true)
			expect(Rules.state({ phase = "Recover", hasTarget = true })).toBe("Recover")
		end)
		it("bible counters map to mechanics", function()
			for _, binding in Enemies047.Catalog do
				local counter = string.lower(binding.counter)
				local p = binding.pattern
				local id = binding.id
				expect(`{id} interrupt {has(counter, "interrupt")}`).toBe(`{id} interrupt {p.interruptible == true}`)
				if has(counter, "line of sight") then
					expect(`{id} sight {p.sight}`).toBe(`{id} sight true`)
				end
				if string.find(counter, "destroy a marked") or has(counter, "sever") or has(counter, "valve") then
					expect(`{id} sever {p.tether and p.tether.sever ~= nil}`).toBe(`{id} sever true`)
				end
				if has(counter, "uncovered") or has(counter, "flank") then
					expect(`{id} shield {p.shield ~= nil}`).toBe(`{id} shield true`)
				end
				if binding.mechanic == "flee" then
					expect(`{id} {binding.family} {p.catch}`).toBe(`{id} fleer true`)
				end
				if has(counter, "marker") or has(counter, "marked public lane") or has(counter, "unlit lane") then
					local plan = Rules.resolve(p, Random.new(1))
					expect(`{id} safe {#plan.safe > 0}`).toBe(`{id} safe true`)
				end
				if has(counter, "swap lanes") or has(counter, "switch sides") then
					expect(`{id} variants {p.variants ~= nil}`).toBe(`{id} variants true`)
				end
				if p.status then
					expect(Statuses[p.status.id] ~= nil).toBe(true)
				end
			end
		end)
		it("tethers: links strike along their posts; Ends / Valve posts break exactly their links", function()
			local frame = frameOf("Target")
			for _, binding in Enemies047.Catalog do
				local tether = binding.pattern.tether
				if tether then
					local plan = Rules.resolve(binding.pattern, Random.new(3))
					expect(plan.links).toBe(#tether.links)
					expect(#plan.strikes).toBe(#tether.links * #tether.ticks)
					for i, link in tether.links do
						local a, b = tether.points[link[1]], tether.points[link[2]]
						local mid = { (a[1] + b[1]) / 2, (a[2] + b[2]) / 2 }
						local struck = Rules.struck(plan.strikes, frame, point(frame, mid))
						expect(#struck >= #tether.ticks).toBe(true)
						for _, s in struck do
							expect(plan.strikes[s].link == i or plan.strikes[s].link ~= nil).toBe(true)
						end
					end
					local holding = 0
					for _, mark in plan.marks do
						holding += #mark.links
					end
					if tether.sever == "Ends" then
						expect(#plan.marks).toBe(#tether.points)
						expect(holding).toBe(#tether.links * 2)
					elseif tether.sever == "Valve" then
						expect(#plan.marks).toBe(#tether.links)
						expect(holding).toBe(#tether.links)
					else
						expect(#plan.marks).toBe(#tether.points) -- plain posts, nothing to break
						expect(holding).toBe(0)
					end
				end
			end
			-- Garden Weft: closing one valve breaks one of its two links
			local weft = Rules.resolve(Enemies047.CatalogById["A.E6"].pattern, Random.new(1))
			expect(#weft.marks).toBe(2)
			expect(#weft.marks[1].links).toBe(1)
		end)
		it("plate shift: the guarded arc turns during the tell and keeps guarding while exposed", function()
			local look = Vector3.new(0, 0, -1)
			local back = Rules.turned(look, 180)
			expect(math.abs(back.Z - 1) < 1e-6).toBe(true)
			local right = Rules.turned(look, 90)
			expect(math.abs(right.X - 1) < 1e-6).toBe(true) -- clockwise from above = to its right
			local front = Vector3.new(0, 0, -10)
			expect(Rules.frontal(Vector3.zero, look, front)).toBe(true)
			expect(Rules.frontal(Vector3.zero, back, front)).toBe(false) -- Ballast Walker: front uncovered
			expect(Rules.damageFactor({ phase = "Recover", frontal = true, frontalFactor = 0.6, holdShield = true })).toBe(
				Enemies047.Exposed * 0.6
			)
			expect(Rules.damageFactor({ phase = "Recover", frontal = true, frontalFactor = 0.6 })).toBe(
				Enemies047.Exposed
			)
			for _, binding in Enemies047.Catalog do
				if binding.pattern.shield then
					expect(binding.family).toBe("guardian")
				end
			end
			expect(has(families, "look = Rules.turned(look, arc)")).toBe(true)
		end)
		it("fleers: alternate their turns, mark a perch, and are caught only on the catch area", function()
			for _, binding in Enemies047.Catalog do
				if binding.family == "fleer" then
					local p = binding.pattern
					local a = Rules.perchFacing(Vector3.zero, Vector3.new(0, 0, 10), p.turn, 1)
					local b = Rules.perchFacing(Vector3.zero, Vector3.new(0, 0, 10), p.turn, -1)
					expect(a.Z < 0 and b.Z < 0).toBe(true) -- away from the threat
					expect(math.abs(a.X + b.X) < 1e-6 and math.abs(a.X) > 0.1).toBe(true) -- both sides
					local plan = Rules.resolve(p, Random.new(1))
					local frame = frameOf("Self")
					expect(Rules.caught(plan.safe, frame, { centerOf(plan.safe[1], frame) })).toBe(true)
					expect(Rules.caught(plan.safe, frame, { Vector3.new(0, 0, 12) })).toBe(false) -- behind it
					expect(p.perch > 0).toBe(true)
				end
			end
			expect(has(families, 'Text.get("AI.Enemy047Caught")')).toBe(true)
		end)
		it("Horizon Sentinel: one unlit lane all attack, the lit lanes swept in turn", function()
			local p = Enemies047.CatalogById["A.E8"].pattern
			for seed = 1, 8 do
				local plan = Rules.resolve(p, Random.new(seed))
				expect(#plan.strikes).toBe(p.lanes.waves)
				local unlit: number? = nil
				for _, safe in plan.safe do
					local x = (safe.offset :: { number })[1]
					expect(unlit == nil or unlit == x).toBe(true)
					unlit = x
				end
				for w = 2, #plan.strikes do
					local prev = (plan.strikes[w - 1].offset :: { number })[1]
					expect((plan.strikes[w].offset :: { number })[1] ~= prev).toBe(true)
				end
			end
		end)
		it("dash / leap move along the strike they name", function()
			local leap =
				Rules.moveStrike(Rules.resolve(Enemies047.CatalogById["M.E1"].pattern, Random.new(1)).strikes, true)
			expect(leap.shape).toBe("Circle")
			expect(leap.at > 0).toBe(true) -- Scree Stalker leaps after its gravel
			local dash =
				Rules.moveStrike(Rules.resolve(Enemies047.CatalogById["H.E8"].pattern, Random.new(1)).strikes, false)
			expect(dash.shape).toBe("Line")
			expect(dash.at > 0).toBe(true) -- Manor Gate Echo stamps, then charges once
			-- the 32 GDE enemies keep their first strike as the move
			for _, enemy in Enemies047.List do
				if enemy.pattern.dash or enemy.pattern.leap then
					local s = Rules.moveStrike(
						Rules.resolve(enemy.pattern, Random.new(1)).strikes,
						enemy.pattern.leap == true
					)
					expect(`{enemy.id} {s and s.at}`).toBe(`{enemy.id} 0`)
				end
			end
		end)
	end)

	describe("OB-E-29 | wiring and the Enemies047 flag", function()
		it("AIService binds a catalog spawn only with Enemies047 on; off = the 0.46 behavior", function()
			expect(Features.Flags.Enemies047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Enemies047).toBe(true)
			expect(has(ai, 'elseif opts.authored and FeatureFlags.isEnabled("Enemies047") then')).toBe(true)
			expect(has(ai, "local binding = Enemies047.CatalogById[opts.authored]")).toBe(true)
			expect(has(ai, "Families.attach(guard, opts.pack, binding)")).toBe(true)
			expect(has(ai, 'authored = if typeof(authoredId) == "string" then authoredId else nil,')).toBe(true)
			-- without a family the guard keeps the legacy think (shared Guards type + tell board)
			expect(has(ai, "if guard.fam then\n\t\tFamilies.think(guard, now)")).toBe(true)
			-- 0.49 F14: the tell + counter are facts; the client's one overhead stack shows them
			expect(has(ai, 'model:SetAttribute("Telegraph", tell)')).toBe(true)
			expect(has(ai, 'model:SetAttribute("Counter", counter)')).toBe(true)
			local client = fs.readFile("src/client/Controllers/Map/EnemyIntentController.luau")
			expect(has(client, 'Text.format("Ui.EnemyIntent.Tell", { tell = tell })')).toBe(true)
			local modifiers = fs.readFile("src/server/Services/Map/ExpeditionModifierService.luau")
			expect(has(modifiers, "authored = if typeof(authoredId)")).toBe(true)
		end)
		it("tether posts: legal hit boxes, never killed, their damage never reaches a guard", function()
			expect(has(ai, "if Families.onMarkDamaged(humanoid) then")).toBe(true)
			expect(has(ai, "return if Families.isMark(humanoid) then 1 else nil")).toBe(true)
			expect(has(families, 'model:SetAttribute("LegalHunt", true)')).toBe(true)
			expect(has(families, 'Text.get("AI.Enemy047Severed")')).toBe(true)
			expect(has(ai, "status = StatusService,")).toBe(true)
		end)
		it("a hidden ambusher acquires only within its family's reveal range", function()
			expect(has(ai, "local bestDistance = range or def.aggroRange")).toBe(true)
			expect(has(families, 'if fam.phase == "Hidden" then fam.family.aggro else nil')).toBe(true)
		end)
		it("every dynamic string key exists", function()
			for _, binding in Enemies047.Catalog do
				for _, variant in binding.pattern.variants or {} do
					expect(Strings.en[`AI.Enemy047Symbol.{variant.label}`] ~= nil).toBe(true)
				end
			end
			expect(Strings.en["AI.Enemy047Caught"] ~= nil and Strings.en["AI.Enemy047Severed"] ~= nil).toBe(true)
		end)
	end)
end
