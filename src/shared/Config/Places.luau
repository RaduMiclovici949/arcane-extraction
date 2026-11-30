--!strict
-- Which kind of place each PlaceId is. One codebase runs in every place of
-- the universe; the bootstrap uses this to load only the right services.
--
-- Fill in the real PlaceIds after creating the places in the Creator Hub
-- (Experience > Places). Until then everything runs as StudioDefault.
--
-- To test another place kind in Studio without publishing, set a string
-- attribute "PlaceKind" on Workspace (e.g. "Map") before pressing Play.

export type PlaceKind = "Tavern" | "Map" | "Neighborhood"

export type PlaceDef = {
	kind: PlaceKind,
	neighborhoodId: string?, -- authored housing hub; legacy places omit this
	mapId: string?, -- only for kind == "Map", key into Config/Maps (later)
}

local Places = {
	ById = {
		-- [1234567890] = { kind = "Tavern" },
		-- [1234567891] = { kind = "Map", mapId = "Map1" },
		-- [1234567892] = { kind = "Neighborhood" },
	} :: { [number]: PlaceDef },

	StudioDefault = { kind = "Tavern" } :: PlaceDef,
}

return Places
