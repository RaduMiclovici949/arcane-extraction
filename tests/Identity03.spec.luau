--!strict
-- Update 0.3 WP2: lineages, Paths, the combat model's damage pipeline and
-- caps, enhancement rules, effective power and IdentityService.
-- "Regression | ..." = intended 0.3 behavior.

local Services = require("./lib/Services")
local task = require("@lune/task")
local Saves = require("./fixtures/Saves")

local function near(a: number, b: number, eps: number?): boolean
	return math.abs(a - b) <= (eps or 1e-9)
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Lineages = Runtime.require("ReplicatedStorage/Shared/Config/Lineages")
	local Paths = Runtime.require("ReplicatedStorage/Shared/Config/Paths")
	local StatCaps = Runtime.require("ReplicatedStorage/Shared/Config/StatCaps")
	local GearStats = Runtime.require("ReplicatedStorage/Shared/Config/GearStats")
	local Modifiers = Runtime.require("ReplicatedStorage/Shared/Util/Modifiers")
	local IdentityStats = Runtime.require("ReplicatedStorage/Shared/Util/IdentityStats")
	local CombatMath = Runtime.require("ReplicatedStorage/Shared/Util/CombatMath")
	local Enhancement = Runtime.require("ReplicatedStorage/Shared/Util/Enhancement")
	local EffectivePower = Runtime.require("ReplicatedStorage/Shared/Util/EffectivePower")
	local FeatureFlags = Runtime.require("ReplicatedStorage/Shared/Util/FeatureFlags")

	describe("Regression | lineage and Path catalogues", function()
		it("49 lineages (7 families x 7 rarities), 12 Paths, 7 starting Commons", function()
			expect(#Lineages.List).toBe(49)
			expect(#Paths.List).toBe(12)
			expect(#Lineages.Commons).toBe(7)
			for _, id in Lineages.Commons do
				expect(Lineages.ById[id].rarity).toBe("Common")
			end
		end)
		it("roll odds: each pool sums to 100, free rolls never give Mythical/Divine", function()
			local gameplay, premium, seen = 0, 0, {}
			for _, lineage in Lineages.List do
				if not seen[lineage.rarity] then
					seen[lineage.rarity] = true
					gameplay += lineage.gameplayOdds
					premium += lineage.premiumOdds
				end
				if lineage.rarity == "Mythical" or lineage.rarity == "Divine" then
					expect(lineage.gameplayOdds).toBe(0)
				end
			end
			expect(near(gameplay, 100)).toBe(true)
			expect(near(premium, 100)).toBe(true)
		end)
	end)

	describe("Regression | every lineage x Path x tier combination is valid and capped", function()
		it(
			"588 pairs x levels 1/50 x 4 tiers: no bad modifiers, all within caps, mastery never lowers a stat",
			function()
				local cases = 0
				for _, lineage in Lineages.List do
					for _, path in Paths.List do
						local low, lowProblems = Modifiers.combine(
							IdentityStats.modifiers(lineage.id, path.id, 1),
							GearStats.Rules,
							StatCaps.Caps
						)
						local high, highProblems = Modifiers.combine(
							IdentityStats.modifiers(lineage.id, path.id, 50),
							GearStats.Rules,
							StatCaps.Caps
						)
						if #lowProblems + #highProblems > 0 then
							error(`{lineage.id}/{path.id}: {(lowProblems[1] or highProblems[1]).problem}`)
						end
						for stat, value in high do
							expect(value == value and value ~= math.huge).toBe(true)
							local cap = StatCaps.Caps[stat]
							if cap and cap.max then
								expect(value).toBeAtMost(cap.max)
							end
							expect(value).toBeAtLeast(low[stat] or 0)
						end
						for element in StatCaps.ElementStat do
							local additive = CombatMath.additiveDamage(high, element)
							expect(additive).toBeAtMost(StatCaps.DamageAdditiveCap)
							local previous = 0
							for tier = 1, 4 do
								local hit = CombatMath.damage({
									base = 22,
									wandMultiplier = StatCaps.WandMultiplier[tier],
									additive = additive,
								})
								expect(hit).toBeAtLeast(previous) -- higher tier never weaker
								previous = hit
								cases += 1
							end
						end
					end
				end
				expect(cases).toBe(49 * 12 * 8 * 4)
			end
		)
		it("Path bonuses follow the level formula, secondary zero at level 1", function()
			local pyro = Paths.ById.Pyromancer
			expect(near(IdentityStats.pathPrimary(pyro, 1), 0.12)).toBe(true)
			expect(near(IdentityStats.pathPrimary(pyro, 50), 0.20)).toBe(true)
			expect(near(IdentityStats.pathPrimary(pyro, 25.5), 0.16)).toBe(true)
			expect(IdentityStats.pathSecondary(pyro, 1)).toBe(0)
			expect(near(IdentityStats.pathSecondary(pyro, 50), 0.10)).toBe(true)
			expect(near(IdentityStats.pathPrimary(pyro, 999), 0.20)).toBe(true) -- clamped
			expect(near(IdentityStats.pathPrimary(pyro, 0 / 0), 0.12)).toBe(true)
		end)
		it("unknown lineage or Path ids give no bonuses (fail closed)", function()
			expect(#IdentityStats.modifiers("Nope", "AlsoNope", 50)).toBe(0)
		end)
	end)

	describe("Regression | combat model v0.1 worked examples (LINEAGE_AND_PATH_BALANCE)", function()
		local function fireball(lineage: string, path: string, tier: number): number
			local stats = Modifiers.combine(IdentityStats.modifiers(lineage, path, 50), GearStats.Rules, StatCaps.Caps)
			return CombatMath.damage({
				base = 22,
				wandMultiplier = StatCaps.WandMultiplier[tier],
				additive = CombatMath.additiveDamage(stats, "Fire"),
			})
		end
		it("T1 Phoenixborn mastered Pyromancer Fireball = 30.36", function()
			expect(near(fireball("Phoenixborn", "Pyromancer", 1), 30.36)).toBe(true)
		end)
		it("T2 / T4 Ashborn mastered Pyromancer = 33.825 / 56.826", function()
			expect(near(fireball("Ashborn", "Pyromancer", 2), 33.825)).toBe(true)
			expect(near(fireball("Ashborn", "Pyromancer", 4), 56.826)).toBe(true)
		end)
		it("Divine vs Common on the same mastered Path: about 12.2% more matching damage", function()
			local ratio = fireball("Phoenixborn", "Pyromancer", 1) / fireball("Ashborn", "Pyromancer", 1)
			expect(near(ratio, 1.38 / 1.23)).toBe(true)
		end)
		it("additive bonuses share one 50% cap; crit, resistance and bad input are bounded", function()
			expect(CombatMath.additiveDamage({ damageBonus = 0.4, fireDamage = 0.4 }, "Fire")).toBe(0.5)
			expect(CombatMath.additiveDamage({ fireDamage = 0.4 }, "Frost")).toBe(0)
			expect(near(CombatMath.damage({ base = 10, critChance = 1, canCrit = true }), 10 * (1 + 0.2 * 0.5))).toBe(
				true
			)
			expect(CombatMath.damage({ base = 10, critChance = 1, canCrit = false })).toBe(10)
			expect(near(CombatMath.damage({ base = 10, resistance = 0.9 }), 7)).toBe(true)
			expect(CombatMath.damage({ base = 0 / 0 })).toBe(0)
			expect(CombatMath.damage({ base = -5 })).toBe(0)
			expect(CombatMath.damage({ base = 10, wandMultiplier = math.huge })).toBe(10)
			expect(near(CombatMath.healing(10, 0.9), 13.5)).toBe(true)
		end)
		it("Earth and Nature share one bonus (never counted twice)", function()
			expect(StatCaps.ElementStat.Earth).toBe(StatCaps.ElementStat.Nature)
		end)
	end)

	describe("Regression | enhancement +1..+5 with pity", function()
		it("expected attempts match the balance sheet", function()
			local expected = { 1.00000, 1.17250, 1.51537, 2.11038, 2.94117 }
			for level, value in expected do
				expect(near(Enhancement.expectedAttempts(level), value, 1e-5)).toBe(true)
			end
		end)
		it("a failure keeps the level and counts; the guaranteed attempt always succeeds", function()
			local state = { level = 4, fails = 0 } -- going for +5: 30%, guaranteed on attempt 6
			for _ = 1, 5 do
				local nextState, ok = Enhancement.attempt(state, 0.99)
				expect(ok).toBe(false)
				expect(nextState.level).toBe(4)
				state = nextState
			end
			expect(state.fails).toBe(5)
			local final, ok = Enhancement.attempt(state, 0.99)
			expect(ok).toBe(true)
			expect(final.level).toBe(5)
			expect(final.fails).toBe(0)
			local capped, more = Enhancement.attempt(final, 0)
			expect(more).toBe(false)
			expect(capped.level).toBe(5)
		end)
		it("effects: wand x1.10 at +5, armor +1 HP per plate per level, trinket +2% per level", function()
			expect(near(Enhancement.wandMultiplier(2.1, 5), 2.31)).toBe(true)
			expect(Enhancement.armorBuffer(4, 5)).toBe(20)
			expect(near(Enhancement.trinketScale(3), 1.06)).toBe(true)
		end)
	end)

	describe("Regression | effective power includes identity and has a build fingerprint", function()
		local equipped = {
			Spells = { { uid = "s", id = "Tome_FrostBolt", tier = 1 }, false },
			Armor = false,
			Bag = false,
			Wand = false,
			Trinket = false,
		}
		it("no identity = the 0.25 gear score exactly", function()
			local snapshot = EffectivePower.snapshot(equipped)
			expect(snapshot.power).toBe(snapshot.gearScore)
			expect(snapshot.identity).toBe(1)
		end)
		it("identity raises power, mastery raises it more, fingerprints differ", function()
			local base = EffectivePower.snapshot(equipped, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 1 })
			local mastered =
				EffectivePower.snapshot(equipped, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 50 })
			expect(base.identity > 1).toBe(true)
			expect(mastered.identity > base.identity).toBe(true)
			expect(base.fingerprint ~= mastered.fingerprint).toBe(true)
			local again = EffectivePower.snapshot(equipped, { lineage = "Ashborn", path = "Pyromancer", pathLevel = 1 })
			expect(again.fingerprint).toBe(base.fingerprint)
			expect(again.power).toBe(base.power)
		end)
	end)

	describe("Regression | IdentityService: random Common saved before reveal, free Path once", function()
		local function world(data: any, saveResult: boolean?)
			local env, fakes = Services.engine(Runtime)
			local player = Services.player(7, fakes.Players)
			table.insert(fakes.Players.list, player)
			local choose = Services.signal()
			local notes = {}
			local saves = {}
			local loaded: any
			local net = {
				get = function(name)
					if name == "RequestChoosePath" then
						return { OnServerEvent = choose }
					end
					return {
						OnServerEvent = Services.signal(), -- 0.46 identity remotes
						FireClient = function(_, _, text)
							table.insert(notes, text)
						end,
					}
				end,
			}
			local service = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/IdentityService",
				env,
				{ Net = net, FeatureFlags = FeatureFlags } -- share the flag overrides with the test
			)
			service:Init({
				DataService = {
					GetData = function(_, p)
						return if p == player then data else nil
					end,
					SaveAndWait = function(_, _, _, accept)
						-- what would be written is the current data
						table.insert(
							saves,
							{ lineage = data.Identity.Lineage, revealedBefore = player:GetAttribute("Lineage") }
						)
						return saveResult ~= false and accept(data)
					end,
					OnLoaded = function(_, callback)
						loaded = callback
					end,
				},
				RaidService = { OnSettle = function() end }, -- Path mastery step (0.3 completion)
			})
			service:Start()
			return {
				service = service,
				player = player,
				load = function()
					loaded(player, data)
				end,
				choose = function(id)
					choose:Fire(player, id)
				end,
				saves = saves,
				notes = notes,
			}
		end
		local function fresh(): any
			local data = Saves.ByVersion[10]()
			data.Identity = { Lineage = "", Path = "", PathChosen = false, PathXP = 0 }
			return data
		end

		it("flag off: nothing is rolled, saved or shown", function()
			local data = fresh()
			local w = world(data)
			w.load()
			expect(data.Identity.Lineage).toBe("")
			expect(#w.saves).toBe(0)
			expect(w.player:GetAttribute("Lineage")).toBeNil()
			expect(#w.service:GetModifiers(w.player)).toBe(0)
		end)

		it("flag on: rolls one Common, saves it, and only then reveals it", function()
			FeatureFlags._set("Identities", true)
			local data = fresh()
			local w = world(data)
			w.load()
			local lineage = Lineages.ById[data.Identity.Lineage]
			expect(lineage ~= nil and lineage.rarity == "Common").toBe(true)
			expect(#w.saves).toBe(1)
			expect(w.saves[1].lineage).toBe(data.Identity.Lineage)
			expect(w.saves[1].revealedBefore).toBeNil() -- not shown before the save
			expect(w.player:GetAttribute("Lineage")).toBe(data.Identity.Lineage)
			expect(w.player:GetAttribute("PathRecommended")).toBe(Lineages.Families[lineage.family].path)
			FeatureFlags._set("Identities", nil)
		end)

		it("an unconfirmed save never reveals the roll", function()
			FeatureFlags._set("Identities", true)
			local w = world(fresh(), false)
			w.load()
			expect(w.player:GetAttribute("Lineage")).toBeNil()
			expect(#w.service:GetModifiers(w.player)).toBe(0)
			FeatureFlags._set("Identities", nil)
		end)

		it("no reroll on reconnect: an existing lineage is kept and not re-saved", function()
			FeatureFlags._set("Identities", true)
			local data = fresh()
			data.Identity.Lineage = "Hillfolk"
			local w = world(data)
			w.load()
			w.load()
			expect(data.Identity.Lineage).toBe("Hillfolk")
			expect(#w.saves).toBe(0)
			FeatureFlags._set("Identities", nil)
		end)

		it("the starting roll is uniform over the 7 Commons", function()
			FeatureFlags._set("Identities", true)
			local counts: { [string]: number } = {}
			local w = world(fresh())
			for _ = 1, 7000 do
				local data = fresh()
				local probe = world(data)
				probe.service.Random = w.service.Random
				local id = probe.service:EnsureLineage(probe.player)
				counts[id] = (counts[id] or 0) + 1
			end
			for _, id in Lineages.Commons do
				expect(counts[id] or 0).toBeAtLeast(850)
				expect(counts[id] or 0).toBeAtMost(1150)
			end
			FeatureFlags._set("Identities", nil)
		end)

		it("the Path choice is free once; invalid, repeated or pre-reveal choices are ignored", function()
			FeatureFlags._set("Identities", true)
			local data = fresh()
			local w = world(data)
			w.choose("Pyromancer") -- before reveal
			expect(data.Identity.Path).toBe("")
			w.load()
			task.wait(1.1) -- RequestChoosePath is rate limited to one per second
			w.choose(42)
			w.choose("NotAPath")
			expect(data.Identity.Path).toBe("")
			task.wait(1.1)
			w.choose("Battlemage")
			expect(data.Identity.Path).toBe("Battlemage")
			expect(data.Identity.PathChosen).toBe(true)
			task.wait(1.1) -- past the rate limit
			w.choose("Lifebinder")
			expect(data.Identity.Path).toBe("Battlemage")
			expect(#w.service:GetModifiers(w.player) > 0).toBe(true)
			FeatureFlags._set("Identities", nil)
		end)
	end)
end
