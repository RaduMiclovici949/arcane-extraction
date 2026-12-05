--!strict
-- Geometry and physical bindings for the authored world. Stable identities
-- always come from the catalog; offsets only choose model transforms.
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Build = require(script.Parent.Build)
local Catalog = require(script.Parent.AuthoredCatalog)
local Regions = require(Shared.Config.Regions)
local Crafting = require(Shared.Config.Crafting)
local World = {}
local encounterSites: { [string]: any } = {}
local securedProofs: { [string]: string } = {
	["H.D02.goal.MAIN.008.concealed_shift_log"] = "Sealed records office",
	["S.D07.goal.MAIN.016.hand_tunnel"] = "Bonded tunnel store",
	["A.D04.goal.MAIN.032.causeway_service"] = "Restricted causeway service room",
}
for _, def in Catalog.Quests do
	for _, req in def.objective.requirements do
		if req.encounterId and Catalog.QuestEncounters[req.encounterId] then
			encounterSites[req.anchorId] = { encounter = req.encounterId, quest = def.id, requirement = req.id }
		end
	end
end

local CELL = 160
local ROAD = 12
local GROUND = Color3.fromRGB(105, 124, 96)
local STONE = Color3.fromRGB(145, 138, 126)
local WALL = Color3.fromRGB(175, 171, 160)
local WOOD = Color3.fromRGB(123, 92, 63)
local PAPER = Color3.fromRGB(235, 225, 190)

-- Use the inherited combat state machine for each authored role.
local enemyTypes: { [string]: string } = {
	ambush = "Bandit",
	patrol = "ManorGuard",
	pressure = "BanditBrute",
	caster = "SwampWitch",
	armor = "MineGolem",
	control = "GuardHound",
	flee = "GoldenGoblin",
	elite = "BanditChief",
}

World.enemyTypes = table.freeze(enemyTypes)

-- Existing container tables (Config/LootTables) used for authored sockets,
-- by catalog access level. 0.46 (audit F-01/F-10): one type per access left
-- whole themes (Inn, Market, Chapel, Crypt, Cursed, Treasure, Witch, Mine,
-- Bandit) unreachable outside the legacy Hollowmere buildings. A socket takes
-- the type at its position in the district (stable: same socket, same type).
local containerTypes: { [string]: { string } } = {
	public = { "SupplyCrate", "Cupboard", "Wardrobe", "MarketCounter", "InnRoom", "OfferingBox" },
	["permit or public commission"] = {
		"BarnCrate",
		"WarehouseCrate",
		"ApothecaryShelf",
		"Bookshelf",
		"OreCart",
		"GrainSack",
	},
	guarded = { "HouseChest", "Lockbox", "Sarcophagus", "WitchShelf", "SmugglersLockbox", "ChapelReliquary" },
	restricted = { "StudyDesk", "Safe", "VaultSafe", "ManorStudy", "ForemansDesk" },
}
for _, list in containerTypes do
	table.freeze(list)
end
World.containerTypes = table.freeze(containerTypes)
-- socket id -> container type for one region: each access level cycles
-- through its list in catalog order across the whole region, so every type
-- appears in every region (a district has only 1-6 sockets per access).
function World.containerTypesFor(regionId: string): { [string]: string }
	local result: { [string]: string } = {}
	local seen: { [string]: number } = {}
	for _, district in assert(Catalog.Regions[regionId], "Unknown authored region").districts do
		for _, socket in district.containers do
			local list = containerTypes[socket.access]
			if list and not socket.reuseBaseline then
				seen[socket.access] = (seen[socket.access] or 0) + 1
				result[socket.id] = list[(seen[socket.access] - 1) % #list + 1]
			end
		end
	end
	return result
end

-- The retained Hollowmere layout has absolute positions of its own.
local hollowmere: { [string]: Vector3 } = {
	["H.D01"] = Vector3.new(0, 0, 25),
	["H.D02"] = Vector3.new(24, 0, -24),
	["H.D03"] = Vector3.new(-86, 0, 180),
	["H.D04"] = Vector3.new(170, 0, 109),
	["H.D05"] = Vector3.new(311, 0, -170),
	["H.D06"] = Vector3.new(-21, 0, -40),
	["H.D07"] = Vector3.new(99, 0, -112),
	["H.D08"] = Vector3.new(145, 0, -178),
	["H.D09"] = Vector3.new(-201, 0, 215),
	["H.D10"] = Vector3.new(-310, 0, -262),
}
-- 0.47 B02: where the overlay lays out a district's sockets and storehouse
-- when the district center would put them inside a retained building
-- (tests/Loot047.spec "never walled into a building"). Default: the center.
local hollowmereYards: { [string]: Vector3 } = {
	["H.D05"] = Vector3.new(340, 0, -176), -- clear of the Fish Market and the Harbor Office
	["H.D08"] = Vector3.new(190, 0, -178), -- clear of the Chapel and its bell tower
}
local hollowmereGates: { [string]: Vector3 } = {
	["H.G2"] = Vector3.new(23, 0, -17),
	["H.G4"] = Vector3.new(106, 0, -116),
	["H.G5"] = Vector3.new(-312, 0, -263),
	["H.G7"] = Vector3.new(158, 0, -185),
}

local function makePart(parent: Instance, name: string, at: Vector3, size: Vector3, color: Color3): Part
	return Build.part(parent, name, size, CFrame.new(at), color)
end

-- 0.49 CH05 F15: a place name stands on a short wooden signpost (a
-- physical cue) and its small label reads only near it (Build.sign rule);
-- the map and the Guide name the place from afar (AtlasSite).
local function label(parent: Instance, name: string, at: Vector3, text: string): Part
	local base = at.Y - 0.5
	local part = makePart(parent, name, Vector3.new(at.X, base + 2, at.Z), Vector3.new(0.5, 4, 0.5), WOOD)
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local board = makePart(part, "Board", Vector3.new(at.X, base + 3.4, at.Z), Vector3.new(2.6, 1, 0.2), WOOD)
	board.CanCollide, board.CanQuery, board.CanTouch = false, false, false
	Build.sign(part, text, Color3.new(1, 1, 1), { maxDistance = 40 })
	return part
end

-- 0.49 CH05 F12: the permit desk is a physical desk with an open ledger, no
-- floating advert; its prompt (LootService) says what a permit opens and
-- what it costs, and a sealed crate's refusal says where to get one.
local function permitDesk(parent: Instance, district: any, at: Vector3): Part
	local base = at.Y - 1
	local desk = makePart(parent, "Loot permit desk", Vector3.new(at.X, base + 1.5, at.Z), Vector3.new(4, 3, 2), WOOD)
	desk.CanCollide, desk.CanQuery, desk.CanTouch = false, false, false
	local ledger = makePart(desk, "Ledger", Vector3.new(at.X, base + 3.1, at.Z), Vector3.new(2, 0.2, 1.4), PAPER)
	ledger.CanCollide, ledger.CanQuery, ledger.CanTouch = false, false, false
	local seal = makePart(
		desk,
		"PermitSeal",
		Vector3.new(at.X, base + 3.25, at.Z),
		Vector3.new(0.6, 0.1, 0.6),
		Build.PERMIT_SEAL
	)
	seal.CanCollide, seal.CanQuery, seal.CanTouch = false, false, false
	desk:SetAttribute("DistrictId", district.id)
	desk:SetAttribute("DistrictName", district.name)
	CollectionService:AddTag(desk, "DistrictPermitDesk")
	return desk
end

local function road(parent: Instance, a: Vector3, b: Vector3)
	local mid = (a + b) / 2
	Build.part(parent, "Road", Vector3.new(ROAD, 0.2, (b - a).Magnitude + ROAD), CFrame.lookAt(mid, b), STONE)
end

local function room(parent: Instance, name: string, at: Vector3, locked: boolean): Model
	local model = Instance.new("Model")
	model.Name = name
	if locked then
		model:SetAttribute("BuildingType", "Cottage")
	end
	makePart(model, "Floor", at - Vector3.new(0, 0.25, 0), Vector3.new(30, 0.5, 28), STONE)
	makePart(model, "Roof", at + Vector3.new(0, 10.5, 0), Vector3.new(31, 1, 29), WOOD)
	for _, side in { -1, 1 } do
		makePart(model, "Wall", at + Vector3.new(side * 15, 5, 0), Vector3.new(1, 10, 28), WALL)
		makePart(model, "Front", at + Vector3.new(side * 9.5, 5, -14), Vector3.new(11, 10, 1), WALL)
	end
	makePart(model, "Back", at + Vector3.new(0, 5, 14), Vector3.new(30, 10, 1), WALL)
	if locked then
		makePart(model, "Door", at + Vector3.new(0, 4.5, -14), Vector3.new(8, 9, 1), WOOD)
		makePart(model, "Lintel", at + Vector3.new(0, 9.5, -14), Vector3.new(8, 1, 1), WALL)
		CollectionService:AddTag(model, Tags.Building)
	end
	model.Parent = parent
	return model
end

-- Where World.anchors puts the index-th anchor of a site (sorted by id).
local function anchorOffset(index: number, kind: string): Vector3
	local column = (index - 1) % 12
	local line = math.floor((index - 1) / 12)
	return if kind == "route" then Vector3.zero else Vector3.new(column * 3 - 36, 0, -9 - line * 3)
end

-- 0.47 B01/B05: a district's layout center and the layout position of a
-- catalog anchor (before a model replaces it; the three secured proof anchors
-- move into their archive room). Pure; tests validate deep-route and trail
-- distances with them.
function World.districtCenter(districtId: string): Vector3?
	for regionId, def in Catalog.Regions do
		for _, district in def.districts do
			if district.id == districtId then
				return if regionId == "H"
					then hollowmere[districtId]
					else Vector3.new(district.grid[1] * CELL, 0, district.grid[2] * CELL)
			end
		end
	end
	return nil
end

function World.anchorPosition(anchorId: string): Vector3?
	local row = Catalog.Anchors[anchorId]
	local center = row and World.districtCenter(row.site)
	if not center or securedProofs[anchorId] then
		return nil
	end
	for index, other in Catalog.AnchorsBySite[row.site] do
		if other.id == anchorId then
			return center + anchorOffset(index, other.kind)
		end
	end
	return nil
end

function World.anchors(parent: Instance, site: string, center: Vector3)
	local existing: { [string]: boolean } = {}
	for _, part in CollectionService:GetTagged(Tags.Anchor) do
		local id = part:GetAttribute("Anchor")
		if typeof(id) == "string" then
			existing[id] = true
		end
	end
	-- The Tavern builder supplies several anchors before its root is parented.
	for _, part in parent:GetDescendants() do
		local id = part:GetAttribute("Anchor")
		if part:IsA("BasePart") and typeof(id) == "string" then
			existing[id] = true
		end
	end
	local rows: { any } = Catalog.AnchorsBySite[site] or {}
	for index, row in rows do
		if not existing[row.id] then
			local marker = makePart(parent, "Anchor", center + anchorOffset(index, row.kind), Vector3.one, STONE)
			marker.Transparency = 1
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker:SetAttribute("Anchor", row.id)
			marker:SetAttribute("AnchorKind", row.kind)
			marker:SetAttribute("AuthoredSiteId", site)
			local secured = securedProofs[row.id]
			if secured then
				local position = center + Vector3.new(51, 0, 45)
				local archive = room(parent, secured, position, true)
				marker.Position = position + Vector3.new(0, 1, 6)
				marker.Parent = archive
			end
			CollectionService:AddTag(marker, Tags.Anchor)
			local encounter = encounterSites[row.id]
			if encounter then
				marker:SetAttribute("EncounterId", encounter.encounter)
				marker:SetAttribute("QuestId", encounter.quest)
				marker:SetAttribute("RequirementId", encounter.requirement)
				CollectionService:AddTag(marker, "QuestEncounterSite")
			end
			local provider = Catalog.ProvidersByAnchor[row.id]
			if provider then
				marker:SetAttribute("Station", "Quests")
				marker:SetAttribute("ConfidentialIntake", provider.kind == "restricted")
				marker:SetAttribute("Giver", provider.id)
				CollectionService:AddTag(marker, Tags.Station)
			end
		end
	end
end

type Gate = { id: string, name: string, at: Vector3, eventSignal: string? }
export type Layout = { root: Folder, gates: { Gate }, spawns: { Vector3 } }

function World.region(regionId: string): Layout
	local def = assert(Catalog.Regions[regionId], "Unknown authored region")
	local socketTypes = World.containerTypesFor(regionId)
	local overlay = regionId == "H"
	local root = Instance.new("Folder")
	root.Name = def.name .. " Districts"
	root:SetAttribute("AuthoredRegionId", regionId)
	local centers: { [string]: Vector3 } = {}
	for _, district in def.districts do
		local center = if overlay
			then assert(hollowmere[district.id], "Missing Hollowmere district transform")
			else Vector3.new(district.grid[1] * CELL, 0, district.grid[2] * CELL)
		centers[district.id] = center
		local section = Instance.new("Folder")
		section.Name = district.id
		section:SetAttribute("DistrictId", district.id)
		section:SetAttribute("DistrictName", district.name)
		section:SetAttribute("DistrictInteraction", district.interaction)
		section.Parent = root
		if not overlay then
			local floor =
				makePart(section, "District", center - Vector3.new(0, 0.65, 0), Vector3.new(CELL, 1, CELL), GROUND)
			floor:SetAttribute("DistrictId", district.id)
		end
		local sign = label(section, "District sign", center + Vector3.new(8, 0.5, 8), district.name)
		sign:SetAttribute("AtlasId", district.id)
		CollectionService:AddTag(sign, Tags.AtlasSite)
		permitDesk(section, district, center + Vector3.new(12, 1, 16))
		World.anchors(section, district.id, center)
		for index, site in district.sites do
			if not overlay then
				local at = center + Vector3.new(25 + (index - 1) % 2 * 36, 0, 27 + math.floor((index - 1) / 2) * 32)
				local building = room(section, site.socket, at, false)
				building:SetAttribute("AuthoredSiteId", district.id)
				label(building, "Entrance", at - Vector3.new(0, 0, 16), site.socket)
			end
		end
		local guarded: Model? = nil
		local yard = if overlay then hollowmereYards[district.id] or center else center
		for index, socket in district.containers do
			-- Reserved source sockets are already live in the legacy map.
			if not socket.reuseBaseline then
				local column, row = (index - 1) % 5, math.floor((index - 1) / 5)
				local at = yard + Vector3.new(-32 + column * 5, 1, 21 + row * 5)
				local parent: Instance = section
				if socket.access == "guarded" or socket.access == "restricted" then
					local store = yard + Vector3.new(-40, 0, 53)
					guarded = guarded or room(section, district.name .. " Storehouse", store, true)
					at = store + Vector3.new(-10 + column * 5, 1, -8 + row * 5)
					parent = guarded :: Model
				end
				local chest = makePart(parent, socket.socket, at, Vector3.new(3, 2, 2), WOOD)
				chest:SetAttribute("SocketId", socket.id)
				chest:SetAttribute("AuthoredLootPool", socket.pool)
				chest:SetAttribute("AuthoredLootAccess", socket.access)
				chest:SetAttribute("DistrictId", district.id)
				local cooldowns: { [string]: number } = { public = 300, standard = 420, guarded = 600 }
				chest:SetAttribute("RefillSeconds", cooldowns[socket.cooldownKey])
				chest:SetAttribute("ContainerType", socketTypes[socket.id])
				chest:SetAttribute("RegionTier", Regions.ById[regionId].tier)
				if socket.access == "permit or public commission" then
					chest:SetAttribute("DistrictName", district.name)
					Build.permitSeal(chest)
				end
				CollectionService:AddTag(chest, Tags.Container)
			end
		end
	end
	if not overlay then
		for _, district in def.districts do
			for _, neighbor in district.neighbors do
				if district.id < neighbor then
					local neighborCenter = assert(centers[neighbor], "Unknown adjacent district")
					road(root, centers[district.id], neighborCenter)
				end
			end
		end
	end
	local enemyOffsets: { [string]: number } = {}
	for id, enemy in Catalog.Enemies do
		if enemy.region == regionId then
			local center = assert(centers[enemy.habitat], "Unknown enemy habitat")
			local count = enemyOffsets[enemy.habitat] or 0
			enemyOffsets[enemy.habitat] = count + 1
			local spawn =
				makePart(root, "Enemy spawn", center + Vector3.new(25 + count * 8, 0, -36), Vector3.one, STONE)
			spawn.Transparency = 1
			spawn.CanCollide = false
			spawn.CanQuery = false
			spawn.CanTouch = false
			local enemyType = assert(enemyTypes[enemy.mechanic], "Unknown enemy role")
			spawn:SetAttribute("EnemyType", enemyType)
			spawn:SetAttribute("AuthoredEnemyId", id)
			spawn:SetAttribute("AuthoredEnemyName", enemy.name)
			spawn:SetAttribute("AuthoredLootPool", enemy.dropPool)
			spawn:SetAttribute("AuthoredMechanic", enemy.mechanic)
			spawn:SetAttribute("AuthoredTelegraph", enemy.telegraph)
			spawn:SetAttribute("AuthoredCounter", enemy.counter)
			CollectionService:AddTag(spawn, Tags.EnemySpawn)
		end
	end
	for id, boss in Catalog.Bosses do
		if boss.region == regionId then
			local center = assert(centers[boss.arena], "Unknown boss arena")
			local marker = makePart(root, "Boss arena", center + Vector3.new(47, 0, -46), Vector3.one, STONE)
			marker.Transparency = 1
			marker.CanCollide = false
			marker.CanQuery = false
			marker.CanTouch = false
			marker:SetAttribute("EncounterId", id)
			CollectionService:AddTag(marker, Tags.EncounterArena)
		end
	end
	local spawns: { Vector3 } = {}
	for _, entry in def.entry do
		table.insert(spawns, assert(centers[entry], "Unknown entry district") + Vector3.new(8, 0, -4))
	end
	local existing: { [string]: boolean } = {}
	for _, part in CollectionService:GetTagged(Tags.Channel) do
		local id = part:GetAttribute("GateId")
		if typeof(id) == "string" then
			existing[id] = true
		end
	end
	local gates: { Gate } = {}
	local offsets: { [string]: number } = {}
	for _, gate in def.gates do
		if not existing[gate.id] then
			local count = offsets[gate.at] or 0
			offsets[gate.at] = count + 1
			table.insert(gates, {
				id = gate.id,
				name = gate.name,
				at = if overlay
					then assert(hollowmereGates[gate.id], "Missing retained Hollowmere gate")
					else assert(centers[gate.at], "Unknown gate district") + Vector3.new(12 + count * 18, 0, -19),
				eventSignal = gate.eventWindow and gate.eventWindow.openSignal,
			})
		end
	end
	return { root = root, gates = gates, spawns = spawns }
end

-- 0.46 WP11: the working stations behind each hub's listed services
-- (Property Row: directory / showcase / visiting controls, construction
-- preview, decor; Community Hall: noticeboard + activity, business desk with
-- collect-all, jobs overview, the regional facility, CAT.nb.1-5, FD42.58).
local function serviceStations(id: string, name: string): { { string } }
	if name == "Property Row" then
		return {
			{ "PropertyRow", "PROPERTY DESK" },
			{ "Builder", "CONSTRUCTION PREVIEW" },
			{ "Decor", "DECOR & THEMES" },
		}
	elseif name == "Community Hall" then
		local list = {
			{ "Noticeboard", "NOTICEBOARD" },
			{ "Businesses", "BUSINESS DESK" },
			{ "Jobs", "CRAFTING & RESEARCH" },
		}
		for facility, site in Crafting.RegionalFacilities do
			if site == id then
				table.insert(list, { facility, string.upper(Crafting.FacilityNames[facility]) })
			end
		end
		return list
	end
	return {}
end

function World.neighborhood(parent: Instance, id: string)
	local hub = assert(Catalog.Neighborhoods[id], "Unknown neighborhood")
	parent.Name = hub.name
	parent:SetAttribute("AuthoredSiteId", id)
	local positions: { [string]: Vector3 } = { Arrival = Vector3.new(0, 0, 12) }
	local slots = { Vector3.new(-64, 0, 18), Vector3.new(-64, 0, -34), Vector3.new(63, 0, 18), Vector3.new(63, 0, -34) }
	local nextSlot = 1
	for _, edge in hub.adjacency do
		for _, name in edge do
			if not positions[name] then
				positions[name] = assert(slots[nextSlot], "Unexpected neighborhood topology")
				nextSlot += 1
			end
		end
		road(parent, positions[edge[1]], positions[edge[2]])
	end
	for name, services in hub.services do
		local at = assert(positions[name], "Service area has no road")
		local building = room(parent, name, at + Vector3.new(0, 0, 24), false)
		building:SetAttribute("AuthoredSiteId", id)
		building:SetAttribute("ServiceArea", name)
		label(building, "Service entrance", at + Vector3.new(0, 0, 8), name)
		building:SetAttribute("Facilities", table.concat(services, ", "))
		for index, station in serviceStations(id, name) do
			local booth = makePart(
				building,
				station[1],
				at + Vector3.new(-12 + index * 5, 1.5, 32),
				Vector3.new(4, 3, 3),
				Color3.fromRGB(150, 120, 80)
			)
			booth:SetAttribute("Station", station[1])
			Build.sign(booth, station[2], Color3.new(1, 1, 1))
			CollectionService:AddTag(booth, Tags.Station)
		end
	end
	local sign = label(parent, "Neighborhood sign", positions.Arrival + Vector3.new(6, 0, 0), hub.name)
	sign:SetAttribute("AtlasId", id)
	CollectionService:AddTag(sign, Tags.AtlasSite)
	World.anchors(parent, id, Vector3.new(4, 0.4, 13))
end

return World
