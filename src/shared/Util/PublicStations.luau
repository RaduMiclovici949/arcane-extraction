--!strict
-- 0.47 F housing: who may use which public station for what
-- (Config/PublicStations047; founder FA-0.47-10). Pure: CraftingService (and
-- the research lane, wave 2) decide with it, the station windows list with
-- it, Lune tests pin it. Refusals are Config/Strings keys (+ format args).
--
-- Content (a recipe now; research rows take the same fields in wave 2):
--   access        "public" | "home" (nil = "home": public is opt-in)
--   publicStation the SP.Public.<R>.<Kind> id it is offered at
--   publicStations (0.47 F recipes) further stations of other hubs that offer it too
--   mandatory     true = needed for progression / a quest (public even above tier 2)
-- A public station serves an entry only if all hold: access "public", tier
-- <= MaxPublicTier or mandatory, offered at THIS station, same kind, and no
-- boss material / Witness Seal input (FA-0.47-06 sinks stay home-only).
-- The player: in the station's hub, at the hub's relocation level gate,
-- within Reach of its anchor. No house, plot or property is ever asked for.

local Config = require(script.Parent.Parent.Config.PublicStations047)
local Housing = require(script.Parent.Parent.Config.Housing)
local BossMaterials = require(script.Parent.Parent.Config.BossMaterials047)

local PublicStations = {}

export type Entry = {
	access: string?,
	publicStation: string?,
	publicStations: { string }?,
	mandatory: boolean?,
	where: string?, -- recipe station kind ("Workshop" / "Cauldron"); research: "Research"
	valuables: { [string]: number }?,
}
export type Context = {
	here: string?, -- this server's neighborhood site id (nil outside a neighborhood)
	level: number, -- wizard level
	distance: number?, -- studs to the nearest anchor of the station (nil = no anchor found)
}

function PublicStations.accessOf(entry: Entry): string
	return if entry.access == "public" then "public" else "home"
end

local function bossInput(entry: Entry): boolean
	for templateId in (entry.valuables or {}) :: { [string]: number } do
		if BossMaterials.ByItem[templateId] or string.sub(templateId, 1, 9) == "BossSeal_" then
			return true
		end
	end
	return false
end

-- Is the entry offered at this station (its own, or one of `publicStations`)?
function PublicStations.offeredAt(entry: Entry, stationId: string): boolean
	return entry.publicStation == stationId
		or (entry.publicStations ~= nil and table.find(entry.publicStations, stationId) ~= nil)
end

-- The station that offers the entry in this hub (nil = none there): its own
-- station when that is in `hub`, else one of `publicStations`; outside every
-- offering hub, its own station (so the refusal names that one).
function PublicStations.stationIn(entry: Entry, hub: string?): string?
	local own = entry.publicStation
	local ownStation = if own then Config.ById[own] else nil
	if not own or (ownStation and ownStation.hub == hub) then
		return own
	end
	for _, id in (entry.publicStations or {}) :: { string } do
		local station = Config.ById[id]
		if station and station.hub == hub then
			return id
		end
	end
	return own
end

-- Why this content is never served at a public station (nil = it may be).
-- Static: the same answer for every player (tests check every entry with it).
function PublicStations.contentBlocked(stationId: string, entry: Entry, tier: number): string?
	local station = Config.ById[stationId]
	if not station then
		return "PublicStations.Unknown"
	end
	if PublicStations.accessOf(entry) ~= "public" or bossInput(entry) then
		return "PublicStations.HomeOnly"
	end
	if tier > Config.MaxPublicTier and entry.mandatory ~= true then
		return "PublicStations.HomeOnly"
	end
	if not PublicStations.offeredAt(entry, stationId) or (entry.where or station.kind) ~= station.kind then
		return "PublicStations.NotOffered"
	end
	return nil
end

-- The hub's level gate (the relocation gate of its neighborhood tier).
function PublicStations.levelGate(stationId: string): number
	local station = Config.ById[stationId]
	for _, hood in Housing.Neighborhoods do
		if station and hood.siteId == station.hub then
			return hood.level
		end
	end
	return math.huge
end

-- Why this player can't use the station right now (nil = can).
function PublicStations.playerBlocked(stationId: string, ctx: Context): (string?, { [string]: any }?)
	local station = Config.ById[stationId]
	if not station then
		return "PublicStations.Unknown", nil
	end
	if ctx.here ~= station.hub then
		return "PublicStations.NotHere", nil
	end
	local gate = PublicStations.levelGate(stationId)
	if ctx.level < gate then
		return "PublicStations.Level", { level = gate }
	end
	if ctx.distance == nil or ctx.distance > Config.Reach then
		return "PublicStations.TooFar", nil
	end
	return nil, nil
end

-- Everything together: (refusal key, args) or nil.
function PublicStations.blocked(
	stationId: string,
	entry: Entry,
	tier: number,
	ctx: Context
): (string?, { [string]: any }?)
	local content = PublicStations.contentBlocked(stationId, entry, tier)
	if content then
		return content, nil
	end
	return PublicStations.playerBlocked(stationId, ctx)
end

-- Ids of the entries a station serves, from an id -> entry map (station windows).
function PublicStations.served(stationId: string, entries: { [string]: any }, tierOf: (any) -> number): { string }
	local out: { string } = {}
	for id, entry in entries do
		if not PublicStations.contentBlocked(stationId, entry, tierOf(entry)) then
			table.insert(out, id)
		end
	end
	table.sort(out)
	return out
end

return PublicStations
