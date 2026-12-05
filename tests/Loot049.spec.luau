--!strict
-- 0.49 F3 / F4 loot discovery (docs/audits/0.49/LOOT_AUDIT.md).
--   F3: a container's prompt names the container only until someone searches
--       it (no count, no "empty"); the search ring's colour tells the best
--       rarity inside only to a Collector's Monocle wearer.
--   F4: placed world containers roll their capacity class (small furniture
--       1-2, chests 2-3, safes / vaults 3-5), never a dead roll, and guarded /
--       secured sites pay clearly more (LootTables.Capacity049). Behind its
--       flag (Gameplay profile on, Release off = the 0.46 tables and RNG);
--       every other LootRoll caller (enemy drops, caches, ladders) unchanged.

local fs = require("@lune/fs")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Features = Runtime.require("ReplicatedStorage/Shared/Config/Features")
	local LootTables = Runtime.require("ReplicatedStorage/Shared/Config/LootTables")
	local Items = Runtime.require("ReplicatedStorage/Shared/Config/Items")
	local Strings = Runtime.require("ReplicatedStorage/Shared/Config/Strings")
	local ItemRules = Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")
	local Layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
	local Capacity = LootTables.Capacity049

	local function flagsModule(overrides: { [string]: boolean }): any
		return {
			isEnabled = function(name: string): boolean
				assert(Features.Flags[name] ~= nil, `unknown flag {name}`)
				local forced = overrides[name]
				if forced ~= nil then
					return forced
				end
				return Features.Profiles.Gameplay[name] == true
			end,
			retired = function(def: any): boolean
				return def.retiredBy ~= nil and Features.Profiles.Gameplay[def.retiredBy] == true
			end,
		}
	end
	local function lootRoll(capacityOn: boolean): any
		return Runtime.loadFresh("ServerScriptService/Server/Util/LootRoll", {
			__modules = { FeatureFlags = flagsModule({ [Capacity.Flag] = capacityOn }) },
		})
	end
	local On, Off = lootRoll(true), lootRoll(false)

	local function same(a: { string }, b: { string }): boolean
		if #a ~= #b then
			return false
		end
		for i, id in a do
			if b[i] ~= id then
				return false
			end
		end
		return true
	end

	-- every container the Hollowmere layout places, with its building type
	local placed: { { type: string, building: string? } } = {}
	for _, b in Layout.buildings do
		for _, c in b.containers do
			table.insert(placed, { type = c.type, building = b.type })
		end
	end
	for _, f in Layout.fixtures or {} do
		if f.cache then
			table.insert(placed, { type = f.cache.type })
		end
	end

	local function meanGold(LootRoll: any, containerType: string, site: string?, n: number, seed: number): number
		local rng = Runtime.Random.new(seed)
		local total = 0
		for _ = 1, n do
			for _, id in LootRoll.roll(containerType, rng, 0, 0, nil, 1, nil, { site = site }) do
				total += ItemRules.sellPrice({ id = id, c = "F" }) or 0
			end
		end
		return total / n
	end
	local function buildingGold(LootRoll: any, buildingType: string, n: number): number
		for _, b in Layout.buildings do
			if b.type == buildingType then
				local total = 0
				for index, c in b.containers do
					total += meanGold(LootRoll, c.type, LootRoll.siteRisk(b.type), n, 4900 + index)
				end
				return total
			end
		end
		error(`no {buildingType} in the Hollowmere layout`)
	end

	describe("0.49 F4 | capacity classes (config)", function()
		it("small furniture 1-2, chests 2-3, strongboxes / safes / vaults 3-5", function()
			expect(Capacity.Classes.Small.minRolls).toBe(1)
			expect(Capacity.Classes.Small.rolls).toBe(2)
			expect(Capacity.Classes.Chest.minRolls).toBe(2)
			expect(Capacity.Classes.Chest.rolls).toBe(3)
			expect(Capacity.Classes.Secure.minRolls).toBe(3)
			expect(Capacity.Classes.Secure.rolls).toBe(5)
			expect(Capacity.Classes.Secure.maxEmpty).toBe(0)
			for _, id in { "Cupboard", "GrainSack", "Bookshelf", "WitchShelf", "OreCart" } do
				expect(Capacity.ByType[id]).toBe("Small")
			end
			for _, id in { "HouseChest", "Wardrobe", "Cauldron", "Sarcophagus", "BanditChest" } do
				expect(Capacity.ByType[id]).toBe("Chest")
			end
			for _, id in { "Safe", "VaultSafe", "ChiefStrongbox" } do
				expect(Capacity.ByType[id]).toBe("Secure")
			end
		end)

		it("every Hollowmere container type has a class; every classed type and risk site exists", function()
			for _, p in placed do
				expect(Capacity.ByType[p.type] ~= nil).toBeTruthy()
			end
			for containerType, class in Capacity.ByType do
				expect(LootTables.Containers[containerType] ~= nil).toBeTruthy()
				expect(Capacity.Classes[class] ~= nil).toBeTruthy()
			end
			local MapBuildings = Runtime.require("ReplicatedStorage/Shared/Config/MapBuildings")
			for buildingType, risk in Capacity.SiteRisk do
				expect(MapBuildings[buildingType] ~= nil).toBeTruthy()
				expect(Capacity.Sites[risk] ~= nil).toBeTruthy()
			end
			-- every building type with guards (Config/MapBuildings) is a risk site
			for buildingType, def in MapBuildings do
				if def.guards then
					expect(Capacity.SiteRisk[buildingType] ~= nil).toBeTruthy()
				end
			end
		end)

		it("a site never touches Mythical / Divine (Config/Jackpots source rates, FD46-02)", function()
			for _, site in Capacity.Sites do
				expect(site.rarity.Mythical).toBeNil()
				expect(site.rarity.Divine).toBeNil()
			end
		end)

		it("the capacity flag is on in the Gameplay profile and off in Release", function()
			expect(Features.Profiles.Gameplay[Capacity.Flag]).toBe(true)
			expect(Features.Flags[Capacity.Flag].default).toBe(false)
		end)
	end)

	describe("0.49 F4 | placed rolls", function()
		it("flag off: a placed roll is exactly the 0.46 roll (same items, same RNG)", function()
			for containerType in LootTables.Containers do
				local a, b = Runtime.Random.new(49), Runtime.Random.new(49)
				for _ = 1, 30 do
					local plain = Off.roll(containerType, a, 0, 0, nil, 1, nil)
					local placedRoll = Off.roll(containerType, b, 0, 0, nil, 1, nil, { site = "Guarded" })
					expect(same(plain, placedRoll)).toBe(true)
				end
			end
		end)

		it("flag on: unplaced callers (enemy drops, caches, ladders) still roll the 0.46 tables", function()
			for containerType in LootTables.Containers do
				local a, b = Runtime.Random.new(50), Runtime.Random.new(50)
				for _ = 1, 30 do
					expect(
						same(
							Off.roll(containerType, a, 0, 1, nil, 2, nil),
							On.roll(containerType, b, 0, 1, nil, 2, nil)
						)
					).toBe(true)
				end
			end
		end)

		it("flag on: item counts stay in the class range (plus the container's extras)", function()
			local rng = Runtime.Random.new(51)
			for containerType, class in Capacity.ByType do
				local range = Capacity.Classes[class]
				local container = LootTables.Containers[containerType]
				local cap = range.rolls + #(container.extras or {}) + #LootTables.Common
				local seenMax = 0
				for _ = 1, 400 do
					local n = #On.roll(containerType, rng, 0, 0, nil, 1, nil, {})
					expect(n).toBeAtMost(cap)
					seenMax = math.max(seenMax, n)
				end
				expect(seenMax).toBeAtLeast(range.rolls)
			end
		end)

		it("flag on: safes, vaults and strongboxes always hold at least three finds", function()
			local rng = Runtime.Random.new(52)
			for containerType, class in Capacity.ByType do
				if class == "Secure" then
					for _ = 1, 500 do
						expect(#On.roll(containerType, rng, 0, 0, nil, 1, nil, {})).toBeAtLeast(3)
					end
				end
			end
		end)

		it("no dead rolls: a market counter or offering box is rarely empty (0.46: ~60 %)", function()
			for _, containerType in { "MarketCounter", "OfferingBox", "BanditChest" } do
				local function emptyShare(LootRoll: any): number
					local rng = Runtime.Random.new(53)
					local empty = 0
					for _ = 1, 2000 do
						if #LootRoll.roll(containerType, rng, 0, 0, nil, 1, nil, {}) == 0 then
							empty += 1
						end
					end
					return empty / 2000
				end
				expect(emptyShare(Off)).toBeAtLeast(0.3)
				expect(emptyShare(On)).toBeAtMost(0.15)
			end
		end)

		it("more than two items is common at last (0.46: never in the most placed types)", function()
			local rng = Runtime.Random.new(54)
			local over2 = 0
			for _ = 1, 2000 do
				if #On.roll("HouseChest", rng, 0, 0, nil, 1, nil, {}) > 2 then
					over2 += 1
				end
			end
			expect(over2 / 2000).toBeAtLeast(0.3)
		end)

		it("risk matches reward: guarded / secured sites pay clearly more than an unguarded cottage", function()
			local cottage = buildingGold(On, "Cottage", 1500)
			for _, site in { "WitchHut", "ManorVault", "MineGate", "Strongroom" } do
				expect(buildingGold(On, site, 1500)).toBeAtLeast(cottage * 5)
			end
			-- the same container pays more at a guarded site
			expect(meanGold(On, "Wardrobe", "Guarded", 3000, 7) > meanGold(On, "Wardrobe", nil, 3000, 7)).toBeTruthy()
			expect(meanGold(On, "Lockbox", "Secured", 3000, 7) > meanGold(On, "Lockbox", nil, 3000, 7)).toBeTruthy()
		end)

		it("an unguarded cottage gets more finds but stays a modest payout (<= +40 % gold)", function()
			local before = buildingGold(Off, "Cottage", 3000)
			local after = buildingGold(On, "Cottage", 3000)
			expect(after).toBeAtMost(before * 1.4)
		end)

		it("every placed roll gives real items", function()
			local rng = Runtime.Random.new(55)
			for _, p in placed do
				for _ = 1, 20 do
					for _, id in On.roll(p.type, rng, 0, 0, nil, 1, nil, { site = On.siteRisk(p.building) }) do
						expect(Items[id] ~= nil).toBeTruthy()
					end
				end
			end
		end)
	end)

	describe("0.49 F3 | nothing about the contents before a search", function()
		local function setup(bagSpace: number)
			local part: any
			local attributes: { [string]: any } = { ContainerType = "HouseChest" }
			part = {
				Name = "HouseChest1",
				Position = Runtime.Vector3.new(0, 0, 0),
				Destroying = Services.signal(),
				GetAttribute = function(_, name: string)
					return attributes[name]
				end,
				SetAttribute = function(_, name: string, value: any)
					attributes[name] = value
				end,
				IsA = function(_, className: string)
					return className == "BasePart"
				end,
				IsDescendantOf = function()
					return true
				end,
				GetFullName = function()
					return "Workspace.HouseChest1"
				end,
			}
			local env = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function(_, tag: string)
						return if tag == "Container" then { part } else {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
					HasTag = function()
						return false
					end,
				},
			})
			local prompts: { any } = {}
			local fakePrompts = {
				create = function(_, options: any)
					local prompt = { ObjectText = options.objectText, ActionText = options.actionText }
					table.insert(prompts, prompt)
					return prompt
				end,
				onTriggered = function(prompt: any, callback: any)
					prompt.callback = callback
				end,
				inRange = function()
					return true
				end,
			}
			local fakeTask = {
				delay = function() end,
				spawn = function(fn: any, ...)
					fn(...)
				end,
				wait = function() end,
			}
			local net = Services.net()
			local service = Runtime.loadFresh("ServerScriptService/Server/Services/Map/LootService", {
				game = env.game,
				workspace = env.workspace,
				task = fakeTask,
				warn = function() end,
				__modules = { Net = net, Prompts = fakePrompts, FeatureFlags = flagsModule({}) },
			})
			local building = {
				GetAttribute = function(_, name: string)
					return if name == "BuildingType" then "Cottage" else nil
				end,
			}
			local made = 0
			service:Init({
				DataService = {
					GetData = function()
						return { Run = {}, Quests = {} }
					end,
				},
				StatusService = {
					CanLoot = function()
						return true
					end,
				},
				StateService = {
					IsGhost = function()
						return false
					end,
					CanLoot = function()
						return true
					end,
					IsPolice = function()
						return false
					end,
				},
				BreakInService = {
					GetBuildingOf = function()
						return building
					end,
					IsOpen = function()
						return true
					end,
				},
				GearService = {
					Get = function()
						return 0
					end,
				},
				InventoryService = {
					CreateIntoBag = function(_, _, id: string, c: string?)
						if made >= bagSpace then
							return nil
						end
						made += 1
						return { uid = `uid-{made}`, id = id, c = c }
					end,
				},
			})
			service:Start()
			local prompt = prompts[#prompts]
			return prompt, part, net
		end
		-- a container whose roll holds something (TopRarity is set only then)
		local function filled(bagSpace: number): (any, any, any)
			for _ = 1, 50 do
				local prompt, part, net = setup(bagSpace)
				if part:GetAttribute("TopRarity") ~= nil then
					return prompt, part, net
				end
			end
			error("no filled container in 50 rolls")
		end

		it("before a search the prompt names the container only and no count replicates", function()
			for _ = 1, 20 do
				local prompt, part = setup(99)
				expect(prompt.ObjectText).toBe(LootTables.Containers.HouseChest.displayName)
				expect(part:GetAttribute("Remaining")).toBeNil()
			end
		end)

		it("after a search: 'empty' (and the count) are fine", function()
			local prompt, part, net = filled(99)
			expect(prompt.ObjectText).toBe(LootTables.Containers.HouseChest.displayName)
			local player = Services.player(4901, nil)
			prompt.callback(player)
			expect(prompt.ObjectText).toBe(
				(
					string.gsub(
						Strings.en["Loot.Container.Empty"],
						"{name}",
						LootTables.Containers.HouseChest.displayName
					)
				)
			)
			expect(part:GetAttribute("Remaining")).toBe(0)
			local found = false
			for _, sent in net.sent do
				found = found or sent.remote == "LootFound"
			end
			expect(found).toBe(true)
		end)

		it("a full bag leaves 'something left', never a number", function()
			local prompt, _ = filled(0)
			prompt.callback(Services.player(4902, nil))
			expect(prompt.ObjectText).toBe(
				(string.gsub(Strings.en["Loot.Container.Left"], "{name}", LootTables.Containers.HouseChest.displayName))
			)
			expect(string.find(prompt.ObjectText, "%d") == nil).toBe(true)
		end)

		it("no client code or prompt text shows a container's count before the search", function()
			local loot = fs.readFile("src/server/Services/Map/LootService.luau")
			expect(string.find(loot, "item(s)", 1, true) == nil).toBe(true)
			for _, text in { Strings.en["Loot.Container.Empty"], Strings.en["Loot.Container.Left"] } do
				expect(string.find(text, "{count}", 1, true) == nil).toBe(true)
			end
			for _, path in fs.readDir("src/client/Controllers/Map") do
				local source = fs.readFile(`src/client/Controllers/Map/{path}`)
				expect(string.find(source, '"Remaining"', 1, true) == nil).toBe(true)
			end
			-- the search ring tells the best rarity inside only to a Monocle wearer
			local reveal = fs.readFile("src/client/Controllers/Map/LootRevealController.luau")
			expect(
				string.find(
					reveal,
					'if LocalPlayer:GetAttribute("Monocle") == true then adornee:GetAttribute("TopRarity") else nil',
					1,
					true
				) ~= nil
			).toBe(true)
		end)
	end)
end
