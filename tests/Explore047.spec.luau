--!strict
-- 0.47 D03 functional exploration (docs/audits/0.47/D/EXPLORE.md): the
-- 40 explored districts of Config/Exploration047 (the D03 batch of 17 plus
-- the 23 that 0.47 E OB-D-01 added), built by the real Util/ExploreWorld and
-- run by the real ExplorationService (fake engine).

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")
local Sockets = require("./lib/Sockets")

type Box = { name: string, minX: number, maxX: number, minZ: number, maxZ: number }

local function overlaps(a: Box, b: Box): boolean
	return a.minX < b.maxX and b.minX < a.maxX and a.minZ < b.maxZ and b.minZ < a.maxZ
end

local function boxOf(part: any, name: string): Box
	local cf, s = part.CFrame, part.Size
	local box = { name = name, minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local w = cf * Roblox.Vector3.new(dx * s.X / 2, 0, dz * s.Z / 2)
			box.minX, box.maxX = math.min(box.minX, w.X), math.max(box.maxX, w.X)
			box.minZ, box.maxZ = math.min(box.minZ, w.Z), math.max(box.maxZ, w.Z)
		end
	end
	return box
end

local HOSTS = { "Mill Basement", "The Crypt", "Manor Vault" }

-- Builds one region with the real builder module (under Lune). Returns the
-- folder and the tag lists (host buildings are stand-in tagged models).
local function loadWorld(Runtime: any, module: string, tags: { [string]: { any } }): any
	local env = Services.engine(Runtime, {
		CollectionService = {
			GetTagged = function(_, tag)
				return tags[tag] or {}
			end,
			AddTag = function(_, instance, tag)
				tags[tag] = tags[tag] or {}
				table.insert(tags[tag], instance)
			end,
		},
	})
	env.Instance = Roblox.Instance
	return Runtime.loadFresh(`ServerScriptService/Server/Util/{module}`, env)
end

local function buildExplore(Runtime: any, regionId: string): (any, { [string]: { any } })
	local tags: { [string]: { any } } = { Building = {} }
	for _, name in HOSTS do
		local host = Roblox.Instance.new("Model")
		host.Name = name
		host:SetAttribute("BuildingType", name)
		table.insert(tags.Building, host)
	end
	local root = loadWorld(Runtime, "ExploreWorld", tags).region(regionId)
	return root, tags
end

local function buildAuthored(Runtime: any, regionId: string): any
	local tags: { [string]: { any } } = {}
	if regionId == "H" then
		tags.Channel = {}
		for _, id in { "H.G1", "H.G3", "H.G6" } do
			local gate = Roblox.Instance.new("Part")
			gate:SetAttribute("GateId", id)
			table.insert(tags.Channel, gate)
		end
	end
	return loadWorld(Runtime, "AuthoredWorld", tags).region(regionId).root
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local LootTables = Runtime.require(Shared .. "Config/LootTables")
	local Items = Runtime.require(Shared .. "Config/Items")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Secrets = Runtime.require(Shared .. "Config/Secrets")
	local Runes = Runtime.require(Shared .. "Config/Runes")
	local Lineages = Runtime.require(Shared .. "Config/Lineages")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Features = Runtime.require(Shared .. "Config/Features")
	local DistrictPoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local Catalog = Runtime.require(Shared .. "Config/Items/Catalog047")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")
	local ReceiptLedger = Runtime.require("ServerScriptService/Server/Util/ReceiptLedger")
	local Ascension = Runtime.require("ServerScriptService/Server/Util/Ascension")
	local SpecialLoot = Runtime.require("ServerScriptService/Server/Util/SpecialLoot047")
	local World = loadWorld(Runtime, "ExploreWorld", {})

	describe("0.47 D03 | exploration sites: placed, reachable, nothing overlaps", function()
		it("the flag is new, off by default and in the Gameplay profile", function()
			expect(Features.Flags.Exploration047.default).toBe(false)
			expect(Features.Profiles.Gameplay.Exploration047).toBe(true)
		end)

		it("each explored district has its six bible sites; ids are unique", function()
			local perDistrict: { [string]: number } = {}
			for _, site in Exploration.Sites do
				perDistrict[site.district] = (perDistrict[site.district] or 0) + 1
				expect(string.match(site.id, "^GDE%.Site%.(%u%.D%d%d)%.%d$")).toBe(site.district)
			end
			for _, district in Exploration.SiteDistricts do
				expect(`{district} {perDistrict[district]}`).toBe(`{district} 6`)
			end
			expect(#Exploration.Sites).toBe(6 * #Exploration.SiteDistricts)
		end)

		it("no site overlaps another, a retained building, or anything AuthoredWorld builds", function()
			local legacy = Sockets.legacyFootprints(Runtime)
			local layout = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
			for _, regionId in { "H", "S", "M", "A" } do
				local mine: { Box } = {}
				for _, site in Exploration.Sites do
					if site.region == regionId then
						local f = World.footprint(site)
						table.insert(
							mine,
							{ name = site.id, minX = f.minX, maxX = f.maxX, minZ = f.minZ, maxZ = f.maxZ }
						)
					end
				end
				for i, a in mine do
					for j = i + 1, #mine do
						expect(`{a.name} x {mine[j].name} {overlaps(a, mine[j])}`).toBe(
							`{a.name} x {mine[j].name} false`
						)
					end
				end
				local others: { Box } = {}
				for _, part in buildAuthored(Runtime, regionId):GetDescendants() do
					if part:IsA("BasePart") and part.Name ~= "District" then
						table.insert(others, boxOf(part, `{regionId} {part.Name}`))
					end
				end
				if regionId == "H" then
					for _, f in legacy do
						table.insert(others, f)
					end
					for _, prop in layout.props do
						table.insert(others, {
							name = prop.name,
							minX = prop.at.X - prop.size.X / 2,
							maxX = prop.at.X + prop.size.X / 2,
							minZ = prop.at.Z - prop.size.Z / 2,
							maxZ = prop.at.Z + prop.size.Z / 2,
						})
					end
				end
				for _, a in mine do
					for _, b in others do
						if overlaps(a, b) then
							expect(`{a.name} overlaps {b.name}`).toBe("")
						end
					end
				end
			end
		end)

		it("Hollowmere sites stand on open ground; other regions on an annex joined to the district cell", function()
			local layout = Runtime.require(Shared .. "Config/Layouts/Hollowmere")
			local half = layout.playableHalf
			local annexOf: { [string]: any } = {}
			for _, annex in Exploration.Annexes do
				annexOf[annex.district] = annex
				-- the annex shares an edge with its 160-stud district cell
				local cellEdge = if annex.at.Z < 0 then -80 else 240
				local annexEdge = if annex.at.Z < 0
					then annex.at.Z + annex.size.Z / 2
					else annex.at.Z - annex.size.Z / 2
				expect(`{annex.district} {annexEdge}`).toBe(`{annex.district} {cellEdge}`)
			end
			for _, site in Exploration.Sites do
				local f = World.footprint(site)
				if site.region == "H" then
					expect(f.minX > -half and f.maxX < half and f.minZ > -half and f.maxZ < half).toBe(true)
					-- never in the river (x1..x2), always on the bank its district is on
					expect(f.maxX < layout.river.x1 or f.minX > layout.river.x2).toBe(true)
				else
					local annex = assert(annexOf[site.district], site.id)
					expect(
						f.minX >= annex.at.X - annex.size.X / 2
							and f.maxX <= annex.at.X + annex.size.X / 2
							and f.minZ >= annex.at.Z - annex.size.Z / 2
							and f.maxZ <= annex.at.Z + annex.size.Z / 2
					).toBe(true)
				end
			end
		end)

		it("every explored district has a district record stone tagged AtlasSite", function()
			local recorded: { [string]: number } = {}
			for _, regionId in { "H", "S", "M", "A" } do
				local _, tags = buildExplore(Runtime, regionId)
				for _, part in tags.AtlasSite or {} do
					local id = part:GetAttribute("AtlasId")
					recorded[id] = (recorded[id] or 0) + 1
				end
			end
			for _, district in Exploration.Districts do
				expect(`{district} {recorded[district]}`).toBe(`{district} 1`)
			end
		end)

		it("restricted sites are locked buildings with a Door and a Window; public ones are open", function()
			for _, regionId in { "H", "S", "M", "A" } do
				local root = buildExplore(Runtime, regionId)
				for _, model in root:GetChildren() do
					local siteId = model:GetAttribute("ExploreSiteId")
					if model:IsA("Model") and siteId then
						local site = Exploration.SiteById[siteId]
						local locked = site.access == "restricted" and site.host == nil
						expect(`{siteId} {model:GetAttribute("BuildingType") ~= nil}`).toBe(`{siteId} {locked}`)
						expect(`{siteId} {model:FindFirstChild("Door") ~= nil}`).toBe(`{siteId} {locked}`)
						expect(`{siteId} {model:FindFirstChild("Window") ~= nil}`).toBe(`{siteId} {locked}`)
						expect(model:FindFirstChild("Ladder") ~= nil).toBe(true) -- the rooftop is reachable
					end
				end
			end
		end)
	end)

	describe("0.47 D03 | planned sockets become physical", function()
		local planned: { [string]: { site: string, archetype: string, pool: string } } = {}
		local batch: { [string]: boolean } = {}
		for _, district in Exploration.Districts do
			batch[district] = true
		end
		local csv = fs.readFile("docs/audits/0.47/B/SOCKETS.csv")
		for line in string.gmatch(csv, "[^\n]+") do
			local cells = string.split(line, ",")
			if
				cells[1]
				and string.sub(cells[1], 1, 11) == "GDE.Socket."
				and string.find(line, ",PLANNED,", 1, true)
			then
				if batch[cells[4]] then
					planned[cells[1]] = { site = cells[5], archetype = cells[7], pool = cells[9] }
				end
			end
		end

		it("every PLANNED socket of the explored districts is placed once, at its planned site", function()
			local placed: { [string]: boolean } = {}
			local count = 0
			for _, site in Exploration.Sites do
				for _, socket in site.sockets do
					expect(placed[socket.id]).toBeNil()
					placed[socket.id] = true
					count += 1
					local row = planned[socket.id]
					expect(`{socket.id} {row ~= nil}`).toBe(`{socket.id} true`)
					expect(row.site).toBe(site.id)
					expect(row.archetype).toBe(socket.archetype)
				end
			end
			for id in planned do
				expect(`{id} {placed[id] == true}`).toBe(`{id} true`)
			end
			expect(count).toBe(967) -- D03 batch 409 + OB-D-01 558
		end)

		it("every new socket resolves its district pool and archetype; no id is already live", function()
			local live: { [string]: boolean } = {}
			for _, socket in Sockets.enumerate(Runtime) do
				live[socket.id] = true
			end
			for _, site in Exploration.Sites do
				for _, socket in site.sockets do
					local pool = LootTables.DistrictPools[socket.pool]
					local archetype = LootTables.SocketArchetypes[socket.archetype]
					expect(`{socket.id} {pool ~= nil} {archetype ~= nil}`).toBe(`{socket.id} true true`)
					expect(pool.district).toBe(site.district)
					expect(pool.kind).toBe(archetype.poolKind)
					expect(LootTables.Containers[archetype.containerType] ~= nil).toBe(true)
					expect(live[socket.id]).toBeNil()
				end
			end
		end)

		it("built sockets carry the LootService attributes; locked and host sockets sit behind a break-in", function()
			local total = 0
			for _, regionId in { "H", "S", "M", "A" } do
				local _, tags = buildExplore(Runtime, regionId)
				for _, part in tags.Container or {} do
					total += 1
					local id = part:GetAttribute("SocketId")
					local site = Exploration.SiteById[part:GetAttribute("ExploreSiteId")]
					local socket
					for _, s in site.sockets do
						if s.id == id then
							socket = s
						end
					end
					local archetype = LootTables.SocketArchetypes[socket.archetype]
					expect(part:GetAttribute("ContainerType")).toBe(archetype.containerType)
					expect(part:GetAttribute("AuthoredLootAccess")).toBe(archetype.access)
					expect(part:GetAttribute("DistrictLootPool")).toBe(socket.pool)
					expect(part:GetAttribute("RefillSeconds")).toBe(archetype.refillSeconds)
					expect(part:GetAttribute("DistrictId")).toBe(site.district)
					local building = part.Parent
					local behindBreakIn = building:IsA("Model") and building:GetAttribute("BuildingType") ~= nil
					expect(`{id} {behindBreakIn}`).toBe(`{id} {archetype.access == "restricted"}`)
					if site.host then
						expect(building.Name).toBe(site.host)
					end
				end
			end
			expect(total).toBe(967)
		end)

		it("pool items of the explored districts are live (not sourcePending) and the Grimoire counts them", function()
			local live: { [string]: boolean } = {}
			for _, district in Exploration.Districts do
				for _, kind in { "Trade", "Work", "Rare" } do
					for _, entry in DistrictPoolItems[`GDE.Pool.{district}.{kind}`] or {} do
						if Items[entry.id] and not entry.condition then
							live[entry.id] = true
						end
					end
				end
			end
			local n = 0
			for id in live do
				n += 1
				expect(`{id} {Items[id].sourcePending}`).toBe(`{id} nil`)
				expect(`{id} {Grimoire.ChapterOf[id] ~= nil}`).toBe(`{id} true`)
			end
			-- 153 (D03) + 207 (OB-D-01) newly live, 14 already live (C seams: vendor / cursed gear),
			-- + 17 field kit pool items (0.47 E closure OB-E-15 / OB-D-02)
			-- + 25 by the 0.47 E special loot (19 brooms + 6 pool appraisal lenses)
			-- + 22 named materials templated by 0.47 F items (tests/Items047F)
			-- + 128 curated furniture pieces of the district pools (0.47 F housing, tests/Housing047F)
			expect(n).toBeAtLeast(566) -- floor: content only becomes live (per-item checks above)
			-- every chapter size is its entry count (versioned denominator)
			for _, chapter in Grimoire.Chapters do
				expect(`{chapter.id} {#chapter.entries}`).toBe(`{chapter.id} {chapter.size}`)
			end
			expect(Grimoire.ById.Atlas.version).toBeAtLeast(3)
			-- v4 E seams (boss items), v5 OB-D-01, v6 brooms, v7 0.47 F recipes (crafted gear)
			expect(Grimoire.ById.Armory.version).toBeAtLeast(7)
			-- v8: the 0.47 E closure field kit (tests/ItemSeams047E); Artifacts v9: + E special loot
			-- Arcana v9: + 16 boss Witness Seals (tests/BossGear047)
			-- v10: 0.47 F items named materials; v11: 0.47 F recipes (crafted consumables)
			expect(Grimoire.ById.Arcana.version).toBeAtLeast(11)
			-- v10: OB-E-24 puzzle-cache relics; v11: 0.47 F curated furniture (tests/Housing047F)
			-- v12: 0.47 F recipes (crafted lenses / furniture, tests/Recipes047F)
			expect(Grimoire.ById.Artifacts.version).toBeAtLeast(12)
			-- the rest of the catalogue still waits for its source
			local pending = 0
			for _, t in Catalog do
				if t.sourcePending then
					pending += 1
					expect(live[t.id]).toBeNil()
				end
			end
			-- E seams: 5 caravan items sold; OB-D-01: 207 district-pool items at sockets (3 overlap);
			-- E closure OB-E-24: 7 puzzle-cache relics moved to Items/Special047
			expect(pending).toBeAtMost(61) -- ceiling: later chapters only give items sources
		end)
	end)

	describe("0.47 D03 | secrets, rites and lineage records", function()
		it("100 secrets are Atlas entries with a world route, three ordered steps at their sites", function()
			expect(#Exploration.Secrets).toBe(100)
			for _, secret in Exploration.Secrets do
				expect(Secrets.ById[secret.id] ~= nil).toBe(true)
				expect(Grimoire.ChapterOf[`Place:{secret.id}`]).toBe("Atlas")
				expect(#secret.steps).toBe(3)
				for i, step in secret.steps do
					local site = Exploration.SiteById[step.site]
					expect(site.district).toBe(secret.district)
					expect(step.kind).toBe(({ "examine", "rooftop", "compartment" })[i])
					local f = World.footprint(site)
					local near = step.at.X > f.minX - 4
						and step.at.X < f.maxX + 4
						and step.at.Z > f.minZ - 4
						and step.at.Z < f.maxZ + 4
					expect(`{secret.id}.{i} {near}`).toBe(`{secret.id}.{i} true`)
					-- rooftop steps are on the roof (size.Y + 1), the others on the ground
					expect(step.at.Y).toBe(if step.kind == "rooftop" then site.size.Y + 1 else 0)
				end
				local reward = Items[secret.reward]
				expect(`{secret.id} {reward ~= nil}`).toBe(`{secret.id} true`)
				expect(reward.sourcePending).toBeNil()
			end
		end)

		it("rites are Read Rune, Detect, Ground at their site; lineage inscriptions cover all 49 lineages", function()
			expect(#Exploration.Rites).toBe(40)
			for _, rite in Exploration.Rites do
				expect(Exploration.SecretById[rite.secret] ~= nil).toBe(true)
				expect(Runes.ById[rite.rune] ~= nil).toBe(true)
				expect(Strings.en[rite.clue] ~= nil).toBe(true)
				for i, fixture in rite.fixtures do
					expect(fixture.kind).toBe(ExploreRules.RiteKinds[i])
				end
			end
			local seen: { [string]: boolean } = {}
			for _, entry in Exploration.Lineage do
				seen[entry.lineage] = true
				local rune = Runes.ById[entry.rune]
				expect(rune.lineage).toBe(entry.lineage)
				expect(Strings.en[rune.title] ~= nil and Strings.en[rune.text] ~= nil).toBe(true)
				expect(Strings.en[`Explore.Lineage.{entry.lineage}`] ~= nil).toBe(true)
			end
			for _, lineage in Lineages.List do
				expect(`{lineage.id} {seen[lineage.id] == true}`).toBe(`{lineage.id} true`)
			end
			local specs = 0
			for _, regionId in { "H", "S", "M", "A" } do
				specs += #World.fixtureSpecs(regionId)
			end
			expect(specs).toBe(40 * 3 + 49)
		end)

		it("ordered steps: next advances, done is known, a skip resets; rites need the right spell", function()
			expect(select(1, ExploreRules.step(0, 1))).toBe("advance")
			expect(select(1, ExploreRules.step(1, 1))).toBe("known")
			expect(select(2, ExploreRules.step(1, 3))).toBe(0)
			expect(select(1, ExploreRules.rite(0, 1, "RuneRead"))).toBe("advance")
			expect(select(1, ExploreRules.rite(1, 2, "Ground"))).toBe("reset")
			expect(select(1, ExploreRules.rite(2, 3, "Ground"))).toBe("advance")
			expect(ExploreRules.parseRite("Rite:GDE.Ritual.H.D01:2")).toBe("GDE.Ritual.H.D01")
			expect(ReceiptLedger.validKey(ExploreRules.receiptKey("GDE.Secret.H.D01.1"))).toBe(true)
		end)

		it("the real ExplorationService grants a secret once per account, across Ascension", function()
			local net = Services.net()
			local markers: { any } = {}
			local secret = Exploration.SecretById["GDE.Secret.H.D01.1"]
			for i, step in secret.steps do
				local part = Roblox.Instance.new("Part")
				part.Name = `{secret.id}.step.{i}`
				part:SetAttribute("SecretId", secret.id)
				part:SetAttribute("Step", i)
				part:SetAttribute("StepKind", step.kind)
				table.insert(markers, part)
			end
			local engine = Services.engine(Runtime, {
				CollectionService = {
					GetTagged = function(_, tag)
						return if tag == "ExploreStep" then markers else {}
					end,
					GetInstanceAddedSignal = function()
						return Services.signal()
					end,
					AddTag = function() end,
				},
			})
			local handlers: { [any]: (any) -> () } = {}
			local Service =
				Services.load(Runtime, "ServerScriptService/Server/Services/Map/ExplorationService", engine, {
					Net = net,
					FeatureFlags = {
						isEnabled = function()
							return true
						end,
					},
					RateLimit = {
						new = function()
							return function()
								return true
							end
						end,
					},
					Prompts = {
						create = function(part)
							return { part = part }
						end,
						onTriggered = function(prompt, handler)
							handlers[prompt.part] = handler
						end,
					},
				})
			local data: any = {
				Receipts = {},
				Quests = {},
				Progress = { Atlas = {} },
				Stash = {},
				Grimoire = {},
				Unlocks = {},
			}
			-- 0.47 E special loot (FA-0.47-05): the artifacts are physical loot in the bag
			local delivered, unlocks, free, bag = 0, {}, 0, {}
			local usedCallback: any = nil
			local discoveredCallback: any = nil
			local credited: { string } = {}
			Service:Init({
				DataService = {
					GetData = function()
						return data
					end,
				},
				RaidService = {
					IsInRun = function()
						return true
					end,
				},
				ReceiptService = {
					Claim = function(_, _player, key, kind, apply)
						if ReceiptLedger.has(data.Receipts, key) then
							return "duplicate"
						end
						apply(data)
						ReceiptLedger.record(data.Receipts, key, kind, 1)
						return "committed"
					end,
				},
				InventoryService = {
					GetFreeBagSlots = function()
						return free
					end,
					CreateIntoBag = function(_, _player, id)
						delivered += 1
						table.insert(bag, { uid = `u{delivered}`, id = id })
						return true
					end,
				},
				AchievementService = {
					OnDiscovered = function(_, callback)
						discoveredCallback = callback
					end,
					Discover = function(_, _player, id)
						if data.Progress.Atlas[id] then
							return false
						end
						data.Progress.Atlas[id] = 1
						return true
					end,
				},
				UnlockService = {
					Grant = function(_, _player, id)
						unlocks[id] = true
						return true
					end,
				},
				FixtureService = {
					OnUsed = function(_, callback)
						usedCallback = callback
					end,
				},
				FactionService = {
					CreditDistrictVisit = function(_, _player, districtId)
						table.insert(credited, districtId)
					end,
				},
			})
			Service:Start()
			local player = Services.player(7, nil)
			local function trigger(step: number)
				handlers[markers[step]](player)
			end
			-- out of order: the trail resets, nothing is granted
			trigger(2)
			trigger(3)
			expect(delivered).toBe(0)
			-- the spell route: the district rite in order solves step 1
			local rite = Exploration.RiteById["GDE.Ritual.H.D01"]
			for index, kind in ExploreRules.RiteKinds do
				local part = Roblox.Instance.new("Part")
				part.Name = `Rite:{rite.id}:{index}`
				usedCallback(player, kind, part)
			end
			trigger(2)
			-- a full bag and no ground drop: nothing is committed, the last step stays
			trigger(3)
			expect(delivered).toBe(0)
			expect(data.Receipts[ExploreRules.receiptKey(secret.id)]).toBeNil()
			free = 10
			trigger(3)
			-- the secret's own artifact, then its relic (GDE.Flex.0141), into the bag
			local grants = SpecialLoot.secretGrants(secret.id, secret.reward)
			expect(table.concat(grants, ",")).toBe("GDE.Flex.0021,GDE.Flex.0141")
			expect(delivered).toBe(2)
			expect(bag[1].id).toBe(secret.reward)
			expect(bag[2].id).toBe("GDE.Flex.0141")
			expect(#data.Stash).toBe(0)
			expect(data.Receipts[ExploreRules.receiptKey(secret.id)] ~= nil).toBe(true)
			expect(data.Quests.ItemClaims[ExploreRules.claimKey(secret.id)]).toBe(true)
			expect(data.Progress.Atlas[secret.id] ~= nil).toBe(true)
			-- again (new server session, same account): already solved, nothing more
			for step = 1, 3 do
				trigger(step)
			end
			expect(delivered).toBe(2)
			-- Ascension keeps the receipt, the claim and the Atlas entry
			data.Gold, data.Packed, data.Equipped, data.Level, data.XP = 0, {}, {}, 100, 0
			data.House = { Tier = 0 }
			data.Ascension = { Rank = 0, Lineage = 0 }
			Ascension.apply(data, 1)
			expect(ExploreRules.solved(data, secret.id)).toBe(true)
			-- even with the receipt pruned, the durable claim stops a second grant
			data.Receipts = {}
			for step = 1, 3 do
				trigger(step)
			end
			expect(delivered).toBe(2)
			-- lineage: only a reader of that lineage gets the journal entry
			local inscription = Roblox.Instance.new("Part")
			inscription.Name = "Lineage:GDE.LineageLore.Ashborn"
			inscription:SetAttribute("Rune", "LineageAshborn")
			player:SetAttribute("Lineage", "Emberkin")
			usedCallback(player, "RuneRead", inscription)
			expect(unlocks.LineageLore_Ashborn).toBeNil()
			player:SetAttribute("Lineage", "Ashborn")
			usedCallback(player, "RuneRead", inscription)
			expect(unlocks.LineageLore_Ashborn).toBe(true)
			-- a recorded district (Atlas) is a faction visit; a secret is not
			discoveredCallback(player, "H.D01")
			discoveredCallback(player, secret.id)
			expect(table.concat(credited, ",")).toBe("H.D01")
		end)
	end)
end
