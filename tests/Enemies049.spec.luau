--!strict
-- 0.49 enemy combat behaviour (founder playtest F7, F19, F14):
--   F7  enemies healed excessively (a step past a 34-stud leash fully reset a
--       Hollowmere enemy; RetreatHeal mended 24 % every 25 s while being hit)
--   F19 the replicated state flipped almost every tick (Chase <-> Attack at
--       the range edge, Idle <-> Leash at the post, instant target loss)
--   F14 three boards over one enemy (state badge, catalog "Tell", elite tell)
--       overlapped each other, Roblox's name and the damage numbers
-- Rules: Server/Util/EnemyTactics; data: Config/EnemyBehavior (Commit, Stack,
-- Traits.RetreatHeal); wiring: AIService, Enemies/Families, the client
-- EnemyIntentController.

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local V = Runtime.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Behavior = Runtime.require(Shared .. "Config/EnemyBehavior")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Tactics = Runtime.require("ServerScriptService/Server/Util/EnemyTactics")
	local Rules = Runtime.require("ServerScriptService/Server/Util/EnemyFamilies")
	local Commit = Behavior.Commit

	local function has(source: string, needle: string): boolean
		return string.find(source, needle, 1, true) ~= nil
	end

	-- Replays a stream of proposed states at the AI tick (0.2 s) through a
	-- setState; returns how many times the replicated attribute changed.
	local function replay(proposals: { string }, committed: boolean): number
		local state, since, changes = "Idle", 0, 0
		for i, proposed in proposals do
			local now = i * 0.2
			local apply = if committed then Tactics.commit(state, since, proposed, now) else proposed ~= state
			if apply then
				state, since, changes = proposed, now, changes + 1
			end
		end
		return changes
	end

	describe("0.49 F19 | the replicated state changes only on real transitions", function()
		it("events and reactions change at once; flips between calm / engaged states wait holdSeconds", function()
			expect(Tactics.commit("Idle", 0, "Chase", 0.1)).toBe(true) -- spotted: a reaction
			expect(Tactics.commit("Patrol", 0, "Investigate", 0.1)).toBe(true) -- heard: a reaction
			expect(Tactics.commit("Chase", 0, "Telegraph", 0.1)).toBe(true) -- wind-up: an event
			expect(Tactics.commit("Telegraph", 0, "Attack", 0.1)).toBe(true)
			expect(Tactics.commit("Recover", 0, "Chase", 0.1)).toBe(true)
			expect(Tactics.commit("Chase", 0, "Leash", 0.1)).toBe(true) -- giving up is an event
			expect(Tactics.commit("Chase", 0, "Attack", 0.5)).toBe(false) -- a flip: held
			expect(Tactics.commit("Chase", 0, "Attack", Commit.holdSeconds)).toBe(true)
			expect(Tactics.commit("Attack", 0, "Patrol", 0.4)).toBe(false)
			expect(Tactics.commit("Idle", 0, "Patrol", 0.4)).toBe(false)
			expect(Tactics.commit("Chase", 0, "Chase", 5)).toBe(false) -- no change, no write
			for state in Behavior.HardStates do
				expect(Behavior.States[state] ~= nil).toBe(true)
			end
		end)

		it("'in range' has hysteresis: enter at the range, leave past rangeExit x", function()
			expect(Tactics.inRange(false, 10, 10)).toBe(true)
			expect(Tactics.inRange(false, 10.5, 10)).toBe(false)
			expect(Tactics.inRange(true, 10 * Commit.rangeExit, 10)).toBe(true)
			expect(Tactics.inRange(true, 10 * Commit.rangeExit + 0.1, 10)).toBe(false)
			expect(Tactics.inRange(true, 0 / 0, 10)).toBe(false)
		end)

		it("a target dancing on the range edge: 50 changes in 10 s before, 2 after (spotted, fighting)", function()
			local before, after = {}, {}
			local was = false
			for i = 1, 50 do
				local distance = if i % 2 == 0 then 9.5 else 10.5 -- range 10, +-0.5 every tick
				table.insert(before, if distance <= 10 then "Attack" else "Chase")
				was = Tactics.inRange(was, distance, 10)
				table.insert(after, if was then "Attack" else "Chase")
			end
			local old, new = replay(before, false), replay(after, true)
			expect(old).toBe(50)
			expect(new).toBe(2) -- Idle -> Chase at once, Chase -> Attack after the hold, then it stays
		end)

		it("any proposal stream changes the state at most once a second between soft states", function()
			-- worst case: the proposal alternates soft states every tick for 10 s
			local stream = {}
			for i = 1, 50 do
				table.insert(stream, if i % 2 == 0 then "Chase" else "Attack")
			end
			expect(replay(stream, false)).toBe(50)
			expect(replay(stream, true) <= 10 / Commit.holdSeconds + 1).toBe(true)
		end)

		it("at the post with hysteresis (no Idle <-> Leash flicker)", function()
			local post = V.new(0, 0, 0)
			expect(Tactics.atHome(false, post, V.new(Commit.homeEnter, 0, 0))).toBe(true)
			expect(Tactics.atHome(false, post, V.new(Commit.homeEnter + 0.5, 0, 0))).toBe(false)
			expect(Tactics.atHome(true, post, V.new(Commit.homeExit - 0.5, 9, 0))).toBe(true) -- height ignored
			expect(Tactics.atHome(true, post, V.new(Commit.homeExit + 0.5, 0, 0))).toBe(false)
		end)

		it("AIService and Families replicate through the commit rule", function()
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(has(ai, "if EnemyTactics.commit(guard.state, guard.stateSince, state, now) then")).toBe(true)
			expect(has(ai, "EnemyTactics.inRange(guard.inRange, distance, def.attackRange)")).toBe(true)
			expect(has(ai, "EnemyTactics.atHome(guard.home, guard.post, position)")).toBe(true)
			local families = fs.readFile("src/server/Enemies/Families.luau")
			expect(has(families, "api.setState(")).toBe(true) -- Families goes through AIService setState
			expect(has(families, "EnemyTactics.inRange(guard.inRange == true, distance, fam.family.range)")).toBe(true)
		end)
	end)

	describe("0.49 F7 | no heal loops", function()
		it("a target out of reach is kept targetGrace seconds; stepping back in clears the timer", function()
			local keep, since = Tactics.holdTarget(true, nil, 10)
			expect(keep).toBe(true)
			expect(since).toBe(10)
			keep, since = Tactics.holdTarget(true, since, 10 + Commit.targetGrace - 0.1)
			expect(keep).toBe(true)
			keep = Tactics.holdTarget(true, since, 10 + Commit.targetGrace)
			expect(keep).toBe(false)
			keep, since = Tactics.holdTarget(false, 10, 11)
			expect(keep).toBe(true)
			expect(since).toBeNil()
		end)

		it("leash hysteresis: noticed inside the leash, kept up to leashMargin past it", function()
			local post, leash = V.new(0, 0, 0), 34
			expect(Tactics.pastLeash(post, V.new(leash + 1, 0, 0), leash)).toBe(false) -- before: a full reset
			expect(Rules.outOfLeash(post, post, V.new(leash + 1, 0, 0), leash)).toBe(true) -- the old bound
			expect(Tactics.pastLeash(post, V.new(leash + Commit.leashMargin, 0, 0), leash)).toBe(false)
			expect(Tactics.pastLeash(post, V.new(leash + Commit.leashMargin + 0.1, 0, 0), leash)).toBe(true)
			-- every Hollowmere bible enemy sees no farther than its leash (acquire stays inside it)
			for _, enemy in Enemies047.ByRegion.H do
				expect(Guards[enemy.id].aggroRange <= enemy.stats.leash).toBe(true)
			end
		end)

		it("kiting across the leash edge every second never resets the enemy (it reset at once before)", function()
			local post, leash = V.new(0, 0, 0), 34
			local resetsBefore, resetsAfter = 0, 0
			local lostSince: number? = nil
			for i = 1, 50 do -- 10 s at the 0.2 s tick
				local now = i * 0.2
				local out = math.floor(now) % 2 == 1 -- 1 s past the leash (+6 studs), 1 s inside
				local target = V.new(if out then leash + 6 else leash - 4, 0, 0)
				if Rules.outOfLeash(post, V.new(20, 0, 0), target, leash) then
					resetsBefore += 1 -- walked home to a full heal (and re-engaged after)
				end
				local keep
				keep, lostSince = Tactics.holdTarget(Tactics.pastLeash(post, target, leash), lostSince, now)
				if not keep then
					resetsAfter += 1
				end
			end
			expect(resetsBefore > 0).toBe(true)
			expect(resetsAfter).toBe(0)
			-- standing well past the margin for longer than the grace still ends the chase
			local keep, since = Tactics.holdTarget(true, nil, 0)
			keep = Tactics.holdTarget(true, since, Commit.targetGrace + 0.2)
			expect(keep).toBe(false)
		end)

		it("movement goals and blinks stay inside the leash (drifting out walked it home to a reset)", function()
			local post = V.new(10, 5, 10)
			local inside = V.new(20, 5, 10)
			expect(Tactics.clampToLeash(post, inside, 34)).toBe(inside)
			local clamped = Tactics.clampToLeash(post, V.new(110, 7, 10), 34)
			expect(clamped.X).toBeNear(44, 1e-6)
			expect(clamped.Y).toBe(7)
			expect(clamped.Z).toBeNear(10, 1e-6)
			local families = fs.readFile("src/server/Enemies/Families.luau")
			expect(
				has(families, "guard.humanoid:MoveTo(EnemyTactics.clampToLeash(guard.post, destination, guard.leash))")
			).toBe(true)
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(has(ai, "EnemyTactics.clampToLeash(guard.post, from + offset, guard.leash)")).toBe(true)
		end)

		it("a homeward enemy hit by a prey player inside its leash fights back instead of resetting", function()
			local families = fs.readFile("src/server/Enemies/Families.luau")
			local at = string.find(families, 'if fam.phase == "Return" then\n\t\tif typeof(source)', 1, true)
			expect(at ~= nil).toBe(true)
			local block = string.sub(families, at :: number, (at :: number) + 500)
			expect(has(block, "api.isPrey(guard, source)")).toBe(true)
			expect(has(block, "<= guard.leash")).toBe(true)
			expect(has(block, 'fam.phase = "Engage"')).toBe(true)
			-- the arrival reset (bible rule) is unchanged
			expect(has(families, "api.combat:Heal(guard.humanoid, guard.humanoid.MaxHealth)")).toBe(true)
		end)

		it("RetreatHeal mends at most 15 % once per fight and nothing while it is being hit", function()
			local p = Behavior.Traits.RetreatHeal
			expect(p.healPerSecond * p.seconds).toBeAtMost(0.15 + 1e-9) -- was 0.24
			expect(p.perFight).toBe(1)
			local traits = { RetreatHeal = true }
			expect(Tactics.shouldRetreat(traits, 0.3, 100, -math.huge, 0)).toBe(true)
			expect(Tactics.shouldRetreat(traits, 0.3, 100, -math.huge, 1)).toBe(false)
			expect(Tactics.retreatHeal(300, 0.2, 10, 10 - p.hurtPause + 0.1)).toBe(0)
			expect(Tactics.retreatHeal(300, 0.2, 10, 10 - p.hurtPause)).toBeNear(300 * p.healPerSecond * 0.2, 1e-9)
			-- a starter firing Fireball (cooldown 0.8 s) keeps the mend at zero
			expect(Spells.Fireball.cooldown < p.hurtPause).toBe(true)
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(has(ai, "EnemyTactics.retreatHeal(guard.humanoid.MaxHealth, TICK, now, guard.lastHurt)")).toBe(true)
			expect(has(ai, "guard.lastRetreat, guard.retreats)")).toBe(true)
		end)

		it("summons never run the summoner's catalog binding", function()
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(has(ai, "summonOpts.authored = nil")).toBe(true)
		end)
	end)

	describe("0.49 F7 | starter viability (Fireball + Frost Bolt, 100 HP, level 1)", function()
		-- A level-1 starter: Fireball (slot 1) + Frost Bolt, 100 mana, 8 mana/s.
		-- 80 % of casts hit; the enemy lands every attack (worst case, no dodging).
		local function playerKillSeconds(hp: number): number
			local fire, frost = Spells.Fireball, Spells.FrostBolt
			local mana, dealt, t = PlayerConfig.MaxMana, 0, 0
			local nextFire, nextFrost = 0, 0
			while dealt < hp and t < 120 do
				if t >= nextFire and mana >= fire.manaCost then
					mana -= fire.manaCost
					dealt += fire.damage * 0.8
					nextFire = t + fire.cooldown
				elseif t >= nextFrost and mana >= frost.manaCost then
					mana -= frost.manaCost
					dealt += frost.damage * 0.8
					nextFrost = t + frost.cooldown
				end
				mana = math.min(PlayerConfig.MaxMana, mana + PlayerConfig.ManaRegenPerSecond * 0.1)
				t += 0.1
			end
			return t
		end
		local function guardDps(def: any): number
			return def.damage / def.attackCooldown
		end

		it("one on one, a starter beats every T1 rank-1/2 enemy with health to spare", function()
			for _, id in { "Toad", "GiantRat", "RestlessBones", "Bandit", "Warden", "GuardHound" } do
				local def = Guards[id]
				expect(def.rank <= 2).toBe(true)
				local kill = playerKillSeconds(def.health)
				local die = PlayerConfig.MaxHealth / guardDps(def)
				expect(`{id} {kill < die}`).toBe(`{id} true`)
			end
			-- the Hollowmere bible enemies (95 HP, 10 per 3.2 s)
			for _, enemy in Enemies047.ByRegion.H do
				local kill = playerKillSeconds(enemy.stats.hp)
				local die = PlayerConfig.MaxHealth / (enemy.stats.damage / enemy.stats.cooldown)
				expect(kill * 3 < die).toBe(true)
			end
		end)

		it("a rank-4 elite stays a group fight; its retreat no longer cancels a starter's damage", function()
			local chief = Guards.BanditChief
			local p = Behavior.Traits.RetreatHeal
			local mendPerSecond = chief.health * p.healPerSecond -- only while nobody hits it
			-- before: 6 %/s = 18 HP/s on 300 HP, above the 10 DPS a starter sustains on mana regen
			local sustained = PlayerConfig.ManaRegenPerSecond * Spells.Fireball.damage / Spells.Fireball.manaCost
			expect(sustained).toBe(10)
			expect(mendPerSecond).toBeNear(15, 1e-9)
			expect(chief.health * p.healPerSecond * p.seconds).toBeNear(45, 1e-9) -- was 72, every 25 s
			local kill = playerKillSeconds(chief.health)
			local die = PlayerConfig.MaxHealth / (guardDps(chief) + chief.bomb.damage / chief.bomb.cooldown)
			expect(kill > die).toBe(true) -- solo it still wins: rank 4 = bring friends
		end)
	end)

	describe("0.49 F14 | one overhead stack, instructions only when relevant", function()
		it("instructions show only while it winds up or stands exposed", function()
			local states = {}
			for state in Behavior.Stack.Instructions do
				table.insert(states, state)
			end
			table.sort(states)
			expect(table.concat(states, ",")).toBe("Recover,Telegraph")
			expect(Behavior.Stack.headGap >= 3.5).toBe(true) -- above the rising damage numbers (root + 5.5)
			expect(Strings.en["Ui.EnemyIntent.Tell"]).toBe("Tell: {tell}")
			expect(Strings.en["Ui.EnemyIntent.Counter"]).toBe("Counter: {counter}")
		end)

		it("the server draws no overhead boards; Roblox's name is off; the client stacks everything", function()
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(has(ai, 'Instance.new("BillboardGui")')).toBe(false)
			expect(has(ai, "humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None")).toBe(true)
			local families = fs.readFile("src/server/Enemies/Families.luau")
			expect(has(families, '"EliteBoard"')).toBe(false)
			expect(has(families, "HumanoidDisplayDistanceType.Viewer")).toBe(false)
			local client = fs.readFile("src/client/Controllers/Map/EnemyIntentController.luau")
			expect(has(client, "Behavior.Stack.Instructions[state] or {}")).toBe(true)
			expect(has(client, 'model:GetAttribute("Hidden") == true')).toBe(true)
			expect(has(client, "board.SizeOffset = Vector2.new(0, 0.5)")).toBe(true)
			expect(has(client, "board.StudsOffsetWorldSpace = Vector3.new(0, stack.headGap, 0)")).toBe(true)
			-- one board per enemy
			local _, boards = string.gsub(client, 'board.Name = "Intent"', "")
			expect(boards).toBe(1)
		end)
	end)
end
