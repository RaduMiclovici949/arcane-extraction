--!strict
-- Answers "what kind of place is this server/client running in?"
-- Order: Workspace "PlaceKind" attribute (Studio testing) -> Places.ById -> StudioDefault.

local Places = require(script.Parent.Parent.Config.Places)

local VALID_KINDS = { Tavern = true, Map = true, Neighborhood = true }

local function resolve(): Places.PlaceDef
	local override = workspace:GetAttribute("PlaceKind")
	if typeof(override) == "string" and VALID_KINDS[override] then
		local mapId = workspace:GetAttribute("MapId")
		return {
			kind = override :: any,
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

return PlaceInfo
