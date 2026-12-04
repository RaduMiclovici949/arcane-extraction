--!strict
-- 0.47 Chapter C seams (docs/audits/0.47/C/SEAMS.md): the merged items, gear
-- and economy lanes played together.
--   * cursed equipment: the 17 Config/CursedEquipment entries are real
--     catalogue gear with a live, low-rate, flagged loot source (pool
--     "CursedGear"), and the curse acts on a REAL granted item through the
--     real InventoryService, CursedGearService and GearService (no fixture);
--   * vendor bindings: every Vendors.json binding whose item exists and may
--     be sold is a Vendor047 offer; the rest are pinned as missing;
--   * runestones: recipe inputs are obtainable, plus a flagged loot source.
local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

local function item(uid: string, id: string, tier: number, extra: { [string]: any }?): any
	local made: any = { uid = uid, id = id, tier = tier }
	for k, v in extra or {} do
		made[k] = v
	end
	return made
end

local function save(stash: { any }): any
	local data = Saves.ByVersion[8]()
	data.Stash = stash
	data.StashSlots = 50
	data.House = { Tier = 0, Buildings = {}, Furniture = { Seat = "", Wall = "", Light = "", Floor = "" } }
	data.Materials = { Cloth = 50, Metal = 50, Glass = 50, Wood = 50, Gem = 50, Bone = 50, Essence = 50 }
	data.Gold = 10000
	data.Quests = { Active = {}, Done = {} }
	data.Equipped = {
		Spells = { false, false, false, false, false, false },
		Armor = false,
		Bag = false,
		Wand = false,
		Trinket = false,
	}
	return data
end

-- A Random stand-in that always answers `value` and counts its draws.
local function constantRng(value: number): any
	local rng = { draws = 0 }
	function rng.NextNumber(self: any): number
		self.draws += 1
		return value
	end
	return rng
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Catalog = Runtime.require(Shared .. "Config/Items/Catalog047")
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local CursedEquipment = Runtime.require(Shared .. "Config/CursedEquipment")
	local Runestones = Runtime.require(Shared .. "Config/Runestones")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Traits = Runtime.require(Shared .. "Config/Traits")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Sources = Runtime.require(Shared .. "Config/AcquisitionSources")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local CurseRules = Runtime.require(Shared .. "Util/CurseRules")
	local LootRoll = Runtime.require("ServerScriptService/Server/Util/LootRoll")
	local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")

	local GEAR = { Wand = true, Trinket = true, Armor = true }
	local GEAR_VALUE = { 30, 120, 400, 1200 }
	local FLAG = "GearProgression"

	local function withFlag<T>(on: boolean, fn: () -> T): T
		FeatureFlags._set(FLAG, on)
		local ok, result = pcall(fn)
		FeatureFlags._set(FLAG, nil)
		if not ok then
			error(result, 0)
		end
		return result
	end

	-- every container that rolls a pool, with that extra
	local function containersWith(pool: string): { [string]: any }
		local out: { [string]: any } = {}
		for containerType, container in LootTables.Containers do
			for _, extra in container.extras or {} do
				if extra.pool == pool then
					out[containerType] = extra
				end
			end
		end
		return out
	end

	-------------------------------------------------------------------------
	-- service harness: the REAL InventoryService / CursedGearService /
	-- GearService with the REAL catalogue (no fixture templates)
	-------------------------------------------------------------------------
	local function harness(data: any, place: string?)
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(1, fakes.Players)
		table.insert(fakes.Players.list, player)
		local dataService = {
			GetData = function(_, p)
				return if p == player then data else nil
			end,
			IsLoaded = function()
				return true
			end,
			GetGold = function()
				return data.Gold
			end,
			TrySpendGold = function(_, _, amount)
				if data.Gold < amount then
					return false
				end
				data.Gold -= amount
				return true
			end,
			AddGold = function(_, _, amount)
				data.Gold += amount
				return true, amount
			end,
			IsUsingMock = function()
				return false
			end,
		}
		local net = Services.net()
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return name == FLAG
				end,
			},
			PlaceInfo = {
				kind = function()
					return place or "Tavern"
				end,
				neighborhoodId = function()
					return nil
				end,
			},
		}
		local function load(path: string): any
			return Services.load(Runtime, `ServerScriptService/Server/Services/Common/{path}`, env, modules)
		end
		local Inventory = load("InventoryService")
		Inventory:Init({ DataService = dataService })
		local registry = {
			DataService = dataService,
			InventoryService = Inventory,
			BuildingService = {
				GetLevel = function()
					return 0
				end,
			},
		}
		local Cursed = load("CursedGearService")
		Cursed:Init(registry)
		local Gear = load("GearService")
		Gear:Init({
			InventoryService = Inventory,
			RaidService = {
				IsPolice = function()
					return false
				end,
			},
			IdentityService = {
				GetModifiers = function()
					return {}
				end,
			},
			DataService = {
				GetData = function()
					return nil
				end,
			},
		})
		return { player = player, Inventory = Inventory, Cursed = Cursed, Gear = Gear }
	end

	-------------------------------------------------------------------------
	describe("0.47 C seams | cursed equipment is real catalogue gear", function()
		it("every cursed entry is a wand / armor / trinket template built by the C01 gear rules", function()
			local catalog: { [string]: any } = {}
			for _, t in Catalog do
				catalog[t.id] = t
			end
			expect(#CursedEquipment.List).toBe(17)
			for _, entry in CursedEquipment.List do
				local t = Items[entry.itemId]
				expect(`{entry.itemId} {t ~= nil and catalog[entry.itemId] == t}`).toBe(`{entry.itemId} true`)
				expect(GEAR[t.kind]).toBe(true)
				expect(t.goldValue).toBe(GEAR_VALUE[t.tier])
				expect(t.tier >= 2 and t.tier <= 4).toBe(true)
				if t.kind == "Armor" then
					expect(t.plates).toBe(t.tier)
				end
				if t.trait then
					expect(Traits[t.trait].slot).toBe(t.kind)
					expect(Traits[t.trait].tier <= t.tier).toBe(true)
				end
				-- a live source: not pending, the CursedGear pool, a Grimoire entry, no seam row
				expect(t.sourcePending).toBeNil()
				expect(t.dropPool).toBe("CursedGear")
				expect(Seams[entry.itemId]).toBeNil()
				expect(Grimoire.ChapterOf[entry.itemId]).toBe("Armory")
				-- gear never sells; it trades like any equipment (no new rule)
				expect(ItemRules.sellPrice({ id = entry.itemId })).toBeNil()
			end
			-- every catalogue item in the CursedGear pool is a cursed entry
			for _, id in LootRoll.poolCandidates("CursedGear", 1, 4) do
				expect(CursedEquipment.ByItem[id] ~= nil).toBe(true)
			end
			expect(#LootRoll.poolCandidates("CursedGear", 1, 4)).toBe(17)
		end)

		it("no cursed-gear seam row is left; the Grimoire chapters grew by exactly the sourced items", function()
			for id, seam in Seams do
				expect(`{id} {string.find(seam.reason, "cursed equipment", 1, true) == nil}`).toBe(`{id} true`)
			end
			local armory, arcana = Grimoire.ById.Armory, Grimoire.ById.Arcana
			-- 0.47 D03 (tests/Explore047): v3 / v5 add the explored district-pool items;
			-- 0.47 E seams (tests/Seams047E): v4 adds the 32 boss Focus / Wardcoat;
			-- 0.47 E OB-D-01: v5 adds the pool items of the other 23 districts;
			-- 0.47 E special loot (FA-0.47-05): v6 adds the 19 brooms
			-- 0.47 F recipes (tests/Recipes047F): v7 adds the 25 crafted gear with a live recipe
			expect(armory.version).toBeAtLeast(7)
			expect(#armory.entries).toBe(armory.size)
			expect(armory.size).toBeAtLeast(47 + 17 + 101 + 32 + 131 + 19 + 25)
			-- 0.47 E closure (tests/ItemSeams047E): v8 adds the 21 field kit consumables;
			-- v9 adds the 16 boss Witness Seals (tests/BossGear047)
			-- 0.47 F items (tests/Items047F): v10 adds the 28 live named materials
			-- 0.47 F recipes (tests/Recipes047F): v11 adds the 24 crafted consumables with a live recipe
			expect(arcana.version).toBeAtLeast(11)
			expect(#arcana.entries).toBe(arcana.size)
			expect(table.find(arcana.entries, "GDE.Item.BondingLacquer") ~= nil).toBe(true)
		end)

		it("ConfigCheck passes, and refuses a cursed entry without a live pool or with an unknown loot flag", function()
			local sources = ConfigCheck.sources()
			expect(#ConfigCheck.run(sources)).toBe(0)
			local id = CursedEquipment.List[1].itemId
			local items = setmetatable({
				[id] = { id = id, kind = "Trinket", tier = Items[id].tier, goldValue = 1, sourcePending = true },
			}, { __index = Items })
			local broken = table.clone(sources)
			broken.Items = items
			local problems = ConfigCheck.run(broken)
			expect(
				string.find(table.concat(problems, "\n"), `Cursed equipment {id}: needs a live loot pool`, 1, true)
					~= nil
			).toBe(true)
			-- an extra naming an unknown flag fails the boot
			local tables = table.clone(LootTables)
			local containers = table.clone(LootTables.Containers)
			local cauldron = table.clone(containers.Cauldron)
			cauldron.extras = { { pool = "CursedGear", chance = 0.02, flag = "NoSuchFlag" } }
			containers.Cauldron = cauldron
			tables.Containers = containers
			broken = table.clone(sources)
			broken.LootTables = tables
			problems = ConfigCheck.run(broken)
			expect(string.find(table.concat(problems, "\n"), "unknown feature flag NoSuchFlag", 1, true) ~= nil).toBe(
				true
			)
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C seams | the cursed-gear and runestone loot sources", function()
		it("sources: crypt sarcophagi and witches' cauldrons (cursed), safes and vault safes (runes)", function()
			local cursed, runes = containersWith("CursedGear"), containersWith("Runestone")
			expect(cursed.Sarcophagus ~= nil and cursed.Cauldron ~= nil).toBe(true)
			expect(runes.Safe ~= nil and runes.VaultSafe ~= nil).toBe(true)
			for _, list in { cursed, runes } do
				local count = 0
				for _, extra in list do
					count += 1
					expect(extra.flag).toBe(FLAG)
					expect(extra.chance > 0 and extra.chance <= 0.02).toBe(true)
					expect(extra.minTier).toBe(1)
					expect(extra.maxTier).toBe(1)
				end
				expect(count).toBe(2)
			end
			-- never in the 0.47 district socket archetypes (their extras must roll at tier 1)
			for _, archetype in LootTables.SocketArchetypes do
				expect(cursed[archetype.containerType]).toBeNil()
				expect(runes[archetype.containerType]).toBeNil()
			end
		end)

		it("flag off: the extra is skipped without an RNG draw, so every other roll is unchanged", function()
			for _, containerType in { "Sarcophagus", "Cauldron", "Safe", "VaultSafe" } do
				local off = withFlag(false, function()
					local rng = constantRng(0.99)
					LootRoll.roll(containerType, rng, 0, 0, nil, 2)
					return rng.draws
				end)
				local on = withFlag(true, function()
					local rng = constantRng(0.99)
					LootRoll.roll(containerType, rng, 0, 0, nil, 2)
					return rng.draws
				end)
				expect(`{containerType} {on - off}`).toBe(`{containerType} 1`)
			end
			-- and never a cursed item or a runestone while it is off
			withFlag(false, function()
				local rng = Runtime.Random.new(4731)
				for _ = 1, 3000 do
					for _, containerType in { "Sarcophagus", "Cauldron", "Safe", "VaultSafe" } do
						for _, id in LootRoll.roll(containerType, rng, 0, 0, nil, 3) do
							expect(Items[id].dropPool ~= "CursedGear" and Items[id].dropPool ~= "Runestone").toBe(true)
						end
					end
				end
				return nil
			end)
		end)

		it("flag on: about 2 % of searches, exactly the region's tier; Hollowmere never drops a curse", function()
			withFlag(true, function()
				local rng = Runtime.Random.new(4732)
				local runs = 12000
				for regionTier = 1, 4 do
					local cursed, runes = 0, 0
					for _ = 1, runs do
						for _, id in LootRoll.roll("Sarcophagus", rng, 0, 0, nil, regionTier) do
							if Items[id].dropPool == "CursedGear" then
								cursed += 1
								expect(Items[id].tier).toBe(regionTier)
								expect(CursedEquipment.ByItem[id] ~= nil).toBe(true)
							end
						end
						for _, id in LootRoll.roll("Safe", rng, 0, 0, nil, regionTier) do
							if Items[id].dropPool == "Runestone" then
								runes += 1
								expect(Items[id].tier).toBe(regionTier)
							end
						end
					end
					if regionTier == 1 then
						expect(cursed).toBe(0)
					else
						expect(cursed / runs).toBeNear(0.02, 0.006)
					end
					expect(runes / runs).toBeNear(0.02, 0.006)
				end
				return nil
			end)
		end)

		it("every cursed item and every runestone is reachable in its own region", function()
			local reach: { [string]: boolean } = {}
			for _, pool in { "CursedGear", "Runestone" } do
				for containerType in containersWith(pool) do
					for regionTier = 1, 4 do
						local container = LootRoll.forRegion(LootTables.Containers[containerType], regionTier)
						for _, extra in container.extras do
							if extra.pool == pool then
								expect(extra.flag).toBe(FLAG) -- the region shift keeps the flag
								for _, id in LootRoll.poolCandidates(pool, extra.minTier or 1, extra.maxTier or 4) do
									expect(Items[id].tier).toBe(regionTier)
									reach[id] = true
								end
							end
						end
					end
				end
			end
			for _, entry in CursedEquipment.List do
				expect(`{entry.itemId} {reach[entry.itemId] == true}`).toBe(`{entry.itemId} true`)
			end
			for _, profile in Runestones.List do
				expect(`{profile.id} {reach[profile.id] == true}`).toBe(`{profile.id} true`)
			end
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C seams | a real cursed drop acts through the real services", function()
		it("a dropped cursed item is disclosed, penalised while equipped and lifted by purification", function()
			-- one real drop per penalty kind, from the real loot roll
			local drops: { [string]: string } = {}
			withFlag(true, function()
				local rng = Runtime.Random.new(4733)
				for _ = 1, 40000 do
					local regionTier = rng:NextInteger(2, 4)
					for _, id in LootRoll.roll("Cauldron", rng, 0, 0, nil, regionTier) do
						local entry = CursedEquipment.ByItem[id]
						if entry then
							drops[entry.penalty.kind] = drops[entry.penalty.kind] or id
						end
					end
					if drops.ManaFlat and drops.Slow and drops.ManaCost then
						break
					end
				end
				return nil
			end)
			expect(drops.ManaFlat ~= nil and drops.Slow ~= nil and drops.ManaCost ~= nil).toBe(true)

			for kind, templateId in drops do
				local entry = CursedEquipment.ByItem[templateId]
				local template = Items[templateId]
				local data = save({})
				local h = harness(data)
				-- granted the only way items come into existence, then stored
				local granted = h.Inventory:CreateItem(templateId)
				expect(granted ~= nil).toBe(true)
				expect(h.Inventory:AddToStash(h.player, granted)).toBe(true)
				local uid = granted.uid
				-- disclosure before the first equip (the remote consults this guard)
				local first = h.Cursed:Guard(h.player, granted)
				expect(`{kind} {first ~= nil and string.find(first, "is cursed", 1, true) ~= nil}`).toBe(`{kind} true`)
				expect(string.find(first :: string, template.displayName, 1, true) ~= nil).toBe(true)
				expect(h.Cursed:Guard(h.player, granted)).toBeNil()
				expect(CurseRules.equipmentText(granted, Items) ~= nil).toBe(true)
				expect(h.Inventory:Equip(h.player, uid, template.kind)).toBe(true)
				expect(data.Equipped[template.kind].uid).toBe(uid)

				local cursedStats = h.Gear:PreviewWith(h.player, data.Equipped).stats
				local clean = table.clone(data.Equipped)
				clean[template.kind] = item(uid, templateId, template.tier, { cleansed = true })
				local cleanStats = h.Gear:PreviewWith(h.player, clean).stats
				local stat = entry.penalty.stat
				if kind == "ManaFlat" then
					expect((cursedStats[stat] or 0) - (cleanStats[stat] or 0)).toBe(entry.penalty.value)
				else
					local ratio = (cursedStats[stat] or 1) / (cleanStats[stat] or 1)
					expect(`{kind} {math.abs(ratio - entry.penalty.value) < 1e-9}`).toBe(`{kind} true`)
				end

				-- lawful removal: unequip, purify at the Tavern, the same UID is clean
				expect(h.Inventory:Unequip(h.player, template.kind)).toBe(true)
				expect(h.Cursed:Purify(h.player, uid)).toBeNil()
				local after: any = nil
				for _, it2 in data.Stash do
					if it2.uid == uid then
						after = it2
					end
				end
				expect(after ~= nil and after.cleansed == true and after.id == templateId).toBe(true)
				expect(data.Gold).toBe(10000 - entry.purify.gold)
				expect(h.Inventory:Equip(h.player, uid, template.kind)).toBe(true)
				local purified = h.Gear:PreviewWith(h.player, data.Equipped).stats
				expect((purified[stat] or 0) == (cleanStats[stat] or 0)).toBe(true)
				expect(h.Cursed:Guard(h.player, after)).toBeNil()
			end
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C seams | vendor bindings (Vendors.json)", function()
		-- binding -> its item and the candidate price (bible Vendors.json)
		local BINDINGS = {
			["GDE.VendorBinding.HarborSignalChalk"] = { item = "GDE.Item.HarborSignalChalk", price = 22 },
			["GDE.VendorBinding.BondingLacquer"] = { item = "GDE.Item.BondingLacquer", price = 44 },
			["GDE.VendorBinding.CargoInspectionLens"] = { item = "GDE.Item.CargoInspectionLens", price = 153 },
			["GDE.VendorBinding.ThermalWitnessStrip"] = { item = "GDE.Item.ThermalWitnessStrip", price = 252 },
			["GDE.VendorBinding.ArrivalRingCommemorativeDisc"] = {
				item = "GDE.Item.ArrivalRingCommemorativeDisc",
				price = 576,
			},
			["GDE.VendorBinding.AnchorAlignmentPlumb"] = { item = "GDE.Item.AnchorAlignmentPlumb", price = 1350 },
		}
		it("every binding whose item exists and may be sold is a flagged Vendor offer at its price", function()
			-- 0.47 E closure OB-E-20: the three D bindings sell at their authored
			-- site counters instead (Config/SiteCounters047, tests/SquadSite047E)
			local SiteCounters = Runtime.require(Shared .. "Config/SiteCounters047")
			local offered: { [string]: any } = {}
			for _, list in Shops.Vendor047 do
				for _, offer in list do
					if offer.binding then
						expect(offered[offer.binding]).toBeNil()
						offered[offer.binding] = offer
					end
				end
			end
			local missing = {}
			for binding, def in BINDINGS do
				local template = Items[def.item]
				local sellable = template ~= nil and template.kind ~= "Valuable"
				local offer = offered[binding]
				local counter = SiteCounters.ById[binding]
				if counter then
					expect(offer).toBeNil()
					expect(counter.stock[1].item).toBe(def.item)
					expect(counter.stock[1].price).toBe(def.price)
					expect(template.sourcePending).toBeNil()
					expect(ItemRules.sellPrice({ id = def.item })).toBeNil() -- no buy-sell loop
				elseif sellable then
					expect(`{binding} {offer ~= nil}`).toBe(`{binding} true`)
					expect(offer.templateId).toBe(def.item)
					expect(offer.price).toBe(def.price)
					expect(offer.kind).toBe("Vendor")
					expect(template.sourcePending).toBeNil()
					expect(ItemRules.sellPrice({ id = def.item })).toBeNil() -- no buy-sell loop
					-- only while EconomyVendors is on
					expect(Shops.TavernById[def.item]).toBeNil()
					local inOn = false
					for _, o in Shops.listFor("Tavern", true) do
						inOn = inOn or o.templateId == def.item
					end
					expect(inOn).toBe(true)
				else
					expect(offer).toBeNil()
					table.insert(missing, binding)
				end
			end
			table.sort(missing)
			-- still missing (docs/audits/0.47/C/SEAMS.md): the F research strip has
			-- no runtime mechanic, and the disc is a Valuable (shops never sell
			-- valuables). The D route mark / cargo lens / anchor plumb are sold
			-- since the 0.47 E closure (OB-D-02, tests/ItemSeams047E).
			-- 0.47 F (lane F-items): the research strip is a template now, sold
			-- (tests/Items047F); its research use is OB-F-24
			expect(table.concat(missing, " ")).toBe(table.concat({
				"GDE.VendorBinding.ArrivalRingCommemorativeDisc",
			}, " "))
			-- the registry keeps a site-NPC trigger pending until its authored site
			-- counter sells it (0.47 E closure OB-E-20; status refresh OB-E-23)
			local Counters = Runtime.require(Shared .. "Config/SiteCounters047")
			for _, source in Sources.Sources do
				if source.family == "Vendor" then
					local counter = Counters.ByItem[source.item]
					local live = counter ~= nil and counter.source == source.id
					expect(`{source.id} {source.status}`).toBe(`{source.id} {if live then "bound" else "pending"}`)
				end
			end
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C seams | runestone recipe inputs are obtainable", function()
		it("every runestone recipe material comes from salvaging live container valuables", function()
			-- themes of valuables the live base containers can roll, any region
			local themes: { [string]: boolean } = {}
			for containerType in LootTables.Containers do
				for regionTier = 1, 4 do
					for _, id in LootRoll.possibleValuables(containerType, regionTier) do
						local template = Items[id]
						if template.theme and not template.sourcePending then
							themes[template.theme] = true
						end
					end
				end
			end
			local salvage: { [string]: boolean } = {}
			for theme in themes do
				for _, material in Crafting.SalvageByTheme[theme] or {} do
					salvage[material] = true
				end
			end
			for _, profile in Runestones.List do
				local key = "Runestone_" .. (string.gsub(string.sub(profile.id, 15), "%.", ""))
				local recipe = Crafting.Recipes[key]
				expect(recipe.output).toBe(profile.id)
				for material in recipe.materials do
					expect(`{key} {material} {salvage[material] == true}`).toBe(`{key} {material} true`)
				end
				expect(recipe.valuables).toBeNil()
			end
		end)
	end)
end
