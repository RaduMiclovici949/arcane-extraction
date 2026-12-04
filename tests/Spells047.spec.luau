--!strict
-- 0.47A core combat and spell progression: school parity (SP01), starter
-- projectiles (SP02), acquisition coverage, inherited IDs, new mechanic
-- data contracts and the shared shape geometry (Util/SpellPatterns).

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Vector3 = Runtime.Vector3
	local Spells = Runtime.require("ReplicatedStorage/Shared/Config/Spells")
	local Statuses = Runtime.require("ReplicatedStorage/Shared/Config/Statuses")
	local Research = Runtime.require("ReplicatedStorage/Shared/Config/Research")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Shops = Runtime.require("ReplicatedStorage/Shared/Config/Shops")
	local SpellPatterns = Runtime.require("ReplicatedStorage/Shared/Util/SpellPatterns")

	local SCHOOLS = { "Fire", "Frost", "Storm", "Arcane", "Shadow", "Earth", "Light" }
	local INHERITED = string.split(
		"ArcaneBarrage ArcaneMissile ArcaneWard Bind Blink Blizzard CatForm ChainLightning CurseOfFrailty Dispel EarthSpike EmberSpray Entangle FeatherFall FireBomb Fireball FlameWall FrostBolt FrostNova FrozenTomb GlacialWard Glamour GravityWell Gust Hex IceShards IceWall Ignite Illusion Knock LightningDash ManaSiphon Meteor MimicTrap MirrorShield MistVeil NightEyes Overcharge OwlFamiliar PermafrostLance PhaseDoor PhoenixRebirth Quake RadiantBeam RecallSigil Regrowth Rewind Sanctuary ShadowBolt ShadowStep Silence SirenLight SoulLeech Spark StaticField StoneSkin StormCall Telekinesis ThornBarrier Thunderbolt Vanish WildGrowth",
		" "
	)
	-- SP02: the free, easily obtained starter projectile of every school
	local STARTERS = {
		Fire = "Fireball",
		Frost = "FrostBolt",
		Storm = "Spark",
		Arcane = "AetherDart",
		Shadow = "ShadowBolt",
		Earth = "StoneShard",
		Light = "Sunlance",
	}

	describe("0.47A | SP01 school parity and the 134-spell roster", function()
		it("keeps all 62 inherited spell ids", function()
			expect(#INHERITED).toBe(62)
			for _, id in INHERITED do
				expect(Spells[id] ~= nil).toBe(true)
			end
		end)
		-- GDE-G02 noncombat utility spells (mode "Fixture") sit outside the combat parity
		it(
			"has 134 spells: 126 ordinary (18 per school, 3/5/5/5 by tier), 6 noncombat utility, 2 Watch-issued",
			function()
				local total, issued, utility = 0, 0, 0
				local count: { [string]: { number } } = {}
				for _, school in SCHOOLS do
					count[school] = { 0, 0, 0, 0 }
				end
				for _, spell in Spells do
					total += 1
					if spell.source == "Issued" then
						issued += 1
					elseif spell.mode == "Fixture" then
						utility += 1
					else
						local row = count[spell.element]
						expect(row ~= nil).toBe(true)
						row[spell.tier] += 1
					end
				end
				expect(total).toBe(134)
				expect(issued).toBe(2)
				expect(utility).toBe(6)
				for _, school in SCHOOLS do
					local row = count[school]
					expect(`{school} {row[1]}/{row[2]}/{row[3]}/{row[4]}`).toBe(`{school} 3/5/5/5`)
				end
			end
		)
		it("every school has a tier 4 capstone that deals damage (viable offensive progression)", function()
			for _, school in SCHOOLS do
				local found = false
				for _, spell in Spells do
					if spell.element == school and spell.tier == 4 and spell.source ~= "Issued" then
						local deals = (spell.damage or 0) > 0
						for _, strike in (spell.pattern or {}) :: { any } do
							deals = deals or (strike.damage or 0) > 0
						end
						found = found or deals
					end
				end
				expect(`{school} {found}`).toBe(`{school} true`)
			end
		end)
	end)

	describe("0.47A | SP02 starter projectiles", function()
		it("each school's starter is a tier 1 projectile sold publicly (Buy) or researched from tier 1", function()
			for school, id in STARTERS do
				local spell = Spells[id]
				expect(spell ~= nil).toBe(true)
				expect(spell.element).toBe(school)
				expect(spell.tier).toBe(1)
				expect(spell.kind == "Projectile" or spell.kind == "Status").toBe(true)
				expect((spell.damage or 0) > 0).toBe(true)
				expect(spell.source == "Buy" or spell.source == "Research").toBe(true)
			end
		end)
	end)

	describe("0.47A | acquisition coverage (no orphan spells)", function()
		it(
			"every ordinary spell has a tome item; Buy spells are sold, Research spells have a recipe, Loot spells drop",
			function()
				local sold: { [string]: boolean } = {}
				for _, list in { Shops.Tavern, Shops.Home } :: { any } do
					for _, offer in list do
						sold[offer.templateId] = true
					end
				end
				for id, spell in Spells do
					if spell.source ~= "Issued" then
						expect(`{id} {Items[`Spell_{id}`] ~= nil}`).toBe(`{id} true`)
					end
					if spell.source == "Buy" then
						expect(`{id} sold {sold[`Spell_{id}`] == true}`).toBe(`{id} sold true`)
					end
					if spell.source == "Research" then
						expect(`{id} {Research.ById[id] ~= nil}`).toBe(`{id} true`)
						expect(Research.ById[id].unlocksItem).toBe(`Spell_{id}`)
					end
				end
			end
		)
		it("57 new school research contracts use materials of the spell's own tier", function()
			local fresh = 0
			local inherited: { [string]: boolean } = {}
			for _, id in INHERITED do
				inherited[id] = true
			end
			for id, spell in Spells do
				if spell.source == "Research" and not inherited[id] then
					fresh += 1
					local def = Research.ById[id]
					expect(def.minHouseTier).toBe(spell.tier)
					for _, need in def.valuables do
						local template = Items[need.templateId]
						expect(`{id} {need.templateId} {template ~= nil}`).toBe(`{id} {need.templateId} true`)
						expect(`{id} tier {template.tier}`).toBe(`{id} tier {spell.tier}`)
					end
				end
			end
			expect(fresh).toBe(57)
		end)
	end)

	describe("0.47A | new mechanic data contracts", function()
		it("marks are caster-specific statuses consumed by their element; consumers name real statuses", function()
			expect(Statuses.Coalbrand.mark).toBe(true)
			expect(Statuses.Coalbrand.consumedBy.element).toBe("Fire")
			expect(Statuses.Radiance.consumedBy.element).toBe("Light")
			for id, spell in Spells do
				if spell.consumeMark and spell.consumeMark.status ~= "FrostHold" then
					expect(`{id} {Statuses[spell.consumeMark.status] ~= nil}`).toBe(`{id} true`)
				end
			end
		end)
		it("every pattern is valid and per-target caps never exceed the sum of their strikes", function()
			for id, spell in Spells do
				if spell.pattern then
					expect(`{id} {SpellPatterns.validate(spell.pattern) or "ok"}`).toBe(`{id} ok`)
					local sum = 0
					for _, strike in spell.pattern do
						sum += strike.damage or spell.damage or 0
					end
					if spell.perTargetCap then
						local bonus = if spell.consumeMark then spell.consumeMark.bonus or 0 else 0
						expect(`{id} {spell.perTargetCap <= sum + bonus}`).toBe(`{id} true`)
					end
				end
			end
		end)
		it("channels are bounded: every new beam has maxDuration and a cap", function()
			for _, id in
				{
					"ScorchingRay",
					"FurnaceBreath",
					"CelestialConductor",
					"PrismaticRay",
					"SeraphicVerdict",
					"RestoringThread",
				}
			do
				local spell = Spells[id]
				expect(spell.kind).toBe("Beam")
				expect(spell.maxDuration).toBe(2)
				expect(spell.perTargetCap ~= nil).toBe(true)
			end
		end)
		it("major shields are exactly Stone Skin, Mountain Heart and Solar Aegis", function()
			local major = {}
			for id, spell in Spells do
				if spell.major then
					table.insert(major, id)
				end
			end
			table.sort(major)
			expect(table.concat(major, ",")).toBe("MountainHeart,SolarAegis,StoneSkin")
		end)
	end)

	describe("0.47A | Util/SpellPatterns geometry (server hits = client telegraphs)", function()
		local center = Vector3.new(10, 0, 10)
		local frame = SpellPatterns.frame(center, Vector3.new(0, 0, -1)) -- facing -Z
		local function at(right: number, forward: number): any
			return center + Vector3.new(right, 0, -forward)
		end
		it("Circle and Ring (inside of a ring is safe)", function()
			local ring = { shape = "Ring", inner = 4, radius = 8 }
			expect(SpellPatterns.contains({ shape = "Circle", radius = 3 }, frame, at(0, 2.9))).toBe(true)
			expect(SpellPatterns.contains({ shape = "Circle", radius = 3 }, frame, at(0, 3.2))).toBe(false)
			expect(SpellPatterns.contains(ring, frame, at(0, 2))).toBe(false)
			expect(SpellPatterns.contains(ring, frame, at(5, 0))).toBe(true)
			expect(SpellPatterns.contains(ring, frame, at(0, 9))).toBe(false)
		end)
		it("Sector points by angle (clockwise from facing) and Line runs from its offset", function()
			local wedge = { shape = "Sector", angle = 90, width = 90, radius = 10 } -- to the right
			expect(SpellPatterns.contains(wedge, frame, at(6, 0))).toBe(true)
			expect(SpellPatterns.contains(wedge, frame, at(-6, 0))).toBe(false)
			expect(SpellPatterns.contains(wedge, frame, at(0, 6))).toBe(false)
			local line = { shape = "Line", angle = 0, width = 3, length = 24 }
			expect(SpellPatterns.contains(line, frame, at(1, 20))).toBe(true)
			expect(SpellPatterns.contains(line, frame, at(2, 20))).toBe(false)
			expect(SpellPatterns.contains(line, frame, at(0, -1))).toBe(false)
		end)
		it("ignores targets far above or below the pattern's plane", function()
			expect(SpellPatterns.contains({ shape = "Circle", radius = 5 }, frame, center + Vector3.new(0, 12, 0))).toBe(
				false
			)
		end)
		it("spokes rotate over the zone's life and lanes alternate each tick", function()
			local spec = { count = 4, width = 2, length = 10, sweep = 90 }
			local start = SpellPatterns.spokes(spec, 0, 4)
			expect(SpellPatterns.anyContains(start, frame, at(0, 5))).toBe(true) -- forward spoke
			local mid = SpellPatterns.spokes(spec, 2, 4) -- rotated 45 degrees
			expect(SpellPatterns.anyContains(mid, frame, at(0, 5))).toBe(false)
			local lanes = { count = 4, width = 3, length = 20, spacing = 5 }
			local even = SpellPatterns.lanes(lanes, 0)
			local odd = SpellPatterns.lanes(lanes, 1)
			expect(#even).toBe(2)
			expect(#odd).toBe(2)
			local p = at(-7.5, 0) -- first lane
			expect(SpellPatterns.anyContains(even, frame, p)).toBe(true)
			expect(SpellPatterns.anyContains(odd, frame, p)).toBe(false)
		end)
		it("caps damage per target and rejects malformed strikes", function()
			expect(SpellPatterns.capped(12, 30, 36)).toBe(6)
			expect(SpellPatterns.capped(12, 36, 36)).toBe(0)
			expect(SpellPatterns.capped(12, 99, nil)).toBe(12)
			expect(SpellPatterns.validate({}) ~= nil).toBe(true)
			expect(SpellPatterns.validate({ { at = 0, shape = "Ring", inner = 5, radius = 4 } }) ~= nil).toBe(true)
			expect(SpellPatterns.validate({
				{ at = 1, shape = "Circle", radius = 2 },
				{ at = 0.5, shape = "Circle", radius = 2 },
			}) ~= nil).toBe(true)
		end)
	end)
end
