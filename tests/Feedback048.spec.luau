--!strict
-- 0.48 WP04 gameplay feedback (PX03-001..030, PX03-061..070; flag Feedback048).
-- Doc: docs/audits/0.48/FEEDBACK.md. Covers: config coverage (every spell,
-- mapped encounter / event / hazard, broom, guard and motif resolves), the
-- photosensitivity flash cap, critical cues surviving reduced effects, the
-- result / acknowledgement / snapshot rules, and flag-off parity.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local fs = require("@lune/fs")
	local Vector3 = Runtime.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Feedback = Runtime.require(Shared .. "Config/Feedback")
	local Rules = Runtime.require(Shared .. "Util/FeedbackRules")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local BossBodies = Runtime.require(Shared .. "Config/BossBodies047")
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Brooms = Runtime.require(Shared .. "Config/Brooms")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Settings = Runtime.require(Shared .. "Config/Settings")
	local SettingsRules = Runtime.require(Shared .. "Util/SettingsRules")
	local Strings = Runtime.require(Shared .. "Config/Strings048/Feedback")

	local CONTROLLERS = {
		"src/client/Controllers/Common/CombatFeedbackController.luau",
		"src/client/Controllers/Common/TraversalFeedbackController.luau",
		"src/client/Controllers/Common/CraftFeedbackController.luau",
		"src/client/Controllers/Map/EncounterFeedbackController.luau",
	}
	local OWNED = {
		"src/client/Controllers/Common/SpellFxController.luau",
		"src/client/Controllers/Common/BossTelegraphController.luau",
		"src/client/Controllers/Map/EnemyIntentController.luau",
	}

	local function spellIds(): { string }
		local out = {}
		for id, def in Spells do
			if type(def) == "table" and type(def.kind) == "string" then
				table.insert(out, id)
			end
		end
		table.sort(out)
		return out
	end

	describe("0.48 WP04 | config coverage", function()
		it("every Config/Spells id resolves to a school profile and a tier I-IV look (PX03-001/002/007)", function()
			local ids = spellIds()
			expect(#ids).toBeAtLeast(128)
			for _, id in ids do
				local look = Rules.spell(id)
				expect(look ~= nil).toBe(true)
				expect(Feedback.Schools[look.school] ~= nil).toBe(true)
				expect(look.tier >= 1 and look.tier <= 4).toBe(true)
				expect(look.tierLook == Feedback.Tiers[look.tier]).toBe(true)
			end
			expect(Rules.spell("NoSuchSpell")).toBeNil()
			expect(Rules.spell(42)).toBeNil()
		end)

		it(
			"the seven schools are distinct by shape and motion, not colour alone; Watch-issued use the Watch profile",
			function()
				local seen = { motif = {}, impact = {}, miss = {}, gesture = {} }
				for _, school in { "Fire", "Frost", "Storm", "Arcane", "Shadow", "Earth", "Light" } do
					local look = Feedback.Schools[school]
					for field, set in seen do
						expect(set[look[field]]).toBeNil()
						set[look[field]] = true
					end
				end
				expect(Rules.spell("Bind").school).toBe("Watch")
				expect(Rules.spell("SirenLight").school).toBe("Watch")
				expect(Rules.spell("Fireball").school).toBe("Fire")
				-- tiers grow and the strongest tiers are distinct
				for t = 2, 4 do
					expect(Feedback.Tiers[t].scale > Feedback.Tiers[t - 1].scale).toBe(true)
				end
				expect(Feedback.Tiers[1].ring).toBe(false)
				expect(Feedback.Tiers[4].double).toBe(true)
			end
		)

		it("the 126 + 2 spell candidates are real runtime spells (no fake ids)", function()
			expect(#Feedback.Candidates.Spells).toBe(126)
			expect(#Feedback.Candidates.WatchIssued).toBe(2)
			for _, list in { Feedback.Candidates.Spells, Feedback.Candidates.WatchIssued } do
				for _, id in list do
					expect(type(Spells[id]) == "table" and Spells[id].kind ~= nil).toBe(true)
				end
			end
			for _, id in Feedback.Candidates.WatchIssued do
				expect(Spells[id].kind).toBe(Feedback.WatchKind)
			end
		end)

		it("all 80 encounter candidates map to runtime enemies / bosses and get feedback", function()
			expect(#Feedback.Candidates.Encounters).toBe(80)
			for _, id in Feedback.Candidates.Encounters do
				local runtime = Enemies047.CatalogById[id] or Enemies047.ById[id] or BossBodies.ById[id]
				expect(runtime ~= nil).toBe(true)
				local info = Rules.encounter({ AuthoredEnemyId = id, EnemyType = id, EncounterId = id })
				expect(info ~= nil).toBe(true)
				if BossBodies.ById[id] then
					expect(Rules.bossDefeat(id) ~= nil).toBe(true)
					expect(info.boss).toBe(true)
				end
			end
			-- every boss body (and the event bosses) has its own defeat style
			for id in BossBodies.ById do
				expect(Feedback.BossDefeats[id] ~= nil).toBe(true)
			end
		end)

		it("every Config/Guards type resolves to a family look (legacy guards included)", function()
			for typeName, def in Guards do
				if type(def) == "table" then
					local info = Rules.encounter({ EnemyType = typeName })
					expect(info ~= nil).toBe(true)
					expect(table.find(Feedback.Personalities, info.personality) ~= nil).toBe(true)
				end
			end
			expect(Rules.encounter({ EnemyType = "ConstableT2" }).personality).toBe("Territorial")
			expect(Rules.encounter({ EnemyType = "Toad" }).personality).toBe("Cowardly")
			expect(Rules.encounter({ EnemyType = "Nope" })).toBeNil()
		end)

		it("all 80 event candidates map to runtime events (EVn:R -> EVn.R) and resolve", function()
			expect(#Feedback.Candidates.Events).toBe(80)
			for _, source in Feedback.Candidates.Events do
				local runtime = Rules.candidateEvent(source)
				expect(runtime ~= nil).toBe(true)
			end
			for _, def in Events047.List do
				local event = Rules.event(def.id, def.district)
				expect(event ~= nil).toBe(true)
				expect(event.runtime).toBe(def.id)
			end
			for _, row in Events047.Existing do
				local event = Rules.event(row.event, row.district)
				expect(event ~= nil).toBe(true)
				expect(event.runtime).toBe(row.runtime)
			end
			expect(Rules.event("EV99", "H.D01")).toBeNil()
		end)

		it("all 16 natural hazards resolve to a warning level and motif", function()
			local n = 0
			for _, def in Hazards.List do
				n += 1
				local h = Rules.hazard(def.id)
				expect(h ~= nil).toBe(true)
				expect(h.level).toBeAtLeast(2)
			end
			expect(n).toBe(16)
		end)

		it("every broom, motif, sound slot and personality string referenced exists", function()
			for _, def in Brooms.List do
				expect(Feedback.Brooms[def.id] ~= nil).toBe(true)
			end
			local names: { string } = {}
			for _, s in Feedback.Schools do
				table.insert(names, s.motif)
				table.insert(names, s.impact)
				table.insert(names, s.miss)
				expect(Feedback.Sounds[s.sound]).toBe("")
			end
			for _, f in Feedback.Families do
				table.insert(names, f.reaction)
				table.insert(names, f.tell)
			end
			for _, b in Feedback.BossDefeats do
				table.insert(names, b.style)
			end
			for _, e in Feedback.EventKinds do
				table.insert(names, e.motif)
			end
			for _, h in Feedback.HazardKinds do
				table.insert(names, h.motif)
			end
			for _, b in Feedback.Brooms do
				table.insert(names, b.trail)
			end
			for key, v in Feedback.Movement do
				if type(v) == "string" then
					table.insert(names, v)
				end
				local _ = key
			end
			for _, st in Feedback.Stations do
				table.insert(names, st.motif)
			end
			for _, g in Feedback.Gather do
				table.insert(names, g)
			end
			table.insert(names, Feedback.DefaultGather)
			-- literal motif and sound names used by the controllers
			for _, path in CONTROLLERS do
				local source = fs.readFile(path)
				for name in string.gmatch(source, 'FeedbackFx%.motif%(%s*"([%w]+)"') do
					table.insert(names, name)
				end
				for slot in string.gmatch(source, 'FeedbackFx%.cue%(%s*"([%w%.]+)"') do
					expect(Feedback.Sounds[slot]).toBe("")
				end
			end
			for _, name in names do
				expect(Feedback.Motifs[name] ~= nil).toBe(true)
			end
			for _, p in Feedback.Personalities do
				expect(type(Strings[`Ui.Feedback.Personality.{p}`])).toBe("string")
			end
			for _, level in Feedback.Levels do
				expect(type(Strings[level.caption])).toBe("string")
			end
			for _, field in Feedback.Appraisal.Order do
				expect(type(Strings[`Ui.Feedback.Appraise.{field}`])).toBe("string")
			end
		end)
	end)

	describe("0.48 WP04 | photosensitivity and reduced effects", function()
		local full = Rules.effects({})
		local safe = Rules.effects({ PhotosensitiveSafe = true })
		local minimal = Rules.effects({ EffectIntensity = "Minimal", ReducedMotion = true })

		local function worstWindow(fx: any): number
			local gate = Rules.gate()
			local allowed: { number } = {}
			-- a lightning storm: a flash request every frame for 5 s
			for frame = 0, 300 do
				local t = frame / 60
				if Rules.allowFlash(gate, t, fx) then
					table.insert(allowed, t)
				end
			end
			local worst = 0
			for i, t in allowed do
				local n = 0
				for j = i, #allowed do
					if allowed[j] - t < 1 then
						n += 1
					end
				end
				worst = math.max(worst, n)
			end
			return worst
		end

		it("never more than 3 flashes in any second; 1 in safe mode (WCAG 2.3.1)", function()
			expect(worstWindow(full)).toBeAtMost(3)
			expect(worstWindow(full)).toBeAtLeast(1)
			expect(worstWindow(safe)).toBeAtMost(1)
			expect(Feedback.Flash.MaxPerSecond).toBeAtMost(3)
		end)

		it("safe mode is never white; a refused flash is still drawn softly (no lost information)", function()
			expect(Rules.flashStyle(safe, true).white).toBe(false)
			expect(Rules.flashStyle(safe, true).transparency).toBeAtLeast(Feedback.Flash.SafeMinTransparency)
			expect(Rules.flashStyle(full, true).white).toBe(true)
			local refused = Rules.flashStyle(full, false)
			expect(refused.white).toBe(false)
			expect(refused.transparency < 1).toBe(true)
		end)

		it("critical telegraph cues keep their outlines, glyph and caption under Minimal + Reduced motion", function()
			for level = 1, #Feedback.Levels do
				local a = Rules.cue(level, full)
				local b = Rules.cue(level, minimal)
				expect(b.visible).toBe(true)
				expect(b.outlines).toBe(a.outlines)
				expect(b.glyph).toBe(a.glyph)
				expect(b.caption).toBe(a.caption)
				expect(b.pulseHz).toBe(0) -- motion stops, information stays
				expect(a.pulseHz).toBeAtMost(Feedback.TellPulseCap)
				expect(Rules.cue(level, safe).pulseHz).toBe(0)
			end
			-- decoration (not critical) goes to zero
			expect(Rules.decor(minimal, 8)).toBe(0)
			expect(Rules.decor(Rules.effects({ EffectIntensity = "Reduced" }), 8)).toBe(4)
			expect(Rules.decor(full, 0 / 0)).toBe(0)
		end)

		it("telegraph hierarchy: greater danger, stronger cue (PX03-017)", function()
			for level = 2, #Feedback.Levels do
				local a, b = Rules.cue(level - 1, full), Rules.cue(level, full)
				expect(#b.glyph > #a.glyph).toBe(true)
				expect(b.outlines >= a.outlines).toBe(true)
			end
			local minion = Rules.tellLevel("Melee", { rank = 1 })
			local veteran = Rules.tellLevel("Melee", { rank = 3 })
			local elite = Rules.tellLevel("Melee", { rank = 4 })
			local boss = Rules.tellLevel("Pattern", { rank = 1, boss = true })
			expect(veteran > minion).toBe(true)
			expect(elite > veteran).toBe(true)
			expect(boss > minion).toBe(true)
			expect(Rules.tellLevel("Melee", { rank = 4, elite = true, boss = true })).toBe(4)
			expect(Rules.tellLevel("Hazard", { hazard = "damage" }) > Rules.tellLevel("Hazard", { hazard = "debuff" })).toBe(
				true
			)
		end)

		it(
			"the draw kit honours settings: critical pieces survive Minimal, motion stops under Reduced motion",
			function()
				local source = fs.readFile("src/client/Util/FeedbackFx.luau")
				expect(string.find(source, "if critical and n < 1 then", 1, true) ~= nil).toBe(true)
				expect(string.find(source, 'if fx.motion then def.motion else "Still"', 1, true) ~= nil).toBe(true)
				expect(string.find(source, "FeedbackRules.allowFlash(gate, now, fx)", 1, true) ~= nil).toBe(true)
			end
		)
	end)

	describe("0.48 WP04 | facts, never fake results", function()
		it("only the server's 'hit' result is a confirmed hit; a bare hit flag is not (PX03-005/006/014)", function()
			expect(Rules.outcome(true, "hit")).toBe("hit")
			expect(Rules.isConfirmedHit(Rules.outcome(true, nil))).toBe(false) -- flag off / old server
			expect(Rules.outcome(true, nil)).toBe("blocked")
			expect(Rules.outcome(false, nil)).toBe("surface")
			expect(Rules.outcome(false, "expire")).toBe("fizzle")
			expect(Rules.outcome(true, "blocked")).toBe("blocked")
			expect(Rules.outcome(false, "nonsense")).toBe("surface")
			local me = Vector3.new(0, 0, 0)
			expect(Rules.nearMiss("surface", Vector3.new(3, 0, 0), me, 6)).toBe(true)
			expect(Rules.nearMiss("hit", Vector3.new(3, 0, 0), me, 6)).toBe(false)
			expect(Rules.nearMiss("surface", Vector3.new(30, 0, 0), me, 6)).toBe(false)
			expect(Rules.nearMiss("surface", Vector3.new(3, 0, 0), nil, 6)).toBe(false)
		end)

		it("input acknowledgement only on a rising local cooldown; stale or repeated frames do not re-fire", function()
			local edges = Rules.ackEdges({}, { Fireball = 1.2, FrostBolt = 0 })
			expect(#edges).toBe(1)
			expect(edges[1]).toBe("Fireball")
			expect(#Rules.ackEdges({ Fireball = 1.2 }, { Fireball = 1.18 })).toBe(0) -- same cast, still cooling
			-- a rejection clears the local cooldown; the next real press acknowledges again
			expect(#Rules.ackEdges({ Fireball = 1.18 }, { Fireball = 0 })).toBe(0)
			expect(#Rules.ackEdges({ Fireball = 0 }, { Fireball = 1.2 })).toBe(1)
		end)

		it("ward absorption = the ShieldHP drop only", function()
			expect(Rules.absorbed(20, 12)).toBe(8)
			expect(Rules.absorbed(12, 20)).toBe(0)
			expect(Rules.absorbed(10, nil)).toBe(10)
			expect(Rules.absorbed(nil, nil)).toBe(0)
			expect(Rules.absorbed(0 / 0, 1)).toBe(0)
		end)

		it("boss phase moments only when the phase goes up (a reset is not one)", function()
			expect(Rules.phaseUp(1, 2)).toBe(true)
			expect(Rules.phaseUp(3, 1)).toBe(false)
			expect(Rules.phaseUp(nil, 1)).toBe(false)
		end)

		it("appraisal reveals only the report's real fields, in order (PX03-065)", function()
			local steps = Rules.appraisalSteps({ rarity = "Rare", merchantValue = 40, tradable = false, curse = nil })
			expect(#steps).toBe(3)
			expect(steps[1].field).toBe("rarity")
			expect(steps[2].field).toBe("merchantValue")
			expect(steps[3].field).toBe("tradable")
			expect(steps[3].value).toBe(false)
			expect(#Rules.appraisalSteps(nil)).toBe(0)
			expect(#Rules.appraisalSteps({})).toBe(0)
		end)

		it("crafts: started / collected from CraftJobs, ready only when its time passes (PX03-062/063)", function()
			local a = Rules.craftChanges({}, { Cauldron = { recipe = "R1", endsAt = 100 } })
			expect(#a).toBe(1)
			expect(a[1].stage).toBe("started")
			expect(
				#Rules.craftChanges(
					{ Cauldron = { recipe = "R1", endsAt = 100 } },
					{ Cauldron = { recipe = "R1", endsAt = 100 } }
				)
			).toBe(0)
			local c = Rules.craftChanges({ Cauldron = { recipe = "R1", endsAt = 100 } }, {})
			expect(c[1].stage).toBe("collected")
			expect(Rules.readyNow({ endsAt = 100 }, 99, 100)).toBe(true)
			expect(Rules.readyNow({ endsAt = 100 }, 100, 101)).toBe(false)
			expect(Rules.readyNow({ endsAt = 100 }, 90, 95)).toBe(false)
		end)

		it("research and profession milestones only from real snapshot changes (PX03-066/069)", function()
			local new = Rules.newlyDone({ A = true }, { A = true, B = true })
			expect(#new).toBe(1)
			expect(new[1]).toBe("B")
			expect(#Rules.newlyDone({ "A" }, { "A" })).toBe(0)
			local ups = Rules.rankUps(
				{ { key = "Herb", rank = 1 } },
				{ { key = "Herb", rank = 2, name = "Herbalism" } }
			)
			expect(#ups).toBe(1)
			expect(ups[1].rank).toBe(2)
			expect(#Rules.rankUps(nil, { { key = "Herb", rank = 2 } })).toBe(0)
			expect(#Rules.rankUps({ { key = "Herb", rank = 2 } }, { { key = "Herb", rank = 2 } })).toBe(0)
		end)

		it("landing approach cue (PX03-024) and broom trails (PX03-023)", function()
			expect(Rules.landing(30, -10)).toBe("none")
			expect(Rules.landing(10, -10)).toBe("approach")
			expect(Rules.landing(3, -10)).toBe("imminent")
			expect(Rules.landing(3, 5)).toBe("none") -- climbing away
			expect(Rules.broom("Broom_T4").trail).toBe("Comet")
			expect(Rules.broom("Unknown").trail).toBe(Feedback.Brooms[Feedback.DefaultBroom].trail)
		end)
	end)

	describe("0.48 WP04 | settings, scope and flag-off parity", function()
		it("Feedback048 is off by default (Release = 0.47 presentation)", function()
			expect(Features.Flags.Feedback048.default).toBe(false)
		end)

		it("the two new prefs validate and fall back (one block at the end of Config/Settings)", function()
			expect(Settings.Prefs.EffectIntensity.default).toBe("Full")
			expect(Settings.Prefs.PhotosensitiveSafe.default).toBe(false)
			expect((SettingsRules.validate("EffectIntensity", "Minimal", {}))).toBe(true)
			expect((SettingsRules.validate("EffectIntensity", "Blinding", {}))).toBe(false)
			expect((SettingsRules.validate("PhotosensitiveSafe", "yes", {}))).toBe(false)
			local resolved = SettingsRules.resolve({ EffectIntensity = 3 })
			expect(resolved.EffectIntensity).toBe("Full")
			local source = fs.readFile("src/shared/Config/Settings.luau")
			expect(string.find(source, "-- 0.48 Feedback", 1, true) ~= nil).toBe(true)
		end)

		it("every new controller does nothing with the flag off; owned controllers branch on it", function()
			for _, path in CONTROLLERS do
				local source = fs.readFile(path)
				expect(string.find(source, "if not FeedbackFx.enabled() then\n\t\treturn", 1, true) ~= nil).toBe(true)
				-- presentation never asks the player for input (PX03-070) or moves the camera (PX03-029)
				expect(string.find(source, ":FireServer(", 1, true)).toBeNil()
				expect(string.find(source, "CurrentCamera", 1, true)).toBeNil()
				expect(string.find(source, "ContextActionService", 1, true)).toBeNil()
			end
			for _, path in OWNED do
				local source = fs.readFile(path)
				expect(string.find(source, "FeedbackFx.enabled()", 1, true) ~= nil).toBe(true)
			end
		end)

		it("server facts are gated and minimal: SpellEnded result, BroomId, FeedbackFact", function()
			local projectile = fs.readFile("src/server/Spells/Projectile.luau")
			expect(
				string.find(projectile, 'if FeatureFlags.isEnabled("Feedback048") then p.result else nil', 1, true)
					~= nil
			).toBe(true)
			local broom = fs.readFile("src/server/Services/Common/BroomService.luau")
			expect(
				string.find(broom, 'if FeatureFlags.isEnabled("Feedback048") then flight.def.id else nil', 1, true)
					~= nil
			).toBe(true)
			local service = fs.readFile("src/server/Services/Common/FeedbackService.luau")
			expect(select(2, string.gsub(service, "not enabled%(%)", ""))).toBe(2)
			expect(string.find(service, "FireAllClients", 1, true)).toBeNil() -- only the two players involved
			-- no Request* remote was added under the Feedback marker
			local net = fs.readFile("src/shared/Net.luau")
			local from = string.find(net, "-- 0.48 Feedback (WP04)", 1, true)
			local to = string.find(net, "-- 0.48 World (WP05)", 1, true)
			expect(from ~= nil and to ~= nil).toBe(true)
			local block = string.sub(net, from :: number, to :: number)
			expect(string.find(block, '"Request', 1, true)).toBeNil()
			expect(string.find(block, '"FeedbackFact"', 1, true) ~= nil).toBe(true)
		end)
	end)
end
