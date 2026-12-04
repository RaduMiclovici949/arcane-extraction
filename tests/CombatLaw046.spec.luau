--!strict
-- 0.46 WP16 combat (WP07) and law (WP09) gap batch: wind-up, heavy-hit
-- interrupts, hard-CC diminishing returns, plate wear, heal over time,
-- movement, wand strike, boss tier scaling, stat sheet, corruption, district
-- markers, remains, surrender channel, finish, Watch ranks.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Vector3 = Runtime.Vector3
	local CombatFeel = Runtime.require("ReplicatedStorage/Shared/Config/CombatFeel")
	local Watch = Runtime.require("ReplicatedStorage/Shared/Config/Watch")
	local Statuses = Runtime.require("ReplicatedStorage/Shared/Config/Statuses")
	local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Quests = Runtime.require("ReplicatedStorage/Shared/Config/Quests")
	local StatSheet = Runtime.require("ReplicatedStorage/Shared/Util/StatSheet")
	local CombatMath = Runtime.require("ReplicatedStorage/Shared/Util/CombatMath")
	local CombatRules = Runtime.require("ServerScriptService/Server/Util/CombatRules")
	local WatchRules = Runtime.require("ServerScriptService/Server/Util/WatchRules")
	local Remains = Runtime.require("ServerScriptService/Server/Util/Remains")
	local LawRules = Runtime.require("ServerScriptService/Server/Util/LawRules")
	local CrimePolicy = Runtime.require("ServerScriptService/Server/Util/CrimePolicy")

	local function src(path: string): string
		return fs.readFile(path)
	end

	describe("0.46 WP16 | M5.3 wind-up for powerful spells", function()
		it("basic spells are instant; tier 3-4 attack spells wind up; defensive and movement kinds never do", function()
			local instant, wound = 0, 0
			for _, spell in Spells do
				local seconds = CombatRules.windUp(spell)
				if spell.tier <= 2 or CombatFeel.WindUp.InstantKinds[spell.kind] then
					expect(seconds).toBe(0)
					instant += 1
				else
					expect(seconds > 0).toBe(true)
					wound += 1
				end
			end
			expect(instant > 0 and wound > 0).toBe(true)
		end)
		it("the wind-up slows its caster and the service re-checks everything when it lands", function()
			expect(Statuses.WindUp.speed).toBe("magnitude")
			expect(CombatFeel.WindUp.Slow > 0 and CombatFeel.WindUp.Slow < 1).toBe(true)
			local source = src("src/server/Services/Common/SpellService.luau")
			expect(string.find(source, "local stillNot, c, h, r = readyToCast(player)", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "local why, manaCost = costs()", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "windUps[player] then", 1, true) ~= nil).toBe(true) -- Busy while winding up
		end)
	end)

	describe("0.46 WP16 | M5.8 only heavy hits and interrupt effects interrupt", function()
		it("chip damage does not interrupt; a heavy hit or an interrupt-tagged effect does", function()
			expect(CombatRules.interrupts(5, 100, {})).toBe(false)
			expect(CombatRules.interrupts(14, 100, {})).toBe(false)
			expect(CombatRules.interrupts(15, 100, {})).toBe(true) -- 15% of max health
			expect(CombatRules.interrupts(20, 400, {})).toBe(true) -- flat threshold
			expect(CombatRules.interrupts(1, 100, { interrupt = true })).toBe(true)
			expect(CombatRules.interrupts(0 / 0, 100, {})).toBe(false)
		end)
		it("hard CC statuses interrupt casts, channels and scrolls", function()
			for _, id in { "Root", "Frog", "Silence" } do
				expect(Statuses[id].interrupts).toBe(true)
			end
			expect(
				string.find(
					src("src/server/Services/Map/ConsumableService.luau"),
					"StatusService:OnControlled(interrupted)",
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.46 WP16 | M5.10 hard crowd control diminishing returns", function()
		it("each repeat within the window is shorter, then the target is briefly immune", function()
			local state = CombatRules.newCc()
			expect(CombatRules.diminish(state, 0, 2)).toBe(2)
			expect(CombatRules.diminish(state, 3, 2)).toBe(1)
			expect(CombatRules.diminish(state, 5, 2)).toBe(0.5)
			expect(CombatRules.diminish(state, 6, 2)).toBe(0) -- immune
			expect(CombatRules.diminish(state, 9, 2)).toBe(0)
			-- after immunity and the window, full strength again
			expect(CombatRules.diminish(state, 40, 2)).toBe(2)
		end)
		it("a gap longer than the window resets the count", function()
			local state = CombatRules.newCc()
			CombatRules.diminish(state, 0, 2)
			expect(CombatRules.diminish(state, CombatFeel.HardCC.Window + 1, 2)).toBe(2)
		end)
		it("root, frog and silence are hard CC; slows are not", function()
			expect(Statuses.Root.hardCC and Statuses.Frog.hardCC and Statuses.Silence.hardCC).toBe(true)
			expect(Statuses.Slow.hardCC).toBeNil()
		end)
	end)

	describe("0.46 WP16 | M5.12 / M5.13 armor and healing consumables", function()
		it("Mend Plate is an interruptible ~3 s channel; heal scrolls heal over time", function()
			expect(Items.Scroll_MendPlate.consumable.castTime).toBe(3)
			for _, id in { "Scroll_MinorHeal", "Scroll_GreaterHeal" } do
				local def = Items[id].consumable
				expect(def.overTime).toBe(true)
				expect(def.castTime <= 0.5).toBe(true)
			end
			local perSecond, seconds = CombatRules.healPerSecond(60)
			expect(seconds).toBe(CombatFeel.HealOverTimeSeconds)
			expect(perSecond * seconds).toBe(60)
			expect(Statuses.Mending.hps).toBe("magnitude")
			expect(Statuses.Mending.speed).toBeNil() -- you can move
		end)
		it("plate damage is kept per armor piece; re-equipping never repairs it", function()
			local source = src("src/server/Services/Common/CombatService.luau")
			expect(string.find(source, "plateWear[player][key]", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "refillPlates(player) -- armor changed", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "refillPlates(player, true) -- every run starts", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | M5.5 movement and M5.15 wand strike", function()
		it("walk / sprint / crouch 16 / 23 / 9 and an 8-stud dodge with 0.2 s i-frames on a 3 s cooldown", function()
			local m = CombatFeel.Movement
			expect(m.Walk == 16 and m.Sprint == 23 and m.Crouch == 9).toBe(true)
			expect(CombatRules.modeFactor("Sprint")).toBe(23 / 16)
			expect(CombatRules.modeFactor("Crouch")).toBe(9 / 16)
			expect(CombatRules.modeFactor("Walk")).toBe(1)
			expect(CombatRules.modeFactor("Fly")).toBeNil()
			local velocity = CombatRules.dodgeVelocity(Vector3.new(3, 5, 4)) :: any
			expect(math.abs(velocity.Magnitude * m.DodgeSeconds - m.DodgeStuds) < 1e-6).toBe(true)
			expect(velocity.Y).toBe(0)
			expect(CombatRules.dodgeVelocity(Vector3.new(0, 1, 0))).toBeNil()
			expect(CombatRules.dodgeVelocity(Vector3.new(0 / 0, 0, 1))).toBeNil()
			expect(Statuses.Dodge.invulnerable).toBe(true)
			expect(m.DodgeCooldown).toBe(3)
		end)
		it("the wand strike only works out of mana and is weak", function()
			expect(CombatRules.meleeDamage(50, true)).toBeNil()
			expect(CombatRules.meleeDamage(0, true)).toBe(CombatFeel.Melee.Damage)
			expect(CombatRules.meleeDamage(0, false)).toBe(CombatFeel.Melee.UnarmedDamage)
			expect(CombatRules.meleeDamage(0 / 0, true)).toBeNil()
			expect(CombatFeel.Melee.Damage < 15).toBe(true)
		end)
		it("crouching wizards make no footstep noise", function()
			expect(
				string.find(
					src("src/server/Services/Map/NoiseService.luau"),
					'GetAttribute("MoveMode") ~= "Crouch"',
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.46 WP16 | M5.19 every Path may cast every ordinary spell; affinity boosts it", function()
		it("no ordinary spell names a Path or lineage requirement", function()
			for _, spell in Spells do
				local any = spell :: any
				expect(any.path == nil and any.paths == nil and any.lineage == nil and any.requiresPath == nil).toBe(
					true
				)
			end
		end)
		it("a matching element affinity adds damage; another element doesn't", function()
			local stats = { fireDamage = 0.1 }
			expect(CombatMath.additiveDamage(stats, "Fire") > 0).toBe(true)
			expect(CombatMath.additiveDamage(stats, "Frost")).toBe(0)
		end)
	end)

	describe("0.46 WP16 | M10.10 boss difficulty by tier and party", function()
		it("tier 1 is the solo base; higher tiers are tougher; group scaling stacks on top", function()
			expect(CombatRules.bossTierScale(1)).toBe(1)
			expect(CombatRules.bossTierScale(2) > 1).toBe(true)
			expect(CombatRules.bossTierScale(4) >= CombatRules.bossTierScale(3)).toBe(true)
			expect(CombatRules.bossTierScale(nil)).toBe(1)
			expect(CombatRules.bossTierScale(99)).toBe(CombatRules.bossTierScale(4))
			expect(
				string.find(
					src("src/server/Services/Map/EncounterService.luau"),
					"CombatRules.bossTierScale(region and region.tier)",
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.46 WP16 | IP.3 one stat snapshot for server and client", function()
		it("rows list only changed stats, sorted, with shared formatting", function()
			local rows = StatSheet.rows({ manaCost = 0.9, maxMana = 25, monocle = true, cooldown = 1 })
			expect(#rows).toBe(3)
			expect(rows[1].key).toBe("manaCost")
			expect(rows[1].text).toBe("-10%")
			expect(rows[2].text).toBe("+25")
			expect(rows[3].text).toBe("yes")
		end)
	end)

	describe("0.46 WP16 | CAT.boss.1 arena recovery lane and permanent gate", function()
		it("every boss arena builds a marked lane to an always-open gate outside its radius", function()
			local source = src("src/server/Util/AuthoredArena.luau")
			expect(string.find(source, "function Arena.fixtures", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "center + outward * (radius + 6)", 1, true) ~= nil).toBe(true)
			-- 0.47 E OB-E-31: the sign text moved to Config/Strings (same text)
			expect(string.find(source, 'Text.get("Encounter.RecoveryLane")', 1, true) ~= nil).toBe(true)
			expect(
				string.find(
					src("src/shared/Config/Strings.luau"),
					'["Encounter.RecoveryLane"] = "Public recovery lane"',
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)

	describe("0.46 WP16 | A16 / GC.B.20 Watch corruption", function()
		it("the server sets the bribe from carried coins (the client sends no number)", function()
			expect(WatchRules.bribeAmount(100)).toBe(math.floor(100 * Watch.BribeShare))
			expect(WatchRules.bribeAmount(1)).toBeNil()
			expect(WatchRules.bribeAmount(0)).toBeNil()
			expect(WatchRules.bribeAmount(0 / 0)).toBeNil()
		end)
		it("denied without personal equipment to fall back on, or while already suspended", function()
			expect((WatchRules.canCorrupt(true, false))).toBe(true)
			expect((WatchRules.canCorrupt(false, false))).toBe(false)
			expect((WatchRules.canCorrupt(true, true))).toBe(false)
		end)
		it(
			"a corrupt officer has no authority (CrimePolicy) and the remediation quest restores qualification",
			function()
				local ctx = { actorState = "Police", targetState = "Red", actorCorrupt = true }
				expect(CrimePolicy.classify("AttackPlayer", ctx).allowed).toBe(false)
				local quest = Quests.ById[Watch.RemediationQuest]
				expect(quest ~= nil and quest.remediation == true).toBe(true)
				expect(quest.reward.gold).toBeNil() -- no paid clean slate
				expect(Watch.CorruptionReputation).toBe(-100)
				local corruption = src("src/server/Services/Map/CorruptionService.luau")
				expect(string.find(corruption, "data.Law.SuspendedUntilQuest = true", 1, true) ~= nil).toBe(true)
				expect(string.find(corruption, "PoliceService:Reclaim(officer)", 1, true) ~= nil).toBe(true)
				local quests = src("src/server/Services/Common/QuestService.luau")
				expect(string.find(quests, "data.Law.SuspendedUntilQuest = nil", 1, true) ~= nil).toBe(true)
			end
		)
	end)

	describe("0.46 WP16 | M4.6 district marker fades without fresh evidence", function()
		it("the marker is active ~30 s after the last sighting and the spot is coarse", function()
			local wanted = LawRules.newWanted()
			expect(LawRules.markerActive(wanted, 0)).toBe(false)
			LawRules.sighted(wanted, "NorthEast", 100, Vector3.new(123, 7, -58))
			expect(LawRules.markerActive(wanted, 129)).toBe(true)
			expect(LawRules.markerActive(wanted, 100 + LawRules.MarkerSeconds + 1)).toBe(false)
			local spot = wanted.lastKnown :: any
			expect(spot.X % LawRules.LastKnownGrid).toBe(0)
			expect(spot.Z % LawRules.LastKnownGrid).toBe(0)
			expect(spot.Y).toBe(0)
			expect(LawRules.MarkerSeconds).toBe(Watch.MarkerSeconds)
		end)
	end)

	describe("0.46 WP16 | M4.15 / M4.10 remains", function()
		it("bound and insured items never lie on the ground; each uid once", function()
			local lost = {
				{ uid = "a", id = "Wand_T1" },
				{ uid = "b", id = "Wand_T1", bound = true },
				{ uid = "c", id = "Wand_T1" },
				{ uid = "a", id = "Wand_T1" },
			}
			local items = Remains.eligible(lost, { c = true })
			expect(#items).toBe(1)
			expect(items[1].uid).toBe("a")
		end)
		it("taking moves what fits, leaves the rest, and never gives an item twice", function()
			local ledger = Remains.new()
			local bag = Remains.add(ledger, 1, { { uid = "x" }, { uid = "y" } }, 0, Watch.CorpseSeconds) :: any
			local room = 1
			local taken = Remains.take(ledger, bag.id, 1, function()
				if room > 0 then
					room -= 1
					return true
				end
				return false
			end)
			expect(#taken).toBe(1)
			expect(#ledger.bags[bag.id].items).toBe(1)
			local rest = Remains.take(ledger, bag.id, 2, function()
				return true
			end)
			expect(#rest).toBe(1)
			expect(ledger.bags[bag.id]).toBeNil()
			expect(#Remains.take(ledger, bag.id, 3, function()
				return true
			end)).toBe(0)
		end)
		it("the Watch confiscates (nobody gets it) and remains expire after ~300 s", function()
			local ledger = Remains.new()
			local bag = Remains.add(ledger, 1, { { uid = "x" } }, 0, Watch.CorpseSeconds) :: any
			expect(Remains.confiscate(ledger, bag.id)).toBe(1)
			expect(Remains.confiscate(ledger, bag.id)).toBe(0)
			local later = Remains.add(ledger, 1, { { uid = "y" } }, 0, Watch.CorpseSeconds) :: any
			expect(#Remains.expire(ledger, 299)).toBe(0)
			expect(#Remains.expire(ledger, 300)).toBe(1)
			expect(ledger.bags[later.id]).toBeNil()
			expect(Remains.add(ledger, 1, {}, 0, 300)).toBeNil()
		end)
	end)

	describe("0.46 WP16 | GC.B.22 surrender channel and GC.B.25 finish", function()
		it("surrender completes only after 3 s, standing still, unhurt, with an officer near", function()
			expect(WatchRules.surrenderHolds(3, 0, true, false)).toBe(true)
			expect(WatchRules.surrenderHolds(1, 0, true, false)).toBe(false)
			expect(WatchRules.surrenderHolds(3, 10, true, false)).toBe(false)
			expect(WatchRules.surrenderHolds(3, 0, false, false)).toBe(false)
			expect(WatchRules.surrenderHolds(3, 0, true, true)).toBe(false)
			expect(Watch.SurrenderHoldSeconds).toBe(3)
		end)
		it("only a Red wizard finishes a hostile downed player (~2 s)", function()
			expect(WatchRules.canFinish("Red", "Red", false)).toBe(true)
			expect(WatchRules.canFinish("Red", "Police", false)).toBe(true)
			expect(WatchRules.canFinish("Red", "Red", true)).toBe(false)
			expect(WatchRules.canFinish("Police", "Red", false)).toBe(false)
			expect(WatchRules.canFinish("Ghost", "Red", false)).toBe(false)
			expect(Watch.FinishHoldSeconds).toBe(2)
			local downed = src("src/server/Services/Map/DownedService.luau")
			expect(string.find(downed, "info.source and not info.finish", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.46 WP16 | GC.B.23 Watch ranks", function()
		it("thresholds 0/100/400/1000/2500/5000 give titles, no combat stat", function()
			local thresholds = {}
			for _, rank in Watch.Ranks do
				table.insert(thresholds, rank.threshold)
				local any = rank :: any
				expect(any.damage == nil and any.bonus == nil).toBe(true)
			end
			expect(table.concat(thresholds, "/")).toBe("0/100/400/1000/2500/5000")
			expect(WatchRules.rank(0)).toBe(1)
			expect(WatchRules.rank(99)).toBe(1)
			expect(WatchRules.rank(100)).toBe(2)
			expect(WatchRules.rank(4999)).toBe(5)
			expect(WatchRules.rank(1e9)).toBe(6)
			expect(WatchRules.rank(0 / 0)).toBe(1)
		end)
	end)

	describe("0.46 WP16 | GC.B.2 / GC.B.18 visible zones and a district-only bounty board", function()
		it("hostile zones are outlined and signed on the client; the board never names anyone", function()
			local law = src("src/client/Controllers/Map/LawController.luau")
			expect(string.find(law, "SelectionBox", 1, true) ~= nil).toBe(true)
			-- MON.11: the sign text lives in Config/Strings
			expect(string.find(law, "Ui.Law.RESTRICTEDEnteringIsA", 1, true) ~= nil).toBe(true)
			local strings = src("src/shared/Config/Strings.luau")
			expect(string.find(strings, "entering is a crime", 1, true) ~= nil).toBe(true)
			local wanted = src("src/server/Services/Map/WantedService.luau")
			expect(string.find(wanted, "function WantedService:Board()", 1, true) ~= nil).toBe(true)
			expect(string.find(wanted, "DisplayName", 1, true)).toBeNil()
		end)
	end)
end
