--!strict
-- 0.47 Chapter G02, lane G-mastery (docs/audits/0.47/G/MASTERY.md; bible G02
-- Spell_Mastery_256_Choices; fixture tests/fixtures/Mastery047G.json written by
-- tools/audit/mastery047.py):
--   * every record resolves to a real spell id; the two empty-school records
--     are the Watch-issued Bind / Siren Light (not ordinary);
--   * every choice is live (applied to its real spell) or blocked with a
--     reason; superseded modifiers are never applied;
--   * modifiers stay bounded and run through the StatCaps floors and the
--     Spells/Context damage path; the 12 behavioral variants are bounded;
--   * rank + verified trial gates; equip at safe preparation only, one choice
--     per spell, clear back to base;
--   * meaningful use: no valid target = no mastery XP; anti-farm caps and
--     rank thresholds unchanged;
--   * the v30 -> v31 migration keeps mastery XP exactly.

local fs = require("@lune/fs")
local serde = require("@lune/serde")
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Mastery = Runtime.require(Shared .. "Config/Mastery047")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Data = Runtime.require(Shared .. "Config/Data")
	local Progression = Runtime.require(Shared .. "Config/Progression03")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local Rules = Runtime.require(Shared .. "Util/MasteryRules")
	local SpellPatterns = Runtime.require(Shared .. "Util/SpellPatterns")
	local MasteryUse = Runtime.require(Server .. "Util/MasteryUse")
	local ProgressRules = Runtime.require(Server .. "Util/ProgressRules")
	local CombatRules = Runtime.require(Server .. "Util/CombatRules")
	local SaveMigrations = Runtime.require(Server .. "Util/SaveMigrations")
	local SaveGuard = Runtime.require(Server .. "Util/SaveGuard")
	local Vector3 = Runtime.Vector3
	local fixture = serde.decode("json", fs.readFile("tests/fixtures/Mastery047G.json"))

	local VARIANT_IDS = {
		"GDE.Mastery.Fireball.A",
		"GDE.Mastery.FlameWall.A",
		"GDE.Mastery.FrostBolt.A",
		"GDE.Mastery.IceWall.A",
		"GDE.Mastery.ChainLightning.A",
		"GDE.Mastery.ArcaneMissile.A",
		"GDE.Mastery.MistVeil.A",
		"GDE.Mastery.EarthSpike.A",
		"GDE.Mastery.ThornBarrier.A",
		"GDE.Mastery.RadiantBeam.A",
		"GDE.Mastery.Sanctuary.A",
		"GDE.Mastery.GravityWell.A",
	}
	local REASONS = { "Off", "Unknown", "Watch", "Blocked", "NotSafe", "Rank", "Trial" }

	local function ordinaryChoices(): { any }
		local list = {}
		for _, record in Mastery.Records do
			if not record.watch then
				for _, choice in record.choices do
					table.insert(list, choice)
				end
			end
		end
		return list
	end

	local function state(overrides: { [string]: any }?): any
		local s: any = { flag = true, safe = true, rank = 6, trialDone = true }
		for k, v in overrides or {} do
			s[k] = v
		end
		return s
	end

	describe("0.47 G02 | records resolve to the real spell list", function()
		it("every bible record (fixture) is in the config and names a real spell", function()
			expect(#fixture).toBeAtLeast(128)
			for _, row in fixture do
				local record = Mastery.BySpell[row.spell]
				expect(`{row.id}:{record ~= nil and record.id or "missing"}`).toBe(`{row.id}:{row.id}`)
				expect(`{row.spell}:{Spells[row.spell] ~= nil}`).toBe(`{row.spell}:true`)
				expect(#row.choices).toBe(2)
				for _, choice in row.choices do
					expect(Mastery.RecordOfChoice[choice.id]).toBe(record)
				end
			end
		end)

		it("the two empty-school records are the Watch-issued Bind and Siren Light", function()
			local watch = {}
			for _, row in fixture do
				if row.school == nil or row.school == "" then
					table.insert(watch, row.spell)
				end
			end
			table.sort(watch)
			expect(table.concat(watch, ",")).toBe("Bind,SirenLight")
			for _, id in watch do
				expect(Mastery.BySpell[id].watch).toBe(true)
				expect(Spells[id].source).toBe("Issued")
				-- OB-G-16 (FA-0.47-13): live, but only for someone who served the Watch
				for _, choice in Mastery.BySpell[id].choices do
					expect(Rules.isLive(choice.id)).toBe(true)
					expect(select(2, Rules.canEquip(choice.id, state()))).toBe("Watch")
					expect(Rules.canEquip(choice.id, state({ watchServed = true }))).toBe(true)
				end
			end
		end)

		it("ordinary choices: two per ordinary spell, one spell per record", function()
			expect(#ordinaryChoices()).toBeAtLeast(250)
			local seen = {}
			for _, record in Mastery.Records do
				expect(seen[record.spell]).toBeNil()
				seen[record.spell] = true
			end
		end)
	end)

	describe("0.47 G02 | live or blocked, never silent", function()
		it("every ordinary choice is applied to its spell or blocked with a reason", function()
			local live, blocked = 0, 0
			for _, choice in ordinaryChoices() do
				local applied, why = Rules.resolve(choice.id)
				if applied then
					live += 1
					expect(why).toBeNil()
				else
					blocked += 1
					expect(`{choice.id}:{type(why) == "string" and #why > 0}`).toBe(`{choice.id}:true`)
					-- a blocked choice runs nothing: the base definition stays
					local spell = Spells[Mastery.RecordOfChoice[choice.id].spell]
					expect(Rules.effective(spell, choice.id, false)).toBe(spell)
				end
			end
			expect(live).toBeAtLeast(190)
			expect(blocked).toBeAtMost(62)
		end)

		it("all 12 behavioral variants are live", function()
			for _, id in VARIANT_IDS do
				local applied, why = Rules.resolve(id)
				expect(`{id}:{applied ~= nil}:{why or ""}`).toBe(`{id}:true:`)
			end
		end)

		it("superseded modifiers are recorded, never applied", function()
			local checked = 0
			for _, choice in ordinaryChoices() do
				local applied = Rules.resolve(choice.id)
				if choice.superseded and applied then
					for _, entry in applied do
						if choice.superseded[entry.key] ~= nil then
							expect(choice.modifiers[entry.key]).toBe(entry.value)
						end
					end
					checked += 1
				end
			end
			expect(checked).toBeAtLeast(12)
		end)

		it("every equip refusal has player text", function()
			for _, reason in REASONS do
				expect(type(Strings[`ProgressExtras.Mastery.{reason}`])).toBe("string")
			end
		end)
	end)

	describe("0.47 G02 | modifiers are bounded and go through the caps", function()
		it("percent modifiers stay within +-MaxPct", function()
			for _, choice in ordinaryChoices() do
				for key, value in choice.modifiers do
					if string.sub(key, -4) == "_pct" then
						expect(math.abs(value)).toBeAtMost(Rules.MaxPct)
					end
				end
			end
		end)

		it("pipeline scalars stay within [ScaleMin, ScaleMax]; base fields move at most MaxPct", function()
			local FIELDS =
				{ "range", "speed", "radius", "duration", "length", "absorb", "distance", "castRange", "coneAngle" }
			for _, choice in ordinaryChoices() do
				local record = Mastery.RecordOfChoice[choice.id]
				local base = Spells[record.spell]
				local d = Rules.effective(base, choice.id, false)
				if d ~= base then
					expect(d.id).toBe(base.id)
					expect(d.masteryChoice).toBe(choice.id)
					for _, field in { "manaScale", "cooldownScale", "windUpScale", "damageScale", "directScale" } do
						if d[field] then
							expect(d[field]).toBeAtLeast(Rules.ScaleMin)
							expect(d[field]).toBeAtMost(Rules.ScaleMax)
						end
					end
					if not choice.variant then
						for _, field in FIELDS do
							if type(base[field]) == "number" and base[field] > 0 and type(d[field]) == "number" then
								local ratio = d[field] / base[field]
								expect(ratio).toBeAtLeast(1 - Rules.MaxPct / 100 - 1e-6)
								expect(ratio).toBeAtMost(1 + Rules.MaxPct / 100 + 1e-6)
							end
						end
					end
					-- the base definition itself is never changed
					expect(base.masteryChoice).toBeNil()
				end
			end
		end)

		it("mana / cooldown scales never go under the StatCaps floor (0.70)", function()
			expect(Rules.costMultiplier(0.72, 0.85, "manaCost")).toBeNear(0.70)
			expect(Rules.costMultiplier(0.72, 0.85, "cooldown")).toBeNear(0.70)
			expect(Rules.costMultiplier(1, 0.85, "manaCost")).toBeNear(0.85)
			expect(Rules.costMultiplier(1, nil, "cooldown")).toBe(1)
			expect(Rules.costMultiplier(0.9, 1.15, "manaCost")).toBeNear(1.035)
		end)

		it("wind-up scaling only changes a real wind-up", function()
			local withWindUp, without
			for _, spell in Spells do
				if type(spell) == "table" and spell.kind then
					local w = Rules.baseWindUp(spell)
					if w > 0 and not withWindUp then
						withWindUp = spell
					elseif w <= 0 and not without then
						without = spell
					end
				end
			end
			expect(withWindUp ~= nil and without ~= nil).toBe(true)
			local base = CombatRules.windUp(withWindUp)
			expect(base).toBeAtLeast(0.01)
			local scaled = table.clone(withWindUp)
			scaled.windUpScale = 0.85
			expect(CombatRules.windUp(scaled)).toBeNear(base * 0.85)
			local none = table.clone(without)
			none.windUpScale = 0.85
			none.windUpAdd = 0.3
			expect(CombatRules.windUp(none)).toBe(CombatRules.windUp(without))
		end)

		it("a windup choice on a spell with no live wind-up is never faked: it is re-designed (FA-0.47-13)", function()
			local adaptedWindUp = 0
			for _, row in fixture do
				local spell = Spells[row.spell]
				for _, bible in row.choices do
					if bible.modifiers.windup_pct and Rules.baseWindUp(spell) <= 0 then
						local choice = Mastery.ChoiceById[bible.id]
						expect(choice.adapted ~= nil).toBe(true)
						expect(choice.modifiers.windup_pct).toBeNil()
						adaptedWindUp += 1
					end
				end
			end
			expect(adaptedWindUp).toBeAtLeast(1)
		end)

		it("damage scales run through the real Spells/Context hit (before gear and caps)", function()
			local BossWorld = require("./lib/BossWorld")(Runtime)
			local w = BossWorld.world({ flag = false })
			local caster = w.wizard(Vector3.new(0, 0, 0))
			local reports = {}
			w.ctx.meaningful = function(player, spell, kind)
				table.insert(reports, { player = player, id = spell.id, kind = kind })
			end
			local plain = BossWorld.spell("Fire", 20)
			local base = w.hit(caster, w.npc(Vector3.new(10, 0, 0), 500, 500), plain)
			local half = table.clone(plain)
			half.damageScale = 0.5
			expect(w.hit(caster, w.npc(Vector3.new(10, 0, 0), 500, 500), half)).toBeNear(base * 0.5)
			local direct = table.clone(plain)
			direct.directScale = 0.75
			expect(w.hit(caster, w.npc(Vector3.new(10, 0, 0), 500, 500), direct)).toBeNear(base * 0.75)
			-- a hit that dealt damage reports a meaningful use for its caster
			expect(#reports).toBe(3)
			expect(reports[1].kind).toBe("hit")
			expect(reports[1].player).toBe(caster)
		end)
	end)

	describe("0.47 G02 | the 12 behavioral variants are bounded", function()
		local function eff(id: string): (any, any)
			local spell = Spells[Mastery.RecordOfChoice[id].spell]
			return Rules.effective(spell, id, false), spell
		end

		it("Ember Wake: direct hit + whole patch never exceed the base hit", function()
			local d, s = eff("GDE.Mastery.Fireball.A")
			local base = Rules.baseDamage(s, false)
			expect(d.wakeOn).toBe("Hit")
			expect(d.wake.cap).toBeAtMost(base * 0.25 + 1e-6)
			expect(base * d.directScale + d.wake.cap).toBeAtMost(base + 1e-6)
			local dc = Rules.effective(s, "GDE.Mastery.Fireball.A", true)
			local baseCm = Rules.baseDamage(s, true)
			expect(baseCm * dc.directScale + dc.wake.cap).toBeAtMost(baseCm + 1e-6)
		end)

		it("Splinter Frost: a terrain-only slow patch, no hard CC, -20 % direct", function()
			local d = eff("GDE.Mastery.FrostBolt.A")
			expect(d.wakeOn).toBe("Terrain")
			expect(d.directScale).toBeNear(0.8)
			for _, status in d.wake.statuses do
				expect(status.id).toBe("Slow")
			end
			expect(d.wake.dps).toBeNil()
		end)

		it("walls: segments never add length (Cinder Gate, Twin Ramparts, Bramble Arch)", function()
			for _, id in { "GDE.Mastery.FlameWall.A", "GDE.Mastery.IceWall.A", "GDE.Mastery.ThornBarrier.A" } do
				local d, s = eff(id)
				local segments = if d.arch then #d.arch.angles elseif d.twin then 2 else 1
				expect(segments).toBeAtLeast(2)
				expect(d.length * segments).toBeAtMost(s.length + 1e-6)
				expect(d.duration).toBe(s.duration)
			end
		end)

		it("Storm Relay: the final jump reaches further for less damage", function()
			local d, s = eff("GDE.Mastery.ChainLightning.A")
			expect(d.chain.finalRange).toBeAtMost(s.chain.range * 1.25)
			expect(d.chain.finalRange).toBeAtLeast(s.chain.range)
			expect(d.chain.finalScale).toBeAtMost(0.8)
			expect(d.chain.jumps).toBe(s.chain.jumps)
			expect(s.chain.finalRange).toBeNil() -- base definition untouched
		end)

		it("Orbit Break: curved launch, weaker homing and speed", function()
			local d, s = eff("GDE.Mastery.ArcaneMissile.A")
			expect(d.curve).toBeAtMost(45)
			expect(d.homing).toBeAtMost(s.homing)
			expect(d.speed).toBeAtMost(s.speed)
		end)

		it("Moving Mist / Pilgrim Light: drift is short and the zone is smaller", function()
			for _, id in { "GDE.Mastery.MistVeil.A", "GDE.Mastery.Sanctuary.A" } do
				local d, s = eff(id)
				expect(d.drift.max).toBeAtMost(10)
				expect(d.drift.speed).toBeAtMost(3)
				expect(d.radius).toBeAtMost(s.radius)
				expect(d.duration).toBeAtMost(s.duration)
			end
		end)

		it("Fault Line: valid strike pattern, one spike per actor, total -10 %", function()
			local d, s = eff("GDE.Mastery.EarthSpike.A")
			expect(SpellPatterns.validate(d.pattern)).toBeNil()
			expect(#d.pattern).toBe(3)
			local base = Rules.baseDamage(s, false)
			expect(d.perTargetCap).toBeAtMost(base * 0.9 + 1e-6)
			for _, strike in d.pattern do
				expect(strike.damage).toBeAtMost(d.perTargetCap + 1e-6)
				expect(strike.at).toBeAtLeast(s.delay or 0)
			end
		end)

		it("Prism Sweep: bounded swing, -20 % damage per second", function()
			local d = eff("GDE.Mastery.RadiantBeam.A")
			expect(d.sweep.angle).toBeAtMost(30)
			expect(d.sweep.period).toBeAtLeast(1)
			expect(d.damageScale).toBeAtMost(0.8 + 1e-6)
		end)

		it("Orbit Well: weaker pull onto an orbit inside the well", function()
			local d, s = eff("GDE.Mastery.GravityWell.A")
			expect(d.pull).toBeAtMost(s.pull)
			expect(d.orbit).toBeAtMost(s.radius)
			expect(d.orbit).toBeAtLeast(1)
		end)
	end)

	describe("0.47 G02 | unlock and equip rules", function()
		local live = "SP.Mastery.CinderGuard.B"

		it("flag, safe preparation, rank and verified trial gate an equip, in that order", function()
			expect(Rules.isLive(live)).toBe(true)
			expect(Rules.canEquip(live, state())).toBe(true)
			expect(select(2, Rules.canEquip(live, state({ flag = false })))).toBe("Off")
			expect(select(2, Rules.canEquip("No.Such.Choice", state()))).toBe("Unknown")
			expect(select(2, Rules.canEquip(live, state({ safe = false })))).toBe("NotSafe")
			local record = Mastery.RecordOfChoice[live]
			expect(select(2, Rules.canEquip(live, state({ rank = record.minRank - 1 })))).toBe("Rank")
			expect(select(2, Rules.canEquip(live, state({ trialDone = false })))).toBe("Trial")
		end)

		it("every record's unlock is a rank plus a trial", function()
			for _, record in Mastery.Records do
				expect(record.minRank).toBeAtLeast(2)
				expect(record.minRank).toBeAtMost(#Progression.MasteryRanks)
				expect(record.count).toBeAtLeast(1)
				expect(record.site ~= nil or record.region ~= nil or record.watch).toBe(true)
				if record.site then
					expect(Exploration.SiteById[record.site] ~= nil).toBe(true)
				end
			end
		end)

		it("clearing back to base needs only the flag and safe preparation", function()
			expect(Rules.canClear(state({ rank = 1, trialDone = false }))).toBe(true)
			expect(select(2, Rules.canClear(state({ safe = false })))).toBe("NotSafe")
			expect(select(2, Rules.canClear(state({ flag = false })))).toBe("Off")
		end)

		it("encode / decode: one choice per spell, only known choices of their own spell", function()
			local text = Rules.encode({ Fireball = "GDE.Mastery.Fireball.B", CinderGuard = live })
			local back = Rules.decode(text)
			expect(back.Fireball).toBe("GDE.Mastery.Fireball.B")
			expect(back.CinderGuard).toBe(live)
			expect(next(Rules.decode("nope,,"))).toBeNil()
			expect(next(Rules.decode(nil))).toBeNil()
			-- two choices of one spell decode to one
			local both = Rules.decode("GDE.Mastery.Fireball.A,GDE.Mastery.Fireball.B")
			local n = 0
			for _ in both do
				n += 1
			end
			expect(n).toBe(1)
		end)

		it("an effective definition is only built for the choice's own spell", function()
			local fireball = Spells.Fireball
			expect(Rules.effective(fireball, live, false)).toBe(fireball)
			expect(Rules.effective(fireball, "", false)).toBe(fireball)
			expect(Rules.effective(fireball, nil, false)).toBe(fireball)
		end)

		it("trials: site footprint + margin in its region, authored sites on; region records by region", function()
			local record = Mastery.BySpell.Fireball
			local site = Exploration.SiteById[record.site]
			local place = { at = site.at, size = site.size, region = site.region }
			local inside = { region = site.region, position = site.at, sites = true, site = place }
			expect(Rules.trialCounts(record, inside)).toBe(true)
			local edge = math.max(site.size.X, site.size.Z) / 2 + Rules.SiteMargin
			local far = table.clone(inside)
			far.position = site.at + Vector3.new(edge + 5, 0, 0)
			expect(Rules.trialCounts(record, far)).toBe(false)
			local off = table.clone(inside)
			off.sites = false
			expect(Rules.trialCounts(record, off)).toBe(false)
			local wrongRegion = table.clone(inside)
			wrongRegion.region = if site.region == "H" then "S" else "H"
			expect(Rules.trialCounts(record, wrongRegion)).toBe(false)
			local cinder = Mastery.BySpell.CinderGuard
			expect(Rules.trialCounts(cinder, { region = cinder.region, sites = false })).toBe(true)
			expect(Rules.trialCounts(cinder, { region = "A", sites = true })).toBe(cinder.region == "A")
		end)
	end)

	describe("0.47 G02 | meaningful use ledger", function()
		it("one accepted cast credits at most once, inside the use window", function()
			local ledger = MasteryUse.new()
			MasteryUse.open(ledger, "p", "Fireball", 0)
			expect(MasteryUse.credit(ledger, "p", "Fireball", 1)).toBe(true)
			expect(MasteryUse.credit(ledger, "p", "Fireball", 1)).toBe(false)
			MasteryUse.open(ledger, "p", "Fireball", 10)
			expect(MasteryUse.credit(ledger, "p", "Fireball", 10 + Rules.UseWindowSeconds + 1)).toBe(false)
			expect(MasteryUse.credit(ledger, "p", "FrostBolt", 10)).toBe(false) -- never cast
		end)

		it("a refused cast credits nothing", function()
			local ledger = MasteryUse.new()
			MasteryUse.open(ledger, "p", "Fireball", 0)
			MasteryUse.cancel(ledger, "p", "Fireball")
			expect(MasteryUse.credit(ledger, "p", "Fireball", 0)).toBe(false)
		end)

		it("threat lasts ThreatSeconds and is forgotten on leave", function()
			local ledger = MasteryUse.new()
			expect(MasteryUse.underThreat(ledger, "p", 0)).toBe(false)
			MasteryUse.markThreat(ledger, "p", 5)
			expect(MasteryUse.underThreat(ledger, "p", 5 + Rules.ThreatSeconds)).toBe(true)
			expect(MasteryUse.underThreat(ledger, "p", 5 + Rules.ThreatSeconds + 0.1)).toBe(false)
			MasteryUse.markThreat(ledger, "p", 20)
			MasteryUse.forget(ledger, "p")
			expect(MasteryUse.underThreat(ledger, "p", 20)).toBe(false)
		end)

		it("targeted spells report effects; pure self / movement spells need a threat", function()
			expect(MasteryUse.useClass(Spells.Fireball)).toBe("effect")
			expect(MasteryUse.useClass({ kind = "Teleport", mode = "Blink" })).toBe("threat")
			expect(MasteryUse.useClass({ kind = "Dash" })).toBe("threat")
			expect(MasteryUse.useClass({ kind = "Dash", damage = 5 })).toBe("effect")
			expect(MasteryUse.useClass({ kind = "Wall" })).toBe("threat")
			expect(MasteryUse.useClass({ kind = "Wall", touchDps = 5 })).toBe("effect")
			expect(MasteryUse.useClass({ kind = "Self", heal = 10 })).toBe("effect")
			expect(MasteryUse.useClass({ kind = "Self" })).toBe("threat")
		end)

		it("trial progress counts uses per run to the record's count", function()
			local progress = {}
			expect(MasteryUse.trialStep(progress, "Fireball", 3)).toBe(false)
			expect(MasteryUse.trialStep(progress, "Fireball", 3)).toBe(false)
			expect(MasteryUse.trialStep(progress, "Fireball", 3)).toBe(true)
		end)
	end)

	describe("0.47 G02 | anti-farm rules unchanged", function()
		it("ranks, per-use XP, caps, window and rested values are the 0.46 values", function()
			expect(table.concat(Progression.MasteryRanks, "/")).toBe("0/250/1000/3000/7500/15000")
			expect(Progression.MasteryPerUse).toBe(10)
			expect(Progression.MasterySpellCap).toBe(120)
			expect(Progression.MasterySharedCap).toBe(400)
			expect(Progression.MasteryWindowSeconds).toBe(900)
			expect(Progression.RestedAwayHours).toBe(72)
			expect(Progression.RestedActiveSeconds).toBe(3600)
			expect(Progression.RestedBonus).toBe(0.25)
		end)

		it("rolling caps still bind: one spell stops at 120, all spells at 400", function()
			local log = {}
			local total = 0
			for _ = 1, 20 do
				total += ProgressRules.masteryGain(log, "Fireball", 0)
			end
			expect(total).toBe(120)
			for i = 1, 60 do
				total += ProgressRules.masteryGain(log, `S{i}`, 0)
			end
			expect(total).toBe(400)
		end)
	end)

	describe("0.47 G02 | v31 save step", function()
		it("v30 -> v31 keeps mastery XP exactly and adds an empty choice map", function()
			local save = Saves.ByVersion[30]()
			save.Extras.Mastery = { Fireball = 7600, FrostBolt = 251, AetherDart = 15000 }
			SaveMigrations.run(save)
			expect(save.DataVersion).toBe(Data.Template.DataVersion)
			expect(Data.Template.DataVersion).toBeAtLeast(31)
			expect(save.Extras.Mastery.Fireball).toBe(7600)
			expect(save.Extras.Mastery.FrostBolt).toBe(251)
			expect(save.Extras.Mastery.AetherDart).toBe(15000)
			expect(type(save.Extras.MasteryChoice)).toBe("table")
			expect(next(save.Extras.MasteryChoice)).toBeNil()
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
		end)

		it("a v31 save keeps its equipped choice; the guard rejects a malformed map", function()
			local save = Saves.ByVersion[31]()
			SaveMigrations.run(save)
			expect(save.Extras.MasteryChoice.Fireball).toBe("GDE.Mastery.Fireball.B")
			expect(save.Extras.Mastery.Fireball).toBe(7600)
			expect(SaveGuard.check(save, Data.Template)).toBe("ok")
			local bad = Saves.ByVersion[31]()
			bad.Extras.MasteryChoice = { Fireball = 7 }
			expect(SaveGuard.check(bad, Data.Template)).toBe("malformed")
		end)

		it("the flag exists, defaults off and is in the Gameplay profile", function()
			local entry = Features.Flags.SpellMastery047
			expect(entry ~= nil).toBe(true)
			expect(entry.default).toBe(false)
			expect(Features.Profiles.Gameplay.SpellMastery047).toBe(true)
		end)
	end)

	---------------------------------------------------------------------------
	-- ProgressExtrasService (the owner) through its real handlers
	---------------------------------------------------------------------------
	local function harness(opts: { inRun: boolean?, training: boolean? }?)
		local o = opts or {}
		FeatureFlags._set("ProgressExtras", true)
		FeatureFlags._set("SpellMastery047", true)
		local env, fakes = Services.engine(Runtime)
		local net = Services.net()
		local data: any = Saves.ByVersion[30]()
		SaveMigrations.run(data)
		local unlocks: { [string]: boolean } = {}
		local h: any = { data = data, net = net, unlocks = unlocks, inRun = o.inRun == true, cbs = {} }
		local registry: any = {
			DataService = {
				GetData = function()
					return data
				end,
				OnLoaded = function() end,
			},
			UnlockService = {
				Has = function(_, _, id)
					return unlocks[id] == true
				end,
				Grant = function(_, _, id)
					if unlocks[id] then
						return false
					end
					unlocks[id] = true
					return true
				end,
			},
			RaidService = {
				OnSettle = function() end,
				OnRunStarted = function(_, fn)
					h.cbs.runStarted = fn
				end,
				IsInRun = function()
					return h.inRun
				end,
				IsPolice = function()
					return h.police == true
				end,
			},
			QuestService = {
				TrainingNearby = function()
					return o.training == true
				end,
			},
			SpellService = {
				OnCastAccepted = function(_, fn)
					h.cbs.cast = fn
				end,
				OnMeaningfulUse = function(_, fn)
					h.cbs.meaningful = fn
				end,
				SetMasteryResolver = function(_, fn)
					h.cbs.resolve = fn
				end,
			},
		}
		local service = Services.load(
			Runtime,
			"ServerScriptService/Server/Services/Common/ProgressExtrasService",
			env,
			{ Net = net, FeatureFlags = FeatureFlags }
		)
		service:Init(registry)
		service:Start()
		local nextId = 3100
		function h.player(): any
			nextId += 1 -- a fresh player per request (the rate limit is per player)
			local p = Services.player(nextId, fakes.Players)
			table.insert(fakes.Players.list, p)
			return p
		end
		function h.choose(player: any, spellId: any, choiceId: any)
			net.get("RequestMasteryChoice").OnServerEvent:Fire(player, spellId, choiceId)
		end
		function h.lastNotify(): string?
			for i = #net.sent, 1, -1 do
				if net.sent[i].remote == "Notify" then
					return net.sent[i].args[1]
				end
			end
			return nil
		end
		return h
	end
	local function done()
		FeatureFlags._set("ProgressExtras", nil)
		FeatureFlags._set("SpellMastery047", nil)
	end

	describe("0.47 G02 | ProgressExtrasService: XP only from meaningful use", function()
		it("with the flag on an accepted cast alone earns nothing; a meaningful use earns 10", function()
			local h = harness({ inRun = true })
			local p = h.player()
			h.cbs.cast(p, "Fireball")
			expect(h.data.Extras.Mastery.Fireball).toBeNil()
			h.cbs.meaningful(p, "Fireball", "hit", nil)
			expect(h.data.Extras.Mastery.Fireball).toBe(10)
			done()
		end)

		it("the same rolling cap binds meaningful uses (120 per spell per window)", function()
			local h = harness({ inRun = true })
			local p = h.player()
			for _ = 1, 30 do
				h.cbs.meaningful(p, "Fireball", "hit", nil)
			end
			expect(h.data.Extras.Mastery.Fireball).toBe(120)
			done()
		end)

		it("outside a run or near training targets: no XP", function()
			local h = harness({ inRun = false })
			h.cbs.meaningful(h.player(), "Fireball", "hit", nil)
			expect(h.data.Extras.Mastery.Fireball).toBeNil()
			done()
			local t = harness({ inRun = true, training = true })
			t.cbs.meaningful(t.player(), "Fireball", "hit", nil)
			expect(t.data.Extras.Mastery.Fireball).toBeNil()
			done()
		end)

		it("with the flag off the 0.46 cast path is unchanged", function()
			local h = harness({ inRun = true })
			FeatureFlags._set("SpellMastery047", false)
			local p = h.player()
			h.cbs.cast(p, "Fireball")
			expect(h.data.Extras.Mastery.Fireball).toBe(10)
			h.cbs.meaningful(p, "FrostBolt", "hit", nil)
			expect(h.data.Extras.Mastery.FrostBolt).toBeNil()
			done()
		end)

		it("a region trial completes at rank, once, as a permanent unlock", function()
			local h = harness({ inRun = true })
			local record = Mastery.BySpell.CinderGuard
			local p = h.player()
			h.cbs.meaningful(p, "CinderGuard", "shield", nil) -- rank too low: XP only
			local unlockId = Rules.TrialUnlockPrefix .. "CinderGuard"
			expect(h.unlocks[unlockId]).toBeNil()
			h.data.Extras.Mastery.CinderGuard = Progression.MasteryRanks[record.minRank]
			local region = Runtime.require(Shared .. "Util/StableIds").region("Map1")
			h.cbs.meaningful(h.player(), "CinderGuard", "shield", nil)
			expect(h.unlocks[unlockId] == true).toBe(region == record.region)
			done()
		end)
	end)

	describe("0.47 G02 | ProgressExtrasService: RequestMasteryChoice", function()
		local choice = "SP.Mastery.CinderGuard.B"
		local other = "SP.Mastery.CinderGuard.A"

		local function ready(h: any)
			h.data.Extras.Mastery.CinderGuard = 15000
			h.unlocks[Rules.TrialUnlockPrefix .. "CinderGuard"] = true
		end

		it("equips at safe preparation; one choice per spell; clears back to base", function()
			local h = harness({ inRun = false })
			ready(h)
			local p = h.player()
			h.choose(p, "CinderGuard", choice)
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBe(choice)
			expect(p:GetAttribute(Rules.AttributeName)).toBe(choice)
			local resolved = h.cbs.resolve(p, Spells.CinderGuard)
			expect(resolved.masteryChoice).toBe(choice)
			if Rules.isLive(other) then
				h.choose(h.player(), "CinderGuard", other)
				expect(h.data.Extras.MasteryChoice.CinderGuard).toBe(other)
			end
			h.choose(h.player(), "CinderGuard", "")
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBeNil()
			expect(h.cbs.resolve(p, Spells.CinderGuard)).toBe(Spells.CinderGuard)
			done()
		end)

		it("no in-run respec: during a run equip and clear are refused", function()
			local h = harness({ inRun = false })
			ready(h)
			h.choose(h.player(), "CinderGuard", choice)
			h.inRun = true
			h.choose(h.player(), "CinderGuard", "")
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBe(choice)
			expect(h.lastNotify()).toBe(Strings["ProgressExtras.Mastery.NotSafe"])
			done()
		end)

		it("rank and trial gates are enforced by the server", function()
			local h = harness({ inRun = false })
			h.choose(h.player(), "CinderGuard", choice)
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBeNil()
			expect(h.lastNotify()).toBe(Strings["ProgressExtras.Mastery.Rank"])
			h.data.Extras.Mastery.CinderGuard = 15000
			h.choose(h.player(), "CinderGuard", choice)
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBeNil()
			expect(h.lastNotify()).toBe(Strings["ProgressExtras.Mastery.Trial"])
			done()
		end)

		it("malformed, foreign and rate-limited requests change nothing", function()
			local h = harness({ inRun = false })
			ready(h)
			h.choose(h.player(), 5, choice)
			h.choose(h.player(), "CinderGuard", { choice })
			h.choose(h.player(), "Fireball", choice) -- a choice of another spell
			h.choose(h.player(), "NoSuchSpell", "")
			h.choose(h.player(), string.rep("x", 200), "")
			expect(next(h.data.Extras.MasteryChoice)).toBeNil()
			local p = h.player()
			h.choose(p, "CinderGuard", choice)
			h.choose(p, "CinderGuard", "") -- same player inside the rate limit
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBe(choice)
			done()
		end)

		it("with the flag off nothing can be equipped and casts resolve to base", function()
			local h = harness({ inRun = false })
			ready(h)
			FeatureFlags._set("SpellMastery047", false)
			h.choose(h.player(), "CinderGuard", choice)
			expect(h.data.Extras.MasteryChoice.CinderGuard).toBeNil()
			h.data.Extras.MasteryChoice.CinderGuard = choice
			expect(h.cbs.resolve(h.player(), Spells.CinderGuard)).toBe(Spells.CinderGuard)
			done()
		end)
	end)

	describe("0.47 G02 | FA-0.47-13 through ProgressExtrasService (OB-G-15 / OB-G-16)", function()
		it("OB-G-16: a Watch choice is refused to someone who never served the Watch", function()
			local h = harness({ inRun = false })
			h.data.Extras.Mastery.Bind = 15000
			h.unlocks[Rules.TrialUnlockPrefix .. "Bind"] = true
			h.data.Extras.Reputation.Watch = 0
			h.choose(h.player(), "Bind", "GDE.Mastery.Bind.B")
			expect(h.data.Extras.MasteryChoice.Bind).toBeNil()
			expect(h.lastNotify()).toBe(Strings["ProgressExtras.Mastery.Watch"])
			done()
		end)

		it("OB-G-16: a Watch officer equips at safe preparation; it runs only on a police run", function()
			local h = harness({ inRun = false })
			h.data.Extras.Mastery.Bind = 15000
			h.unlocks[Rules.TrialUnlockPrefix .. "Bind"] = true
			h.data.Extras.Reputation.Watch = 120
			local p = h.player()
			h.choose(p, "Bind", "GDE.Mastery.Bind.B")
			expect(h.data.Extras.MasteryChoice.Bind).toBe("GDE.Mastery.Bind.B")
			-- an ordinary run: Bind (and its choice) never runs for a non-police
			expect(h.cbs.resolve(p, Spells.Bind)).toBe(Spells.Bind)
			h.police = true
			local onDuty = h.cbs.resolve(p, Spells.Bind)
			expect(onDuty.masteryChoice).toBe("GDE.Mastery.Bind.B")
			expect(onDuty.range).toBeAtLeast(Spells.Bind.range)
			done()
		end)

		it("OB-G-15: one real save counts as useWeight uses, still capped per window", function()
			local h = harness({ inRun = true })
			local record = Mastery.BySpell.PhoenixRebirth
			local p = h.player()
			h.cbs.meaningful(p, "PhoenixRebirth", "heal", nil)
			expect(h.data.Extras.Mastery.PhoenixRebirth).toBe(
				math.min(Progression.MasterySpellCap, Progression.MasteryPerUse * record.useWeight)
			)
			-- a second save in the same window adds nothing (the 0.46 cap binds)
			h.cbs.meaningful(p, "PhoenixRebirth", "heal", nil)
			expect(h.data.Extras.Mastery.PhoenixRebirth).toBeAtMost(Progression.MasterySpellCap)
			-- ordinary spells keep one use = MasteryPerUse
			h.cbs.meaningful(p, "Fireball", "hit", nil)
			expect(h.data.Extras.Mastery.Fireball).toBe(Progression.MasteryPerUse)
			done()
		end)

		it("OB-G-15: nothing outside a run, even for a weighted spell", function()
			local h = harness({ inRun = false })
			h.cbs.meaningful(h.player(), "RecallSigil", "evade", nil)
			expect(h.data.Extras.Mastery.RecallSigil).toBeNil()
			done()
		end)
	end)
end
