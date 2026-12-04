--!strict
-- 0.47 Chapter C02 (GEAR): fixed primary traits + bounded secondary rerolls,
-- runestone sockets (16 profiles), the two retuned traits (Ghost Lantern,
-- Nightshade), cursed equipment disclosure / purification and masterwork
-- projects. Pure rules plus SERVICE-LEVEL runs of the real InventoryService,
-- RunestoneService, CursedGearService, GearProjectService and GearService
-- under Lune (tests/lib/Services.luau).

local Services = require("./lib/Services")
local Saves = require("./fixtures/Saves")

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

local function same(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in a do
		if not same(v, b[k]) then
			return false
		end
	end
	for k in b do
		if a[k] == nil then
			return false
		end
	end
	return true
end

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

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Traits = Runtime.require(Shared .. "Config/Traits")
	local GearStats = Runtime.require(Shared .. "Config/GearStats")
	local StatCaps = Runtime.require(Shared .. "Config/StatCaps")
	local Runestones = Runtime.require(Shared .. "Config/Runestones")
	local CursedEquipment = Runtime.require(Shared .. "Config/CursedEquipment")
	local GearProjects = Runtime.require(Shared .. "Config/GearProjects")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local SocketRules = Runtime.require(Shared .. "Util/SocketRules")
	local CurseRules = Runtime.require(Shared .. "Util/CurseRules")
	local GearScore = Runtime.require(Shared .. "Util/GearScore")
	local GearRarity = Runtime.require(Shared .. "Util/GearRarity")
	local GearProjectRules = Runtime.require(Shared .. "Util/GearProjectRules")
	local EffectivePower = Runtime.require(Shared .. "Util/EffectivePower")
	local Modifiers = Runtime.require(Shared .. "Util/Modifiers")
	local ItemRules = Runtime.require(Shared .. "Util/ItemRules")
	local ItemLedger = Runtime.require("ServerScriptService/Server/Util/ItemLedger")
	local ConfigCheck = Runtime.require("ServerScriptService/Server/Util/ConfigCheck")

	-- A fixture catalogue with one cursed trinket (the real cursed templates
	-- arrive with the C01 catalogue): the pure curse rules take `items`.
	local CURSED_ID = CursedEquipment.List[1].itemId
	local fixtureItems = setmetatable({
		[CURSED_ID] = { id = CURSED_ID, kind = "Trinket", displayName = "Cursed Brooch", tier = 2, goldValue = 1 },
	}, { __index = Items })

	-------------------------------------------------------------------------
	-- service harness
	-------------------------------------------------------------------------
	local function harness(data: any, options: { failSpend: boolean?, place: string?, flag: boolean?, items: any? }?)
		local opts = options or {}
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
				if opts.failSpend or data.Gold < amount then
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
		local flagOn = opts.flag ~= false
		local modules: { [string]: any } = {
			Net = net,
			FeatureFlags = {
				isEnabled = function(name: string)
					return flagOn and name == "GearProgression"
				end,
			},
			PlaceInfo = {
				kind = function()
					return opts.place or "Tavern"
				end,
				neighborhoodId = function()
					return nil
				end,
			},
		}
		if opts.items then
			modules.Items = opts.items -- a catalogue with fixture templates (by module name)
		end
		local function load(path: string): any
			return Services.load(Runtime, `ServerScriptService/Server/Services/Common/{path}`, env, modules)
		end
		local Inventory = load("InventoryService")
		Inventory:Init({ DataService = dataService })
		local buildings = {
			GetLevel = function(_, _, building: string)
				return (data.TestBuildings or {})[building] or 0
			end,
		}
		local registry = { DataService = dataService, InventoryService = Inventory, BuildingService = buildings }
		return {
			player = player,
			net = net,
			Inventory = Inventory,
			load = function(name: string)
				local service = load(name)
				service:Init(registry)
				return service
			end,
		}
	end

	local function stashById(data: any, uid: string): any
		for _, it in data.Stash do
			if it.uid == uid then
				return it
			end
		end
		return nil
	end

	-------------------------------------------------------------------------
	describe("0.47 C02 | runestone profiles (GDE.Runestone.*)", function()
		it("all 16 bible profiles exist as runestone items with a Workshop recipe", function()
			expect(#Runestones.List).toBe(16)
			for _, profile in Runestones.List do
				local template = Items[profile.id]
				expect(template ~= nil and template.kind == "Runestone" and template.tier == profile.tier).toBe(true)
				expect(GearStats.Rules[profile.stat] ~= nil).toBe(true)
				local key = "Runestone_" .. (string.gsub(string.sub(profile.id, 15), "%.", ""))
				local recipe = Crafting.Recipes[key]
				expect(recipe ~= nil and recipe.output == profile.id and recipe.where == "Workshop").toBe(true)
				expect(Strings.en[`Runestone.Effect.{profile.family}`] ~= nil).toBe(true)
			end
		end)
		it("the live config passes ConfigCheck (runestones, cursed equipment, projects)", function()
			local problems = ConfigCheck.run(ConfigCheck.sources())
			expect(table.concat(problems, "\n")).toBe("")
		end)
		it("a runestone fits one socket of an eligible slot of its own tier only", function()
			local wand = item("w", "Wand_EmberStaff", 2)
			local armor = item("a", "Armor_FirewovenRobe", 2)
			local focus2 = item("r", "GDE.Runestone.S.1", 2)
			local ward2 = item("r2", "GDE.Runestone.S.3", 2)
			local focus1 = item("r3", "GDE.Runestone.H.1", 1)
			expect(SocketRules.canSocket(wand, focus2)).toBeNil()
			expect(SocketRules.canSocket(armor, focus2)).toBe("Runestone.WrongSlot")
			expect(SocketRules.canSocket(armor, ward2)).toBeNil()
			expect(SocketRules.canSocket(wand, focus1)).toBe("Runestone.WrongTier")
			expect(SocketRules.canSocket(item("w2", "Wand_EmberStaff", 2, { rs = "GDE.Runestone.S.2" }), focus2)).toBe(
				"Runestone.AlreadySocketed"
			)
			expect(SocketRules.canSocket(item("w3", "Wand_EmberStaff", 2, { bound = true }), focus2)).toBe(
				"Runestone.NotFreeKit"
			)
			expect(SocketRules.canSocket(item("b", "Bag_Rucksack", 2), focus2)).toBe("Runestone.OnlyGear")
			expect(SocketRules.canSocket(wand, item("x", "Wand_Quickwood", 2))).toBe("Runestone.NotARunestone")
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | caps hold", function()
		it("runestone + gear modifiers are clamped by Config/StatCaps", function()
			-- far more mana-cost reduction than any build can reach: floored at 0.70
			local list = {}
			for i = 1, 30 do
				table.insert(list, { source = `rune:test{i}`, stat = "manaCost", value = 0.98 })
				table.insert(list, { source = `rune:test{i}`, stat = "cooldown", value = 0.98 })
				table.insert(list, { source = `rune:test{i}`, stat = "maxHealthPct", value = 0.03 })
			end
			local result = Modifiers.combine(list, GearStats.Rules, StatCaps.Caps)
			expect(result.manaCost).toBe(0.70)
			expect(result.cooldown).toBe(0.70)
			expect(result.maxHealthPct).toBe(0.20)
		end)
		it("every 0.46 trait combination stays above the new floors (legacy unchanged)", function()
			local lowestMana, lowestCooldown = 1, 1
			for _, a in Traits do
				for _, b in Traits do
					if a ~= b and a.slot ~= b.slot then
						lowestMana = math.min(lowestMana, (a.mods.manaCost or 1) * (b.mods.manaCost or 1))
						lowestCooldown = math.min(lowestCooldown, (a.mods.cooldown or 1) * (b.mods.cooldown or 1))
					end
				end
			end
			-- worst case also stacks the full rarity budget on both stats
			local rarity = (1 - 0.005 * GearRarity.MaxPerAttribute) ^ 2
			expect(lowestMana * rarity > 0.70).toBe(true)
			expect(lowestCooldown * rarity > 0.70).toBe(true)
		end)
		it("a full socket set (wand + armor + trinket) adds at most the configured modifiers", function()
			local equipped = {
				Wand = item("w", "Wand_ArchmagesStaff", 4, { rs = "GDE.Runestone.A.2" }),
				Armor = item("a", "Armor_CelestialRobe", 4, { rs = "GDE.Runestone.A.3" }),
				Trinket = item("t", "Trinket_PhoenixCharm", 4, { rs = "GDE.Runestone.A.2" }),
			}
			local list = {}
			for _, slot in { "Wand", "Armor", "Trinket" } do
				for _, modifier in SocketRules.modifiers(slot, equipped[slot]) do
					table.insert(list, modifier)
				end
			end
			expect(#list).toBe(3)
			local result = Modifiers.combine(list, GearStats.Rules, StatCaps.Caps)
			expect(math.abs(result.damageBonus - 0.04) < 1e-9).toBe(true)
			expect(math.abs(result.maxHealthPct - 0.03) < 1e-9).toBe(true)
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | fixed primary traits, bounded secondary reroll", function()
		it("the reroll stays within the rarity budget and the per-attribute cap (every kind, every rarity)", function()
			math.randomseed(47)
			local rng: any = { -- a Random-like stand-in (Lune tests have no Random global)
				NextInteger = function(_, low: number, high: number)
					return math.random(low, high)
				end,
				NextNumber = function()
					return math.random()
				end,
			}
			for _, kind in { "Wand", "Armor", "Trinket" } do
				for rarity, budget in GearRarity.Budget do
					for _ = 1, 40 do
						local rolled = GearRarity.roll(rng, kind, rarity)
						local total, count = 0, 0
						for attribute, points in rolled do
							expect(table.find(GearRarity.Pools[kind], attribute) ~= nil).toBe(true)
							expect(points >= 1 and points <= GearRarity.MaxPerAttribute).toBe(true)
							total += points
							count += 1
						end
						local pool = #GearRarity.Pools[kind]
						if budget > 0 and pool > 0 then
							expect(total).toBe(budget)
							expect(count <= GearRarity.Attributes[rarity]).toBe(true)
						else
							expect(total).toBe(0)
						end
					end
				end
			end
		end)
		it("Enchanting with GearProgression rerolls only `s`; the primary trait never changes", function()
			local source = require("@lune/fs").readFile("src/server/Services/Common/CraftingService.luau")
			local start = assert(string.find(source, "local function rerollSecondaries", 1, true))
			local finish = assert(string.find(source, "local function onRequestEnchant", start, true))
			local body = string.sub(source, start, finish)
			expect(string.find(body, "SetTrait", 1, true)).toBeNil()
			expect(string.find(body, "fields = { s = secondaries }", 1, true) ~= nil).toBe(true)
			-- the flag branch runs before the 0.46 trait reroll
			local branch = assert(string.find(source, 'FeatureFlags.isEnabled("GearProgression")', finish, true))
			expect(branch < assert(string.find(source, "InventoryService:SetTrait", finish, true))).toBe(true)
		end)
		it(
			"a reroll transaction changes the secondaries and nothing else on the item (same UID, trait kept)",
			function()
				local legacy =
					item("g", "Trinket_ManaPearl", 2, { r = "Epic", s = { mana = 6 }, trait = "WardStone", e = 2 })
				local data = save({ legacy })
				local h = harness(data)
				local ok = h.Inventory:Transact(h.player, {
					reason = "Enchant:g",
					spendGold = 1000,
					takeMaterials = { Essence = 10, Gem = 2 },
					setFields = { uid = "g", fields = { s = { crit = 3, healing = 3 } } },
				})
				expect(ok).toBe(true)
				local after = stashById(data, "g")
				expect(after.uid).toBe("g")
				expect(after.trait).toBe("WardStone") -- legacy gear retained unchanged
				expect(ItemRules.traitOf(after)).toBe("WardStone")
				expect(after.e).toBe(2)
				expect(after.r).toBe("Epic")
				expect(same(after.s, { crit = 3, healing = 3 })).toBe(true)
				expect(data.Gold).toBe(9000)
			end
		)
		it("primary-trait fields can't be set by a transaction (only cleared)", function()
			local data = save({ item("g", "Trinket_ManaPearl", 2) })
			local h = harness(data)
			local before = deepCopy(data)
			local ok, why = h.Inventory:Transact(h.player, {
				reason = "Bad",
				setFields = { uid = "g", fields = { trait = 5 } },
			})
			expect(ok).toBe(false)
			expect(why).toBe("field trait can't be set")
			ok, why = h.Inventory:Transact(h.player, {
				reason = "Bad",
				setFields = { uid = "g", fields = { trait = "ArchmagesStaff" } },
			})
			expect(ok).toBe(false)
			expect(why).toBe("field trait can't be set")
			ok = h.Inventory:Transact(h.player, { reason = "Bad", setFields = { uid = "g", fields = { uid = "x" } } })
			expect(ok).toBe(false)
			ok = h.Inventory:Transact(
				h.player,
				{ reason = "Bad", setFields = { uid = "g", fields = { bound = false } } }
			)
			expect(ok).toBe(false)
			expect(same(before, data)).toBe(true)
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | socket transactions are atomic", function()
		it("socketing takes the runestone + fee and saves `rs` on the same item", function()
			local data = save({ item("w", "Wand_EmberStaff", 2), item("r", "GDE.Runestone.S.2", 2) })
			local h = harness(data)
			local Runestone = h.load("RunestoneService")
			expect(Runestone:Socket(h.player, "w", "r")).toBeNil()
			expect(#data.Stash).toBe(1)
			expect(stashById(data, "w").rs).toBe("GDE.Runestone.S.2")
			expect(data.Gold).toBe(10000 - Runestones.ById["GDE.Runestone.S.2"].fee)
		end)
		it("a failing gold debit rolls everything back (rune kept, gear unchanged)", function()
			local data = save({ item("w", "Wand_EmberStaff", 2), item("r", "GDE.Runestone.S.2", 2) })
			local h = harness(data, { failSpend = true })
			local Runestone = h.load("RunestoneService")
			local before = deepCopy(data)
			expect(Runestone:Socket(h.player, "w", "r")).toBe("Runestone.CantPay")
			expect(same(before, data)).toBe(true)
			expect(stashById(data, "w").rs).toBeNil()
		end)
		it("a failing commit (injected ledger error) restores the original item table", function()
			local data = save({ item("w", "Wand_EmberStaff", 2), item("r", "GDE.Runestone.S.2", 2) })
			local h = harness(data)
			local original = data.Stash[1]
			local ok = h.Inventory:Transact(h.player, {
				reason = "Socket:w",
				takeUid = "r",
				grantToStash = { { templateId = "No_Such_Item" } },
				setFields = { uid = "w", fields = { rs = "GDE.Runestone.S.2" } },
			})
			expect(ok).toBe(false)
			expect(data.Stash[1]).toBe(original)
			expect(original.rs).toBeNil()
			expect(#data.Stash).toBe(2)
		end)
		it("refusals change nothing (wrong tier, already socketed, flag off, during a run)", function()
			local data = save({
				item("w", "Wand_EmberStaff", 2, { rs = "GDE.Runestone.S.1" }),
				item("r", "GDE.Runestone.S.2", 2),
				item("r1", "GDE.Runestone.H.2", 1),
				item("w2", "Wand_Quickwood", 2),
			})
			local h = harness(data)
			local Runestone = h.load("RunestoneService")
			local before = deepCopy(data)
			expect(Runestone:Socket(h.player, "w", "r")).toBe("Runestone.AlreadySocketed")
			expect(Runestone:Socket(h.player, "w2", "r1")).toBe("Runestone.WrongTier")
			expect(Runestone:Socket(h.player, "w2", "w2")).toBe("Runestone.NotARunestone")
			data.Run = { Carried = {} }
			expect(Runestone:Socket(h.player, "w2", "r")).toBe("Runestone.NotDuringRun")
			data.Run = nil
			expect(same(before, data)).toBe(true)
			local off = harness(data, { flag = false }).load("RunestoneService")
			expect(off:Socket(h.player, "w2", "r")).toBe("Runestone.NotAvailable")
		end)
		it("unsocketing destroys the runestone (no refund, no duplicate) and keeps the UID", function()
			local data = save({ item("w", "Wand_EmberStaff", 2, { rs = "GDE.Runestone.S.2", e = 1 }) })
			local h = harness(data)
			local Runestone = h.load("RunestoneService")
			expect(Runestone:Unsocket(h.player, "w")).toBeNil()
			expect(#data.Stash).toBe(1)
			local after = stashById(data, "w")
			expect(after.rs).toBeNil()
			expect(after.e).toBe(1)
			expect(data.Gold).toBe(10000)
			expect(Runestone:Unsocket(h.player, "w")).toBe("Runestone.NothingSocketed")
		end)
		it("a Neighborhood socket needs the Wand Workshop", function()
			local data = save({ item("w", "Wand_EmberStaff", 2), item("r", "GDE.Runestone.S.2", 2) })
			local h = harness(data, { place = "Neighborhood" })
			local Runestone = h.load("RunestoneService")
			expect(Runestone:Socket(h.player, "w", "r")).toBe("Runestone.NeedsWorkshop")
			data.TestBuildings = { [Crafting.Stations.Workshop] = 1 }
			expect(Runestone:Socket(h.player, "w", "r")).toBeNil()
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | gear score and admission", function()
		it("a socket adds ScorePerSocket; legacy gear scores exactly as before", function()
			local plain = { Spells = {}, Armor = false, Bag = false, Wand = item("w", "Wand_EmberStaff", 2) }
			expect(GearScore.compute(plain :: any)).toBe(2)
			local socketed = {
				Spells = {},
				Armor = false,
				Bag = false,
				Wand = item("w", "Wand_EmberStaff", 2, { rs = "GDE.Runestone.S.2" }),
			}
			expect(GearScore.compute(socketed :: any)).toBe(2 + Runestones.ScorePerSocket)
			-- bound gear still counts 0 (it can't be socketed anyway)
			local bound = {
				Spells = {},
				Armor = false,
				Bag = false,
				Wand = item("w", "Wand_EmberStaff", 2, { bound = true, rs = "GDE.Runestone.S.2" }),
			}
			expect(GearScore.compute(bound :: any)).toBe(0)
		end)
		it(
			"socket -> equip -> the server gear score and power fingerprint update; unequip/re-equip repairs nothing",
			function()
				local data = save({ item("w", "Wand_EmberStaff", 2), item("r", "GDE.Runestone.S.2", 2) })
				local h = harness(data)
				local Runestone = h.load("RunestoneService")
				expect(h.Inventory:Equip(h.player, "w", "Wand")).toBe(true)
				local before = h.Inventory:GetGearScore(h.player)
				local fingerprint = EffectivePower.snapshot(data.Equipped).fingerprint
				expect(h.Inventory:Unequip(h.player, "Wand")).toBe(true)
				expect(Runestone:Socket(h.player, "w", "r")).toBeNil()
				expect(h.Inventory:Equip(h.player, "w", "Wand")).toBe(true)
				expect(h.Inventory:GetGearScore(h.player)).toBe(before + Runestones.ScorePerSocket)
				expect(EffectivePower.snapshot(data.Equipped).fingerprint ~= fingerprint).toBe(true)
				-- equip cycles never change the instance (no re-equip repair / reset)
				local snapshot = deepCopy(data.Equipped.Wand)
				for _ = 1, 3 do
					expect(h.Inventory:Unequip(h.player, "Wand")).toBe(true)
					expect(h.Inventory:Equip(h.player, "w", "Wand")).toBe(true)
				end
				expect(same(snapshot, data.Equipped.Wand)).toBe(true)
			end
		)
		it("a socket never lifts an item above its admission tier (same-tier rule)", function()
			for _, profile in Runestones.List do
				for _, template in Items do
					if type(template) == "table" and profile.slots[template.kind] then
						local fits = SocketRules.canSocket(
							item("g", template.id, template.tier),
							item("r", profile.id, profile.tier)
						) == nil
						if fits then
							expect(profile.tier).toBe(template.tier)
						end
					end
				end
			end
		end)
	end)

	-------------------------------------------------------------------------
	describe("Regression | 0.47 C02 Ghost Lantern and Nightshade act (were inert since 0.45)", function()
		it("neither trait uses the retired ghostTime stat any more", function()
			for id, trait in Traits do
				expect(`{id} {trait.mods.ghostTime == nil}`).toBe(`{id} true`)
			end
			expect(Traits.GhostLantern.mods.containerSense).toBe(25)
			expect(Traits.Nightshade.mods.noiseReduction).toBe(0.15)
			expect(string.find(Traits.GhostLantern.description, "No effect", 1, true)).toBeNil()
			expect(string.find(Traits.Nightshade.description, "No effect", 1, true)).toBeNil()
		end)
		it("both stats have live readers and caps (no Ghost / Red time stat)", function()
			local fs = require("@lune/fs")
			expect(
				string.find(
					fs.readFile("src/server/Services/Map/NoiseService.luau"),
					'Get(player, "noiseReduction")',
					1,
					true
				) ~= nil
			).toBe(true)
			expect(
				string.find(
					fs.readFile("src/server/Services/Common/GearService.luau"),
					'Get(player, "containerSense")',
					1,
					true
				) ~= nil
			).toBe(true)
			expect(StatCaps.Caps.noiseReduction.max <= 0.45).toBe(true)
			-- nothing reads ghostTime anywhere in src
			local function scan(dir: string)
				for _, name in fs.readDir(dir) do
					local path = `{dir}/{name}`
					if fs.isDir(path) then
						scan(path)
					elseif string.sub(name, -5) == ".luau" and name ~= "GearStats.luau" then
						expect(`{path} {string.find(fs.readFile(path), "ghostTime", 1, true) == nil}`).toBe(
							`{path} true`
						)
					end
				end
			end
			scan("src")
		end)
		it(
			"GearService gives the equipped Lantern / Nightshade their stats (real service, preview pipeline)",
			function()
				local data = save({})
				local h = harness(data)
				local env = Services.engine(Runtime)
				local Gear = Services.load(
					Runtime,
					"ServerScriptService/Server/Services/Common/GearService",
					env,
					{ Net = h.net }
				)
				Gear:Init({
					InventoryService = h.Inventory,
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
				local equipped = {
					Spells = {},
					Armor = item("a", "Armor_NightshadeCloak", 3),
					Bag = false,
					Wand = false,
					Trinket = item("t", "Trinket_GhostLantern", 3),
				}
				local stats = Gear:PreviewWith(h.player, equipped).stats
				expect(stats.containerSense).toBe(25)
				expect(stats.noiseReduction).toBe(0.15)
				-- sockets and curses go through the same capped pipeline
				equipped.Armor = item("a", "Armor_NightshadeCloak", 3, { rs = "GDE.Runestone.M.3" })
				stats = Gear:PreviewWith(h.player, equipped).stats
				expect(math.abs(stats.maxHealthPct - 0.03) < 1e-9).toBe(true)
			end
		)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | cursed equipment disclosure (GDE.Curse.*)", function()
		it("every bible cursed item has a disclosed penalty text and a purification", function()
			expect(#CursedEquipment.List).toBe(17)
			for _, entry in CursedEquipment.List do
				expect(Strings.en[CursedEquipment.TextKey[entry.penalty.kind]] ~= nil).toBe(true)
				expect(entry.purify.gold > 0).toBe(true)
				local fixture = setmetatable(
					{ [entry.itemId] = { id = entry.itemId, kind = "Armor", tier = 2 } },
					{ __index = Items }
				)
				expect(CurseRules.equipmentText({ id = entry.itemId }, fixture) ~= nil).toBe(true)
				expect(CurseRules.equipmentText({ id = entry.itemId, cleansed = true }, fixture)).toBeNil()
			end
		end)
		it("the penalty applies only while equipped and stops after purification", function()
			local equipped = { Trinket = item("c", CURSED_ID, 2) }
			local list = CurseRules.equipmentModifiers(equipped, fixtureItems)
			expect(#list).toBe(1)
			expect(list[1].stat).toBe(CursedEquipment.ByItem[CURSED_ID].penalty.stat)
			equipped.Trinket.cleansed = true
			expect(#CurseRules.equipmentModifiers(equipped, fixtureItems)).toBe(0)
			-- cursed valuables keep their own rules
			expect(CurseRules.text({ id = CURSED_ID }, fixtureItems)).toBeNil()
		end)
		it("the first equip request is refused with the disclosure; the second accepts", function()
			local data = save({})
			local h = harness(data, { items = fixtureItems })
			local Cursed = h.load("CursedGearService")
			local cursed = item("c", CURSED_ID, 2)
			local first = Cursed:Guard(h.player, cursed)
			expect(first ~= nil and string.find(first, "is cursed", 1, true) ~= nil).toBe(true)
			expect(string.find(first :: string, "max mana", 1, true) ~= nil).toBe(true)
			expect(Cursed:Guard(h.player, cursed)).toBeNil() -- accepted on the second request
			expect(Cursed:Guard(h.player, item("c2", CURSED_ID, 2))).toBe(first) -- each item is disclosed
			expect(Cursed:Guard(h.player, item("c3", CURSED_ID, 2, { cleansed = true }))).toBeNil()
			expect(Cursed:Guard(h.player, item("n", "Wand_EmberStaff", 2))).toBeNil() -- not cursed: never blocked
		end)
		it("GearService applies the penalty while equipped (real service); cleansed = none", function()
			local h = harness(save({}), { items = fixtureItems })
			local env = Services.engine(Runtime)
			local Gear = Services.load(
				Runtime,
				"ServerScriptService/Server/Services/Common/GearService",
				env,
				{ Net = h.net, Items = fixtureItems }
			)
			Gear:Init({
				InventoryService = h.Inventory,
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
			local equipped =
				{ Spells = {}, Armor = false, Bag = false, Wand = false, Trinket = item("c", CURSED_ID, 2) }
			expect(Gear:PreviewWith(h.player, equipped).stats.maxMana).toBe(-8)
			equipped.Trinket = item("c", CURSED_ID, 2, { cleansed = true })
			expect(Gear:PreviewWith(h.player, equipped).stats.maxMana).toBeNil()
		end)
		it("InventoryService consults the equip guards for stash and bag equips; previews carry the curse", function()
			local source = require("@lune/fs").readFile("src/server/Services/Common/InventoryService.luau")
			local handler = assert(string.find(source, "local function onRequestEquip", 1, true))
			local guard = assert(string.find(source, "for _, guard in equipGuards do", handler, true))
			local bag = assert(string.find(source, "InventoryService:EquipFromBag(", handler, true))
			expect(guard < bag).toBe(true)
			expect(string.find(source, "curse = CurseRules.equipmentText(item, Items)", 1, true) ~= nil).toBe(true)
		end)
		it("purification keeps the UID, sets `cleansed` and is all or nothing", function()
			local data = save({ item("c", CURSED_ID, 2, { e = 2 }) })
			local entry = CursedEquipment.ByItem[CURSED_ID]
			local failing = harness(data, { items = fixtureItems, failSpend = true })
			local before = deepCopy(data)
			expect(failing.load("CursedGearService"):Purify(failing.player, "c")).toBe("CursedGear.CantPay")
			expect(same(before, data)).toBe(true)
			local h = harness(data, { items = fixtureItems })
			local Cursed = h.load("CursedGearService")
			expect(Cursed:Purify(h.player, "c")).toBeNil()
			local after = stashById(data, "c")
			expect(after.uid).toBe("c")
			expect(after.cleansed).toBe(true)
			expect(after.e).toBe(2) -- no new rolls, nothing else changes
			expect(data.Gold).toBe(10000 - entry.purify.gold)
			expect(data.Materials.Essence).toBe(50 - entry.purify.materials.Essence)
			expect(Cursed:Purify(h.player, "c")).toBe("CursedGear.NotCursed")
			-- at home it needs the Cauldron Hut
			data.Stash[1] = item("d", CURSED_ID, 2)
			local home = harness(data, { items = fixtureItems, place = "Neighborhood" })
			expect(home.load("CursedGearService"):Purify(home.player, "d")).toBe("CursedGear.NeedsCauldron")
		end)
		it("purifying an uncursed item is refused and changes nothing", function()
			local data = save({ item("n", "Trinket_ManaPearl", 2) })
			local h = harness(data)
			local Cursed = h.load("CursedGearService")
			local before = deepCopy(data)
			expect(Cursed:Purify(h.player, "n")).toBe("CursedGear.NotCursed")
			expect(same(before, data)).toBe(true)
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | masterwork projects (GDE.EndgameProject.*)", function()
		local project = GearProjects.ById["GDE.EndgameProject.04"]
		local function projectSave(extra: { any }?): any
			local stash = {
				item(
					"base",
					project.base,
					Items[project.base].tier,
					{ e = 3, r = "Rare", s = { damage = 4 }, trait = "QuickwoodWand" }
				),
			}
			for i = 1, project.trophyCount do
				table.insert(stash, item(`t{i}`, project.trophy, Items[project.trophy].tier))
			end
			for _, extraItem in extra or {} do
				table.insert(stash, extraItem)
			end
			local data = save(stash)
			data.Quests.Done[project.quest] = 1
			data.TestBuildings = { [Crafting.Stations.Workshop] = project.workshopLevel }
			return data
		end

		it("at least four projects, each a tier-3 -> tier-4 upgrade of the same kind", function()
			-- 0.47 G04 adds the other bible projects' upgrade routes (invariant, not a count pin)
			expect(#GearProjects.List).toBeAtLeast(4)
			for _, p in GearProjects.List do
				local base, output = Items[p.base], Items[p.output]
				expect(base.kind).toBe(output.kind)
				expect(base.tier).toBe(3)
				expect(output.tier).toBe(4)
			end
		end)
		it("steps unlock in order: chronicle, trophies, enhancement, workshop, gold, materials", function()
			local facts = {
				questsDone = {},
				stash = { item("base", project.base, 3, { e = 1 }) },
				materials = {},
				gold = 0,
				workshopLevel = 0,
			}
			local status = GearProjectRules.status(project, facts)
			expect(status.blocked).toBe("GearProject.NeedsQuest")
			facts.questsDone[project.quest] = 1
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.NeedsTrophies")
			for i = 1, project.trophyCount do
				table.insert(facts.stash, item(`t{i}`, project.trophy, 2))
			end
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.NeedsEnhance")
			facts.stash[1].e = project.level
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.NeedsWorkshop")
			facts.workshopLevel = project.workshopLevel
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.NeedsGold")
			facts.gold = project.gold
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.NeedsMaterials")
			facts.materials = table.clone(project.materials)
			status = GearProjectRules.status(project, facts)
			expect(status.ready).toBe(true)
			expect(status.base).toBe("base")
			facts.stash[1].rs = "GDE.Runestone.M.1"
			expect(GearProjectRules.status(project, facts).blocked).toBe("GearProject.RemoveRunestone")
		end)
		it("the craft upgrades the SAME item in place: tier, gear score and admission tier follow", function()
			local data = projectSave()
			local h = harness(data, { place = "Neighborhood" })
			local Projects = h.load("GearProjectService")
			expect(Projects:Craft(h.player, project.id)).toBeNil()
			local after = stashById(data, "base")
			expect(after.id).toBe(project.output)
			expect(after.tier).toBe(4)
			expect(after.e).toBe(3) -- inherited
			expect(after.r).toBe("Rare") -- no extra rarity
			expect(same(after.s, { damage = 4 })).toBe(true)
			expect(after.trait).toBeNil() -- the new item's own fixed primary trait
			expect(ItemRules.traitOf(after)).toBe(Items[project.output].trait)
			expect(#data.Stash).toBe(1) -- trophies used, no second item
			expect(data.Gold).toBe(10000 - project.gold)
			expect(h.Inventory:Equip(h.player, "base", "Wand")).toBe(true)
			expect(h.Inventory:GetGearScore(h.player)).toBe(4)
		end)
		it("a failed craft (gold debit fails) changes nothing", function()
			local data = projectSave()
			local h = harness(data, { place = "Neighborhood", failSpend = true })
			local Projects = h.load("GearProjectService")
			local before = deepCopy(data)
			expect(Projects:Craft(h.player, project.id)).toBe("GearProject.NeedsMaterials")
			expect(same(before, data)).toBe(true)
		end)
		it("projects are refused off-flag, during a run, and at the Tavern (no Workshop)", function()
			local data = projectSave()
			local before = deepCopy(data)
			expect(
				harness(data, { flag = false, place = "Neighborhood" })
					.load("GearProjectService")
					:Craft(Services.player(1, { list = {} }), project.id)
			).toBe("GearProject.NotAvailable")
			local h = harness(data, { place = "Tavern" })
			expect(h.load("GearProjectService"):Craft(h.player, project.id)).toBe("GearProject.NeedsWorkshop")
			data.Run = { Carried = {} }
			local h2 = harness(data, { place = "Neighborhood" })
			expect(h2.load("GearProjectService"):Craft(h2.player, project.id)).toBe("GearProject.NotDuringRun")
			data.Run = nil
			expect(same(before, data)).toBe(true)
		end)
	end)

	-------------------------------------------------------------------------
	describe("0.47 C02 | flag and remotes", function()
		it("GearProgression is off by default and in the Gameplay profile", function()
			expect(Features.Flags.GearProgression.default).toBe(false)
			expect(Features.Profiles.Gameplay.GearProgression).toBe(true)
		end)
		it("the new client requests are intent-only and validated (types, length, rate limit)", function()
			local fs = require("@lune/fs")
			for _, path in
				{
					"src/server/Services/Common/RunestoneService.luau",
					"src/server/Services/Common/CursedGearService.luau",
					"src/server/Services/Common/GearProjectService.luau",
				}
			do
				local source = fs.readFile(path)
				expect(string.find(source, "RateLimit.new(", 1, true) ~= nil).toBe(true)
				expect(string.find(source, "> 64", 1, true) ~= nil or string.find(source, "<= 64", 1, true) ~= nil).toBe(
					true
				)
				expect(string.find(source, 'Instance.new("RemoteEvent")', 1, true)).toBeNil()
			end
			local net = fs.readFile("src/shared/Net.luau")
			for _, name in
				{ "RequestSocket", "RequestUnsocket", "RequestPurify", "RequestGearProject", "GearProjectSnapshot" }
			do
				expect(string.find(net, `"{name}"`, 1, true) ~= nil).toBe(true)
			end
		end)
	end)
end
