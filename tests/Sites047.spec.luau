--!strict
-- 0.47 E integration (SITES; OB-E-01 / 03 / 07 / 09, FA-0.47-02): every
-- regional Buildings_280 site is a built building (Config/Exploration047,
-- Util/ExploreWorld), every site Chapter E content names exists, and no
-- consumer substitutes a district point for a missing site
-- (docs/audits/0.47/E/SITES.md).

local fs = require("@lune/fs")
local Roblox = require("@lune/roblox")
local Services = require("./lib/Services")
local Sockets = require("./lib/Sockets")

type Box = { minX: number, maxX: number, minZ: number, maxZ: number }

-- Buildings_280 per site ordinal (identical for all 40 districts):
-- suggested_footprint_studs, placement.floor and the room ids.
local SPEC = {
	{ w = 36, d = 28, floor = 0, rooms = { "entry", "public_hall", "work", "storage", "balcony", "exit" } },
	{ w = 28, d = 24, floor = 0, rooms = { "entry", "work", "service_gallery", "storage", "cooling_niche", "exit" } },
	{
		w = 32,
		d = 30,
		floor = 0,
		rooms = { "entry", "archive", "work", "storage", "hidden_alcove", "reading_loft", "exit" },
	},
	{ w = 32, d = 26, floor = 0, rooms = { "entry", "shelter", "work", "storage", "open_court", "exit" } },
	{ w = 18, d = 24, floor = 1, rooms = { "entry", "stairs", "work", "lookout", "storage", "exit" } },
	{
		w = 44,
		d = 34,
		floor = -1,
		rooms = { "entry", "descent", "work", "branch_chamber", "storage", "retreat", "exit" },
	},
}

local function overlaps(a: Box, b: Box): boolean
	return a.minX < b.maxX and b.minX < a.maxX and a.minZ < b.maxZ and b.minZ < a.maxZ
end

local function inside(p: any, b: Box): boolean
	return p.X > b.minX and p.X < b.maxX and p.Z > b.minZ and p.Z < b.maxZ
end

local function sorted(list: { string }): string
	local copy = table.clone(list)
	table.sort(copy)
	return table.concat(copy, ",")
end

return function(Runtime: any, Test: any)
	local describe, it, expect = Test.describe, Test.it, Test.expect
	local Shared = "ReplicatedStorage/Shared/"
	local Server = "ServerScriptService/Server/"
	local Exploration = Runtime.require(Shared .. "Config/Exploration047")
	local Hazards = Runtime.require(Shared .. "Config/NaturalHazards047")
	local Enemies047 = Runtime.require(Shared .. "Config/Enemies047")
	local Events047 = Runtime.require(Shared .. "Config/Events047")
	local Bosses047 = Runtime.require(Shared .. "Config/Bosses047")
	local AuthoredCatalog = Runtime.require(Server .. "Util/AuthoredCatalog")
	local HazardRules = Runtime.require(Server .. "Util/HazardRules")
	local EnemyFamilies = Runtime.require(Server .. "Util/EnemyFamilies")

	local function engineWith(tags: { [string]: { any } }): any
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
		return env
	end
	local World = Runtime.loadFresh(Server .. "Util/ExploreWorld", engineWith({}))
	local Arena047 = Runtime.loadFresh(Server .. "Util/BossArena047", engineWith({}))

	-- the D03 batch (17 districts); 0.47 E OB-D-01 rebuilt its sites from the spec
	local batch: { [string]: boolean } = {}
	for _, district in { "H.D01", "H.D02", "H.D03", "H.D04", "H.D05", "H.D06", "H.D07", "H.D08", "H.D09", "H.D10" } do
		batch[district] = true
	end
	for _, district in { "S.D01", "S.D10", "M.D01", "M.D03", "M.D07", "A.D01", "A.D06" } do
		batch[district] = true
	end
	local function ordinal(site: any): number
		return assert(tonumber(string.match(site.id, "%.(%d)$")))
	end

	-- every GDE.Site.* that Chapter E content stands at
	local function eSites(): { [string]: string }
		local out: { [string]: string } = {}
		for _, c in Hazards.List do
			out[c.site] = `hazard {c.id}`
		end
		for _, enemy in Enemies047.List do
			out[enemy.habitat] = `enemy {enemy.id}`
		end
		for _, def in Events047.List do
			for _, phase in def.phases do
				out[phase.site] = `event {def.id}`
			end
		end
		for _, boss in Bosses047.List do
			out[boss.habitat] = `boss {boss.id}`
		end
		return out
	end

	describe("0.47 E SITES | all 240 regional Buildings_280 sites are built", function()
		it("every district of the four regions has its six sites (240); ids unique", function()
			local expected: { string } = {}
			for _, regionId in { "H", "S", "M", "A" } do
				for _, district in AuthoredCatalog.Regions[regionId].districts do
					table.insert(expected, district.id)
				end
			end
			expect(#expected).toBe(40)
			expect(sorted(Exploration.SiteDistricts)).toBe(sorted(expected))
			local seen: { [string]: boolean } = {}
			for _, district in expected do
				for i = 1, 6 do
					local id = `GDE.Site.{district}.{i}`
					expect(`{id} {Exploration.SiteById[id] ~= nil}`).toBe(`{id} true`)
				end
			end
			for _, site in Exploration.Sites do
				expect(seen[site.id]).toBeNil()
				seen[site.id] = true
			end
			expect(#Exploration.Sites).toBe(240)
		end)

		it("all 240 sites use the bible footprint, floor and rooms (the D03 batch too)", function()
			local count = 0
			for _, site in Exploration.Sites do
				local spec = SPEC[ordinal(site)]
				do
					count += 1
					expect(`{site.id} {site.size.X}x{site.size.Z}`).toBe(`{site.id} {spec.w}x{spec.d}`)
					expect(site.size.Y).toBe(if spec.floor == 1 then 2 * Exploration.Storey else Exploration.Storey)
					expect(`{site.id} {site.floor}`).toBe(`{site.id} {spec.floor}`)
					local ids: { string } = {}
					for _, room in site.rooms do
						table.insert(ids, room.id)
						-- each zone stays inside the walls, on its level
						local halfX, halfZ = site.size.X / 2 + 0.01, site.size.Z / 2 + 0.01
						expect(math.abs(room.at.X - site.at.X) + room.size.X / 2 <= halfX).toBe(true)
						expect(math.abs(room.at.Z - site.at.Z) + room.size.Z / 2 <= halfZ).toBe(true)
						local y = ({
							ground = 0.4,
							upper = Exploration.Storey + 0.5,
							basement = -Exploration.BasementDepth + 0.4,
							roof = site.size.Y + 1,
						})[room.level]
						expect(`{site.id} {room.id} {math.abs(room.at.Y - y) < 0.001}`).toBe(`{site.id} {room.id} true`)
					end
					expect(`{site.id} {sorted(ids)}`).toBe(`{site.id} {sorted(spec.rooms)}`)
				end
			end
			expect(count).toBe(240)
		end)

		it("every site Chapter E names (hazards, habitats, event phases, boss arenas) exists", function()
			local named = eSites()
			local total, outside = 0, 0
			for id, owner in named do
				total += 1
				if not batch[string.sub(id, 10, 14)] then
					outside += 1
				end
				expect(`{owner} {id} {Exploration.SiteById[id] ~= nil}`).toBe(`{owner} {id} true`)
			end
			expect(total).toBe(146)
			expect(outside).toBe(85)
		end)
	end)

	describe("0.47 E SITES | collision-safe and reachable", function()
		it("no site overlaps another site, AuthoredWorld or a Waygate / spawn of its region", function()
			for _, regionId in { "S", "M", "A" } do
				local mine: { { id: string, box: Box } } = {}
				for _, site in Exploration.Sites do
					if site.region == regionId then
						table.insert(mine, { id = site.id, box = World.footprint(site) })
					end
				end
				for i, a in mine do
					for j = i + 1, #mine do
						if overlaps(a.box, mine[j].box) then
							expect(`{a.id} overlaps {mine[j].id}`).toBe("")
						end
					end
				end
				local built = Runtime.loadFresh(Server .. "Util/AuthoredWorld", engineWith({})).region(regionId)
				for _, part in built.root:GetDescendants() do
					if part:IsA("BasePart") and part.Name ~= "District" then
						local box = World.aabb(part.CFrame, part.Size.X, part.Size.Z) -- roads are rotated
						for _, a in mine do
							if overlaps(a.box, box) then
								expect(`{a.id} overlaps {part.Name}`).toBe("")
							end
						end
					end
				end
				for _, gate in built.gates do
					for _, a in mine do
						expect(inside(gate.at, a.box)).toBe(false)
					end
				end
				for _, spawn in built.spawns do
					for _, a in mine do
						expect(inside(spawn, a.box)).toBe(false)
					end
				end
			end
		end)

		it("each new annex joins its own district cell edge and no other district's cell", function()
			local cells: { Box } = {}
			for _, regionId in { "S", "M", "A" } do
				for _, district in AuthoredCatalog.Regions[regionId].districts do
					local cx, cz = district.grid[1] * 160, district.grid[2] * 160
					table.insert(cells, { minX = cx - 80, maxX = cx + 80, minZ = cz - 80, maxZ = cz + 80 })
				end
			end
			for _, annex in Exploration.Annexes do
				local box = {
					minX = annex.at.X - annex.size.X / 2,
					maxX = annex.at.X + annex.size.X / 2,
					minZ = annex.at.Z - annex.size.Z / 2,
					maxZ = annex.at.Z + annex.size.Z / 2,
				}
				for _, cell in cells do
					expect(overlaps(box, cell)).toBe(false)
				end
				for _, other in Exploration.Annexes do
					if other ~= annex and string.sub(other.district, 1, 1) == string.sub(annex.district, 1, 1) then
						local o = {
							minX = other.at.X - other.size.X / 2,
							maxX = other.at.X + other.size.X / 2,
							minZ = other.at.Z - other.size.Z / 2,
							maxZ = other.at.Z + other.size.Z / 2,
						}
						expect(`{annex.district} x {other.district} {overlaps(box, o)}`).toBe(
							`{annex.district} x {other.district} false`
						)
					end
				end
			end
		end)

		it("each site's entry stands on open annex ground outside every building", function()
			local annexOf: { [string]: any } = {}
			for _, annex in Exploration.Annexes do
				annexOf[annex.district] = annex
			end
			for _, site in Exploration.Sites do
				if site.region ~= "H" then
					local entry = World.siteAnchors(site)[1]
					expect(entry.id).toBe(site.id .. ".entry")
					local at = entry.at.Position
					local onGround = false
					for _, piece in World.annexPieces(annexOf[site.district]) do
						onGround = onGround or inside(at, piece)
					end
					expect(`{site.id} {onGround}`).toBe(`{site.id} true`)
					for _, other in Exploration.Sites do
						if other.region == site.region then
							expect(`{site.id} in {other.id} {inside(at, World.footprint(other))}`).toBe(
								`{site.id} in {other.id} false`
							)
						end
					end
				end
			end
		end)

		it("a basement site's annex is cut open exactly over its walls", function()
			for _, annex in Exploration.Annexes do
				local pieces = World.annexPieces(annex)
				local area = 0
				for _, piece in pieces do
					area += (piece.maxX - piece.minX) * (piece.maxZ - piece.minZ)
					for _, other in pieces do
						if other ~= piece then
							expect(overlaps(piece, other)).toBe(false)
						end
					end
				end
				local holes = 0
				for _, site in Exploration.Sites do
					if site.district == annex.district and site.floor == -1 and #site.rooms > 0 then
						local w = World.walls(site)
						holes += (w.maxX - w.minX) * (w.maxZ - w.minZ)
					end
				end
				expect(math.abs(area + holes - annex.size.X * annex.size.Z) < 0.01).toBe(true)
			end
		end)

		it("a boss arena in front of its habitat site keeps its pads clear of every building", function()
			local legacy = Sockets.legacyFootprints(Runtime)
			for _, boss in Bosses047.List do
				local at = assert(Arena047.habitatPosition(boss))
				local site = Exploration.SiteById[boss.habitat]
				local buildings: { { id: string, box: Box } } = {}
				for _, other in Exploration.Sites do
					if other.region == site.region then
						table.insert(buildings, { id = other.id, box = World.footprint(other) })
					end
				end
				if site.region == "H" then -- and the retained Hollowmere buildings
					for _, f in legacy do
						table.insert(buildings, { id = f.name, box = f })
					end
				end
				for _, other in buildings do
					local f = other.box
					local dx = math.max(f.minX - at.X, 0, at.X - f.maxX)
					local dz = math.max(f.minZ - at.Z, 0, at.Z - f.maxZ)
					-- 24 = the outermost phase pad ring (BossArena047)
					expect(`{boss.id} {other.id} {math.sqrt(dx * dx + dz * dz) >= 24}`).toBe(
						`{boss.id} {other.id} true`
					)
				end
			end
		end)
	end)

	describe("0.47 E SITES | the builder makes real buildings from the spec", function()
		it("floors, stairs, descent, back exit, locks and room zones", function()
			for _, regionId in { "H", "S", "M", "A" } do
				local tags: { [string]: { any } } = { Building = {} }
				for _, name in { "Mill Basement", "The Crypt", "Manor Vault" } do -- retained hosts (B02)
					local host = Roblox.Instance.new("Model")
					host.Name = name
					table.insert(tags.Building, host)
				end
				local root = Runtime.loadFresh(Server .. "Util/ExploreWorld", engineWith(tags)).region(regionId)
				local models = 0
				for _, model in root:GetChildren() do
					local site = Exploration.SiteById[model:GetAttribute("ExploreSiteId") or ""]
					if model:IsA("Model") and site then
						models += 1
						-- a host site's sockets stand in its retained host building (B02)
						local locked = site.access == "restricted" and site.host == nil
						expect(model:FindFirstChild("Ladder") ~= nil).toBe(true)
						expect(model:FindFirstChild("FrontLintel") ~= nil).toBe(true)
						expect(`{site.id} {model:FindFirstChild("BackLintel") ~= nil}`).toBe(`{site.id} {not locked}`)
						expect(`{site.id} {model:FindFirstChild("Door") ~= nil}`).toBe(`{site.id} {locked}`)
						expect(`{site.id} {model:FindFirstChild("Window") ~= nil}`).toBe(`{site.id} {locked}`)
						expect(model:GetAttribute("BuildingType") ~= nil).toBe(locked)
						expect(model:FindFirstChild("Stairs") ~= nil).toBe(site.floor == 1)
						expect(model:FindFirstChild("UpperFloor") ~= nil).toBe(site.floor == 1)
						expect(model:FindFirstChild("Descent") ~= nil).toBe(site.floor == -1)
						expect(model:FindFirstChild("Gallery") ~= nil).toBe(site.floor == -1)
						if site.floor == -1 then
							local floor = model:FindFirstChild("Floor") :: any
							expect(floor.CFrame.Position.Y < -Exploration.BasementDepth + 1).toBe(true)
						end
						local rooms: { string } = {}
						for _, part in model:GetChildren() do
							if part.Name == "Room" then
								expect(part.CanCollide).toBe(false) -- zones never block the way
								table.insert(rooms, part:GetAttribute("RoomId"))
							end
						end
						expect(sorted(rooms)).toBe(sorted(SPEC[ordinal(site)].rooms))
					end
				end
				expect(models).toBe(60)
			end
		end)
	end)

	describe("0.47 E SITES | no placement fallback (FA-0.47-02)", function()
		it("hazards anchor only at their site or its entry", function()
			for _, c in Hazards.List do
				expect(table.concat(HazardRules.anchorIds(c), ",")).toBe(`{c.site},{c.site}.entry`)
			end
		end)

		it("enemies, bosses and event phases resolve nothing without their site", function()
			expect(EnemyFamilies.spawnPoint(nil)).toBeNil()
			local fake = table.clone(Bosses047.List[1])
			fake.habitat = "GDE.Site.S.D99.1"
			expect(Arena047.habitatPosition(fake)).toBeNil()
			-- the arena is only placed where the sites are built (flag off here)
			expect(Arena047.arenaPosition(Bosses047.List[1])).toBeNil()
			local field = fs.readFile("src/server/Util/DistrictEventField047.luau")
			local body = assert(string.match(field, "function Field%.sitePosition.-\nend"))
			expect(string.find(body, "anchorAt(id)", 1, true) ~= nil).toBe(true)
			for _, banned in { ".route", "SiteRing", "SiteById", "ground(" } do
				expect(`sitePosition {banned} {string.find(body, banned, 1, true) ~= nil}`).toBe(
					`sitePosition {banned} false`
				)
			end
			local ids = assert(string.match(field, "function Field%.siteAnchorIds.-\nend"))
			expect(string.find(ids, '{ siteId .. ".entry", siteId }', 1, true) ~= nil).toBe(true)
		end)

		it("no district-center or route substitute remains in the four consumers or their config", function()
			local checks = {
				{ "src/server/Util/HazardRules.luau", "function HazardRules%.anchorIds.-\nend", ".route" },
				{ "src/server/Util/EnemyFamilies.luau", "function EnemyFamilies%.spawnPoint.-\nend", "district" },
				{ "src/server/Util/BossArena047.luau", "function Arena%.habitatPosition.-\nend", "districtCenter" },
				{ "src/server/Util/BossArena047.luau", "function Arena%.arenaPosition.-\nend", "districtCenter" },
			}
			for _, check in checks do
				local body = assert(string.match(fs.readFile(check[1]), check[2]), check[2])
				expect(`{check[2]} {string.find(body, check[3], 1, true) ~= nil}`).toBe(`{check[2]} false`)
			end
			local ai = fs.readFile("src/server/Services/Map/AIService.luau")
			expect(string.find(ai, "EnemyFamilies.spawnPoint(site)", 1, true) ~= nil).toBe(true)
			expect(Enemies047.DistrictOffset).toBeNil()
			expect(Bosses047.ArenaOffset).toBeNil()
			expect(Runtime.require(Shared .. "Config/World").DistrictEvents.SiteRing).toBeNil()
		end)
	end)
end
