--!strict
-- 0.47 Chapter C01: item identity and the playable candidate catalogue.
-- Config/Items/Catalog047 (curated candidates the live systems name, adapted
-- to the inherited item model), Config/DistrictPoolItems (candidate pool
-- entries, bound by Config/LootTables), Config/ItemSeams047 (referenced
-- candidates the runtime can't support yet). Identity union audit:
-- tools/audit/items047.py -> docs/audits/0.47/C/ITEMS.md.
local fs = require("@lune/fs")
local serde = require("@lune/serde")

local function deepCopy(v: any): any
	if type(v) ~= "table" then
		return v
	end
	local c = {}
	for k, x in v do
		c[k] = deepCopy(x)
	end
	return c
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Catalog = Runtime.require(Shared .. "Config/Items/Catalog047")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Gathering047 = Runtime.require(Shared .. "Config/Gathering047")
	local Restoration047 = Runtime.require(Shared .. "Config/Restoration047")
	-- 0.47 G commissions (OB-F-50): items of a bound Commission source are live too
	local CommissionLive: { [string]: boolean } = {}
	for _, source in Runtime.require(Shared .. "Config/AcquisitionSources").Sources do
		if source.family == "Commission" and source.status == "bound" then
			CommissionLive[source.item] = true
		end
	end
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local PoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local Kits = Runtime.require(Shared .. "Config/KitTemplates")
	local Traits = Runtime.require(Shared .. "Config/Traits")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Regions = Runtime.require(Shared .. "Config/Regions")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local Modifiers = Runtime.require(Shared .. "Util/Modifiers")
	local GearScore = Runtime.require(Shared .. "Util/GearScore")
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")

	local baseline = serde.decode("json", fs.readFile("docs/audits/0.46/entities/items.json"))
	local legacy: { [string]: any } = {}
	for _, row in baseline do
		legacy[row.id] = row
	end
	local catalog: { [string]: any } = {}
	for _, template in Catalog do
		catalog[template.id] = template
	end
	local GEAR = { Wand = true, Trinket = true, Armor = true }
	local GEAR_VALUE = { 30, 120, 400, 1200 }

	-- the 0.46 valuable value band of a tier x rarity (inherited files only)
	local bands: { [string]: { number } } = {}
	for id, template in Items do
		if template.kind == "Valuable" and legacy[id] and template.rarity then
			local key = `{template.tier}/{template.rarity}`
			local band = bands[key] or { math.huge, 0 }
			bands[key] = band
			band[1] = math.min(band[1], template.goldValue)
			band[2] = math.max(band[2], template.goldValue)
		end
	end

	describe("0.47 C01 | identity", function()
		it("no duplicate ids; every catalogue id is a bible id that no legacy item uses", function()
			local seen: { [string]: boolean } = {}
			for _, template in Catalog do
				expect(seen[template.id]).toBeNil()
				seen[template.id] = true
				-- 0.47 F recipes / professions: a clone, no longer pending (live recipe, gather /
				-- work source or restoration cache)
				if
					Recipes047F.LiveOutputs[template.id]
					or Gathering047.LiveItems[template.id]
					or Restoration047.CacheItems[template.id]
					or CommissionLive[template.id]
				then
					expect(Items[template.id].kind).toBe(template.kind)
				else
					expect(Items[template.id]).toBe(template)
				end
				expect(legacy[template.id]).toBeNil()
				expect(string.match(template.id, "^GDE%.[%a]+%.[%w]+$") ~= nil).toBe(true)
				expect(Seams[template.id]).toBeNil()
			end
			for id in Seams do
				expect(Items[id]).toBeNil()
			end
		end)

		it("legacy ids are untouched: all 384 baseline rows keep kind, tier and rarity", function()
			local count = 0
			for id, row in legacy do
				count += 1
				local template = Items[id]
				expect(`{id} {template ~= nil}`).toBe(`{id} true`)
				expect(`{id} {template.kind} {template.tier}`).toBe(`{id} {row.kind} {row.tier}`)
				expect(`{id} {ItemRules.rarityOf(template)}`).toBe(`{id} {row.rarity}`)
				expect(template.sourcePending).toBeNil()
			end
			expect(count).toBe(384)
		end)

		it("retired fish stay source-only: Fish theme, no pool, source, kit or catalogue row", function()
			expect(Features.Flags.RetireFishing.default).toBe(true)
			local fish = 0
			for id, row in legacy do
				if row.status == "RETIRED_SOURCE" then
					fish += 1
					local template = Items[id]
					expect(template.theme).toBe("Fish")
					expect(template.dropPool).toBeNil()
					expect(catalog[id]).toBeNil()
					for _, entries in PoolItems do
						for _, entry in entries do
							expect(entry.id ~= id).toBe(true)
						end
					end
					for _, source in Sources.Sources do
						expect(source.item ~= id).toBe(true)
					end
					for _, kit in Kits.List do
						expect(table.find(kit.bibleItems, id)).toBeNil()
					end
					expect(Grimoire.ChapterOf[id]).toBeNil()
				end
			end
			expect(fish).toBe(9)
		end)
	end)

	describe("0.47 C01 | every live reference resolves", function()
		local function resolves(id: string): boolean
			return Items[id] ~= nil or Seams[id] ~= nil
		end

		it("the 120 pools hold exactly the POOLS.csv candidate ids, each a template or a seam", function()
			local csv = fs.readFile("docs/audits/0.47/B/POOLS.csv")
			local rows = 0
			for line in string.gmatch(csv, "[^\n]+") do
				local poolId = string.match(line, "^(GDE%.Pool%.[^,]+),")
				if poolId then
					rows += 1
					local ids = string.match(line, ",([^,]*),[^,]*$") :: string
					local expected: { string } = {}
					for id in string.gmatch(ids, "%S+") do
						table.insert(expected, id)
					end
					local got: { string } = {}
					for _, entry in PoolItems[poolId] do
						table.insert(got, entry.id)
						expect(`{entry.id} {resolves(entry.id)}`).toBe(`{entry.id} true`)
						expect(entry.weight > 0).toBe(true)
					end
					table.sort(expected)
					table.sort(got)
					expect(table.concat(got, " ")).toBe(table.concat(expected, " "))
				end
			end
			expect(rows).toBe(120)
		end)

		it("a pool binds every entry with a template and no condition, and nothing else", function()
			local bound = 0
			for poolId, pool in LootTables.DistrictPools do
				local want: { [string]: number } = {}
				for _, entry in PoolItems[poolId] do
					if Items[entry.id] and not entry.condition then
						want[entry.id] = entry.weight
					end
				end
				local tier = Regions.ById[pool.region].tier
				for _, entry in pool.items do
					expect(want[entry.id]).toBe(entry.weight)
					want[entry.id] = nil
					expect(Items[entry.id].tier).toBe(tier)
					bound += 1
				end
				expect(next(want)).toBeNil()
				expect(pool.itemChance > 0 and pool.itemChance <= 0.15).toBe(true)
			end
			expect(bound > 400).toBe(true)
		end)

		it("the 80 acquisition-source items and every kit bibleItem resolve", function()
			for _, source in Sources.Sources do
				expect(`{source.item} {resolves(source.item)}`).toBe(`{source.item} true`)
			end
			for _, kit in Kits.List do
				for _, id in kit.bibleItems do
					expect(`{kit.id} {id} {resolves(id)}`).toBe(`{kit.id} {id} true`)
				end
			end
		end)

		it("every seam names an owner chapter C-F and a reason", function()
			local OWNERS = { C = true, D = true, E = true, F = true }
			for id, seam in Seams do
				expect(`{id} {OWNERS[seam.owner] == true}`).toBe(`{id} true`)
				expect(#seam.reason > 10).toBe(true)
			end
		end)
	end)

	describe("0.47 C01 | templates follow the inherited item model", function()
		it("the whole config is valid (ConfigCheck) and a bad pool item fails the boot", function()
			local problems = ConfigCheck.run(ConfigCheck.sources())
			if #problems > 0 then
				error(table.concat(problems, "\n"))
			end
			local src = deepCopy(ConfigCheck.sources())
			table.insert(
				src.LootTables.DistrictPools["GDE.Pool.H.D01.Trade"].items,
				{ id = "GDE.NoSuch.Item", weight = 5 }
			)
			src.LootTables.DistrictPools["GDE.Pool.S.D01.Trade"].items[1].id = "GDE.Equipment.0048" -- a tier-1 item
			local text = table.concat(ConfigCheck.run(src), "\n")
			expect(string.find(text, "unknown item GDE.NoSuch.Item", 1, true) ~= nil).toBe(true)
			expect(string.find(text, "GDE.Equipment.0048 is not tier 2", 1, true) ~= nil).toBe(true)
		end)

		it(
			"gear: slot kind, plates = tier, tier value, an existing same-slot trait of the same or a lower tier",
			function()
				local gear = 0
				for _, t in Catalog do
					if GEAR[t.kind] then
						gear += 1
						expect(t.goldValue).toBe(GEAR_VALUE[t.tier])
						if t.kind == "Armor" then
							expect(t.plates).toBe(t.tier)
						end
						if t.trait then
							local trait = Traits[t.trait]
							expect(trait.slot).toBe(t.kind)
							expect(trait.tier <= t.tier).toBe(true)
							-- the two inert traits are C02's to repair; no new gear uses them
							expect(t.trait ~= "GhostLantern" and t.trait ~= "Nightshade").toBe(true)
						end
					end
				end
				expect(gear > 200).toBe(true)
			end
		)

		it("gear stats stay within the caps and count toward gear score through the tier", function()
			for _, t in Catalog do
				if GEAR[t.kind] then
					local item = { uid = "u", id = t.id, tier = t.tier }
					local equipped = { [t.kind] = item }
					local stats, problems = Modifiers.combine(
						Modifiers.fromGear(equipped, Traits, ItemRules.traitOf),
						GearStats.Rules,
						StatCaps.Caps
					)
					expect(`{t.id} {#problems}`).toBe(`{t.id} 0`)
					for stat, cap in StatCaps.Caps do
						local value = stats[stat]
						if type(value) == "number" then
							expect(value <= (cap.max or math.huge) and value >= (cap.min or -math.huge)).toBe(true)
						end
					end
					local score = GearScore.compute({ Spells = {}, Armor = false, Bag = false, [t.kind] = item } :: any)
					expect(score).toBe(t.tier)
					local bound = table.clone(item) :: any
					bound.bound = true
					expect(GearScore.compute({ Spells = {}, Armor = false, Bag = false, [t.kind] = bound } :: any)).toBe(
						0
					)
				end
			end
		end)

		it("valuables: no theme, never Mythical / Divine, value inside the inherited band, merchant-only", function()
			for _, t in Catalog do
				if t.kind == "Valuable" then
					expect(t.theme).toBeNil()
					expect(t.rarity ~= "Mythical" and t.rarity ~= "Divine").toBe(true)
					local band = bands[`{t.tier}/{t.rarity}`]
					expect(`{t.id} {band ~= nil}`).toBe(`{t.id} true`)
					expect(t.goldValue >= band[1] and t.goldValue <= band[2]).toBe(true)
					expect(ItemRules.sellPrice({ id = t.id })).toBe(t.goldValue)
					expect(ItemRules.tradeBlockReason({ id = t.id }) ~= nil).toBe(true) -- F02: ordinary loot
				end
			end
		end)

		it("materials become one base material; consumables use the inherited effects at bounded amounts", function()
			for _, t in Catalog do
				if t.kind == "Material" then
					expect(table.find(Crafting.Materials, t.materialId) ~= nil).toBe(true)
					expect(t.goldValue).toBe(0)
				elseif t.kind == "Consumable" then
					local c = t.consumable
					if c.effect == "Mana" then
						expect(c.amount >= 1 and c.amount <= Items.Draught_Mana.consumable.amount).toBe(true)
					elseif c.effect == "Heal" then
						expect(c.overTime).toBe(true)
						expect(c.amount >= 1 and c.amount <= Items.Scroll_GreaterHeal.consumable.amount).toBe(true)
					elseif c.effect == "NaturalWard" or c.effect == "NaturalCleanse" or c.effect == "RouteMark" then
						-- 0.47 E closure field kit (tests/ItemSeams047E): bible amounts, bounded
						expect(c.amount >= 1 and c.amount <= 24).toBe(true)
					else
						expect(c.effect).toBe("Plate")
						expect(c.amount).toBe(1)
					end
				end
			end
		end)
	end)

	describe("0.47 C01 | no live source yet: dormant, honest and out of the Grimoire", function()
		it("every catalogue item is sourcePending: no Grimoire entry, no container theme, no drop pool", function()
			-- 0.47 C seams (tests/Seams047C): cursed gear (CursedGear pool) and
			-- vendor-sold items have a live source; they are checked there
			local Cursed = Runtime.require(Shared .. "Config/CursedEquipment")
			local Shops = Runtime.require(Shared .. "Config/Shops")
			local sold: { [string]: boolean } = {}
			for _, list in Shops.Vendor047 do
				for _, offer in list do
					sold[offer.templateId] = true
				end
			end
			-- 0.47 E closure OB-E-20: authored site counters sell too
			for item in Runtime.require(Shared .. "Config/SiteCounters047").ByItem do
				sold[item] = true
			end
			-- 0.47 D03 (tests/Explore047): the explored districts' pool items roll at sockets
			local DistrictPoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
			for _, district in Runtime.require(Shared .. "Config/Exploration047").Districts do
				for _, kind in { "Trade", "Work", "Rare" } do
					for _, entry in DistrictPoolItems[`GDE.Pool.{district}.{kind}`] or {} do
						if not entry.condition then
							sold[entry.id] = true
						end
					end
				end
			end
			-- 0.47 E seams (OB-E-12): a supply caravan's stock has a live seller
			for _, caravan in Runtime.require(Shared .. "Config/Caravans047").List do
				for _, id in caravan.stock do
					sold[id] = true
				end
			end
			for _, t in Catalog do
				if Cursed.ByItem[t.id] or sold[t.id] then
					expect(t.sourcePending).toBeNil()
					continue
				end
				-- 0.47 F recipes / professions: live through its bible recipe, a gather / work
				-- source or a restoration cache
				if
					Recipes047F.LiveOutputs[t.id]
					or Gathering047.LiveItems[t.id]
					or Restoration047.CacheItems[t.id]
					or CommissionLive[t.id]
				then
					expect(Items[t.id].sourcePending).toBeNil()
					expect(Grimoire.ChapterOf[t.id] ~= nil).toBe(true)
					continue
				end
				expect(t.sourcePending).toBe(true)
				expect(Grimoire.ChapterOf[t.id]).toBeNil()
				expect(t.dropPool).toBeNil()
			end
			-- no base container (the live loot) can roll one
			for containerType in LootTables.Containers do
				for regionTier = 1, 4 do
					for _, id in LootRoll.possibleValuables(containerType, regionTier) do
						expect(catalog[id]).toBeNil()
					end
				end
			end
		end)

		it("a seeded Market Street trade chest with its pool drops bound items at the pool's chance", function()
			local pool = LootTables.DistrictPools["GDE.Pool.H.D01.Trade"]
			local allowed: { [string]: boolean } = {}
			for _, entry in pool.items do
				allowed[entry.id] = true
			end
			local rng = Runtime.Random.new(4710)
			local picks, runs = 0, 6000
			local kinds: { [string]: number } = {}
			for _ = 1, runs do
				for _, id in LootRoll.roll("TradeChest", rng, 0, 0, nil, 1, "GDE.Pool.H.D01.Trade") do
					-- 0.47 F items: the pool's named materials (Items/Crafted047F) bind too
					if catalog[id] or allowed[id] then
						expect(allowed[id]).toBe(true)
						expect(Items[id].tier).toBe(1)
						picks += 1
						kinds[Items[id].kind] = (kinds[Items[id].kind] or 0) + 1
					end
					expect(Seams[id]).toBeNil()
				end
			end
			expect(picks / runs).toBeNear(pool.itemChance, 0.02)
			expect((kinds.Material or 0) > (kinds.Wand or 0)).toBe(true) -- candidate weights: materials dominate
			-- the same chest without a pool never gives a catalogue item
			for _ = 1, 500 do
				for _, id in LootRoll.roll("TradeChest", rng, 0, 0, nil, 1, nil) do
					expect(catalog[id]).toBeNil()
				end
			end
		end)

		-- 0.47 E special loot (FA-0.47-05): the 40 anomaly entries are templates now,
		-- each the artifact of its own secret (Util/SpecialLoot047), never a pool roll
		it("the Rare-pool anomaly entries (Mythical / Divine flex) are never bound", function()
			local SpecialLoot = Runtime.require("ReplicatedStorage/Shared/Config/SpecialLoot047")
			local conditional = 0
			for poolId, entries in PoolItems do
				for _, entry in entries do
					if entry.condition then
						conditional += 1
						expect(Items[entry.id] ~= nil).toBe(true)
						expect(Seams[entry.id]).toBeNil()
						expect(`{entry.id} {SpecialLoot.ById[entry.id].path}`).toBe(`{entry.id} Secret`)
						for _, bound in LootTables.DistrictPools[poolId].items do
							expect(bound.id ~= entry.id).toBe(true)
						end
					end
				end
			end
			expect(conditional).toBe(40)
		end)
	end)
end
