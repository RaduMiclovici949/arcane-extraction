--!strict
-- 0.48 WP03 map layers (PX02-57..66; Bible §13 "map clutter: filters,
-- discovery state"). Pure: MapController draws with it, tests pin it.
--   * categories the player can switch on and off (quest, merchant,
--     service, landmark, extraction, restricted, atlas, ping, marker)
--   * known content only: a secret-route Waygate shows once its route clue
--     is discovered, judged by THE secret predicate (ExploreRules.discovered);
--     an Atlas site shows once recorded; undiscovered secrets never show
--   * the district you are in (non-interrupting banner on a change)
--   * the nearest KNOWN Waygate for the optional "Way out" help (a pointer,
--     never travel)

local Config = script.Parent.Parent.Config
local ExtractionRoutes = require(Config.ExtractionRoutes)
local ExploreRules = require(script.Parent.ExploreRules)

local MapLayers = {}

MapLayers.Categories = table.freeze({
	"Quest",
	"Merchant",
	"Service",
	"Landmark",
	"Waygate", -- extraction points
	"Restricted",
	"Atlas",
	"Ping",
	"Marker",
})

-- [DEFAULT] (0.48 autonomous design)
MapLayers.DistrictRadius = 90 -- studs from a district sign that count as "in" it
MapLayers.WayOutSeconds = 60 -- the Way out pointer clears itself

-- `closed` (0.49 CH01 D49-19): a Waygate whose route is shut right now
export type Point = { position: Vector3, kind: string, label: string, closed: boolean? }

-- The atlas-shaped save view the client has (HistorySnapshot.atlas).
local function view(atlas: { [string]: any }?): any
	return { Progress = { Atlas = atlas or {} } }
end

-- PX02-58 / 64: is this Waygate known to the player? Standard, conditional
-- and emergency routes are signposted (public); a secret route only once
-- its clue secret is discovered.
function MapLayers.gateKnown(profile: any, routeId: any, atlas: { [string]: any }?): boolean
	if profile ~= "secret_route" then
		return true
	end
	local route = type(routeId) == "string" and ExtractionRoutes.ById[routeId] or nil
	local clue = route and route.clue
	return clue ~= nil and ExploreRules.discovered(view(atlas), clue)
end

-- PX02-58: an Atlas site (district record, secret) shows once discovered.
function MapLayers.siteKnown(atlasId: any, atlas: { [string]: any }?): boolean
	return type(atlasId) == "string" and ExploreRules.discovered(view(atlas), atlasId)
end

function MapLayers.shown(hidden: { [string]: boolean }, kind: string): boolean
	return hidden[kind] ~= true
end

-- Filter points by the switched-off categories.
function MapLayers.filter(points: { Point }, hidden: { [string]: boolean }): { Point }
	local out: { Point } = {}
	for _, point in points do
		if hidden[point.kind] ~= true then
			table.insert(out, point)
		end
	end
	return out
end

-- PX02-66: the nearest point of `kind` (horizontal distance), or nil.
-- 0.49 CH01 D49-19: an open point always beats a closed one ("Way out"
-- never sends a Red player to a shut Waygate while another is open); with
-- every point closed, the nearest closed one is still returned.
function MapLayers.nearest(me: Vector3, points: { Point }, kind: string): Point?
	local best: Point? = nil
	local bestDistance = math.huge
	local bestClosed = true
	for _, point in points do
		if point.kind == kind then
			local delta = point.position - me
			local distance = Vector3.new(delta.X, 0, delta.Z).Magnitude
			local closed = point.closed == true
			if (bestClosed and not closed) or (closed == bestClosed and distance < bestDistance) then
				best, bestDistance, bestClosed = point, distance, closed
			end
		end
	end
	return best
end

export type Sign = { id: string, name: string, position: Vector3 }

-- PX02-60: the district whose sign is nearest within DistrictRadius.
function MapLayers.district(me: Vector3, signs: { Sign }): Sign?
	local best: Sign? = nil
	local bestDistance = MapLayers.DistrictRadius
	for _, sign in signs do
		local delta = sign.position - me
		local distance = Vector3.new(delta.X, 0, delta.Z).Magnitude
		if distance <= bestDistance then
			best, bestDistance = sign, distance
		end
	end
	return best
end

return table.freeze(MapLayers)
