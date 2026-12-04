--!strict
-- 0.47 H04 follow-up (lane H-release): no 0.47 content reaches a player in
-- the Release profile (every 0.47 flag at its default, off). Founder
-- FA-0.47-16 "Gate it" + bible H04 "Release defaults remain 0.45".
-- docs/audits/0.47/H/INTEGRITY.md "Release reachability"; OB-H-160 .. 169.
--
-- The "0.47 set" is derived from the generated 0.47 configs (the Items parts
-- Catalog047 / Runestones / Quests047 / Bosses047 / Special047 / Crafted047F,
-- Furniture.Items047), the Chapter A spells (Config/Spells `flag`; the rest
-- must be exactly the 62 inherited 0.46 spells) with their tomes / scrolls,
-- Recipes047F + runestone recipes and Research047 + Chapter A spell research.
-- For each 0.46 consumer the spec enumerates what it offers, crafts,
-- researches or rolls under the real config and the real rules
-- (Shared/Util/ReleaseGates, Util/LootRoll) and asserts that none of it is in
-- the 0.47 set. The real ShopService / CraftingService / ResearchService
-- refuse gated content at runtime. Under the Gameplay profile every gate is
-- open, so Gameplay plays exactly as before.

local fs = require("@lune/fs")
local Services = require("./lib/Services")

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Features = Runtime.require(Shared .. "Config/Features")
	local FeatureFlags = Runtime.require(Shared .. "Util/FeatureFlags")
	local ReleaseGates = Runtime.require(Shared .. "Util/ReleaseGates")
	local Spells = Runtime.require(Shared .. "Config/Spells")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Shops = Runtime.require(Shared .. "Config/Shops")
	local Research = Runtime.require(Shared .. "Config/Research")
	local Research047 = Runtime.require(Shared .. "Config/Research047")
	local Crafting = Runtime.require(Shared .. "Config/Crafting")
	local Recipes047F = Runtime.require(Shared .. "Config/Recipes047F")
	local Runestones = Runtime.require(Shared .. "Config/Runestones")
	local Furniture = Runtime.require(Shared .. "Config/Furniture")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Quests = Runtime.require(Shared .. "Config/Quests")
	local PlayerConfig = Runtime.require(Shared .. "Config/Player")
	local Guards = Runtime.require(Shared .. "Config/Guards")
	local MapBuildings = Runtime.require(Shared .. "Config/MapBuildings")
	local Cosmetics = Runtime.require(Shared .. "Config/Cosmetics")
	local Hollowmere = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
	local LootRoll = Runtime.require(Server .. "Util/LootRoll")
	local Catalog = Runtime.require(Server .. "Util/AuthoredCatalog")

	-- The 62 spells of the accepted 0.46 baseline (tests/Spells047 pins the same roster).
	local INHERITED = string.split(
		"ArcaneBarrage ArcaneMissile ArcaneWard Bind Blink Blizzard CatForm ChainLightning CurseOfFrailty Dispel EarthSpike EmberSpray Entangle FeatherFall FireBomb Fireball FlameWall FrostBolt FrostNova FrozenTomb GlacialWard Glamour GravityWell Gust Hex IceShards IceWall Ignite Illusion Knock LightningDash ManaSiphon Meteor MimicTrap MirrorShield MistVeil NightEyes Overcharge OwlFamiliar PermafrostLance PhaseDoor PhoenixRebirth Quake RadiantBeam RecallSigil Regrowth Rewind Sanctuary ShadowBolt ShadowStep Silence SirenLight SoulLeech Spark StaticField StoneSkin StormCall Telekinesis ThornBarrier Thunderbolt Vanish WildGrowth",
		" "
	)

	---------------------------------------------------------------------------
	-- the 0.47 set
	local GENERATED_PARTS = { "Catalog047", "Runestones", "Quests047", "Bosses047", "Special047", "Crafted047F" }
	local set047: { [string]: string } = {} -- item id -> where it comes from
	local partSize: { [string]: number } = {}
	for _, part in GENERATED_PARTS do
		partSize[part] = 0
		for _, template in Runtime.require(Shared .. "Config/Items/" .. part) do
			set047[template.id] = part
			partSize[part] += 1
		end
	end
	partSize.Furniture047 = 0
	for _, template in Furniture.Items047 do
		set047[template.id] = "Furniture047"
		partSize.Furniture047 += 1
	end
	local spells047: { [string]: boolean } = {}
	for spellId, spell in Spells do
		if spell.flag then
			spells047[spellId] = true
			set047[`Spell_{spellId}`] = "Chapter A tome"
			set047[`SpellScroll_{spellId}`] = "Chapter A scroll"
		end
	end
	local recipes047: { [string]: string } = {}
	for _, row in Recipes047F.List do
		recipes047[row.id] = "Recipes047F"
	end
	for recipeId, recipe in Crafting.Recipes do
		if Runestones.ById[recipe.output] then
			recipes047[recipeId] = "runestone"
		end
	end
	local research047: { [string]: string } = {}
	for _, row in Research047.List do
		research047[row.id] = "Research047"
	end
	for _, def in Research.List do
		if spells047[def.id] then
			research047[def.id] = "Chapter A spell"
		end
	end

	-- Every flag on its Release default (no override), or the Gameplay profile.
	local function withProfile(profile: { [string]: boolean }?, fn: () -> ())
		if profile then
			for name, on in profile do
				FeatureFlags._set(name, on)
			end
		end
		local ok, problem = pcall(fn)
		for name in Features.Flags do
			FeatureFlags._set(name, nil)
		end
		if not ok then
			error(problem, 0)
		end
	end
	local GAMEPLAY = Features.Profiles.Gameplay

	local function leaks(reached: { [string]: string }): string
		local out: { string } = {}
		for id, via in reached do
			if set047[id] then
				table.insert(out, `{id} <- {via}`)
			end
		end
		table.sort(out)
		return table.concat(out, "\n")
	end

	---------------------------------------------------------------------------
	-- what each 0.46 owner reaches under the current flags
	local function shopReach(): { [string]: string }
		local out: { [string]: string } = {}
		local vendorsOn = FeatureFlags.isEnabled(Shops.VendorFlag)
		for _, shop in { "Tavern", "Home" } do
			-- what the windows list (TavernController / HomeController)
			for _, offer in ReleaseGates.liveOffers(Shops.listFor(shop, vendorsOn)) do
				out[offer.templateId] = `{shop} window`
			end
		end
		-- what ShopService sells by offer id (and its preset quote)
		for shop, byId in { Tavern = Shops.TavernById, Home = Shops.HomeById } do
			for offerId, offer in ReleaseGates.liveOffersById(byId) do
				out[offer.templateId] = `{shop} RequestBuy {offerId}`
			end
			if vendorsOn then
				for offerId, offer in Shops.Vendor047ById[shop] do
					out[offer.templateId] = `{shop} vendor {offerId}`
				end
			end
		end
		return out
	end

	local function researchReach(): ({ [string]: string }, { string })
		local out: { [string]: string } = {}
		local ids: { string } = {}
		for _, def in Research.List do
			if ReleaseGates.researchLive(def) then
				table.insert(ids, def.id)
				if def.unlocksItem then
					out[def.unlocksItem] = `research {def.id}`
				end
			end
		end
		return out, ids
	end

	local function craftReach(): ({ [string]: string }, { string })
		local out: { [string]: string } = {}
		local ids: { string } = {}
		for recipeId, recipe in Crafting.Recipes do
			if ReleaseGates.recipeLive(recipeId, recipe) then
				table.insert(ids, recipeId)
				out[recipe.output] = `recipe {recipeId}`
			end
		end
		return out, ids
	end

	-- Every container type in every region tier (no district socket: those exist
	-- only at Exploration047 sites), every live extra, the common extras and
	-- the regional slot.
	local function lootReach(): { [string]: string }
		local out: { [string]: string } = {}
		local function extras(list: { any }, where: string)
			for _, extra in list do
				if ReleaseGates.live(extra.flag) then
					if extra.id then
						out[extra.id] = where
					end
					for _, entry in extra.items or {} do
						out[entry.id] = where
					end
					if extra.pool then
						local maxTier = extra.maxTier or 4
						if extra.pool == "Gear" then
							maxTier = math.min(4, maxTier + 1) -- the rare one-tier-up gear draw
						end
						for _, id in LootRoll.liveCandidates(extra.pool, extra.minTier or 1, maxTier) do
							out[id] = `{where} pool {extra.pool}`
						end
					end
				end
			end
		end
		for containerType, base in LootTables.Containers do
			for regionTier = 1, 4 do
				local where = `{containerType}@{regionTier}`
				for _, id in LootRoll.possibleValuables(containerType, regionTier) do
					out[id] = `{where} valuable`
				end
				extras(LootRoll.forRegion(base, regionTier).extras or {}, where)
			end
		end
		extras(LootTables.Common, "Common")
		for _, region in Catalog.Regions do
			for _, pool in region.lootPools do
				out[pool.localItem] = `regional {pool.id}`
			end
		end
		return out
	end

	describe("0.47 H release | the 0.47 set (derived from the generated 0.47 configs)", function()
		it("every generated 0.47 item part and the 0.47 furniture items are in the set", function()
			for part, n in partSize do
				expect(`{part} {n > 0}`).toBe(`{part} true`)
			end
			for id in set047 do
				if not string.find(id, "^Spell") then
					expect(`{id} {Items[id] ~= nil}`).toBe(`{id} true`)
				end
			end
		end)

		it(
			"the flagged spells are exactly the Chapter A spells: the others are the 62 inherited 0.46 spells",
			function()
				local inherited: { [string]: boolean } = {}
				for _, id in INHERITED do
					inherited[id] = true
				end
				local unflagged, flagged = 0, 0
				for spellId, spell in Spells do
					if spell.flag then
						flagged += 1
						expect(`{spellId} {inherited[spellId] == nil}`).toBe(`{spellId} true`)
						expect(`{spellId} {spell.flag}`).toBe(`{spellId} Spells047`)
					else
						unflagged += 1
						expect(`{spellId} {inherited[spellId] == true}`).toBe(`{spellId} true`)
					end
				end
				expect(unflagged).toBe(#INHERITED)
				expect(flagged).toBeAtLeast(72)
			end
		)

		it("every flag a release gate can name is a known 0.47 flag, off in Release, on in Gameplay", function()
			local named: { [string]: boolean } =
				{ [ReleaseGates.RecipeFlag] = true, [ReleaseGates.RunestoneFlag] = true, SpellLearning047 = true }
			for _, spell in Spells do
				if spell.flag then
					named[spell.flag] = true
				end
			end
			local lists: { { any } } = { LootTables.Common }
			for _, container in LootTables.Containers do
				table.insert(lists, container.extras or {})
			end
			for _, list in lists do
				for _, extra in list do
					if extra.flag then
						named[extra.flag] = true
					end
				end
			end
			for name in named do
				local flag = Features.Flags[name]
				expect(`{name} {flag ~= nil}`).toBe(`{name} true`)
				expect(`{name} {flag.default}`).toBe(`{name} false`)
				expect(`{name} {GAMEPLAY[name]}`).toBe(`{name} true`)
			end
		end)
	end)

	describe("0.47 H release | Release reaches no 0.47 content through a 0.46 owner (OB-H-160..164)", function()
		it("ShopService / the shop windows: no 0.47 offer (Chapter A tomes held back, vendor stock off)", function()
			withProfile(nil, function()
				expect(leaks(shopReach())).toBe("")
			end)
		end)

		it("ResearchService / the Arcane Library: no 0.47 project and no Chapter A spell research", function()
			withProfile(nil, function()
				local reached, ids = researchReach()
				expect(leaks(reached)).toBe("")
				local found: { string } = {}
				for _, id in ids do
					if research047[id] then
						table.insert(found, `{id} ({research047[id]})`)
					end
				end
				expect(table.concat(found, ", ")).toBe("")
			end)
		end)

		it("CraftingService / the crafting windows: no 0.47 recipe, boss forge or runestone recipe", function()
			withProfile(nil, function()
				local reached, ids = craftReach()
				expect(leaks(reached)).toBe("")
				local found: { string } = {}
				for _, id in ids do
					if recipes047[id] then
						table.insert(found, `{id} ({recipes047[id]})`)
					end
				end
				expect(table.concat(found, ", ")).toBe("")
			end)
		end)

		it("LootRoll / LootService: no container in any region tier can roll 0.47 content", function()
			withProfile(nil, function()
				expect(leaks(lootReach())).toBe("")
			end)
		end)

		it("seeded searches of every container in every region tier give nothing of the 0.47 set", function()
			withProfile(nil, function()
				local found: { [string]: string } = {}
				local rng = Runtime.Random.new(4716)
				for containerType in LootTables.Containers do
					for regionTier = 1, 4 do
						for _ = 1, 25 do
							for _, id in LootRoll.roll(containerType, rng, 0, 0, nil, regionTier) do
								found[id] = `{containerType}@{regionTier}`
							end
						end
					end
				end
				expect(next(found) ~= nil).toBe(true)
				expect(leaks(found)).toBe("")
			end)
		end)

		it("the 0.46 quests, the free claims and the new-player claims grant no 0.47 item", function()
			local reached: { [string]: string } = {}
			for _, quest in Quests.List do
				for _, id in quest.reward.items or {} do
					reached[id] = `quest {quest.id}`
				end
			end
			for name, claim in PlayerConfig.FreeClaims do
				for _, grant in claim.items do
					reached[grant.templateId] = `claim {name}`
				end
			end
			expect(leaks(reached)).toBe("")
		end)

		it("Hollowmere spawns and building guards are 0.46 enemies (the 32 bible enemies need Enemies047)", function()
			local found: { string } = {}
			for _, spawn in Hollowmere.enemySpawns or {} do
				if Guards[spawn.type] and Guards[spawn.type].enemy047 then
					table.insert(found, spawn.type)
				end
			end
			for buildingType, def in MapBuildings do
				local guard = type(def) == "table" and def.guards
				if guard and Guards[guard.type] and Guards[guard.type].enemy047 then
					table.insert(found, `{buildingType}:{guard.type}`)
				end
			end
			expect(table.concat(found, ", ")).toBe("")
		end)

		it("cosmetics: titles are rewards only (the Cosmetic loot pool holds no title)", function()
			for _, id in LootRoll.poolCandidates("Cosmetic", 1, 4) do
				local cosmetic = Cosmetics[string.sub(id, 10)]
				expect(`{id} {cosmetic ~= nil and cosmetic.droppable == true and cosmetic.slot ~= "Title"}`).toBe(
					`{id} true`
				)
			end
		end)

		it("the Hollowmere utility-magic fixtures and their hidden caches are built only with Spells047", function()
			expect(#(Hollowmere.fixtures or {})).toBeAtLeast(1)
			local builder = fs.readFile("src/server/Services/Map/MapBuilderService.luau")
			expect(
				string.find(
					builder,
					'if FeatureFlags.isEnabled("Spells047") then\n\t\tfixtures(root, layout)\n\tend',
					1,
					true
				) ~= nil
			).toBe(true)
			local _, calls = string.gsub(builder, "\n\tfixtures%(root, layout%)", "")
			expect(calls).toBe(0)
		end)

		-- 0.47 placeholder stations and site rows in the 0.46 hubs: each is built
		-- only while the flag that runs it is on (off in Release)
		it(
			"the 0.47 hub stations, the neighborhood site row and the rooms panel exist only with their flags",
			function()
				local GUARDED: { { path: string, flag: string, body: string } } = {
					{
						path = "src/server/Services/Tavern/TavernBuilderService.luau",
						flag = "RareProvenance",
						body = "\t\tlocal appraiser = part(",
					},
					{
						path = "src/server/Services/Neighborhood/NeighborhoodBuilderService.luau",
						flag = "RareProvenance",
						body = '\t\tstation(\n\t\t\troot,\n\t\t\t"Appraiser",',
					},
					{
						path = "src/server/Services/Neighborhood/NeighborhoodBuilderService.luau",
						flag = "Professions047",
						body = '\t\tstation(\n\t\t\troot,\n\t\t\t"Greenhouse",',
					},
					{
						path = "src/server/Services/Neighborhood/NeighborhoodBuilderService.luau",
						flag = "Housing047",
						body = "\t\tHomeSites.build(root,",
					},
				}
				for _, guard in GUARDED do
					local source = fs.readFile(guard.path)
					local wrapped = `\tif FeatureFlags.isEnabled("{guard.flag}") then\n{guard.body}`
					expect(`{guard.flag} {string.find(source, wrapped, 1, true) ~= nil}`).toBe(`{guard.flag} true`)
					expect(`{guard.flag} {FeatureFlags.isEnabled(guard.flag)}`).toBe(`{guard.flag} false`)
					expect(`{guard.flag} {GAMEPLAY[guard.flag]}`).toBe(`{guard.flag} true`)
				end
				local house = fs.readFile("src/server/Services/Neighborhood/HouseService.luau")
				expect(
					string.find(
						house,
						'rooms = if FeatureFlags.isEnabled("Housing047") then PropertyRooms.describe(data) else {}',
						1,
						true
					) ~= nil
				).toBe(true)
			end
		)

		-- 0.46 owners whose 0.47 part sits behind a flag of its own: the owner
		-- reads that flag (static), and the flag is off in Release.
		it("every other 0.46 owner keeps its 0.47 part behind a flag that is off in Release", function()
			local OWNERS: { { path: string, flag: string, what: string } } = {
				{ path = "Common/ShopService", flag = "VendorFlag", what = "vendor stock (EconomyVendors)" },
				{ path = "Common/InventoryService", flag = "SpellLearning047", what = "School Starter kit" },
				{ path = "Common/SpellbookService", flag = "SpellLearning047", what = "study a secured tome" },
				{ path = "Common/QuestService", flag = "Quests047", what = "180 authored quests" },
				{ path = "Common/QuestService", flag = "Bosses047", what = "boss quest branches" },
				{ path = "Common/ContractService", flag = "Contracts", what = "boards incl. veteran variants" },
				{ path = "Common/AchievementService", flag = "Achievements", what = "achievements and titles" },
				{ path = "Common/QueueService", flag = "Admission", what = "0.3+ admission" },
				{ path = "Common/QueueService", flag = "ExpeditionModifiers", what = "modifiers on the board" },
				{ path = "Common/TutorialService", flag = "Onboarding", what = "0.47 steps + Flood Bell keepsake" },
				{ path = "Common/ProgressExtrasService", flag = "SpellMastery047", what = "mastery choices" },
				{ path = "Common/StorageService", flag = "ExtraStorage", what = "kit templates" },
				{ path = "Common/CraftingService", flag = "GearProgression", what = "secondary-only reroll" },
				{ path = "Map/AIService", flag = "Enemies047", what = "the 32 bible enemies" },
				{ path = "Map/EncounterService", flag = "Encounters", what = "boss encounters" },
				{ path = "Map/EncounterService", flag = "Bosses047", what = "new bosses + signature rolls" },
				{ path = "Map/LootService", flag = "SpecialLoot047", what = "socket relics" },
				{ path = "Map/TreasureMapService", flag = "TreasureTrails", what = "authored trails" },
				{ path = "Map/MapBuilderService", flag = "Exploration047", what = "district sites + sockets" },
				{ path = "Map/ExtractionService", flag = "ExtractionRoutes", what = "route profiles" },
				{ path = "Map/WorldService", flag = "WorldEvents047", what = "district events" },
				{ path = "Common/NpcService", flag = "NpcRoster047", what = "the 79 roster NPCs" },
			}
			for _, owner in OWNERS do
				local source = fs.readFile(`src/server/Services/{owner.path}.luau`)
				expect(`{owner.path} {owner.flag} {string.find(source, owner.flag, 1, true) ~= nil}`).toBe(
					`{owner.path} {owner.flag} true`
				)
				local flagName = if owner.flag == "VendorFlag" then Shops.VendorFlag else owner.flag
				expect(`{owner.what} {FeatureFlags.isEnabled(flagName)}`).toBe(`{owner.what} false`)
			end
		end)
	end)

	describe("0.47 H release | the proof-gated recipes (OB-H-165)", function()
		local function proofRecipes(): { string }
			local out: { string } = {}
			for recipeId, recipe in Crafting.Recipes do
				if recipe.regionTier then
					table.insert(out, recipeId)
				end
			end
			return out
		end

		it("Release: no live recipe waits on Study.Proven (the dead end is gone with Recipes047 off)", function()
			expect(#proofRecipes()).toBeAtLeast(1)
			withProfile(nil, function()
				expect(FeatureFlags.isEnabled("SpellLearning047")).toBe(false)
				for _, recipeId in proofRecipes() do
					expect(`{recipeId} {ReleaseGates.recipeLive(recipeId, Crafting.Recipes[recipeId])}`).toBe(
						`{recipeId} false`
					)
				end
			end)
		end)

		it("Gameplay: every proof-gated recipe is live and SpellLearning047 records the proof", function()
			withProfile(GAMEPLAY, function()
				expect(FeatureFlags.isEnabled("SpellLearning047")).toBe(true)
				for _, recipeId in proofRecipes() do
					expect(`{recipeId} {ReleaseGates.recipeLive(recipeId, Crafting.Recipes[recipeId])}`).toBe(
						`{recipeId} true`
					)
				end
			end)
			-- the only writer of Study.Proven is the SchoolStudyService extraction
			-- proof step, which runs with SpellLearning047 (FA-0.47-16)
			local writer = fs.readFile("src/server/Services/Common/SchoolStudyService.luau")
			expect(string.find(writer, "Proven", 1, true) ~= nil).toBe(true)
			expect(string.find(writer, 'isEnabled("SpellLearning047")', 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 H release | Gameplay is unchanged: every gate is open (OB-H-166)", function()
		it("Gameplay offers, researches, crafts and rolls everything the configs hold", function()
			withProfile(GAMEPLAY, function()
				for _, shop in { "Tavern", "Home" } do
					local all = Shops.listFor(shop, true)
					expect(`{shop} {#ReleaseGates.liveOffers(all)}`).toBe(`{shop} {#all}`)
				end
				local _, research = researchReach()
				expect(#research).toBe(#Research.List)
				local _, recipes = craftReach()
				local total = 0
				for _ in Crafting.Recipes do
					total += 1
				end
				expect(#recipes).toBe(total)
				local pools: { [string]: boolean } = {}
				for _, template in Items do
					if template.dropPool then
						pools[template.dropPool] = true
					end
				end
				for pool in pools do
					local all = LootRoll.poolCandidates(pool, 1, 4)
					expect(`{pool} {#LootRoll.liveCandidates(pool, 1, 4)}`).toBe(`{pool} {#all}`)
				end
				for _, container in LootTables.Containers do
					for _, extra in container.extras or {} do
						expect(ReleaseGates.live(extra.flag)).toBe(true)
					end
				end
			end)
		end)

		it("Gameplay reaches the Chapter A spells, the 0.47 recipes and research (the gates are not dead)", function()
			withProfile(GAMEPLAY, function()
				local reached = shopReach()
				expect(reached.Spell_AetherDart ~= nil).toBe(true)
				local _, research = researchReach()
				local n047 = 0
				for _, id in research do
					if research047[id] then
						n047 += 1
					end
				end
				expect(n047).toBe((function()
					local n = 0
					for _ in research047 do
						n += 1
					end
					return n
				end)())
				local tomes = LootRoll.liveCandidates("ResearchTome", 1, 4)
				local chapterA = 0
				for _, id in tomes do
					if set047[id] then
						chapterA += 1
					end
				end
				expect(chapterA).toBeAtLeast(1)
			end)
		end)
	end)

	---------------------------------------------------------------------------
	-- the real owners refuse gated content at runtime (Release) and accept it
	-- with the Gameplay flags; a 0.46 control is accepted in both
	local function owner(path: string, place: string, flags: { [string]: boolean }?): any
		local env, fakes = Services.engine(Runtime)
		local player = Services.player(1, fakes.Players)
		table.insert(fakes.Players.list, player)
		local data: any = {
			Level = 80,
			Gold = 1e9,
			Stash = {},
			StashSlots = 500,
			Materials = { Cloth = 99, Metal = 99, Glass = 99, Wood = 99, Gem = 99, Bone = 99, Essence = 99 },
			House = { Tier = 4, Buildings = {}, Decor = {} },
			Research = { Done = {}, Queue = {} },
			Study = { Active = false, Proven = 4 },
			Grimoire = {},
			Unlocks = {},
			Receipts = {},
			Progress = { Atlas = {}, Achievements = {} },
			Quests = { Active = {}, Done = {}, ItemClaims = {} },
			Spellbook = { Learned = {}, Starter = "" },
			Crafting = { Jobs = {}, Tracked = {} },
			Recovery = { Inbox = {} },
		}
		local transacts: { string } = {}
		local net = Services.net()
		local modules = {
			Net = net,
			FeatureFlags = setmetatable({
				isEnabled = function(name: string)
					if flags and flags[name] ~= nil then
						return flags[name]
					end
					return Features.Flags[name].default
				end,
			}, { __index = FeatureFlags }),
			PlaceInfo = {
				kind = function()
					return place
				end,
				neighborhoodId = function()
					return "H.HOME"
				end,
			},
			RateLimit = {
				new = function()
					return function()
						return true
					end
				end,
			},
		}
		local service = Services.load(Runtime, Server .. path, env, modules)
		local spy = {
			Transact = function(_, _, spec)
				table.insert(transacts, spec.reason or "?")
				return true
			end,
			CountInStash = function()
				return 99
			end,
			GetMaterials = function()
				return data.Materials
			end,
			CreateItem = function() end,
			Deliver = function() end,
			Refresh = function() end,
		}
		service:Init({
			DataService = {
				GetData = function()
					return data
				end,
				IsLoaded = function()
					return true
				end,
				GetGold = function()
					return data.Gold
				end,
				OnLoaded = function() end,
			},
			InventoryService = spy,
			RaidService = {
				IsInRun = function()
					return false
				end,
				CountStat = function() end,
			},
			UnlockService = { CollectFromStash = function() end },
			BuildingService = {
				GetLevel = function()
					return 3
				end,
				HasKind = function()
					return true
				end,
			},
			HouseService = { PushSnapshot = function() end },
			ReceiptService = {},
			ProgressionService = {},
			ProfessionService = {},
		})
		return {
			service = service,
			net = net,
			player = player,
			data = data,
			transacts = transacts,
			fire = function(remote: string, ...: any)
				net.get(remote).OnServerEvent:Fire(player, ...)
			end,
		}
	end
	local RELEASE: { [string]: boolean }? = nil

	describe("0.47 H release | the real owners refuse gated content (OB-H-167)", function()
		it("ShopService: a Chapter A tome is no offer in Release; the 0.46 lockpick still sells", function()
			local h = owner("Services/Common/ShopService", "Tavern", RELEASE)
			h.service:Start()
			h.fire("RequestBuy", "Spell_AetherDart")
			expect(#h.transacts).toBe(0)
			h.fire("RequestBuy", "Tool_Lockpick")
			expect(table.concat(h.transacts, ",")).toBe("Shop:Tool_Lockpick")
			-- the preset quote leaves the held-back tome out too
			local quote = h.service:QuoteMissing({ "Spell_AetherDart", "Tool_Lockpick" })
			expect(#quote.lines).toBe(1)
			expect(quote.lines[1].templateId).toBe("Tool_Lockpick")
			-- Gameplay: the tome sells
			local g = owner("Services/Common/ShopService", "Tavern", GAMEPLAY)
			g.service:Start()
			g.fire("RequestBuy", "Spell_AetherDart")
			expect(table.concat(g.transacts, ",")).toBe("Shop:Spell_AetherDart")
		end)

		it(
			"CraftingService: a 0.47 recipe and a runestone recipe are refused in Release; a 0.46 recipe crafts",
			function()
				local f047: string? = nil
				for _, row in Recipes047F.List do
					if row.where == "Workshop" and not row.research and not row.quest and not row.boss then
						f047 = row.id
						break
					end
				end
				local runestone: string? = nil
				local legacy: string? = nil
				for recipeId, recipe in Crafting.Recipes do
					if Runestones.ById[recipe.output] then
						runestone = recipeId
					elseif
						recipe.where == "Workshop"
						and not recipes047[recipeId]
						and not recipe.valuables
						and (recipe.workshopLevel or 1) <= 3
					then
						legacy = recipeId
					end
				end
				assert(f047 and runestone and legacy, "fixtures")
				local h = owner("Services/Common/CraftingService", "Neighborhood", RELEASE)
				h.service:Start()
				h.fire("RequestCraft", f047)
				h.fire("RequestCraft", runestone)
				h.fire("RequestTrackRecipe", f047, true)
				expect(#h.transacts).toBe(0)
				expect(#h.data.Crafting.Tracked).toBe(0)
				h.fire("RequestCraft", legacy)
				expect(#h.transacts).toBe(1)
				-- Gameplay: both reach the settlement
				local g = owner("Services/Common/CraftingService", "Neighborhood", GAMEPLAY)
				g.service:Start()
				g.fire("RequestCraft", runestone)
				expect(#g.transacts).toBe(1)
				g.fire("RequestTrackRecipe", f047, true)
				expect(g.data.Crafting.Tracked[1]).toBe(f047)
			end
		)

		it(
			"ResearchService: a 0.47 project and a Chapter A spell are refused in Release; 0.46 research starts",
			function()
				local spellResearch: string? = nil
				for id, why in research047 do
					if why == "Chapter A spell" then
						spellResearch = id
						break
					end
				end
				local project = Research047.List[1].id
				assert(spellResearch, "fixture")
				local h = owner("Services/Neighborhood/ResearchService", "Neighborhood", RELEASE)
				h.service:Start()
				h.fire("RequestStartResearch", project)
				h.fire("RequestStartResearch", spellResearch)
				expect(#h.transacts).toBe(0)
				expect(h.data.Research.Active).toBeNil()
				h.fire("RequestStartResearch", "FrozenTomb")
				expect(table.concat(h.transacts, ",")).toBe("Research:FrozenTomb")
				-- Gameplay: the Chapter A spell research starts
				local g = owner("Services/Neighborhood/ResearchService", "Neighborhood", GAMEPLAY)
				g.service:Start()
				g.fire("RequestStartResearch", spellResearch)
				expect(table.concat(g.transacts, ",")).toBe(`Research:{spellResearch}`)
			end
		)
	end)
end
