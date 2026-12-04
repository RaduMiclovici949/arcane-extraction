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
--   district record a stone tagged Tags.AtlasSite (AtlasId = district id) in
--                   front of each district's second site: AchievementService
--                   gives it the "Record in Atlas" prompt (Atlas discovery)
-- Pure geometry helpers (footprint, toWorld) are used by tests/Explore047.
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

-- Ground rectangle of a site's building (walls + roof overhang + ladder).
function ExploreWorld.footprint(site: Site): { minX: number, maxX: number, minZ: number, maxZ: number }
	local size = Exploration.Size
	local hx, hz = size.X / 2 + 2, size.Z / 2 + 0.5
	return { minX = site.at.X - hx, maxX = site.at.X + hx, minZ = site.at.Z - hz, maxZ = site.at.Z + hz }
end

local function wallPart(model: Model, name: string, base: CFrame, size: Vector3, offset: Vector3, color: Color3)
	Build.part(model, name, size, base * CFrame.new(offset), color, Enum.Material.Plaster)
end

local function shell(model: Model, site: Site, locked: boolean)
	local size = Exploration.Size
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

-- Builds the region's batch under a new folder (not parented). Host sockets
-- go straight into their retained building (already in the workspace).
function ExploreWorld.region(regionId: string): Folder
	local root = Instance.new("Folder")
	root.Name = "Exploration"
	root:SetAttribute("ExploreRegionId", regionId)
	for _, annex in Exploration.Annexes do
		if string.sub(annex.district, 1, 1) == regionId then
			local floor = Build.part(root, "District annex", annex.size, CFrame.new(annex.at), GROUND)
			floor:SetAttribute("DistrictId", annex.district)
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
		shell(model, site, locked)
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
			local at = ExploreWorld.toWorld(site, Vector3.new(-7, 1.5, Exploration.Size.Z / 2 + 3))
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
