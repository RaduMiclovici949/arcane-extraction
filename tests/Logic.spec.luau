--!strict
-- Pure helpers: spell slots, loadout encoding, projectile math, loot rolls.

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local SpellSlots = Runtime.require(Shared .. "Util/SpellSlots")
	local Loadout = Runtime.require(Shared .. "Util/Loadout")
	local Projectile = Runtime.require(Shared .. "Util/Projectile")
	local Player = Runtime.require(Shared .. "Config/Player")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Items = Runtime.require(Shared .. "Config/Items")
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local Vector3 = Runtime.Vector3

	describe("Spell slots", function()
		it("starts at the base count", function()
			expect(SpellSlots.unlocked(nil)).toBe(Player.BaseSpellSlots)
			expect(SpellSlots.unlocked({ "ArcaneMissile" })).toBe(Player.BaseSpellSlots)
		end)
		it("Third and Fourth Circle raise it, never past the max", function()
			expect(SpellSlots.unlocked({ "ThirdCircle" })).toBe(3)
			expect(SpellSlots.unlocked({ "FourthCircle", "ThirdCircle" })).toBe(4)
			expect(SpellSlots.unlocked({ "FourthCircle" })).toBeAtMost(Player.MaxSpellSlots)
		end)
	end)

	describe("Loadout encoding", function()
		it("round-trips and pads to the max slot count", function()
			local decoded = Loadout.decode(Loadout.encode({ "Fireball", "" }))
			expect(#decoded).toBe(Player.MaxSpellSlots)
			expect(decoded[1]).toBe("Fireball")
			expect(decoded[2]).toBe("")
			expect(decoded[4]).toBe("")
		end)
		it("decodes nil as all empty", function()
			expect(Loadout.decode(nil)[1]).toBe("")
		end)
	end)

	describe("Projectile math", function()
		it("moves in a straight line at speed", function()
			local p = Projectile.positionAt(Vector3.new(0, 0, 0), Vector3.new(1, 0, 0), 10, 2)
			expect(p.X).toBeNear(20)
		end)
		it("arcs fall with gravity", function()
			local p = Projectile.arcPositionAt(Vector3.new(0, 10, 0), Vector3.new(1, 0, 0), 10, 20, 1)
			expect(p.Y).toBeNear(0) -- 10 - 0.5 * 20 * 1²
			expect(p.X).toBeNear(10)
		end)
		it("pellets are deterministic from the seed (client prediction = server)", function()
			local dir = Vector3.new(0, 0, -1)
			local a = Projectile.pelletDirections(dir, 5, 14, 42)
			local b = Projectile.pelletDirections(dir, 5, 14, 42)
			expect(#a).toBe(5)
			expect((a[1] - dir).Magnitude).toBeNear(0)
			for i = 1, 5 do
				expect((a[i] - b[i]).Magnitude).toBeNear(0)
			end
		end)
		it("homing turns at most the allowed angle per step", function()
			local turned = Projectile.steer(Vector3.new(1, 0, 0), Vector3.new(0, 0, 1), 30)
			local angle = math.deg(math.acos(math.clamp(turned:Dot(Vector3.new(1, 0, 0)), -1, 1)))
			expect(angle).toBeNear(30, 0.01)
		end)
		it("rejects NaN and huge vectors (exploit input)", function()
			expect(Projectile.isFiniteVector(Vector3.new(0 / 0, 0, 0))).toBe(false)
			expect(Projectile.isFiniteVector(Vector3.new(1e7, 0, 0))).toBe(false)
			expect(Projectile.isFiniteVector(Vector3.new(1, 2, 3))).toBe(true)
		end)
	end)

	describe("Loot rolls", function()
		it("unknown tables roll nothing", function()
			expect(#LootRoll.roll("NoSuchTable", Runtime.Random.new(1))).toBe(0)
		end)

		it("every table rolls real items, at most `rolls` of them", function()
			local rng = Runtime.Random.new(7)
			for tableId, lootTable in LootTables do
				for _ = 1, 50 do
					local items = LootRoll.roll(tableId, rng)
					expect(#items).toBeAtMost(lootTable.rolls)
					for _, id in items do
						expect(Items[id] ~= nil).toBeTruthy()
					end
				end
			end
		end)

		it("rolls follow the weights (simulated average close to the expected value)", function()
			for tableId, lootTable in LootTables do
				local total = 0
				local expected = 0
				for _, entry in lootTable.entries do
					total += entry.weight
				end
				for _, entry in lootTable.entries do
					if entry.templateId then
						expected += Items[entry.templateId].goldValue * entry.weight / total
					end
				end
				expected *= lootTable.rolls
				local rng = Runtime.Random.new(99)
				local sum, n = 0, 4000
				for _ = 1, n do
					for _, id in LootRoll.roll(tableId, rng) do
						sum += Items[id].goldValue
					end
				end
				local average = sum / n
				if math.abs(average - expected) > math.max(2, expected * 0.1) then
					error(`{tableId}: average {average} vs expected {expected}`)
				end
			end
		end)
	end)
end
