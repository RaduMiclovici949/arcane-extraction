--!strict
-- 0.47A GDE-G02 noncombat utility magic (Utility_Magic_6): the six fixture
-- spells match the bible, every fixture kind has its spell, the Hollowmere
-- placements are complete and reference real config, and the pure fixture
-- rules (Shared/Util/FixtureRules) behave. FixtureService itself (tags,
-- raycasts, tweens) is verified in Studio.

local fs = require("@lune/fs")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Vector3 = Runtime.Vector3
	local Shared = "ReplicatedStorage/Shared/"
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Fixtures = Runtime.require(Shared .. "Config/Fixtures")
	local Runes = Runtime.require(Shared .. "Config/Runes")
	local Hollowmere = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
	local FixtureRules = Runtime.require(Shared .. "Util/FixtureRules")

	-- the bible's Utility_Magic_6 rows: id -> kind, mana, cooldown (+ the school chosen for it)
	local SPEC = {
		KindleLantern = { kind = "Illuminate", mana = 5, cooldown = 4, element = "Fire" },
		LiftFixture = { kind = "Levitate", mana = 12, cooldown = 8, element = "Arcane" },
		DetectResonance = { kind = "Detect", mana = 10, cooldown = 10, element = "Shadow" },
		MendFixture = { kind = "Restore", mana = 15, cooldown = 10, element = "Earth" },
		ReadRune = { kind = "RuneRead", mana = 6, cooldown = 4, element = "Light" },
		GroundConduit = { kind = "Ground", mana = 12, cooldown = 8, element = "Storm" },
	}

	describe("0.47A GDE-G02 | six noncombat utility spells", function()
		it("each matches the bible: fixture kind, mana, cooldown, range 12, no damage or statuses", function()
			for id, row in SPEC do
				local spell = Spells[id]
				expect(`{id} {spell ~= nil}`).toBe(`{id} true`)
				expect(spell.kind).toBe("Utility")
				expect(spell.mode).toBe("Fixture")
				expect(spell.fixture).toBe(row.kind)
				expect(spell.manaCost).toBe(row.mana)
				expect(spell.cooldown).toBe(row.cooldown)
				expect(spell.range).toBe(12)
				expect(spell.element).toBe(row.element)
				expect(spell.damage).toBeNil()
				expect(spell.statuses).toBeNil()
				expect(FixtureRules.isFixtureSpell(spell)).toBe(true)
			end
		end)
		it("exactly these six spells use fixture mode, one per fixture kind", function()
			local count = 0
			for id, spell in Spells do
				if spell.mode == "Fixture" then
					count += 1
					expect(`{id} {SPEC[id] ~= nil}`).toBe(`{id} true`)
				end
			end
			expect(count).toBe(6)
			for kind, def in Fixtures.Kinds do
				expect(`{kind} {Spells[def.spell] and Spells[def.spell].fixture}`).toBe(`{kind} {kind}`)
				expect(Strings.en[def.sign] ~= nil).toBe(true)
			end
		end)
		it("are cheap tier 1 hub tomes: generated tome item and Tavern shop offer", function()
			local sold: { [string]: number } = {}
			for _, offer in Shops.Tavern do
				sold[offer.templateId] = offer.price
			end
			for id in SPEC do
				local spell = Spells[id]
				expect(spell.tier).toBe(1)
				expect(spell.source).toBe("Buy")
				expect(Items[`Spell_{id}`] ~= nil).toBe(true)
				expect(`{id} {sold[`Spell_{id}`] ~= nil}`).toBe(`{id} true`)
			end
		end)
		it("other spells are not fixture spells (a Ghost may cast only these)", function()
			expect(FixtureRules.isFixtureSpell(Spells.Knock)).toBe(false)
			expect(FixtureRules.isFixtureSpell(Spells.Fireball)).toBe(false)
			expect(FixtureRules.isFixtureSpell(nil)).toBe(false)
		end)
		it("uses the bible's numbers: range 12, light 30 s, clue 6 s", function()
			expect(Fixtures.Range).toBe(12)
			expect(Fixtures.LightSeconds).toBe(30)
			expect(Fixtures.ClueSeconds).toBe(6)
			expect(Fixtures.Charge.minEvery <= Fixtures.Charge.maxEvery).toBe(true)
			expect(Fixtures.Charge.duration > 0).toBe(true)
		end)
	end)

	describe("0.47A GDE-G02 | Hollowmere fixture placements", function()
		local list = Hollowmere.fixtures

		it("every fixture has a known kind and a unique name; every kind is placed", function()
			local names, kinds = {}, {}
			for _, spec in list do
				expect(`{spec.name} {FixtureRules.isKind(spec.kind)}`).toBe(`{spec.name} true`)
				expect(names[spec.name]).toBeNil()
				names[spec.name] = true
				kinds[spec.kind] = (kinds[spec.kind] or 0) + 1
				expect(spec.access == nil or spec.access == "public" or spec.access == "private").toBe(true)
			end
			for kind in Fixtures.Kinds do
				expect(`{kind} {(kinds[kind] or 0) > 0}`).toBe(`{kind} true`)
			end
			expect(kinds.Illuminate >= 4).toBe(true)
		end)
		it("each kind carries the attributes it needs and they reference real config", function()
			for _, spec in list do
				local label = `{spec.kind} {spec.name}`
				if spec.kind == "Detect" then
					expect(`{label} {spec.clue ~= nil and Strings.en[spec.clue] ~= nil}`).toBe(`{label} true`)
				elseif spec.kind == "RuneRead" then
					expect(`{label} {spec.rune ~= nil and Runes.ById[spec.rune] ~= nil}`).toBe(`{label} true`)
				elseif spec.kind == "Levitate" then
					expect(#spec.sockets >= 2).toBe(true)
					local found = false
					for _, socket in spec.sockets do
						found = found or socket.name == spec.solution
					end
					expect(`{label} solution {found}`).toBe(`{label} solution true`)
					expect(spec.at).toBe(spec.sockets[1].at) -- the object starts on the first socket
					expect(spec.sockets[1].name ~= spec.solution).toBe(true) -- not solved at start
					expect(LootTables.Containers[spec.cache.type] ~= nil).toBe(true)
				elseif spec.kind == "Restore" then
					expect(spec.span ~= nil).toBe(true)
					expect((spec.steps or Fixtures.DefaultRepairSteps) >= 1).toBe(true)
				elseif spec.kind == "Ground" then
					expect(spec.span ~= nil).toBe(true)
					expect((spec.steps or Fixtures.DefaultGroundSteps) >= 1).toBe(true)
					expect(LootTables.Containers[spec.cache.type] ~= nil).toBe(true)
				end
			end
		end)
		it("every rune is placed once and its title / text exist in Config/Strings", function()
			local placed: { [string]: number } = {}
			for _, spec in list do
				if spec.rune then
					placed[spec.rune] = (placed[spec.rune] or 0) + 1
				end
			end
			-- 0.47 D03 rite / lineage runes are placed by Util/ExploreWorld (tests/Explore047)
			local explored: { [string]: boolean } = {}
			for _, rune in Runtime.require("ReplicatedStorage/Shared/Config/Exploration047").Runes do
				explored[rune.id] = true
			end
			for _, rune in Runes.List do
				if explored[rune.id] then
					continue
				end
				expect(`{rune.id} {placed[rune.id]}`).toBe(`{rune.id} 1`)
				expect(Strings.en[rune.title] ~= nil).toBe(true)
				expect(Strings.en[rune.text] ~= nil).toBe(true)
			end
		end)
		it("stays inside the playable area", function()
			for _, spec in list do
				expect(math.abs(spec.at.X) <= Hollowmere.playableHalf).toBe(true)
				expect(math.abs(spec.at.Z) <= Hollowmere.playableHalf).toBe(true)
			end
		end)
	end)

	describe("0.47A GDE-G02 | fixture rules (Shared/Util/FixtureRules)", function()
		it("Lift Fixture steps through the authored sockets in order and wraps", function()
			local sockets = FixtureRules.parseSockets(" West, Middle ,East,")
			expect(table.concat(sockets, "|")).toBe("West|Middle|East")
			local index, name = FixtureRules.nextSocket(sockets, 1)
			expect(index).toBe(2)
			expect(name).toBe("Middle")
			index, name = FixtureRules.nextSocket(sockets, 3)
			expect(index).toBe(1)
			expect(name).toBe("West")
			index = FixtureRules.nextSocket(sockets, 99) -- damaged index restarts at the first
			expect(index).toBe(2)
			expect(FixtureRules.nextSocket({ "Only" }, 1)).toBeNil()
			expect(#FixtureRules.parseSockets(nil)).toBe(0)
		end)
		it("Mend Fixture progresses one step per cast and refuses a whole fixture", function()
			local done, whole, needed = FixtureRules.repair(0, 3)
			expect(done).toBe(1)
			expect(whole).toBe(false)
			expect(needed).toBe(3)
			done, whole = FixtureRules.repair(2, 3)
			expect(done).toBe(3)
			expect(whole).toBe(true)
			done, whole = FixtureRules.repair(3, 3)
			expect(done).toBeNil()
			expect(whole).toBe(true)
			done, whole, needed = FixtureRules.repair(nil, nil) -- defaults
			expect(done).toBe(1)
			expect(needed).toBe(Fixtures.DefaultRepairSteps)
		end)
		it("Ground Conduit only works on a charged conductor and settles after its steps", function()
			local done, settled = FixtureRules.ground(false, 0, 2)
			expect(done).toBeNil()
			expect(settled).toBe(false)
			done, settled = FixtureRules.ground(true, 0, 2)
			expect(done).toBe(1)
			expect(settled).toBe(false)
			done, settled = FixtureRules.ground(true, 1, 2)
			expect(done).toBe(2)
			expect(settled).toBe(true)
			local _, _, steps = FixtureRules.ground(true, nil, nil)
			expect(steps).toBe(Fixtures.DefaultGroundSteps)
		end)
		it("public fixtures are open to all; private ones only to a looter in an open building", function()
			expect(FixtureRules.access(nil, false, false)).toBe(true)
			expect(FixtureRules.access("public", false, false)).toBe(true)
			local ok, why = FixtureRules.access("private", false, true)
			expect(ok).toBe(false)
			expect(why).toBe("Fixture.Private")
			expect(FixtureRules.access("private", true, false)).toBe(false)
			expect(FixtureRules.access("private", true, true)).toBe(true)
			expect(FixtureRules.access("odd", true, true)).toBe(false)
		end)
		it("range is measured to the nearest point of the fixture (12 + tolerance)", function()
			local size = Vector3.new(2, 4, 2)
			expect(FixtureRules.distanceToBox(Vector3.new(0, 0, 0), size)).toBe(0)
			expect(FixtureRules.distanceToBox(Vector3.new(11, 0, 0), size)).toBe(10)
			expect(FixtureRules.inReach(12)).toBe(true)
			expect(FixtureRules.inReach(12 + Fixtures.Tolerance)).toBe(true)
			expect(FixtureRules.inReach(12 + Fixtures.Tolerance + 0.5)).toBe(false)
			expect(FixtureRules.inReach(0 / 0)).toBe(false)
		end)
		it("a lantern burns LightSeconds and re-casting refreshes, never shortens", function()
			expect(FixtureRules.litUntil(100, nil)).toBe(100 + Fixtures.LightSeconds)
			expect(FixtureRules.litUntil(110, 130)).toBe(110 + Fixtures.LightSeconds)
			expect(FixtureRules.litUntil(100, 500)).toBe(500)
		end)
		it("conductors recharge within the configured window", function()
			expect(FixtureRules.nextChargeIn(0)).toBe(Fixtures.Charge.minEvery)
			expect(FixtureRules.nextChargeIn(1)).toBe(Fixtures.Charge.maxEvery)
			expect(FixtureRules.nextChargeIn(0 / 0)).toBe(Fixtures.Charge.minEvery)
		end)
	end)

	describe("0.47A GDE-G02 | server gate (static)", function()
		it("FixtureService never touches items, crimes or combat", function()
			local source = fs.readFile("src/server/Services/Common/FixtureService.luau")
			for _, forbidden in
				{ "InventoryService", "CrimeConsent", "MakeRed", "ApplyDamage", "Transact", "CombatService", "Heal" }
			do
				expect(`{forbidden} {string.find(source, forbidden, 1, true) ~= nil}`).toBe(`{forbidden} false`)
			end
		end)
		it("the Utility handler dispatches mode Fixture to FixtureService", function()
			local source = fs.readFile("src/server/Spells/Utility.luau")
			expect(string.find(source, "Fixture = fixture", 1, true) ~= nil).toBe(true)
			expect(string.find(source, "fixtures:Use(", 1, true) ~= nil).toBe(true)
		end)
	end)
end
