--!strict
-- 0.47 Chapter B01: extraction route profiles (bible GDE.Extraction.<R>.<n>,
-- Data/Extraction_Route_Profiles_16.json), bound to the real Waygate ids of
-- the authored catalog (content/0.4.2/catalog/regions.json) and the
-- Hollowmere layout channels. Data only: Util/RouteRules decides, and
-- ExtractionService applies it with the inherited 8 s channel and settlement
-- (behind the ExtractionRoutes flag). A profile never adds a gate, never
-- teleports and never skips eligibility, crime, combat or window rules.
--   standard           : the region's permanent gate; nothing changes
--   conditional        : the temporary gate opens only during its inherited
--                        live window (event signal + lane clearance, or the
--                        legacy OpenEvery / OpenFor cadence)
--   secret_route       : the inherited live window AND a route clue the
--                        player found (`clue` = a Config secret / catalog
--                        discovery id: Atlas discovery, revealed puzzle, or its
--                        first stage solved). No bypass.
--   emergency_recovery : a permanent gate marked as the public recovery
--                        route; eligibility unchanged
-- `fallback` is the permanent gate a player is pointed to while a
-- conditional or secret gate is closed to them.

-- "standard" | "conditional" | "secret_route" | "emergency_recovery"
export type RouteType = string
export type Route = {
	id: string, -- bible id
	region: string, -- Config/Regions id
	type: RouteType,
	gate: string, -- Waygate id (GateId attribute)
	fallback: string, -- permanent Waygate id
	clue: string?, -- secret_route only: catalog secret id
	channelSeconds: number, -- informational: the inherited Config/Expedition.ExtractionSeconds
}

local CHANNEL = 8 -- F07, Config/Expedition.ExtractionSeconds (a test keeps them equal)

-- [DEFAULT] (0.47 autonomous design): the clue for each secret route is the
-- catalog secret in the gate's own district (H.X4, M.X4) or, where that
-- district has none, the secret in a neighbouring district (S.X5 Dry Dock,
-- A.X4 Crown Archive).
local CLUES: { [string]: string } = { H = "H.X4", S = "S.X5", M = "M.X4", A = "A.X4" }

local list: { Route } = {}
for _, region in { "H", "S", "M", "A" } do
	local fallback = `{region}.G1`
	local rows: { { string } } = {
		{ "standard", `{region}.G1` },
		{ "conditional", `{region}.G6` },
		{ "secret_route", `{region}.G7` },
		{ "emergency_recovery", `{region}.G5` },
	}
	for index, row in rows do
		local kind = row[1]
		table.insert(
			list,
			table.freeze({
				id = `GDE.Extraction.{region}.{index}`,
				region = region,
				type = kind,
				gate = row[2],
				fallback = fallback,
				clue = if kind == "secret_route" then CLUES[region] else nil,
				channelSeconds = CHANNEL,
			})
		)
	end
end

local byGate: { [string]: Route } = {}
local byId: { [string]: Route } = {}
for _, route in list do
	assert(byGate[route.gate] == nil, `Gate {route.gate} has two route profiles`)
	assert(byId[route.id] == nil, `Duplicate route {route.id}`)
	byGate[route.gate] = route
	byId[route.id] = route
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ByGate = table.freeze(byGate),
	ById = table.freeze(byId),
})
