--!strict
-- 0.47 E OB-D-01 (FA-0.47-02 / FA-0.47-03): the Chapter D world of all 40
-- districts. The 102 D03 batch sites are rebuilt from their Buildings_280
-- spec, and the 23 S / M / A districts outside the batch get their planned
-- sockets, secrets, rites and district record stones through the same
-- generator (tools/audit/explore047.py -> Config/Exploration047, built by
-- Util/ExploreWorld). docs/audits/0.47/D/EXPLORE.md, E/SITES.md.

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")

type Box = { minX: number, maxX: number, minZ: number, maxZ: number }

-- Buildings_280 per site ordinal (identical in all 40 districts): footprint,
-- floor and the runtime access of the bible access (D03 convention).
local SPEC = {
	{ w = 36, d = 28, floor = 0, access = "public" },
	{ w = 28, d = 24, floor = 0, access = "public" },
	{ w = 32, d = 30, floor = 0, access = "commission" },
	{ w = 32, d = 26, floor = 0, access = "public" },
	{ w = 18, d = 24, floor = 1, access = "route" },
	{ w = 44, d = 34, floor = -1, access = "restricted" },
}
local HOSTS = { "Mill Basement", "The Crypt", "Manor Vault" }
-- the 23 districts 0.47 E OB-D-01 explores (outside the D03 batch)
local NEW = {
	"S.D02",
	"S.D03",
	"S.D04",
	"S.D05",
	"S.D06",
	"S.D07",
	"S.D08",
	"S.D09",
	"M.D02",
	"M.D04",
	"M.D05",
	"M.D06",
	"M.D08",
	"M.D09",
	"M.D10",
	"A.D02",
	"A.D03",
	"A.D04",
	"A.D05",
	"A.D07",
	"A.D08",
	"A.D09",
	"A.D10",
}

local function overlaps(a: Box, b: Box): boolean
	return a.minX < b.maxX and b.minX < a.maxX and a.minZ < b.maxZ and b.minZ < a.maxZ
end

local function around(p: any, hx: number, hz: number): Box
	return { minX = p.X - hx, maxX = p.X + hx, minZ = p.Z - hz, maxZ = p.Z + hz }
end

local function inside(p: any, b: Box): boolean
	return p.X > b.minX and p.X < b.maxX and p.Z > b.minZ and p.Z < b.maxZ
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Secrets = Runtime.require(Shared .. "Config/Secrets")
	local Runes = Runtime.require(Shared .. "Config/Runes")
	local Strings = Runtime.require(Shared .. "Config/Strings")
	local Grimoire = Runtime.require(Shared .. "Config/Grimoire")
	local Items = Runtime.require(Shared .. "Config/Items")
	local DistrictPoolItems = Runtime.require(Shared .. "Config/DistrictPoolItems")
	local ExploreRules = Runtime.require(Shared .. "Util/ExploreRules")

	local function load(tags: { [string]: { any } }): any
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
		return Runtime.loadFresh("ServerScriptService/Server/Util/ExploreWorld", env)
	end
	local World = load({})

	-- one region built by the real builder (retained host buildings stand in)
	local function build(regionId: string): (any, { [string]: { any } })
		local tags: { [string]: { any } } = { Building = {} }
		for _, name in HOSTS do
			local host = Roblox.Instance.new("Model")
			host.Name = name
			table.insert(tags.Building, host)
		end
		return load(tags).region(regionId), tags
	end

	local explored: { [string]: boolean } = {}
	for _, district in Exploration.Districts do
		explored[district] = true
	end
	local function ordinal(id: string): number
		return assert(tonumber(string.match(id, "%.(%d)$")))
	end
	local function room(site: any, id: string): any
		for _, r in site.rooms do
			if r.id == id then
				return r
			end
		end
		return nil
	end
	local function roomBox(r: any): Box
		return around(r.at, r.size.X / 2 + 0.01, r.size.Z / 2 + 0.01)
	end

	describe("0.47 E OB-D-01 | every site is built from its Buildings_280 spec", function()
		it("all 40 districts are explored, the 23 new ones included", function()
			expect(#Exploration.Districts).toBe(40)
			expect(#Exploration.SiteDistricts).toBe(40)
			for _, district in NEW do
				expect(`{district} {explored[district] == true}`).toBe(`{district} true`)
			end
		end)

		it("all 240 sites match their spec: footprint, floor, rooms on their level, access", function()
			for _, site in Exploration.Sites do
				local spec = SPEC[ordinal(site.id)]
				expect(`{site.id} {site.size.X}x{site.size.Z} {site.floor} {site.access}`).toBe(
					`{site.id} {spec.w}x{spec.d} {spec.floor} {spec.access}`
				)
				expect(#site.rooms >= 6).toBe(true)
				for _, r in { "entry", "work", "storage", "exit" } do
					expect(`{site.id} {r} {room(site, r) ~= nil}`).toBe(`{site.id} {r} true`)
				end
			end
		end)

		it(
			"restricted sites are locked buildings (break-in flow); hosts keep theirs in the retained building",
			function()
				local locked, hosts = 0, 0
				for _, regionId in { "H", "S", "M", "A" } do
					local root = build(regionId)
					for _, model in root:GetChildren() do
						local site = Exploration.SiteById[model:GetAttribute("ExploreSiteId") or ""]
						if model:IsA("Model") and site then
							local isLocked = site.access == "restricted" and site.host == nil
							expect(`{site.id} {model:GetAttribute("BuildingType") ~= nil}`).toBe(`{site.id} {isLocked}`)
							expect(`{site.id} {model:FindFirstChild("Door") ~= nil}`).toBe(`{site.id} {isLocked}`)
							if isLocked then
								locked += 1
							elseif site.host then
								hosts += 1
							end
						end
					end
				end
				expect(locked).toBe(37)
				expect(hosts).toBe(3)
			end
		)

		it("Hollowmere basements are cut into the terrain, exactly over their walls", function()
			local cuts = World.terrainCuts("H")
			local expected = 0
			for _, site in Exploration.Sites do
				if site.region == "H" and site.floor == -1 then
					expected += 1
				end
			end
			expect(expected).toBe(10)
			expect(#cuts).toBe(expected)
			for _, cut in cuts do
				expect(cut.cframe.Position.Y - cut.size.Y / 2 < -Exploration.BasementDepth).toBe(true)
				expect(cut.cframe.Position.Y + cut.size.Y / 2 > 0).toBe(true)
			end
			for _, regionId in { "S", "M", "A" } do
				expect(#World.terrainCuts(regionId)).toBe(0) -- annex ground is cut by annexPieces
			end
			local builder = fs.readFile("src/server/Services/Map/MapBuilderService.luau")
			expect(string.find(builder, "ExploreWorld.terrainCuts(region.id)", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("0.47 E OB-D-01 | the 23 districts' content is placed (none pending)", function()
		it("socket counts per district and per site match the B02 plan (PLANNED rows)", function()
			local planned: { [string]: number } = {}
			local plannedSite: { [string]: number } = {}
			local total = 0
			for line in string.gmatch(fs.readFile("docs/audits/0.47/B/SOCKETS.csv"), "[^\n]+") do
				local cells = string.split(line, ",")
				if string.sub(cells[1], 1, 11) == "GDE.Socket." and string.find(line, ",PLANNED,", 1, true) then
					planned[cells[4]] = (planned[cells[4]] or 0) + 1
					plannedSite[cells[5]] = (plannedSite[cells[5]] or 0) + 1
					total += 1
				end
			end
			expect(total).toBe(967)
			local placed: { [string]: number } = {}
			for _, site in Exploration.Sites do
				placed[site.district] = (placed[site.district] or 0) + #site.sockets
				expect(`{site.id} {#site.sockets}`).toBe(`{site.id} {plannedSite[site.id] or 0}`)
			end
			local new = 0
			for district, n in planned do
				expect(`{district} {placed[district]}`).toBe(`{district} {n}`)
			end
			for _, district in NEW do
				new += placed[district]
			end
			expect(new).toBe(558)
		end)

		it("every secret and rite of the 40 districts is bound at a built site", function()
			local secrets, rites = {}, {}
			for _, secret in Exploration.Secrets do
				secrets[secret.district] = (secrets[secret.district] or 0) + 1
				expect(Secrets.ById[secret.id] ~= nil).toBe(true)
				expect(Grimoire.ChapterOf[`Place:{secret.id}`]).toBe("Atlas")
				expect(Items[secret.reward] ~= nil and Items[secret.reward].sourcePending == nil).toBe(true)
				for _, step in secret.steps do
					local site = Exploration.SiteById[step.site]
					expect(`{secret.id} {site ~= nil and site.district == secret.district}`).toBe(`{secret.id} true`)
				end
			end
			for _, district in Exploration.Districts do
				-- Secrets_120: 3 secrets in odd districts, 2 in even ones (GDE.Secret.<d>.<n>)
				local n = if tonumber(string.sub(district, -2)) % 2 == 1 then 3 else 2
				expect(`{district} {secrets[district]}`).toBe(`{district} {n}`)
				for i = 1, n do
					expect(Exploration.SecretById[`GDE.Secret.{district}.{i}`] ~= nil).toBe(true)
				end
				-- Rituals_40: one rite per district, at its site 2, solving step 1 of a district secret
				local rite = Exploration.RiteById[`GDE.Ritual.{district}`]
				expect(`{district} {rite ~= nil}`).toBe(`{district} true`)
				rites[district] = true
				expect(rite.site).toBe(`GDE.Site.{district}.2`)
				expect(Exploration.SecretById[rite.secret].district).toBe(district)
				expect(Runes.ById[rite.rune] ~= nil and Strings.en[rite.clue] ~= nil).toBe(true)
				for i, fixture in rite.fixtures do
					expect(fixture.kind).toBe(ExploreRules.RiteKinds[i])
				end
			end
			expect(#Exploration.Secrets).toBe(100)
			expect(#Exploration.Rites).toBe(40)
		end)

		it("the built regions carry every step marker, socket, rite fixture and record stone", function()
			local steps, containers, records, fixtures = 0, 0, {}, 0
			for _, regionId in { "H", "S", "M", "A" } do
				local _, tags = build(regionId)
				for _, marker in tags.ExploreStep or {} do
					local secret = Exploration.SecretById[marker:GetAttribute("SecretId")]
					expect(secret.steps[marker:GetAttribute("Step")].kind).toBe(marker:GetAttribute("StepKind"))
					steps += 1
				end
				containers += #(tags.Container or {})
				for _, stone in tags.AtlasSite or {} do
					records[stone:GetAttribute("AtlasId")] = (records[stone:GetAttribute("AtlasId")] or 0) + 1
				end
				fixtures += #World.fixtureSpecs(regionId)
			end
			expect(steps).toBe(300)
			expect(containers).toBe(967)
			expect(fixtures).toBe(40 * 3 + 49)
			for _, district in Exploration.Districts do
				expect(`{district} {records[district]}`).toBe(`{district} 1`)
			end
		end)

		it("the district pool items of the 23 districts are live and counted by the Grimoire", function()
			for _, district in NEW do
				for _, kind in { "Trade", "Work", "Rare" } do
					for _, entry in DistrictPoolItems[`GDE.Pool.{district}.{kind}`] or {} do
						if Items[entry.id] and not entry.condition then
							expect(`{entry.id} {Items[entry.id].sourcePending}`).toBe(`{entry.id} nil`)
							expect(Grimoire.ChapterOf[entry.id] ~= nil).toBe(true)
						end
					end
				end
			end
			expect(Grimoire.ById.Atlas.size).toBeAtLeast(106)
			for _, chapter in Grimoire.Chapters do
				expect(`{chapter.id} {#chapter.entries}`).toBe(`{chapter.id} {chapter.size}`)
			end
		end)
	end)

	describe("0.47 E OB-D-01 | content stands in the right room and nothing overlaps", function()
		it("sockets stand in their storage room, on its level, apart from each other", function()
			for _, site in Exploration.Sites do
				if site.host then
					continue -- B02: inside the retained host building
				end
				local storage = room(site, "storage")
				local boxes: { Box } = {}
				for _, socket in site.sockets do
					local box = around(socket.at, 1.5, 1) -- the 3 x 2 x 2 chest
					local zone = roomBox(storage)
					local within = box.minX >= zone.minX - 0.01
						and box.maxX <= zone.maxX + 0.01
						and box.minZ >= zone.minZ - 0.01
						and box.maxZ <= zone.maxZ + 0.01
					expect(`{socket.id} {within}`).toBe(`{socket.id} true`)
					expect(math.abs(socket.at.Y - storage.at.Y) < 0.001).toBe(true)
					for _, other in boxes do
						expect(overlaps(box, other)).toBe(false)
					end
					table.insert(boxes, box)
				end
			end
		end)

		it(
			"rite fixtures stand in their work room; lineage plaques and record stones outside every building",
			function()
				for _, rite in Exploration.Rites do
					local site = Exploration.SiteById[rite.site]
					local zone = roomBox(room(site, "work"))
					for _, fixture in rite.fixtures do
						expect(`{rite.id} {inside(fixture.at, zone)}`).toBe(`{rite.id} true`)
					end
				end
				local outside: { { id: string, at: any, region: string } } = {}
				for _, entry in Exploration.Lineage do
					table.insert(
						outside,
						{ id = entry.id, at = entry.at, region = Exploration.SiteById[entry.site].region }
					)
				end
				for _, regionId in { "H", "S", "M", "A" } do
					local root = build(regionId)
					for _, part in root:GetChildren() do
						if part.Name == "District record" then
							table.insert(outside, {
								id = `record {part:GetAttribute("AtlasId")}`,
								at = part.CFrame.Position,
								region = regionId,
							})
						end
					end
				end
				expect(#outside).toBe(49 + 40)
				for _, item in outside do
					for _, site in Exploration.Sites do
						if site.region == item.region then
							expect(`{item.id} in {site.id} {inside(item.at, World.walls(site))}`).toBe(
								`{item.id} in {site.id} false`
							)
						end
					end
				end
			end
		)

		it("secret markers: ground ones outside every building, rooftop ones on their roof, none on another", function()
			local byRegion: { [string]: { { id: string, box: Box } } } = {}
			for _, secret in Exploration.Secrets do
				for i, step in secret.steps do
					local site = Exploration.SiteById[step.site]
					local box = around(step.at, 1, 1)
					local id = `{secret.id}.step.{i}`
					if step.kind == "rooftop" then
						local roof = World.walls(site)
						expect(`{id} {inside(step.at, roof)}`).toBe(`{id} true`)
						expect(step.at.Y).toBe(site.size.Y + 1)
					else
						for _, other in Exploration.Sites do
							if other.region == site.region then
								expect(`{id} in {other.id} {overlaps(box, World.walls(other))}`).toBe(
									`{id} in {other.id} false`
								)
							end
						end
					end
					byRegion[site.region] = byRegion[site.region] or {}
					for _, other in byRegion[site.region] do
						if overlaps(box, other.box) then
							expect(`{id} overlaps {other.id}`).toBe("")
						end
					end
					table.insert(byRegion[site.region], { id = id, box = box })
				end
			end
		end)
	end)
end
