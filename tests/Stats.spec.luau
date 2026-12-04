--!strict
-- Shared stat modifiers and effective power (0.25 WP6).
--   "Characterization | ..." = the 0.2 gear-stat output, preserved exactly
--   "Regression | ..."       = the new engine's guarantees

-- The 0.2 GearService.combine, copied verbatim from tag v0.2-baseline
-- (src/server/Services/Common/GearService.luau) as the parity reference.
local function combine02(equipped: any, Traits: any, GearStats: any, traitOf: any): { [string]: any }
	local function defaultOf(rule: string): any
		return if rule == "Mult" then 1 elseif rule == "Add" then 0 else false
	end
	local result: { [string]: any } = {}
	for _, kind in { "Armor", "Bag", "Wand", "Trinket" } do
		local item = equipped[kind]
		local traitId = item and traitOf(item)
		local trait = traitId and Traits[traitId]
		if trait then
			for key, value in trait.mods do
				local rule = GearStats.Rules[key]
				local current = if result[key] ~= nil then result[key] else defaultOf(rule)
				if rule == "Mult" then
					result[key] = current * value
				elseif rule == "Add" then
					result[key] = current + value
				else
					result[key] = (current :: boolean) or value == true
				end
			end
		end
	end
	return result
end

local function sameStats(a: { [string]: any }, b: { [string]: any }): (boolean, string?)
	for k, v in a do
		if b[k] ~= v then
			return false, `{k}: {tostring(v)} vs {tostring(b[k])}`
		end
	end
	for k, v in b do
		if a[k] ~= v then
			return false, `{k}: {tostring(a[k])} vs {tostring(v)}`
		end
	end
	return true, nil
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Modifiers = Runtime.require("ReplicatedStorage/Shared/Util/Modifiers")
	local EffectivePower = Runtime.require("ReplicatedStorage/Shared/Util/EffectivePower")
	local GearScore = Runtime.require("ReplicatedStorage/Shared/Util/GearScore")
	local Traits = Runtime.require("ReplicatedStorage/Shared/Config/Traits")
	local GearStats = Runtime.require("ReplicatedStorage/Shared/Config/GearStats")
	local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")

	local function engine(equipped: any): ({ [string]: any }, { any })
		return Modifiers.combine(Modifiers.fromGear(equipped, Traits, ItemRules.traitOf), GearStats.Rules)
	end

	-- trait ids by slot
	local bySlot: { [string]: { string } } = { Armor = {}, Wand = {}, Trinket = {} }
	for id, trait in Traits do
		-- 0.47 F: a school-scoped crafted trait acts on its school's spells only
		-- (Modifiers.fromGear school), which 0.2 never had; tests/Items047F covers it
		if not trait.school then
			table.insert(bySlot[trait.slot], id)
		end
	end
	for _, list in bySlot do
		table.sort(list)
	end
	-- a real bag item (bags have no trait; checks the slot is skipped cleanly)
	local bagId: string? = nil
	for _, template in Items do
		if template.kind == "Bag" then
			bagId = template.id
			break
		end
	end

	describe("Characterization | 0.2 gear stats are preserved exactly", function()
		it("every single trait gives the same stats as 0.2", function()
			for slot, list in bySlot do
				for _, traitId in list do
					local equipped = { [slot] = { uid = "u", id = "x", tier = 1, trait = traitId } }
					local new, problems = engine(equipped)
					local ok, diff = sameStats(new, combine02(equipped, Traits, GearStats, ItemRules.traitOf))
					expect(#problems).toBe(0)
					if not ok then
						error(`{traitId}: {diff}`)
					end
				end
			end
		end)
		it("every armor x wand x trinket combination matches 0.2 bit for bit", function()
			local checked = 0
			for _, armor in bySlot.Armor do
				for _, wand in bySlot.Wand do
					for _, trinket in bySlot.Trinket do
						local equipped = {
							Armor = { uid = "a", id = "x", tier = 1, trait = armor },
							Bag = if bagId then { uid = "b", id = bagId, tier = 1 } else false,
							Wand = { uid = "w", id = "x", tier = 1, trait = wand },
							Trinket = { uid = "t", id = "x", tier = 1, trait = trinket },
						}
						local ok, diff =
							sameStats(engine(equipped), combine02(equipped, Traits, GearStats, ItemRules.traitOf))
						if not ok then
							error(`{armor}+{wand}+{trinket}: {diff}`)
						end
						checked += 1
					end
				end
			end
			expect(checked).toBeAtLeast(100)
		end)
		it("nothing equipped = every stat at its default (via GearService.Get)", function()
			local stats = engine({ Armor = false, Bag = false, Wand = false, Trinket = false })
			expect(next(stats)).toBeNil()
		end)
		it("the effective-power snapshot is exactly the 0.2 gear score (shadow only)", function()
			local equipped = {
				Spells = { { uid = "s", id = "Tome_FrostBolt", tier = 1 }, false },
				Armor = false,
				Bag = if bagId then { uid = "b", id = bagId, tier = 1 } else false,
				Wand = false,
				Trinket = false,
			}
			local snapshot = EffectivePower.snapshot(equipped)
			expect(snapshot.gearScore).toBe(GearScore.compute(equipped))
			expect(snapshot.power).toBe(snapshot.gearScore)
		end)
	end)

	describe("Regression | modifier engine guarantees", function()
		local rules = { speed = "Mult", mana = "Add", immune = "Flag" }
		it("order of input never changes the result", function()
			local a = { source = "race:Elf", stat = "speed", value = 1.1 }
			local b = { source = "gear:1:Armor:X", stat = "speed", value = 0.95 }
			local c = { source = "path:Seer", stat = "speed", value = 1.07 }
			local one = Modifiers.combine({ a, b, c }, rules)
			local two = Modifiers.combine({ c, a, b }, rules)
			expect(one.speed).toBe(two.speed)
		end)
		it("a second modifier from the same source for the same stat is rejected", function()
			local stats, problems = Modifiers.combine({
				{ source = "gear:1:Armor:X", stat = "mana", value = 10 },
				{ source = "gear:1:Armor:X", stat = "mana", value = 10 },
			}, rules)
			expect(stats.mana).toBe(10)
			expect(#problems).toBe(1)
			expect(problems[1].problem).toBe("duplicate source")
		end)
		it("NaN, infinite, wrong-type values and unknown stats are rejected and reported", function()
			local stats, problems = Modifiers.combine({
				{ source = "a", stat = "mana", value = 0 / 0 },
				{ source = "b", stat = "mana", value = math.huge },
				{ source = "c", stat = "mana", value = "5" },
				{ source = "d", stat = "immune", value = 1 },
				{ source = "e", stat = "nope", value = 1 },
				{ source = "", stat = "mana", value = 1 },
				{ source = "f", stat = "mana", value = 3 },
			}, rules)
			expect(stats.mana).toBe(3)
			expect(stats.immune).toBeNil()
			expect(#problems).toBe(6)
		end)
		it("caps clamp after combining", function()
			local stats = Modifiers.combine({
				{ source = "a", stat = "speed", value = 3 },
				{ source = "b", stat = "mana", value = -50 },
			}, rules, { speed = { max = 2 }, mana = { min = 0 } })
			expect(stats.speed).toBe(2)
			expect(stats.mana).toBe(0)
		end)
		it("removing a source removes its effect (recompute from the remaining sources)", function()
			local mods = {
				{ source = "gear:3:Wand:W", stat = "mana", value = 10 },
				{ source = "race:Elf", stat = "mana", value = 5 },
			}
			expect(Modifiers.combine(mods, rules).mana).toBe(15)
			table.remove(mods, 1)
			expect(Modifiers.combine(mods, rules).mana).toBe(5)
		end)
		it("future source kinds (synthetic) combine with gear without code changes", function()
			local mods = Modifiers.fromGear(
				{ Wand = { uid = "w", id = "x", tier = 1, trait = bySlot.Wand[1] } },
				Traits,
				ItemRules.traitOf
			)
			local gearOnly = Modifiers.combine(mods, GearStats.Rules)
			table.insert(mods, { source = "prestige:1", stat = "maxMana", value = 7 })
			local withPrestige, problems = Modifiers.combine(mods, GearStats.Rules)
			expect(#problems).toBe(0)
			expect(withPrestige.maxMana).toBe((gearOnly.maxMana or 0) + 7)
		end)
	end)
end
