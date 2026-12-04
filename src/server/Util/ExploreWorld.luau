--!strict
-- 0.47 D03 functional exploration: builds the greybox batch of
-- Config/Exploration047 for one region (MapBuilderService calls it when
-- AuthoredWorld, the region flag and Exploration047 are on).
--   site buildings  floor, walls, flat roof, a climbable ladder to the roof,
--                   a doorway toward `facing`; restricted sites are locked
--                   buildings (Tags.Building, BuildingType, a Door and a
--                   Window: BreakInService / EntryService break-in, lockpick,
--                   key and window rules, crime flow through them)
--   sockets         Tags.Container parts with SocketId, ContainerType,
--                   AuthoredLootAccess, DistrictLootPool, RefillSeconds,
--                   RegionTier, DistrictId (LootTables.SocketArchetypes);
--                   host sites put theirs inside the retained host building
--   secret steps    marker parts tagged ExploreStep (SecretId, Step,
--                   StepKind); ExplorationService gives them their prompts
--   fixtures        rite and lineage fixture specs in the layout `fixtures`
--                   shape (MapBuilderService builds them, FixtureService runs
--                   them); names "Rite:<id>:<step>" / "Lineage:<id>"
--   annexes         greybox ground on the outer edge of a district cell
--                   (cut open above a basement site)
--   bible sites     (0.47 E SITES, sites with rooms) the Buildings_280
--                   footprint; a back doorway to the lane (open sites); an
--                   upper storey with inner stairs (floor 1) or a basement
--                   down a descent well (floor -1); the bible rooms as
--                   non-blocking zone parts (RoomId, RoomLevel)
--   district record a stone tagged Tags.AtlasSite (AtlasId = district id) in
--                   front of each district's second site: AchievementService
--                   gives it the "Record in Atlas" prompt (Atlas discovery)
--   site anchors    0.47 D seams: invisible parts tagged Tags.Anchor whose
--                   Anchor attribute is the bible id the other D lanes look
--                   for: "<site>" (quest site, DistrictQuestService: in front
--                   of the door, facing out), "<site>.entry" (outside the
--                   door) and "<site>.work" (inside, by the door): the
--                   NpcRoster047 derived anchors give way to them
-- Pure geometry helpers (footprint, toWorld, siteAnchors) are used by tests.
local CollectionService = game:GetService("CollectionService")
local Shared = game:GetService("ReplicatedStorage").Shared
local Tags = require(Shared.Util.MapTags)
local Exploration = require(Shared.Config.Exploration047)
local LootTables = require(Shared.Config.LootTables)
local Regions = require(Shared.Config.Regions)
local Build = require(script.Parent.Build)

local ExploreWorld = {}

ExploreWorld.StepTag = "ExploreStep"
-- Locked sites reuse the AuthoredWorld storehouse break-in type (no new
-- MapBuildings type: the daily prophecy draws from that list). [DEFAULT]
ExploreWorld.LockedType = "Cottage"

local WALL = 1
local DOOR_WIDTH, DOOR_HEIGHT = 6, 8
local GROUND = Color3.fromRGB(105, 124, 96)
local STONE = Color3.fromRGB(145, 138, 126)
local PLASTER = Color3.fromRGB(196, 186, 160)
local VAULT = Color3.fromRGB(110, 110, 118)
local WOOD = Color3.fromRGB(123, 92, 63)
local MARK = Color3.fromRGB(150, 135, 105)
local SIGN = Color3.fromRGB(255, 235, 190)

type Site = Exploration.Site

local function yaw(site: Site): number
	return if site.facing == "N" then math.pi else 0
end

-- A site's local offset (+Z toward its door) in world space.
function ExploreWorld.toWorld(site: Site, offset: Vector3): Vector3
	return (CFrame.new(site.at) * CFrame.Angles(0, yaw(site), 0) * CFrame.new(offset)).Position
end

-- [DEFAULT] (0.47 autonomous design) site anchor offsets, site-local (+Z
-- toward the door): NPC entry 2 out of the doorway, NPC work 4 inside.
ExploreWorld.EntryOut = 2
ExploreWorld.WorkIn = 4

export type Box = { minX: number, maxX: number, minZ: number, maxZ: number }
export type SiteAnchor = { id: string, at: CFrame, archive: Vector3? }

local function aabb(cf: CFrame, sx: number, sz: number): Box
	local box = { minX = math.huge, maxX = -math.huge, minZ = math.huge, maxZ = -math.huge }
	for _, dx in { -1, 1 } do
		for _, dz in { -1, 1 } do
			local w = cf * Vector3.new(dx * sx / 2, 0, dz * sz / 2)
			box.minX, box.maxX = math.min(box.minX, w.X), math.max(box.maxX, w.X)
			box.minZ, box.maxZ = math.min(box.minZ, w.Z), math.max(box.maxZ, w.Z)
		end
	end
	return box
end
ExploreWorld.aabb = aabb

local function overlaps(a: Box, b: Box): boolean
	return a.minX < b.maxX and b.minX < a.maxX and a.minZ < b.maxZ and b.minZ < a.maxZ
end
ExploreWorld.overlaps = overlaps

-- What the quest props of a site's steps cover, in the quest frame
-- (DistrictQuestService: x along the frame, +z back toward the site, -z
-- out): every step's props (identify / fixture rows, two finale branches
-- side by side, records desk and copy, the encounter spawn) and, for the
-- recover site (ordinal 5), the sealed archive: 24 studs out by default
-- (DistrictQuestService), else beside the props (anchor attribute
-- ArchiveOffset). [DEFAULT]
ExploreWorld.PropBox = { center = Vector3.new(0, 0, 3.75), x = 42, z = 11.5 }
ExploreWorld.ArchiveBox = { x = 20, z = 18 }
ExploreWorld.ArchiveOffsets = { Vector3.new(0, 0, -24), Vector3.new(-33, 0, 0), Vector3.new(33, 0, 0) }
ExploreWorld.ArchiveOrdinal = 5

local function hasArchive(site: Site): boolean
	return tonumber(string.match(site.id, "%.(%d+)$")) == ExploreWorld.ArchiveOrdinal
end

function ExploreWorld.questEnvelope(site: Site, frame: CFrame, archiveOffset: Vector3?): { Box }
	local out = {}
	local props = ExploreWorld.PropBox
	table.insert(out, aabb(frame * CFrame.new(props.center), props.x, props.z))
	if hasArchive(site) then
		local archive = ExploreWorld.ArchiveBox
		local offset = archiveOffset or ExploreWorld.ArchiveOffsets[1]
		table.insert(out, aabb(frame * CFrame.new(offset), archive.x, archive.z))
	end
	return out
end

-- Candidate quest frames around a site, best first: in front of the door,
-- then the sides, then the back; each faces away from the building (its
-- LookVector points out). Distances from the wall and slides along it.
local SIDES = { { 0, 1 }, { 1, 0 }, { -1, 0 }, { 0, -1 } } -- site-local outward (x, z)
local DISTANCES = { 12, 16, 22, 30 }
local SLIDES = { 0, -8, 8, -16, 16 }

-- Returns the frame and, for the recover site, the archive offset in it.
function ExploreWorld.questFrame(site: Site, obstacles: { Box }, bounds: Box?): (CFrame?, Vector3?)
	local size = site.size
	local origin = CFrame.new(site.at) * CFrame.Angles(0, yaw(site), 0)
	local near: { Box } = {}
	for _, box in obstacles do
		if
			box.maxX > site.at.X - 90
			and box.minX < site.at.X + 90
			and box.maxZ > site.at.Z - 90
			and box.minZ < site.at.Z + 90
		then
			table.insert(near, box)
		end
	end
	local archives: { Vector3 } = if hasArchive(site) then ExploreWorld.ArchiveOffsets else { Vector3.zero }
	for _, side in SIDES do
		local ox, oz = side[1], side[2]
		local half = if ox ~= 0 then size.X / 2 + 2 else size.Z / 2 + 0.5
		for _, distance in DISTANCES do
			for _, slide in SLIDES do
				local localAt = Vector3.new(ox * (half + distance) + oz * slide, 0, oz * (half + distance) + ox * slide)
				local at = (origin * CFrame.new(localAt)).Position
				local out = (origin * CFrame.new(localAt + Vector3.new(ox, 0, oz))).Position - at
				local frame = CFrame.lookAt(at, at + out)
				for _, archiveOffset in archives do
					local clear = true
					for _, box in ExploreWorld.questEnvelope(site, frame, archiveOffset) do
						if
							bounds
							and (
								box.minX < bounds.minX
								or box.maxX > bounds.maxX
								or box.minZ < bounds.minZ
								or box.maxZ > bounds.maxZ
							)
						then
							clear = false
							break
						end
						for _, other in near do
							if overlaps(box, other) then
								clear = false
								break
							end
						end
						if not clear then
							break
						end
					end
					if clear then
						return frame, if hasArchive(site) then archiveOffset else nil
					end
				end
			end
		end
	end
	return nil, nil
end

-- What a quest frame must stay clear of in one region: every explored site,
-- the retained Hollowmere buildings, props and river (Config/Layouts), the
-- lineage inscriptions, and the solid parts already built under `roots`
-- (AuthoredWorld, the retained layout, this batch): collidable parts that
-- rise above the ground (floors, roads and annex ground are walkable).
function ExploreWorld.obstacles(regionId: string, roots: { Instance }): { Box }
	local out: { Box } = {}
	for _, site in Exploration.Sites do
		if site.region == regionId then
			local f = ExploreWorld.footprint(site)
			table.insert(out, { minX = f.minX, maxX = f.maxX, minZ = f.minZ, maxZ = f.maxZ })
		end
	end
	for _, entry in Exploration.Lineage do
		local site = Exploration.SiteById[entry.site]
		if site.region == regionId then
			table.insert(out, aabb(CFrame.new(entry.at), 3, 3))
		end
	end
	if regionId == "H" then
		local layout = require(Shared.Config.Layouts.Hollowmere) :: any
		for _, building in layout.buildings do
			if building.shape ~= "underground" then
				local w, d = building.size.X / 2, building.size.Z / 2
				if building.facing == "E" or building.facing == "W" then
					w, d = d, w
				end
				table.insert(out, {
					minX = building.at.X - w,
					maxX = building.at.X + w,
					minZ = building.at.Z - d,
					maxZ = building.at.Z + d,
				})
			end
		end
		for _, prop in layout.props do
			table.insert(out, aabb(CFrame.new(prop.at), prop.size.X, prop.size.Z))
		end
		local half = layout.playableHalf
		table.insert(out, { minX = layout.river.x1, maxX = layout.river.x2, minZ = -half, maxZ = half })
	end
	for _, root in roots do
		for _, part in root:GetDescendants() do
			if
				part:IsA("BasePart")
				and part.CanCollide
				and part.Name ~= "District"
				and part.Name ~= "District annex"
				and part:GetAttribute("AnchorKind") == nil
			then
				local cf, size = part.CFrame, part.Size
				if cf.Y + size.Y / 2 > 1.5 then
					table.insert(out, aabb(cf, size.X, size.Z))
				end
			end
		end
	end
	return out
end

-- Where the region's quest props may stand: Hollowmere's playable square,
-- or the site's annex floor elsewhere.
function ExploreWorld.bounds(site: Site): Box?
	if site.region == "H" then
		local layout = require(Shared.Config.Layouts.Hollowmere) :: any
		local half = layout.playableHalf
		return { minX = -half, maxX = half, minZ = -half, maxZ = half }
	end
	for _, annex in Exploration.Annexes do
		if annex.district == site.district then
			return {
				minX = annex.at.X - annex.size.X / 2,
				maxX = annex.at.X + annex.size.X / 2,
				minZ = annex.at.Z - annex.size.Z / 2,
				maxZ = annex.at.Z + annex.size.Z / 2,
			}
		end
	end
	return nil
end

-- The anchors of one site: "<site>.entry" (outside the door) and
-- "<site>.work" (inside, by the door) always; "<site>" (the quest frame)
-- only where questFrame finds clear ground (else the quest lane keeps its
-- ring around the district route anchor).
function ExploreWorld.siteAnchors(site: Site, obstacles: { Box }?): { SiteAnchor }
	local half = site.size.Z / 2
	local out: { SiteAnchor } = {
		{
			id = site.id .. ".entry",
			at = CFrame.new(ExploreWorld.toWorld(site, Vector3.new(0, 0, half + ExploreWorld.EntryOut))),
		},
		{
			id = site.id .. ".work",
			at = CFrame.new(ExploreWorld.toWorld(site, Vector3.new(0, 0, half - ExploreWorld.WorkIn))),
		},
	}
	if obstacles then
		local frame, archive = ExploreWorld.questFrame(site, obstacles, ExploreWorld.bounds(site))
		if frame then
			table.insert(out, { id = site.id, at = frame, archive = archive })
		end
	end
	return out
end

-- Ground rectangle of a site's building (walls + roof overhang + ladder).
function ExploreWorld.footprint(site: Site): { minX: number, maxX: number, minZ: number, maxZ: number }
	local size = site.size
	local hx, hz = size.X / 2 + 2, size.Z / 2 + 0.5
	return { minX = site.at.X - hx, maxX = site.at.X + hx, minZ = site.at.Z - hz, maxZ = site.at.Z + hz }
end

-- Outer face of a site's walls (a basement site's hole in its annex).
function ExploreWorld.walls(site: Site): Box
	local hx, hz = site.size.X / 2 + WALL / 2, site.size.Z / 2 + WALL / 2
	return { minX = site.at.X - hx, maxX = site.at.X + hx, minZ = site.at.Z - hz, maxZ = site.at.Z + hz }
end

-- `box` minus `holes` as non-overlapping boxes (pure).
function ExploreWorld.subtract(box: Box, holes: { Box }): { Box }
	local pieces: { Box } = { box }
	for _, hole in holes do
		local nextPieces: { Box } = {}
		for _, b in pieces do
			if not overlaps(b, hole) then
				table.insert(nextPieces, b)
				continue
			end
			local z0, z1 = math.max(b.minZ, hole.minZ), math.min(b.maxZ, hole.maxZ)
			local candidates: { Box } = {
				{ minX = b.minX, maxX = b.maxX, minZ = b.minZ, maxZ = hole.minZ },
				{ minX = b.minX, maxX = b.maxX, minZ = hole.maxZ, maxZ = b.maxZ },
				{ minX = b.minX, maxX = hole.minX, minZ = z0, maxZ = z1 },
				{ minX = hole.maxX, maxX = b.maxX, minZ = z0, maxZ = z1 },
			}
			for _, c in candidates do
				if c.maxX - c.minX > 0.01 and c.maxZ - c.minZ > 0.01 then
					table.insert(nextPieces, c)
				end
			end
		end
		pieces = nextPieces
	end
	return pieces
end

-- The stair / descent well of a floor 1 / -1 site (its ground room zone).
function ExploreWorld.well(site: Site): Box?
	for _, room in site.rooms do
		if room.level == "ground" and (room.id == "stairs" or room.id == "descent") then
			return {
				minX = room.at.X - room.size.X / 2,
				maxX = room.at.X + room.size.X / 2,
				minZ = room.at.Z - room.size.Z / 2,
				maxZ = room.at.Z + room.size.Z / 2,
			}
		end
	end
	return nil
end

local function wallPart(model: Model, name: string, base: CFrame, size: Vector3, offset: Vector3, color: Color3)
	Build.part(model, name, size, base * CFrame.new(offset), color, Enum.Material.Plaster)
end

local function shell(model: Model, site: Site, locked: boolean)
	local size = site.size
	local w, h, d = size.X, size.Y, size.Z
	local base = CFrame.new(site.at) * CFrame.Angles(0, yaw(site), 0)
	local color = if locked then VAULT else PLASTER
	Build.part(model, "Floor", Vector3.new(w, 0.4, d), base * CFrame.new(0, 0.2, 0), WOOD, Enum.Material.WoodPlanks)
	wallPart(model, "BackWall", base, Vector3.new(w, h, WALL), Vector3.new(0, h / 2, -d / 2), color)
	wallPart(model, "LeftWall", base, Vector3.new(WALL, h, d), Vector3.new(-w / 2, h / 2, 0), color)
	wallPart(model, "RightWall", base, Vector3.new(WALL, h, d), Vector3.new(w / 2, h / 2, 0), color)
	local side = (w - DOOR_WIDTH) / 2
	wallPart(
		model,
		"FrontLeft",
		base,
		Vector3.new(side, h, WALL),
		Vector3.new(-(DOOR_WIDTH + side) / 2, h / 2, d / 2),
		color
	)
	wallPart(
		model,
		"FrontRight",
		base,
		Vector3.new(side, h, WALL),
		Vector3.new((DOOR_WIDTH + side) / 2, h / 2, d / 2),
		color
	)
	wallPart(
		model,
		"Lintel",
		base,
		Vector3.new(DOOR_WIDTH, h - DOOR_HEIGHT, WALL),
		Vector3.new(0, DOOR_HEIGHT + (h - DOOR_HEIGHT) / 2, d / 2),
		color
	)
	-- flat roof: the rooftop is part of the site (reached by the ladder or a broom)
	Build.part(
		model,
		"Roof",
		Vector3.new(w + 1, 1, d + 1),
		base * CFrame.new(0, h + 0.5, 0),
		STONE,
		Enum.Material.Slate
	)
	local ladder = Instance.new("TrussPart")
	ladder.Name = "Ladder"
	ladder.Anchored = true
	ladder.Size = Vector3.new(2, h + 2, 2)
	ladder.CFrame = base * CFrame.new(w / 2 + 1, (h + 2) / 2, 0)
	ladder.Color = WOOD
	ladder.Parent = model
	local entrance =
		Build.part(model, "Entrance", Vector3.new(1, 1, 1), base * CFrame.new(0, h + 2, d / 2 + 0.5), STONE)
	entrance.Transparency = 1
	entrance.CanCollide = false
	entrance.CanQuery = false
	entrance.CanTouch = false
	Build.sign(entrance, site.name, SIGN)
	if locked then
		Build.part(
			model,
			"Door",
			Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, WALL * 0.6),
			base * CFrame.new(0, DOOR_HEIGHT / 2, d / 2),
			WOOD,
			Enum.Material.Wood
		)
		local window = Build.part(
			model,
			"Window",
			Vector3.new(0.4, 3, 3.5),
			base * CFrame.new(-w / 2 - WALL / 2 - 0.1, 5, 0),
			Color3.fromRGB(170, 210, 230),
			Enum.Material.Glass
		)
		window.Transparency = 0.3
		model:SetAttribute("BuildingType", ExploreWorld.LockedType)
	end
end

local function slab(model: Model, name: string, box: Box, y: number, thickness: number, color: Color3)
	Build.part(
		model,
		name,
		Vector3.new(box.maxX - box.minX, thickness, box.maxZ - box.minZ),
		CFrame.new((box.minX + box.maxX) / 2, y, (box.minZ + box.maxZ) / 2),
		color,
		Enum.Material.WoodPlanks
	)
end

-- A wall along local x at local z, from `bottom` to `top`, with a doorway
-- (DOOR_WIDTH x DOOR_HEIGHT from the ground) when `door` is set.
local function frontage(
	model: Model,
	base: CFrame,
	prefix: string,
	w: number,
	z: number,
	bottom: number,
	top: number,
	door: boolean,
	color: Color3
)
	local height, mid = top - bottom, (top + bottom) / 2
	if not door then
		wallPart(model, prefix .. "Wall", base, Vector3.new(w, height, WALL), Vector3.new(0, mid, z), color)
		return
	end
	local side = (w - DOOR_WIDTH) / 2
	wallPart(
		model,
		prefix .. "Left",
		base,
		Vector3.new(side, height, WALL),
		Vector3.new(-(DOOR_WIDTH + side) / 2, mid, z),
		color
	)
	wallPart(
		model,
		prefix .. "Right",
		base,
		Vector3.new(side, height, WALL),
		Vector3.new((DOOR_WIDTH + side) / 2, mid, z),
		color
	)
	wallPart(
		model,
		prefix .. "Lintel",
		base,
		Vector3.new(DOOR_WIDTH, top - DOOR_HEIGHT, WALL),
		Vector3.new(0, DOOR_HEIGHT + (top - DOOR_HEIGHT) / 2, z),
		color
	)
	if bottom < 0 then
		wallPart(
			model,
			prefix .. "Sill",
			base,
			Vector3.new(DOOR_WIDTH, -bottom, WALL),
			Vector3.new(0, bottom / 2, z),
			color
		)
	end
end

local function truss(model: Model, name: string, at: Vector3, bottom: number, top: number)
	local part = Instance.new("TrussPart")
	part.Name = name
	part.Anchored = true
	part.Size = Vector3.new(2, top - bottom, 2)
	part.CFrame = CFrame.new(at.X, (top + bottom) / 2, at.Z)
	part.Color = WOOD
	part.Parent = model
end

-- 0.47 E SITES: a Buildings_280 site (footprint, floor and rooms from the bible).
local function bibleShell(model: Model, site: Site, locked: boolean)
	local w, h, d = site.size.X, site.size.Y, site.size.Z
	local base = CFrame.new(site.at) * CFrame.Angles(0, yaw(site), 0)
	local color = if locked then VAULT else PLASTER
	local bottom = if site.floor == -1 then -Exploration.BasementDepth else 0
	local mid, height = (h + bottom) / 2, h - bottom
	wallPart(model, "LeftWall", base, Vector3.new(WALL, height, d), Vector3.new(-w / 2, mid, 0), color)
	wallPart(model, "RightWall", base, Vector3.new(WALL, height, d), Vector3.new(w / 2, mid, 0), color)
	frontage(model, base, "Front", w, d / 2, bottom, h, true, color)
	-- the exit room: a second doorway to the back lane (a locked site's door is its way out)
	frontage(model, base, "Back", w, -d / 2, bottom, h, not locked, color)
	local inner: Box = {
		minX = site.at.X - w / 2 + WALL / 2,
		maxX = site.at.X + w / 2 - WALL / 2,
		minZ = site.at.Z - d / 2 + WALL / 2,
		maxZ = site.at.Z + d / 2 - WALL / 2,
	}
	local well = ExploreWorld.well(site)
	assert(site.floor == 0 or well, "a floor 1 / -1 site needs its stairs / descent room")
	if site.floor == -1 then
		slab(model, "Floor", inner, bottom + 0.2, 0.4, WOOD)
		for _, piece in ExploreWorld.subtract(inner, { well :: Box }) do
			slab(model, "Gallery", piece, 0.2, 0.4, WOOD)
		end
	else
		slab(model, "Floor", inner, 0.2, 0.4, WOOD)
	end
	if site.floor == 1 then
		for _, piece in ExploreWorld.subtract(inner, { well :: Box }) do
			slab(model, "UpperFloor", piece, Exploration.Storey, 1, WOOD)
		end
	end
	if well then
		local at = Vector3.new((well.minX + well.maxX) / 2, 0, (well.minZ + well.maxZ) / 2)
		if site.floor == -1 then
			truss(model, "Descent", at, bottom, 2)
		else
			truss(model, "Stairs", at, 0, Exploration.Storey + 2)
		end
	end
	Build.part(
		model,
		"Roof",
		Vector3.new(w + 1, 1, d + 1),
		base * CFrame.new(0, h + 0.5, 0),
		STONE,
		Enum.Material.Slate
	)
	truss(model, "Ladder", (base * CFrame.new(w / 2 + 1, 0, 0)).Position, 0, h + 2)
	local entrance =
		Build.part(model, "Entrance", Vector3.new(1, 1, 1), base * CFrame.new(0, DOOR_HEIGHT + 2, d / 2 + 0.5), STONE)
	entrance.Transparency = 1
	entrance.CanCollide, entrance.CanQuery, entrance.CanTouch = false, false, false
	Build.sign(entrance, site.name, SIGN)
	for _, room in site.rooms do
		local zone = Build.part(
			model,
			"Room",
			Vector3.new(math.max(room.size.X - 1, 1), 0.2, math.max(room.size.Z - 1, 1)),
			CFrame.new(room.at + Vector3.new(0, 0.1, 0)),
			MARK
		)
		zone.Transparency = 0.8
		zone.CanCollide, zone.CanQuery, zone.CanTouch = false, false, false
		zone:SetAttribute("RoomId", room.id)
		zone:SetAttribute("RoomLevel", room.level)
		zone:SetAttribute("ExploreSiteId", site.id)
	end
	if locked then
		Build.part(
			model,
			"Door",
			Vector3.new(DOOR_WIDTH, DOOR_HEIGHT, WALL * 0.6),
			base * CFrame.new(0, DOOR_HEIGHT / 2, d / 2),
			WOOD,
			Enum.Material.Wood
		)
		local window = Build.part(
			model,
			"Window",
			Vector3.new(0.4, 3, 3.5),
			base * CFrame.new(w / 2 + WALL / 2 + 0.1, 5, -d / 4),
			Color3.fromRGB(170, 210, 230),
			Enum.Material.Glass
		)
		window.Transparency = 0.3
		model:SetAttribute("BuildingType", ExploreWorld.LockedType)
	end
end

local function socketPart(parent: Instance, site: Site, socket: Exploration.Socket)
	local archetype = assert(LootTables.SocketArchetypes[socket.archetype], "Unknown socket archetype")
	local chest = Build.part(
		parent,
		socket.id,
		Vector3.new(3, 2, 2),
		CFrame.new(socket.at + Vector3.new(0, 1, 0)),
		WOOD,
		Enum.Material.WoodPlanks
	)
	chest:SetAttribute("SocketId", socket.id)
	chest:SetAttribute("ContainerType", archetype.containerType)
	chest:SetAttribute("AuthoredLootAccess", archetype.access)
	chest:SetAttribute("DistrictLootPool", socket.pool)
	chest:SetAttribute("RefillSeconds", archetype.refillSeconds)
	chest:SetAttribute("RegionTier", Regions.ById[site.region].tier)
	chest:SetAttribute("DistrictId", site.district)
	chest:SetAttribute("ExploreSiteId", site.id)
	CollectionService:AddTag(chest, Tags.Container)
end

-- The retained building a host site's sockets stand in (by model name).
local function findHost(name: string): Model?
	for _, building in CollectionService:GetTagged(Tags.Building) do
		if building:IsA("Model") and building.Name == name then
			return building
		end
	end
	return nil
end

local function stepMarker(parent: Instance, secret: Exploration.Secret, index: number, step: Exploration.Step)
	local roof = step.kind == "rooftop"
	local marker = Build.part(
		parent,
		`{secret.id}.step.{index}`,
		if roof then Vector3.new(2, 0.6, 2) else Vector3.new(2, 1, 2),
		CFrame.new(step.at + Vector3.new(0, if roof then 0.3 else 0.5, 0)),
		MARK,
		if roof then Enum.Material.Slate else Enum.Material.Cobblestone
	)
	marker:SetAttribute("SecretId", secret.id)
	marker:SetAttribute("Step", index)
	marker:SetAttribute("StepKind", step.kind)
	CollectionService:AddTag(marker, ExploreWorld.StepTag)
end

-- An annex's ground, open above its basement sites (pure).
function ExploreWorld.annexPieces(annex: Exploration.Annex): { Box }
	local holes: { Box } = {}
	for _, site in Exploration.Sites do
		if site.district == annex.district and site.floor == -1 and #site.rooms > 0 then
			table.insert(holes, ExploreWorld.walls(site))
		end
	end
	local box: Box = {
		minX = annex.at.X - annex.size.X / 2,
		maxX = annex.at.X + annex.size.X / 2,
		minZ = annex.at.Z - annex.size.Z / 2,
		maxZ = annex.at.Z + annex.size.Z / 2,
	}
	return ExploreWorld.subtract(box, holes)
end

-- Builds the region's batch under a new folder (not parented). Host sockets
-- go straight into their retained building (already in the workspace).
-- `world`: what is already built (MapBuilderService passes the workspace)
-- so the quest site anchors keep clear of it.
function ExploreWorld.region(regionId: string, world: Instance?): Folder
	local root = Instance.new("Folder")
	root.Name = "Exploration"
	root:SetAttribute("ExploreRegionId", regionId)
	for _, annex in Exploration.Annexes do
		if string.sub(annex.district, 1, 1) == regionId then
			for _, piece in ExploreWorld.annexPieces(annex) do
				local floor = Build.part(
					root,
					"District annex",
					Vector3.new(piece.maxX - piece.minX, annex.size.Y, piece.maxZ - piece.minZ),
					CFrame.new((piece.minX + piece.maxX) / 2, annex.at.Y, (piece.minZ + piece.maxZ) / 2),
					GROUND
				)
				floor:SetAttribute("DistrictId", annex.district)
			end
		end
	end
	for _, site in Exploration.Sites do
		if site.region ~= regionId then
			continue
		end
		local model = Instance.new("Model")
		model.Name = site.name
		model:SetAttribute("ExploreSiteId", site.id)
		model:SetAttribute("DistrictId", site.district)
		model:SetAttribute("SiteAccess", site.access)
		local locked = site.access == "restricted" and site.host == nil
		if #site.rooms > 0 then
			bibleShell(model, site, locked)
		else
			shell(model, site, locked)
		end
		local host = if site.host then findHost(site.host) else nil
		if site.host and not host then
			warn(`[ExploreWorld] host building {site.host} of {site.id} is missing; its sockets are not placed`)
		end
		for _, socket in site.sockets do
			if site.host then
				if host then
					socketPart(host, site, socket)
				end
			else
				socketPart(model, site, socket)
			end
		end
		if locked then
			CollectionService:AddTag(model, Tags.Building)
		end
		model.Parent = root
	end
	for _, district in Exploration.Districts do
		local site = Exploration.SiteById[`GDE.Site.{district}.2`]
		if site and site.region == regionId then
			local at = ExploreWorld.toWorld(site, Vector3.new(-7, 1.5, site.size.Z / 2 + 3))
			local record = Build.part(root, "District record", Vector3.new(2, 3, 1), CFrame.new(at), STONE)
			record:SetAttribute("AtlasId", district)
			record:SetAttribute("DistrictId", district)
			CollectionService:AddTag(record, Tags.AtlasSite)
		end
	end
	local markers = Instance.new("Folder")
	markers.Name = "Secret steps"
	markers.Parent = root
	for _, secret in Exploration.Secrets do
		if secret.region == regionId then
			for index, step in secret.steps do
				stepMarker(markers, secret, index, step)
			end
		end
	end
	local roots: { Instance } = { root }
	if world then
		table.insert(roots, world)
	end
	local obstacles = ExploreWorld.obstacles(regionId, roots)
	local anchors = Instance.new("Folder")
	anchors.Name = "Site anchors"
	anchors.Parent = root
	for _, site in Exploration.Sites do
		if site.region == regionId then
			for _, anchor in ExploreWorld.siteAnchors(site, obstacles) do
				local part =
					Build.part(anchors, anchor.id, Vector3.new(1, 1, 1), anchor.at + Vector3.new(0, 0.5, 0), STONE)
				part.Transparency = 1
				part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
				part:SetAttribute("Anchor", anchor.id)
				part:SetAttribute("AnchorKind", "explore047")
				part:SetAttribute("ExploreSiteId", site.id)
				if anchor.archive then
					part:SetAttribute("ArchiveOffset", anchor.archive)
				end
				CollectionService:AddTag(part, Tags.Anchor)
			end
		end
	end
	return root
end

-- Rite and lineage fixtures in the layout `fixtures` shape (MapBuilderService).
function ExploreWorld.fixtureSpecs(regionId: string): { any }
	local out = {}
	for _, rite in Exploration.Rites do
		local site = Exploration.SiteById[rite.site]
		if site.region == regionId then
			for index, fixture in rite.fixtures do
				table.insert(out, {
					kind = fixture.kind,
					name = `Rite:{rite.id}:{index}`,
					at = fixture.at,
					rune = if fixture.kind == "RuneRead" then rite.rune else nil,
					clue = if fixture.kind == "Detect" then rite.clue else nil,
				})
			end
		end
	end
	for _, entry in Exploration.Lineage do
		if Exploration.SiteById[entry.site].region == regionId then
			table.insert(out, { kind = "RuneRead", name = `Lineage:{entry.id}`, at = entry.at, rune = entry.rune })
		end
	end
	return out
end

return table.freeze(ExploreWorld)
