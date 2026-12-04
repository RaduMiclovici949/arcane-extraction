--!strict
-- 0.47 E closure: OB-E-15 (14 field kit protections vs the natural hazards),
-- OB-D-02 (route marks + site tools) and OB-E-14 (event defense phases draw
-- their named enemy). Design note + Studio script:
-- docs/audits/0.47/E/ITEM_SEAMS.md.

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox") :: any

local Vector3 = Roblox.Vector3

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Random = Runtime.Random
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Items = Runtime.require(Shared .. "Config/Items")
	local Seams = Runtime.require(Shared .. "Config/ItemSeams047")
	local FieldKit = Runtime.require(Shared .. "Config/FieldKit047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Statuses = Runtime.require(Shared .. "Config/Statuses")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local SiteCounters = Runtime.require(Shared .. "Config/SiteCounters047")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local PoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Features = Runtime.require(Shared .. "Config/Features")
	local Strings = Runtime.require(Shared .. "Config/Strings").en
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local World = Runtime.require(Shared .. "Config/World")
	local HazardRules = Runtime.require(Server .. "Util/HazardRules")
	local Rules = Runtime.require(Server .. "Util/FieldKitRules")
	local Defense = Runtime.require(Server .. "Util/DefenseBinding047")
	local EnemyFamilies = Runtime.require(Server .. "Util/EnemyFamilies")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local FactionCredit = Runtime.require(Server .. "Util/FactionCredit")

	local function read(path: string): string
		return fs.readFile(path)
	end
	local function has(text: string, needle: string): boolean
		return string.find(text, needle, 1, true) ~= nil
	end

	local WARDS = { "0014", "0082", "0089", "0093", "0100", "0111", "0118" }
	local TEAS = { "0016", "0077", "0084", "0099", "0106", "0113", "0120" }
	local CHALKS = { "0017", "0078", "0085", "0096", "0107", "0114" }
	local function ids(list: { string }): { string }
		local out = {}
		for _, n in list do
			table.insert(out, "GDE.Utility." .. n)
		end
		return out
	end
	local E_ITEMS = ids(WARDS)
	for _, id in ids(TEAS) do
		table.insert(E_ITEMS, id)
	end
	local D_ITEMS = ids(CHALKS)
	for _, id in { "GDE.Item.HarborSignalChalk", "GDE.Item.CargoInspectionLens", "GDE.Item.AnchorAlignmentPlumb" } do
		table.insert(D_ITEMS, id)
	end

	-- a legitimate live source: a 0.47 vendor / material-sink offer, or a bound
	-- district pool of an explored district (its sockets roll it)
	local explored: { [string]: boolean } = {}
	for _, district in Exploration.Districts do
		explored[district] = true
	end
	local function sourceOf(id: string): string?
		-- 0.47 E closure OB-E-20: an authored site counter (tests/SquadSite047E)
		if SiteCounters.ByItem[id] then
			return "counter:" .. SiteCounters.ByItem[id].site
		end
		if Shops.Vendor047ById.Tavern[id] then
			return "shop:" .. Shops.Vendor047ById.Tavern[id].kind
		end
		-- 0.47 F recipes (OB-F-05): a live bible recipe is the source
		if Recipes047F.LiveOutputs[id] then
			return "recipe"
		end
		for poolId, pool in LootTables.DistrictPools do
			if explored[pool.district] then
				for _, entry in pool.items do
					if entry.id == id then
						return "pool:" .. poolId
					end
				end
			end
		end
		return nil
	end

	local function contract(id: string): any
		return Hazards.ById[id]
	end

	describe("0.47 E closure | OB-E-15 / OB-D-02 item seams closed", function()
		it("no ItemSeams047 row has owner E or D", function()
			for id, seam in Seams do
				expect(`{id} {seam.owner}`).toBe(
					`{id} {if seam.owner == "E" or seam.owner == "D" then "C" else seam.owner}`
				)
			end
		end)

		it("each of the 23 items is a template with a live source and a Grimoire entry", function()
			for _, list in { E_ITEMS, D_ITEMS } do
				for _, id in list do
					local t = Items[id]
					expect(`{id} {t ~= nil}`).toBe(`{id} true`)
					expect(t.sourcePending).toBeNil()
					expect(Seams[id]).toBeNil()
					expect(`{id} {sourceOf(id) ~= nil}`).toBe(`{id} true`)
					expect(Grimoire.ChapterOf[id]).toBe(if t.kind == "Tool" then "Artifacts" else "Arcana")
				end
			end
			-- the authored vendor bindings at their bible prices, at their site
			-- counters (OB-E-20); the crafted three as material sinks
			expect(SiteCounters.ByItem["GDE.Item.HarborSignalChalk"].stock[1].price).toBe(22)
			expect(SiteCounters.ByItem["GDE.Item.CargoInspectionLens"].stock[1].price).toBe(153)
			expect(SiteCounters.ByItem["GDE.Item.AnchorAlignmentPlumb"].stock[1].price).toBe(1350)
			-- 0.47 F recipes (OB-F-05): 0016 is crafted from its bible recipe; 0014 / 0017
			-- keep their stand-in until their recipe input is live (OB-F-33)
			for _, id in { "GDE.Utility.0014", "GDE.Utility.0017" } do
				expect(Shops.Vendor047ById.Tavern[id].kind).toBe("MaterialSink")
			end
			expect(sourceOf("GDE.Utility.0016")).toBe("recipe")
			-- the 17 loot items roll from the pool the bible names (Work pools)
			for _, id in { "GDE.Utility.0077", "GDE.Utility.0078", "GDE.Utility.0120" } do
				expect(string.find(sourceOf(id) or "", "%.Work$") ~= nil).toBe(true)
			end
		end)

		it("Grimoire Arcana v8+ and Artifacts v8+ count them", function()
			local arcana, artifacts = Grimoire.ById.Arcana, Grimoire.ById.Artifacts
			expect(arcana.version).toBeAtLeast(8) -- v9: + 16 boss Witness Seals (tests/BossGear047)
			expect(#arcana.entries).toBe(arcana.size)
			expect(artifacts.version).toBeAtLeast(8)
			expect(#artifacts.entries).toBe(artifacts.size)
		end)

		it("7 Warmth Elixirs ward, 7 Clarity Teas cleanse, 7 chalks mark, 2 tools read sites", function()
			for _, id in ids(WARDS) do
				local c = Items[id].consumable
				expect(c.effect).toBe("NaturalWard")
				expect(FieldKit.Wards[c.hazardClass] ~= nil).toBe(true)
				expect(Statuses[FieldKit.Wards[c.hazardClass]].buff).toBe(true)
				expect(c.amount == 12 or c.amount == 24).toBe(true)
				expect((c.duration or 0) > 0 and (c.cooldown or 0) > 0).toBe(true)
			end
			-- the crafted elixir keeps its bible contract: 24 % natural cold for 24 s, 30 s cooldown
			local courtscribe = Items["GDE.Utility.0014"].consumable
			expect(`{courtscribe.hazardClass} {courtscribe.amount} {courtscribe.duration} {courtscribe.cooldown}`).toBe(
				"cold 24 24 30"
			)
			for _, id in ids(TEAS) do
				local c = Items[id].consumable
				expect(c.effect).toBe("NaturalCleanse")
				expect(c.hazardClass == "dust" or c.hazardClass == "environment").toBe(true)
			end
			expect(Items["GDE.Utility.0016"].consumable.hazardClass).toBe("dust")
			for _, id in ids(CHALKS) do
				expect(Items[id].consumable.effect).toBe("RouteMark")
			end
			expect(Items["GDE.Item.HarborSignalChalk"].consumable.effect).toBe("RouteMark")
			local canal = Items["GDE.Utility.0017"].consumable
			expect(`{canal.duration} {canal.anchorOnly}`).toBe("30 true")
			for _, tool in FieldKit.SiteTools do
				expect(Items[tool.item].kind).toBe("Tool")
				expect(Items[tool.item].siteTool).toBe(tool.id)
			end
		end)

		it("every hazard has classes; each ward / tea class matches live contracts of its kind", function()
			local count = 0
			for id in FieldKit.HazardClasses do
				expect(Hazards.ById[id] ~= nil).toBe(true)
				count += 1
			end
			expect(count).toBe(#Hazards.List)
			for class in FieldKit.Wards do
				local damage = 0
				for _, def in Hazards.List do
					if HazardRules.inClass(def, class) then
						expect(def.kind).toBe("damage")
						damage += 1
					end
				end
				expect(damage > 0).toBe(true)
			end
			for _, class in { "dust", "environment" } do
				local debuffs = 0
				for _, def in Hazards.List do
					if HazardRules.inClass(def, class) then
						expect(def.kind).toBe("debuff")
						debuffs += 1
					end
				end
				expect(debuffs > 0).toBe(true)
			end
			-- every natural debuff is an environment debuff; rockfall is the only unwarded damage
			for _, def in Hazards.List do
				if def.kind == "debuff" then
					expect(HazardRules.inClass(def, "environment")).toBe(true)
				else
					expect(HazardRules.inClass(def, "weather")).toBe(def.id ~= "SP.Hazard.rockfall")
				end
			end
		end)
	end)

	describe("0.47 E closure | OB-E-15 hazard protection math", function()
		it("a ward cuts a tick of its class only, never past MaxWardPct", function()
			local cold, flood, rock =
				contract("SP.Hazard.cold"), contract("SP.Hazard.flood"), contract("SP.Hazard.rockfall")
			expect(HazardRules.wardPct(cold, { cold = 24 })).toBe(24)
			expect(HazardRules.wardPct(flood, { cold = 24 })).toBe(0)
			expect(HazardRules.wardPct(flood, { weather = 12 })).toBe(12)
			expect(HazardRules.wardPct(cold, { cold = 24, weather = 12 })).toBe(24)
			expect(HazardRules.wardPct(rock, { weather = 12, cold = 24 })).toBe(0)
			expect(HazardRules.wardPct(cold, { cold = 90 })).toBe(FieldKit.MaxWardPct)
			expect(HazardRules.warded(5, 24)).toBeNear(3.8, 1e-9)
			expect(HazardRules.warded(6, 12)).toBeNear(5.28, 1e-9)
			expect(HazardRules.warded(5, 0)).toBe(5)
			-- over a whole instance: 4 ticks of 5 -> 15.2 with the Courtscribe ward
			local exposure = {}
			local total = 0
			for t = 0, 10 do
				local effect = HazardRules.step(cold, exposure, 1, t, true)
				if effect then
					total += HazardRules.warded(effect.damage, HazardRules.wardPct(cold, { cold = 24 }))
				end
			end
			expect(total).toBeNear(HazardRules.maxDamage(cold) * 0.76, 1e-9)
		end)

		it("a ward never makes a Ghost eligible: the environment rule is unchanged", function()
			local cold = contract("SP.Hazard.cold")
			expect(HazardRules.step(cold, {}, 1, 0, false)).toBeNil()
		end)

		it("a tea cleanses one live natural debuff once; nothing to cleanse = nothing used", function()
			local spores, cold = contract("SP.Hazard.spore_dust"), contract("SP.Hazard.cold")
			local exposure = {}
			expect(HazardRules.irritated(spores, exposure, 7, 0)).toBe(false) -- not touched yet
			expect(HazardRules.cleanse(spores, exposure, 7, 0)).toBe(false)
			expect(HazardRules.step(spores, exposure, 7, 0, true) ~= nil).toBe(true)
			expect(HazardRules.irritated(spores, exposure, 7, 0.5)).toBe(true)
			expect(HazardRules.cleanse(spores, exposure, 7, 0.5)).toBe(true)
			-- cleansed: no more effect this instance, and nothing left to cleanse
			expect(HazardRules.step(spores, exposure, 7, 1, true)).toBeNil()
			expect(HazardRules.step(spores, exposure, 7, 5, true)).toBeNil()
			expect(HazardRules.cleanse(spores, exposure, 7, 1.2)).toBe(false)
			-- the irritation fades on its own after interval + CleanseGrace
			local other = {}
			HazardRules.step(spores, other, 8, 0, true)
			expect(HazardRules.irritated(spores, other, 8, 1 + FieldKit.CleanseGrace + 0.1)).toBe(false)
			-- damage contracts are not irritations
			local burnt = {}
			HazardRules.step(cold, burnt, 9, 0, true)
			expect(HazardRules.irritated(cold, burnt, 9, 0.2)).toBe(false)
		end)

		it("the services wire it through NaturalHazardService + StatusService, never around them", function()
			local hazard = read("src/server/Services/Map/NaturalHazardService.luau")
			expect(has(hazard, "HazardRules.warded(effect.damage, HazardRules.wardPct(contract, wardsOf(humanoid)))")).toBe(
				true
			)
			expect(has(hazard, "StateService:CanBeHurt(player)")).toBe(true)
			expect(has(hazard, 'StatusService:GetSource(humanoid, "Slow") == nil')).toBe(true)
			local kit = read("src/server/Services/Map/FieldKitService.luau")
			expect(has(kit, "StatusService:Apply(humanoid, status")).toBe(true)
			expect(has(kit, "NaturalHazardService:Cleanse(")).toBe(true)
			local consumable = read("src/server/Services/Map/ConsumableService.luau")
			expect(has(consumable, "FieldKitService:Blocked(player, def)")).toBe(true)
			expect(has(consumable, "FieldKitService:Apply(player, def)")).toBe(true)
			expect(has(consumable, "FieldKitService:PlaceMark(")).toBe(true)
		end)
	end)

	describe("0.47 E closure | OB-D-02 private route marks", function()
		it("a mark needs reach; NaN / far / too high points are refused", function()
			local me = Vector3.new(0, 5, 0)
			expect(Rules.inReach(me, Vector3.new(8, 5, 8))).toBe(true)
			expect(Rules.inReach(me, Vector3.new(FieldKit.MarkRange + 1, 5, 0))).toBe(false)
			expect(Rules.inReach(me, Vector3.new(0, 5 + FieldKit.MarkHeightSlack + 1, 0))).toBe(false)
			expect(Rules.inReach(me, Vector3.new(0 / 0, 5, 0))).toBe(false)
			expect(Rules.inReach(me, Vector3.new(math.huge, 5, 0))).toBe(false)
			expect(Rules.nearAnchor(Vector3.new(10, 0, 0), { Vector3.new(0, 0, 0) })).toBe(true)
			expect(Rules.nearAnchor(Vector3.new(FieldKit.AnchorRadius + 1, 0, 0), { Vector3.new(0, 0, 0) })).toBe(false)
		end)

		it("only the owner ever sees a mark (privacy)", function()
			local ledger = Rules.newLedger()
			Rules.place(ledger, 1, Vector3.new(1, 0, 1), 0, 0, "GDE.Item.HarborSignalChalk")
			expect(#Rules.visibleTo(ledger, 1, 10)).toBe(1)
			expect(#Rules.visibleTo(ledger, 2, 10)).toBe(0)
			Rules.place(ledger, 2, Vector3.new(5, 0, 5), 0, 0, "GDE.Utility.0078")
			for _, mark in Rules.visibleTo(ledger, 2, 10) do
				expect(mark.item).toBe("GDE.Utility.0078")
			end
			-- the server sends each viewer its own list (owner + squad marks of its
			-- squad, OB-E-19: tests/SquadSite047E); the client draws them locally
			local kit = read("src/server/Services/Map/FieldKitService.luau")
			expect(has(kit, "RouteMarks:FireClient(player")).toBe(true)
			expect(has(kit, "FireAllClients")).toBe(false)
			expect(has(kit, "visibleFor(ledger, player.UserId")).toBe(true)
			expect(has(read("src/shared/Net.luau"), '"RouteMarks"')).toBe(true)
		end)

		it("cap 2 per owner (oldest gives way), timed marks expire, run marks last until the run ends", function()
			local ledger = Rules.newLedger()
			local a = Rules.place(ledger, 1, Vector3.new(0, 0, 0), 0, 30, "GDE.Utility.0017")
			Rules.place(ledger, 1, Vector3.new(1, 0, 0), 1, 0, "GDE.Utility.0096")
			Rules.place(ledger, 1, Vector3.new(2, 0, 0), 2, 0, "GDE.Utility.0096")
			local marks = Rules.visibleTo(ledger, 1, 3)
			expect(#marks).toBe(FieldKit.MarkCap)
			for _, mark in marks do
				expect(mark.id ~= a.id).toBe(true)
			end
			local timed = Rules.newLedger()
			Rules.place(timed, 4, Vector3.new(0, 0, 0), 100, 30, "GDE.Utility.0017")
			expect(#Rules.visibleTo(timed, 4, 129)).toBe(1)
			expect(#Rules.visibleTo(timed, 4, 130)).toBe(0)
			expect(Rules.prune(timed, 4, 131)).toBe(true)
			Rules.place(timed, 4, Vector3.new(0, 0, 0), 200, 0, "GDE.Item.HarborSignalChalk")
			expect(#Rules.visibleTo(timed, 4, 1e9)).toBe(1)
			Rules.clear(timed, 4) -- the run ended
			expect(#Rules.visibleTo(timed, 4, 201)).toBe(0)
			local kit = read("src/server/Services/Map/FieldKitService.luau")
			expect(has(kit, "RaidService:OnRunEnded(")).toBe(true)
		end)
	end)

	describe("0.47 E closure | OB-D-02 site tools", function()
		it("the tools stand in their authored site rooms", function()
			for _, tool in FieldKit.SiteTools do
				local site = Exploration.SiteById[tool.site]
				expect(`{tool.id} {site ~= nil}`).toBe(`{tool.id} true`)
				expect(table.find(Exploration.SiteDistricts, site.district) ~= nil).toBe(true)
				local room = nil
				for _, r in site.rooms do
					if r.id == tool.room then
						room = r
					end
				end
				expect(room ~= nil).toBe(true)
				for _, at in Rules.fixturePositions(room.at, room.size, tool.fixtures) do
					expect(math.abs(at.X - room.at.X) <= room.size.X / 2).toBe(true)
					expect(math.abs(at.Z - room.at.Z) <= room.size.Z / 2).toBe(true)
				end
				for _, value in tool.readings do
					expect(Strings[`SiteTool.{tool.id}.Reading.{value}`] ~= nil).toBe(true)
				end
			end
			expect(FieldKit.SiteToolById.CargoSeal.site).toBe("GDE.Site.S.D03.5")
			expect(FieldKit.SiteToolById.AnchorPlumb.site).toBe("GDE.Site.A.D08.5")
		end)

		it("one damaged seal per session; plumb orientations in range; surveys finish as authored", function()
			local seal, plumb = FieldKit.SiteToolById.CargoSeal, FieldKit.SiteToolById.AnchorPlumb
			for seed = 1, 40 do
				local values = Rules.readings(seal, Random.new(seed))
				local damaged = 0
				for _, v in values do
					damaged += if v == 2 then 1 else 0
				end
				expect(damaged).toBe(1)
				for _, v in Rules.readings(plumb, Random.new(seed)) do
					expect(v >= 1 and v <= #plumb.readings).toBe(true)
				end
			end
			expect(Rules.surveyDone(seal, { 1, 2, 1 }, { [1] = true })).toBe(false)
			expect(Rules.surveyDone(seal, { 1, 2, 1 }, { [2] = true })).toBe(true)
			expect(Rules.surveyDone(plumb, { 1, 4, 2 }, { [1] = true, [3] = true })).toBe(false)
			expect(Rules.surveyDone(plumb, { 1, 4, 2 }, { [1] = true, [2] = true, [3] = true })).toBe(true)
		end)

		it("a finished survey credits Explorer standing once ever (receipt fac:tool:<id>)", function()
			local credit = FactionCredit.forSiteTool("CargoSeal", "S")
			expect(credit.key).toBe("fac:tool:CargoSeal")
			expect(credit.identity).toBe(FactionCredit.Explorer)
			expect(credit.points > 0).toBe(true)
			expect(credit.region).toBe("S")
			local service = read("src/server/Services/Map/SiteToolService.luau")
			expect(has(service, "carries(player, tool)")).toBe(true)
			expect(has(service, "Prompts.onTriggered(")).toBe(true)
			expect(has(service, 'tool.site .. ".work"')).toBe(true) -- only where the authored site is built
		end)
	end)

	describe("0.47 E closure | flag and strings", function()
		it("FieldKit047 is a new off-by-default flag in the Gameplay profile", function()
			expect(Features.Flags.FieldKit047.default).toBe(false)
			expect(Features.Profiles.Gameplay.FieldKit047).toBe(true)
		end)

		it("every field kit string key exists", function()
			for _, key in
				{
					"FieldKit.Unavailable",
					"FieldKit.Dead",
					"FieldKit.Cooldown",
					"FieldKit.NothingToCleanse",
					"FieldKit.MarkTooFar",
					"FieldKit.MarkNeedsAnchor",
					"FieldKit.MarkPlaced",
					"Ui.RouteMark.Label",
					"Ui.ItemUi.Ward",
					"Ui.ItemUi.Cleanse",
					"Ui.ItemUi.RouteMark",
					"Ui.ItemUi.RouteMarkRun",
					"Ui.ItemUi.SiteTool",
				}
			do
				expect(`{key} {Strings[key] ~= nil}`).toBe(`{key} true`)
			end
			for _, tool in FieldKit.SiteTools do
				for _, suffix in { "Action", "Sign", "NeedTool", "Reading", "Done" } do
					local key = `SiteTool.{tool.id}.{suffix}`
					expect(`{key} {Strings[key] ~= nil}`).toBe(`{key} true`)
				end
			end
		end)
	end)

	describe("0.47 E closure | OB-E-14 defense phases draw their named enemy", function()
		local function defensePhases(): { { def: any, index: number, phase: any } }
			local out = {}
			for _, def in Events047.List do
				for index, phase in def.phases do
					if phase.verb == "defense" then
						table.insert(out, { def = def, index = index, phase = phase })
					end
				end
			end
			return out
		end
		-- mirrors AuthoredWorld.enemyTypes (that module needs CollectionService)
		local ENEMY_TYPES = {
			ambush = "Bandit",
			patrol = "ManorGuard",
			pressure = "BanditBrute",
			caster = "SwampWitch",
			armor = "MineGolem",
			control = "GuardHound",
			flee = "GoldenGoblin",
			elite = "BanditChief",
		}
		local CELL = 160 -- AuthoredWorld district grid cell (non-overlay regions)

		it("all 14 defense phases resolve to a live enemy type of their own region, within draw range", function()
			local phases = defensePhases()
			expect(#phases).toBe(14)
			local radius = World.DistrictEvents.DrawRadius
			local named = 0
			for _, entry in phases do
				local def, phase = entry.def, entry.phase
				local typeName = Defense.guardTypeFor(def, entry.index, Catalog.Enemies, ENEMY_TYPES)
				expect(`{phase.id} {typeName ~= nil and Guards[typeName] ~= nil}`).toBe(`{phase.id} true`)
				local site = Exploration.SiteById[phase.site]
				expect(`{phase.id} site {site ~= nil}`).toBe(`{phase.id} site true`)
				local encounter = Defense.encounterFor(def, entry.index)
				local enemy047 = Enemies047.ById[typeName]
				if enemy047 then
					-- the named GDE.Enemy itself: Enemies047 places it at its built habitat
					named += 1
					expect(typeName).toBe(encounter.enemy)
					expect(enemy047.region).toBe(def.region)
					local spawn = EnemyFamilies.spawnPoint(Exploration.SiteById[enemy047.habitat])
					expect(`{phase.id} {spawn ~= nil}`).toBe(`{phase.id} true`)
					local distance = (spawn - site.at).Magnitude
					expect(`{phase.id} {distance <= radius}`).toBe(`{phase.id} true`)
				else
					-- a catalog encounter: its runtime type spawns in the same region near its district
					local catalogEnemy = Catalog.Enemies[encounter.enemy]
					expect(catalogEnemy.region).toBe(def.region)
					local center = nil
					for _, district in Catalog.Regions[def.region].districts do
						if district.id == catalogEnemy.habitat then
							center = Vector3.new(district.grid[1] * CELL, 0, district.grid[2] * CELL)
						end
					end
					expect(center ~= nil).toBe(true)
					-- AuthoredWorld spawns the k-th catalog enemy of a habitat at
					-- center + (25 + k * 8, 0, -36); every k must be in draw range
					local sharing = 0
					for _, other in Catalog.Enemies do
						if other.habitat == catalogEnemy.habitat then
							sharing += 1
						end
					end
					for k = 0, sharing - 1 do
						local spawn = center + Vector3.new(25 + k * 8, 0, -36)
						expect(`{phase.id} {(spawn - site.at).Magnitude <= radius}`).toBe(`{phase.id} true`)
					end
				end
			end
			expect(named).toBe(12)
		end)

		it("ward posts only stand in for hostiles that are not near", function()
			expect(Defense.wardCount(3, 3)).toBe(0)
			expect(Defense.wardCount(3, 1)).toBe(2)
			expect(Defense.wardCount(3, 0)).toBe(3) -- Enemies047 off or all killed
			expect(Defense.wardCount(2, 5)).toBe(0)
			local field = read("src/server/Util/DistrictEventField047.luau")
			expect(has(field, "DefenseBinding.guardTypeFor(def, index, Catalog.Enemies, AuthoredWorld.enemyTypes)")).toBe(
				true
			)
			expect(has(field, "addWards(DefenseBinding.wardCount(need, #drawn))")).toBe(true)
			expect(has(field, 'model:GetAttribute("EnemyType") == guardType')).toBe(true)
			-- the test's mirror of AuthoredWorld.enemyTypes stays in step
			local world = read("src/server/Util/AuthoredWorld.luau")
			for mechanic, typeName in ENEMY_TYPES do
				expect(has(world, `{mechanic} = "{typeName}"`)).toBe(true)
			end
		end)
	end)
end
