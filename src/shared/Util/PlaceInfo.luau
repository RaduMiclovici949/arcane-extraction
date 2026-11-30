--!strict
-- Answers "what kind of place is this server/client running in?"
-- Order: Workspace "PlaceKind" attribute (Studio testing) -> Places.ById -> StudioDefault.

local Places = require(script.Parent.Parent.Config.Places)

local VALID_KINDS = { Tavern = true, Map = true, Neighborhood = true }

local function resolve(): Places.PlaceDef
	local override = workspace:GetAttribute("PlaceKind")
	if typeof(override) == "string" and VALID_KINDS[override] then
		local mapId = workspace:GetAttribute("MapId")
		local neighborhoodId = workspace:GetAttribute("NeighborhoodId")
		return {
			kind = override :: any,
			neighborhoodId = if typeof(neighborhoodId) == "string" then neighborhoodId else nil,
			mapId = if typeof(mapId) == "string" then mapId else nil,
		}
	end
	return Places.ById[game.PlaceId] or Places.StudioDefault
end

local current = resolve()

local PlaceInfo = {}

function PlaceInfo.kind(): Places.PlaceKind
	return current.kind
end

function PlaceInfo.mapId(): string?
	return current.mapId
end

function PlaceInfo.neighborhoodId(): string?
	return current.neighborhoodId
end

-- The PlaceId to teleport to for a place kind (and map), or nil if that place
-- isn't registered in Config/Places yet (always the case in unpublished Studio).
function PlaceInfo.placeIdFor(kind: Places.PlaceKind, siteId: string?): number?
	for placeId, def in Places.ById do
		if
			def.kind == kind
			and (kind ~= "Map" or def.mapId == siteId)
			and (kind ~= "Neighborhood" or def.neighborhoodId == siteId)
		then
			return placeId
		end
	end
	return nil
end

return PlaceInfo
