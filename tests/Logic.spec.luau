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
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local Rarity = Runtime.require(Shared .. "Config/Rarity")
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

	describe("House bonuses and prophecy", function()
		local HouseBonuses = Runtime.require(Shared .. "Util/HouseBonuses")
		local Prophecy = Runtime.require(Shared .. "Util/Prophecy")
		local MapBuildings = Runtime.require(Shared .. "Config/MapBuildings")
		it("Storage Cellar adds stash slots by level", function()
			expect(HouseBonuses.stashSlots({})).toBe(0)
			expect(HouseBonuses.stashSlots({ { Type = "StorageCellar", Level = 2 } })).toBe(20)
		end)
		it("a Treasury doubles the Alchemy cap", function()
			expect(HouseBonuses.productionCapHours({})).toBe(8)
			expect(HouseBonuses.productionCapHours({ { Type = "Treasury", Level = 1 } })).toBe(16)
		end)
		it("demolishing refunds half of everything paid", function()
			-- Alchemy Lab L2: 1500 + 4000 paid
			expect(HouseBonuses.demolishRefund("AlchemyLab", 2)).toBe(2750)
		end)
		it("the prophecy is the same all day and names a real building type", function()
			local day = Prophecy.dayNumber(1800000000)
			local a = Prophecy.blessedBuilding("Map1", day)
			expect(a).toBe(Prophecy.blessedBuilding("Map1", day))
			expect(MapBuildings[a] ~= nil).toBeTruthy()
		end)
	end)

	describe("Wizard level", function()
		local Levels = Runtime.require(Shared .. "Util/Levels")
		it("matches the spec curve (200 XP for 1->2, ~3,600 to 10, ~262,000 to 100)", function()
			expect(Levels.xpToNext(1)).toBe(200)
			expect(Levels.totalTo(10)).toBe(3600)
			expect(Levels.totalTo(100)).toBe(262350)
		end)
		it("adding XP can cross several levels and reports each", function()
			local level, xp, reached = Levels.add(1, 0, 200 + 250 + 10)
			expect(level).toBe(3)
			expect(xp).toBe(10)
			expect(#reached).toBe(2)
		end)
		it("stops at 100 and level gold is capped", function()
			local level = Levels.add(99, 0, 10 ^ 9)
			expect(level).toBe(100)
			-- 0.46 FB.30: 10 x level capped 500, plus milestones at 10/35/60/100
			expect(Levels.goldFor(9)).toBe(90)
			expect(Levels.goldFor(10)).toBe(200)
			expect(Levels.goldFor(35)).toBe(600)
			expect(Levels.goldFor(90)).toBe(500)
			expect(Levels.goldFor(100)).toBe(1500)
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

		it("every container rolls real items", function()
			local rng = Runtime.Random.new(7)
			for containerType, container in LootTables.Containers do
				for _ = 1, 40 do
					local items = LootRoll.roll(containerType, rng)
					expect(#items).toBeAtMost(container.rolls + #(container.extras or {}) + #LootTables.Common)
					for _, id in items do
						expect(Items[id] ~= nil).toBeTruthy()
					end
				end
			end
		end)

		-- Rarity shares of the valuables a container rolls (extras ignored)
		local function rarityShares(containerType: string, luck: number?, n: number): { [string]: number }
			local counts, total = {}, 0
			local rng = Runtime.Random.new(99)
			for _ = 1, n do
				for _, id in LootRoll.roll(containerType, rng, luck) do
					local template = Items[id]
					if template.kind == "Valuable" and template.theme then
						local rarity = ItemRules.rarityOf(template)
						counts[rarity] = (counts[rarity] or 0) + 1
						total += 1
					end
				end
			end
			for rarity, count in counts do
				counts[rarity] = count / total
			end
			return counts
		end

		it("rarities follow Config/Rarity weights", function()
			-- HouseChest uses the default weights and has every rarity at tier 1 (Jackpot included)
			local shares = rarityShares("HouseChest", nil, 6000)
			local total = 0
			for _, weight in Rarity.Weights do
				total += weight
			end
			for rarity, weight in Rarity.Weights do
				expect(shares[rarity] or 0).toBeNear(weight / total, 0.02)
			end
		end)

		it("Lucky Clover raises Epic + Legendary", function()
			local plain = rarityShares("HouseChest", nil, 6000)
			local lucky = rarityShares("HouseChest", 0.25, 6000)
			local function top(shares)
				return (shares.Epic or 0) + (shares.Legendary or 0)
			end
			expect(top(lucky) > top(plain)).toBeTruthy()
		end)

		it("conditions: ~5% Pristine, more with Rabbit's Foot", function()
			local rng = Runtime.Random.new(5)
			local function pristineShare(bonus: number?): number
				local hits = 0
				for _ = 1, 20000 do
					if LootRoll.rollCondition(rng, bonus) == "P" then
						hits += 1
					end
				end
				return hits / 20000
			end
			expect(pristineShare(nil)).toBeNear(0.05, 0.01)
			expect(pristineShare(0.03)).toBeNear(0.08, 0.01)
		end)

		it("condition changes the sell price", function()
			local base = Items.Val_PocketWatch.goldValue
			expect(ItemRules.sellPrice({ id = "Val_PocketWatch", c = "P" })).toBe(math.floor(base * 1.5 + 0.5))
			expect(ItemRules.sellPrice({ id = "Val_PocketWatch", c = "D" })).toBe(math.floor(base * 0.7 + 0.5))
		end)
	end)
end
