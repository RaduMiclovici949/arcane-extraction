--!strict
-- 0.47 B02: every live loot socket, enumerated from the real runtime builders
-- under Lune (no Studio): the retained Hollowmere layout containers (as
-- MapBuilderService places them) and the authored district sockets that
-- Util/AuthoredWorld builds from the 0.4.2 catalog. Used by
-- tests/Loot047.spec.luau and tools/audit/sockets047.luau.
local Roblox = require("@lune/roblox")
local Services = require("./Services")
local Vector3 = Roblox.Vector3
local CFrame = Roblox.CFrame

local Sockets = {}

export type Socket = {
	id: string, -- SocketId attribute (stable identity)
	alias: string?, -- 0.45 catalog alias of a retained legacy container
	region: string,
	district: string?,
	districtMethod: string, -- "attribute" | "alias" | "nearest"
	origin: string, -- "legacy" (Layouts/Hollowmere) | "authored" (AuthoredWorld)
	containerType: string,
	access: string, -- catalog access, or "building" (legacy: the building's break-in)
	pool: string?, -- authored regional pool (H.P1...)
	building: string?, -- name of the building model it stands in
	buildingType: string?, -- its BuildingType (break-in rules), nil = open ground
	door: boolean, -- that building has a Door (the break-in prompt)
	roomX: number?, -- authored: floor center of the room it stands in
	roomZ: number?,
	refillSeconds: number?,
	regionTier: number,
	x: number,
	y: number,
	z: number,
}

local FACING_YAW: { [string]: number } = { S = 0, E = 90, N = 180, W = -90 }
local REGIONS = { "H", "S", "M", "A" }

local function loadWorld(Runtime: any, tags: { [string]: { any } }): any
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
	return Runtime.loadFresh("ServerScriptService/Server/Util/AuthoredWorld", env)
end

local function buildRegion(Runtime: any, regionId: string): { [string]: { any } }
	local tags: { [string]: { any } } = {}
	if regionId == "H" then
		-- the retained Hollowmere layout already has these gates
		tags.Channel = {}
		for _, id in { "H.G1", "H.G3", "H.G6" } do
			local gate = Roblox.Instance.new("Part")
			gate:SetAttribute("GateId", id)
			table.insert(tags.Channel, gate)
		end
	end
	loadWorld(Runtime, tags).region(regionId)
	return tags
end

-- AuthoredWorld's catalog access -> container types table.
function Sockets.containerTypes(Runtime: any): { [string]: { string } }
	return loadWorld(Runtime, {}).containerTypes
end

local function buildingOf(part: any): any
	local node = part.Parent
	while node do
		if node:IsA("Model") and node:GetAttribute("BuildingType") ~= nil then
			return node
		end
		node = node.Parent
	end
	return nil
end

-- All live sockets, sorted by id. Also returns the Hollowmere district
-- centers (from the overlay's district signs) for nearest-district lookups.
function Sockets.enumerate(Runtime: any): ({ Socket }, { [string]: Vector3 })
	local Regions = Runtime.require("ReplicatedStorage/Shared/Config/Regions")
	local StableIds = Runtime.require("ReplicatedStorage/Shared/Util/StableIds")
	local layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
	local out: { Socket } = {}
	local centers: { [string]: Vector3 } = {}
	for _, regionId in REGIONS do
		local tags = buildRegion(Runtime, regionId)
		local tier = Regions.ById[regionId].tier
		for _, sign in tags.AtlasSite or {} do
			local id = sign:GetAttribute("AtlasId")
			if regionId == "H" and typeof(id) == "string" then
				centers[id] = sign.CFrame.Position - Vector3.new(8, 0.5, 8)
			end
		end
		for _, part in tags.Container or {} do
			local building = buildingOf(part)
			table.insert(out, {
				id = part:GetAttribute("SocketId"),
				region = regionId,
				district = part:GetAttribute("DistrictId"),
				districtMethod = "attribute",
				origin = "authored",
				containerType = part:GetAttribute("ContainerType"),
				access = part:GetAttribute("AuthoredLootAccess"),
				pool = part:GetAttribute("AuthoredLootPool"),
				building = if building then building.Name else nil,
				buildingType = if building then building:GetAttribute("BuildingType") else nil,
				door = building ~= nil and building:FindFirstChild("Door") ~= nil,
				roomX = if building then building.Floor.CFrame.Position.X else nil,
				roomZ = if building then building.Floor.CFrame.Position.Z else nil,
				refillSeconds = part:GetAttribute("RefillSeconds"),
				regionTier = part:GetAttribute("RegionTier") or tier,
				x = part.CFrame.Position.X,
				y = part.CFrame.Position.Y,
				z = part.CFrame.Position.Z,
			})
		end
	end
	local hTier = Regions.ById.H.tier
	for _, building in layout.buildings do
		local floorY = building.floorY or 0
		local base = if building.shape == "underground"
			then CFrame.new(building.at.X, building.at.Y, building.at.Z)
			else CFrame.new(building.at.X, floorY, building.at.Z)
		base *= CFrame.Angles(0, math.rad(FACING_YAW[building.facing] or 0), 0)
		-- A building's district: the one its catalog aliases name (0.45
		-- canonical mapping), else the nearest overlay district center.
		local votes: { [string]: number } = {}
		for _, spec in building.containers do
			local alias = StableIds.socketAlias(spec.socketId)
			local n = if alias then string.match(alias, "^H%.C(%d+)%.") else nil
			if n then
				local id = string.format("H.D%02d", tonumber(n) :: number)
				votes[id] = (votes[id] or 0) + 1
			end
		end
		local district: string? = nil
		local method = "alias"
		for id, count in votes do
			if
				not district
				or count > votes[district :: string]
				or (count == votes[district :: string] and id < district :: string)
			then
				district = id
			end
		end
		if not district then
			method = "nearest"
			local best = math.huge
			for id, center in centers do
				local d = (Vector3.new(building.at.X, 0, building.at.Z) - center).Magnitude
				if d < best or (d == best and id < (district :: string)) then
					best, district = d, id
				end
			end
		end
		for _, spec in building.containers do
			local at = (base * CFrame.new(spec.at)).Position
			local alias = StableIds.socketAlias(spec.socketId)
			table.insert(out, {
				id = spec.socketId,
				alias = alias,
				region = "H",
				district = district,
				districtMethod = method,
				origin = "legacy",
				containerType = spec.type,
				access = "building",
				building = building.name,
				buildingType = building.type,
				door = building.shape ~= "underground" or building.hatch ~= nil or building.lever ~= nil,
				regionTier = hTier,
				x = at.X,
				y = at.Y,
				z = at.Z,
			})
		end
	end
	table.sort(out, function(a, b)
		return a.id < b.id
	end)
	return out, centers
end

-- Ground footprints (x/z rectangles) of the retained Hollowmere buildings
-- that stand on the surface, for "nothing is walled in" checks.
export type Footprint = { name: string, minX: number, maxX: number, minZ: number, maxZ: number }
function Sockets.legacyFootprints(Runtime: any): { Footprint }
	local layout = Runtime.require("ReplicatedStorage/Shared/Config/Layouts/Hollowmere")
	local out: { Footprint } = {}
	for _, building in layout.buildings do
		if building.shape ~= "underground" then
			local w, d = building.size.X / 2, building.size.Z / 2
			if building.facing == "E" or building.facing == "W" then
				w, d = d, w
			end
			table.insert(out, {
				name = building.name,
				minX = building.at.X - w,
				maxX = building.at.X + w,
				minZ = building.at.Z - d,
				maxZ = building.at.Z + d,
			})
		end
	end
	return out
end

return Sockets
