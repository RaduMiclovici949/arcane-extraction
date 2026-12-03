--!strict
-- 0.46 WP14 social + WP03 world: cooperative quest credit, team duels,
-- leaderboards, practice trials, Waygate camping, safe arrival, night
-- enemies and destructible objects (pure rules + config links).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/Util/"
	local CoopCredit = Runtime.require(Server .. "CoopCredit")
	local TeamDuel = Runtime.require(Server .. "TeamDuel")
	local CampingRules = Runtime.require(Server .. "CampingRules")
	local SafeSpawn = Runtime.require(Server .. "SafeSpawn")
	local LeaderboardRules = Runtime.require(Server .. "LeaderboardRules")
	local TrialRules = Runtime.require(Server .. "TrialRules")
	local Catalog = Runtime.require(Server .. "AuthoredCatalog")
	local Evidence = Runtime.require(Server .. "AuthoredQuestEvidence")
	local Camping = Runtime.require(Shared .. "Config/Camping")
	local Night = Runtime.require(Shared .. "Config/Night")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Boards = Runtime.require(Shared .. "Config/Leaderboards")
	local Season = Runtime.require(Shared .. "Config/Season")
	local SquadPlay = Runtime.require(Shared .. "Config/SquadPlay")
	local Destructibles = Runtime.require(Shared .. "Config/Destructibles")
	local Services = require("./lib/Services")

	describe("0.46 WP14 | cooperative quest credit (FD42.23, WS.41, CAT.q.4)", function()
		it("exactly the 43 catalog quests marked for squad credit are cooperative", function()
			local n = 0
			for _, def in Catalog.Quests do
				if CoopCredit.isCooperative(def) then
					n += 1
				end
			end
			expect(n).toBe(43)
		end)
		local function mate(userId: number, distance: number?, acceptedAt: number?, alive: boolean?): any
			return {
				userId = userId,
				alive = alive ~= false,
				distance = distance,
				instance = if acceptedAt
					then { id = `q{userId}`, characterId = userId, acceptedAt = acceptedAt }
					else nil,
			}
		end
		it("only present, alive mates who accepted before the event share credit", function()
			local mates = {
				mate(2, 20, 50), -- eligible
				mate(3, 400, 50), -- too far
				mate(4, 20, nil), -- never accepted
				mate(5, 20, 150), -- accepted after the event
				mate(6, 20, 50, false), -- down
				mate(7, nil, 50), -- elsewhere
				mate(1, 0, 50), -- the producer
			}
			local out = CoopCredit.eligible(1, 100, mates, SquadPlay.CoopRange)
			expect(#out).toBe(1)
			expect(out[1].userId).toBe(2)
		end)
		it("the shared copy targets the mate's own instance with a distinct receipt", function()
			local proof = {
				characterId = 1,
				questInstanceId = "q1",
				receiptId = "abc-123",
				targetId = "t",
				source = "s",
				at = 100,
				fields = { a = 1 },
			}
			local copy = CoopCredit.share(proof, mate(2, 10, 50))
			expect(copy.characterId).toBe(2)
			expect(copy.questInstanceId).toBe("q2")
			expect(copy.receiptId ~= proof.receiptId).toBe(true)
			expect(copy.fields.sharedFrom).toBe(1)
			expect(proof.fields.sharedFrom).toBe(nil) -- the original is untouched
			expect(CoopCredit.receiptFor(string.rep("x", 118), 99)).toBe(nil)
		end)
		it("each mate is finalized against their own instance once (duplicate receipt refused)", function()
			local id
			for questId, def in Catalog.Quests do
				if
					CoopCredit.isCooperative(def)
					and #def.objective.requirements == 1
					and next(def.objective.constraints) == nil
				then
					id = questId
					break
				end
			end
			if not id then
				return
			end
			local def = Catalog.Quests[id]
			local req = def.objective.requirements[1]
			local mine = Evidence.new(1, id, "inst-1", 10)
			local theirs = Evidence.new(2, id, "inst-2", 10)
			local fields = {}
			for _, key in req.evidenceFields do
				fields[key] = true
			end
			for key, value in req.bindings do
				if key ~= "targetId" and key ~= "allowedTargetIds" then
					fields[key] = value
				end
			end
			local proof = {
				characterId = 1,
				questInstanceId = "inst-1",
				targetId = req.bindings.targetId
					or (req.bindings.allowedTargetIds and req.bindings.allowedTargetIds[1]),
				source = req.source,
				receiptId = "r-1",
				at = 20,
				fields = fields,
				authorizedBranch = true,
				verifiedPredicate = true,
			}
			expect(Evidence.record(mine, proof)).toBe(true)
			local shared = CoopCredit.share(proof, {
				userId = 2,
				alive = true,
				distance = 1,
				instance = { id = theirs.id, characterId = 2, acceptedAt = theirs.acceptedAt },
			})
			expect(Evidence.record(theirs, shared)).toBe(true)
			expect(Evidence.record(theirs, shared)).toBe(false)
		end)
	end)

	describe("0.46 WP14 | team duels (M11.3)", function()
		it("sides must be equal 1v1 / 2v2 / 3v3 with nobody on both", function()
			expect((TeamDuel.valid({ 1, 2 }, { 3, 4 }, SquadPlay.TeamDuelSizes))).toBe(true)
			expect((TeamDuel.valid({ 1, 2, 3 }, { 4, 5, 6 }, SquadPlay.TeamDuelSizes))).toBe(true)
			expect((TeamDuel.valid({ 1 }, { 2 }, SquadPlay.TeamDuelSizes))).toBe(true)
			expect((TeamDuel.valid({ 1, 2 }, { 3 }, SquadPlay.TeamDuelSizes))).toBe(false)
			expect((TeamDuel.valid({ 1, 2, 3, 4 }, { 5, 6, 7, 8 }, SquadPlay.TeamDuelSizes))).toBe(false)
			expect((TeamDuel.valid({ 1, 2 }, { 2, 3 }, SquadPlay.TeamDuelSizes))).toBe(false)
		end)
		it("only opponents may hit each other; a side loses when all are out", function()
			local match = TeamDuel.new({ 1, 2 }, { 3, 4 })
			expect(TeamDuel.opponents(match, 1, 3)).toBe(true)
			expect(TeamDuel.opponents(match, 1, 2)).toBe(false)
			expect(TeamDuel.opponents(match, 1, 9)).toBe(false)
			expect(TeamDuel.knockOut(match, 3)).toBe(nil)
			expect(TeamDuel.opponents(match, 1, 3)).toBe(false) -- out: can't be hit
			expect(TeamDuel.opponents(match, 3, 1)).toBe(false) -- out: can't hit
			expect(TeamDuel.knockOut(match, 4)).toBe(1)
		end)
	end)

	describe("0.46 WP14 | leaderboards (M9.20)", function()
		local save = {
			Level = 40,
			Stats = { GoldEarned = 1200, Kills = 30, Bosses = 2, Arrests = 4 },
			Grimoire = { a = 1, b = 1 },
			Progress = { Atlas = { x = 1 } },
			Extras = { Mastery = { Fireball = 100, FrostBolt = 50 } },
			Identity = { PathXP = 200, Paths = { Cryomancer = 30 } },
			Ascension = { Rank = 2 },
		}
		it("every category has a value from the save", function()
			local v = LeaderboardRules.values(save)
			expect(v.Wealth).toBe(1200)
			expect(v.Discoveries).toBe(3)
			expect(v.Mastery).toBe(380)
			expect(v.Prestige).toBe(240)
			expect(v.Combat).toBe(50)
			expect(v.Police).toBe(4)
			for _, category in Boards.Categories do
				expect(type(v[category])).toBe("number")
			end
		end)
		it("weekly / seasonal gains never go negative (an Ascension reset)", function()
			local d = LeaderboardRules.deltas({ Prestige = 140, Wealth = 100 }, { Prestige = 101, Wealth = 160 })
			expect(d.Prestige).toBe(0)
			expect(d.Wealth).toBe(60)
		end)
		it("periods: lifetime always, weekly by week, seasonal only while a season runs", function()
			expect(LeaderboardRules.periodKey("Lifetime", 0)).toBe("life")
			expect(LeaderboardRules.periodKey("Weekly", 604800 * 3 + 5)).toBe("w3")
			expect(LeaderboardRules.periodKey("Seasonal", Season.StartsAt + 10)).toBe(Season.Id)
			expect(LeaderboardRules.periodKey("Seasonal", Season.StartsAt - 10)).toBe(nil)
			expect(LeaderboardRules.periodKey("Monthly", 0)).toBe(nil)
		end)
		it("Studio test players are never recorded", function()
			expect(LeaderboardRules.eligible(-1)).toBe(false)
			expect(LeaderboardRules.eligible(0)).toBe(false)
			expect(LeaderboardRules.eligible(123)).toBe(true)
		end)
		it("the service records lifetime values and adds weekly / seasonal gains", function()
			local env = Services.engine(Runtime)
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/LeaderboardService",
				env,
				{ Net = Services.net() }
			)
			service.UseMemory = true
			local now = Season.StartsAt + 100
			service:Record(7, { Wealth = 500 }, { Wealth = 500 }, now)
			service:Record(7, { Wealth = 800 }, { Wealth = 300 }, now)
			service:Record(-3, { Wealth = 99999 }, { Wealth = 99999 }, now)
			expect(service:Top("Wealth", "Lifetime", now)[1].value).toBe(800)
			expect(#service:Top("Wealth", "Lifetime", now)).toBe(1)
			expect(service:Top("Wealth", "Weekly", now)[1].value).toBe(800)
			expect(service:Top("Wealth", "Seasonal", now)[1].value).toBe(800)
			expect(#service:Top("Nope", "Lifetime", now)).toBe(0)
		end)
	end)

	describe("0.46 WP14 | Practice Yard trials (GC.E.4)", function()
		it("rings only count in order and the run is timed", function()
			local run = TrialRules.start("Course", 3, 60, 100)
			expect(TrialRules.passRing(run, 2)).toBe(false)
			expect(TrialRules.passRing(run, 1)).toBe(true)
			expect(TrialRules.passRing(run, 1)).toBe(false)
			TrialRules.passRing(run, 2)
			expect((TrialRules.status(run, 120))).toBe(nil)
			TrialRules.passRing(run, 3)
			local status, time = TrialRules.status(run, 130)
			expect(status).toBe("finished")
			expect(time).toBe(30)
		end)
		it("targets in any order; out of time fails; best keeps the lowest", function()
			local run = TrialRules.start("SpellTrial", 2, 10, 0)
			expect(TrialRules.hitTarget(run)).toBe(true)
			expect((TrialRules.status(run, 11))).toBe("failed")
			expect(TrialRules.best(nil, 12)).toBe(12)
			expect(TrialRules.best(9, 12)).toBe(9)
			expect(TrialRules.best(15, 12)).toBe(12)
		end)
	end)

	describe("0.46 WP03 | Waygate camping (GC.A.16)", function()
		it("90 s within 25 studs draws one response, then a cooldown", function()
			local t = CampingRules.new()
			local fired = 0
			for s = 1, 200 do
				if CampingRules.step(t, Camping, 1, 10, s % 7, 0, s, false) then
					fired += 1
				end
			end
			expect(fired).toBe(1)
		end)
		it("extracting or walking away resets; standing still near a gate counts", function()
			local t = CampingRules.new()
			local fired = false
			for s = 1, 89 do
				CampingRules.step(t, Camping, 1, 10, s, 0, s, false)
			end
			CampingRules.step(t, Camping, 1, 10, 0, 0, 90, true) -- channel: legal use
			for s = 91, 150 do
				fired = fired or CampingRules.step(t, Camping, 1, 10, s, 0, s, false)
			end
			expect(fired).toBe(false)
			local still = CampingRules.new()
			local farmed = false
			for s = 1, 95 do
				farmed = farmed or CampingRules.step(still, Camping, 1, 40, 5, 5, s, false)
			end
			expect(farmed).toBe(true)
		end)
	end)

	describe("0.46 WP03 | safe arrival (GC.A.9)", function()
		local spawns = { { x = 0, z = 0 }, { x = 200, z = 0 }, { x = 400, z = 0 } }
		it("picks a spawn 60+ studs from hostiles and outside buildings / zones", function()
			local hostiles = { { x = 10, z = 0 }, { x = 400, z = 30 } }
			expect(SafeSpawn.pick(spawns, hostiles, {}, 60)).toBe(2)
			local building = { { x = 200, z = 0, hx = 10, hz = 10, yaw = 0 } }
			expect(SafeSpawn.pick(spawns, hostiles, building, 60)).toBe(nil)
			expect(SafeSpawn.isSafe({ x = 0, z = 0 }, {}, {}, 60)).toBe(true)
		end)
		it("with none safe, the fallback is the spawn farthest from hostiles", function()
			local hostiles = { { x = 0, z = 0 }, { x = 400, z = 10 } }
			expect(SafeSpawn.farthest(spawns, hostiles, {})).toBe(2)
		end)
		it("rotated boxes follow the CFrame yaw", function()
			local long = { x = 0, z = 0, hx = 20, hz = 2, yaw = math.pi / 2 }
			expect(SafeSpawn.isSafe({ x = 0, z = 15 }, {}, { long }, 60)).toBe(false)
			expect(SafeSpawn.isSafe({ x = 15, z = 0 }, {}, { long }, 60)).toBe(true)
		end)
	end)

	describe("0.46 WP03 | night enemies and destructibles (M10.4, M10.14, M5.16)", function()
		it("every night variant and the night bonus exist as data", function()
			for base, night in Night.Variants do
				expect(Guards[base] ~= nil).toBe(true)
				expect(Guards[night] ~= nil).toBe(true)
				expect(Guards[night].drops ~= nil).toBe(true)
			end
			expect(Items[Night.Bonus.item] ~= nil).toBe(true)
			expect(Night.Bonus.extraRolls >= 1).toBe(true)
		end)
		it("destructibles have health and props respawn", function()
			for _, prop in Destructibles.Props do
				expect(prop.health > 0 and prop.respawn > 0).toBe(true)
			end
			expect(Destructibles.Props[Destructibles.Scatter.kind] ~= nil).toBe(true)
			expect(Destructibles.Door.health > 0 and Destructibles.Window.health > 0).toBe(true)
		end)
	end)
end
