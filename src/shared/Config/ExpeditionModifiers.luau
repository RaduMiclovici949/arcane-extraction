--!strict
-- 0.47 Chapter B01: expedition modifiers (bible GDE.Modifier.<R>.<n>,
-- Data/Expedition_Modifiers_16.json). Data only. Shared/Util/ModifierRules
-- turns the clock into the active modifier of each region (the same answer on
-- the Tavern map board and on the map server, no messaging);
-- ExpeditionModifierService runs its effects through existing systems.
-- Behind the ExpeditionModifiers flag.
--   AnomalyWatch       : a weather window (WorldService, Config/World
--                        weather id), visible hazard pads and lawful
--                        resource nodes in `district`, one rare cache
--                        attempt per player per run (`cache`: an existing
--                        Config/LootTables container + catalog loot pool)
--   HeightenedWatch    : one extra Watch constable (Config/Guards
--                        ConstableT<tier>, lawful) walking each `routes`
--                        entry (catalog NPC routes); crimes stay crimes,
--                        legal work stays open
--   RoamingInfestation : one elite (AIService elite rank) per affected
--                        habitat (`habitats`: catalog enemy ids, spawned as
--                        their Config/Guards type); reward = its kill drops
--   RecoveryShift      : `district` marked damaged with repair fixtures
--                        (run gold per repair) and salvage nodes; no PvP
--                        change
-- Names and conditions are data (like item names); messages are in
-- Config/Strings (ExpeditionModifier.*).

-- kinds: "AnomalyWatch" | "HeightenedWatch" | "RoamingInfestation" | "RecoveryShift"
export type Kind = string
export type Modifier = {
	id: string,
	region: string,
	kind: Kind,
	name: string,
	condition: string,
	duration: number,
	announcedBeforeEntry: boolean,
	district: string?,
	weather: string?,
	cache: { container: string, pool: string }?,
	routes: { string }?,
	habitats: { string }?,
}

local KINDS: { Kind } = { "AnomalyWatch", "HeightenedWatch", "RoamingInfestation", "RecoveryShift" }
local NAMES: { [Kind]: string } = {
	AnomalyWatch = "Anomaly Watch",
	HeightenedWatch = "Heightened Watch",
	RoamingInfestation = "Roaming Infestation",
	RecoveryShift = "Recovery Shift",
}
local DURATION = 900 -- bible duration_seconds

-- Per region. [DEFAULT] (0.47 autonomous design): the weather that carries
-- each named anomaly, its district, the two patrol routes (Watch-role NPCs
-- where the region has them), the two habitats (the ambush and pressure
-- enemies of each region) and the damaged district.
local REGIONS = {
	H = {
		anomaly = "Floodline Surge",
		weather = "Rain",
		anomalyDistrict = "H.D05", -- Salt Harbor
		routes = { "H.N17.route.break", "H.N20.route.break" }, -- patrol supervisor, market patrol
		habitats = { "H.E1", "H.E3" },
		recoveryDistrict = "H.D04", -- Reed Windmill
	},
	S = {
		anomaly = "Saltglass Squall",
		weather = "Thunderstorm",
		anomalyDistrict = "S.D10", -- Breakwater
		routes = { "S.N18.route.break", "S.N08.route.break" }, -- patrol lead, case clerk (Watch Basin)
		habitats = { "S.E1", "S.E3" },
		recoveryDistrict = "S.D02", -- Canal Steps
	},
	M = {
		anomaly = "Rime Meridian",
		weather = "Fog",
		anomalyDistrict = "M.D05", -- Observatory
		routes = { "M.N11.route.break", "M.N17.route.break" }, -- proctor, registrar
		habitats = { "M.E1", "M.E3" },
		recoveryDistrict = "M.D04", -- Glacier Stair
	},
	A = {
		anomaly = "Astral Shear",
		weather = "Aurora",
		anomalyDistrict = "A.D08", -- Horizon Lock
		routes = { "A.N01.route.break", "A.N18.route.break" }, -- gate steward, gate examiner
		habitats = { "A.E1", "A.E3" },
		recoveryDistrict = "A.D05", -- Anchor Foundry
	},
}

local list: { Modifier } = {}
for _, region in { "H", "S", "M", "A" } do
	local spec = (REGIONS :: any)[region]
	for index, kind in KINDS do
		local row: Modifier = {
			id = `GDE.Modifier.{region}.{index}`,
			region = region,
			kind = kind,
			name = NAMES[kind],
			condition = if kind == "AnomalyWatch"
				then spec.anomaly
				elseif kind == "HeightenedWatch" then "law enforcement patrols"
				elseif kind == "RoamingInfestation" then "enemy territories"
				else "district restoration",
			duration = DURATION,
			announcedBeforeEntry = true,
		}
		if kind == "AnomalyWatch" then
			row.district = spec.anomalyDistrict
			row.weather = spec.weather
			-- [DEFAULT] the rare cache rolls the treasure container with the
			-- region's rarest catalog pool (P4)
			row.cache = table.freeze({ container = "BuriedTreasure", pool = `{region}.P4` })
		elseif kind == "HeightenedWatch" then
			row.routes = table.freeze(table.clone(spec.routes))
		elseif kind == "RoamingInfestation" then
			row.habitats = table.freeze(table.clone(spec.habitats))
		else
			row.district = spec.recoveryDistrict
		end
		table.insert(list, table.freeze(row))
	end
end

local byId: { [string]: Modifier } = {}
local byRegion: { [string]: { Modifier } } = {}
for _, row in list do
	assert(byId[row.id] == nil, `Duplicate modifier {row.id}`)
	byId[row.id] = row
	byRegion[row.region] = byRegion[row.region] or {}
	table.insert(byRegion[row.region], row)
end
for _, rows in byRegion do
	table.freeze(rows)
end

return table.freeze({
	Version = 1,
	Kinds = table.freeze(KINDS),
	List = table.freeze(list),
	ById = table.freeze(byId),
	ByRegion = table.freeze(byRegion),

	ConcurrencyCap = 1, -- bible concurrency_cap: at most one active per region server
	WindowSeconds = DURATION, -- the schedule is cut in windows of one modifier duration
	-- [DEFAULT] (0.47 autonomous design): of every 6 window slots, 4 carry one
	-- of the region's four modifiers and 2 are quiet (no modifier)
	ScheduleSlots = 6,

	-- [DEFAULT] (0.47 autonomous design) effect numbers
	Anomaly = table.freeze({
		Hazards = 3, -- telegraphed pads in the district
		HazardPeriod = 12, -- seconds per cycle: warning, then hot, then calm
		HazardWarning = 3,
		HazardHot = 3,
		HazardDamage = 8, -- per second while hot (CombatService)
		HazardRadius = 6,
		Nodes = 4, -- lawful resource nodes
		NodeGold = 15, -- run gold per gathered node (secured by extracting)
		CacheHoldSeconds = 2,
	}),
	Watch = table.freeze({
		PerRoute = 1, -- extra constables per patrol route
		RespawnSeconds = 30, -- a missing patroller (lifetime / defeated) returns after this
		ArriveDistance = 8, -- studs: close enough to walk on to the next point
		LegSeconds = 40, -- give up on a leg after this long
	}),
	Roaming = table.freeze({
		RoamRadius = 45, -- studs around the habitat
		RoamEvery = 20, -- seconds between new roam points (when not fighting)
	}),
	Recovery = table.freeze({
		Fixtures = 4, -- damaged fixtures to repair
		RepairHoldSeconds = 3,
		RepairGold = 25, -- run gold per repair
		RepairsPerPlayer = 2, -- per player per modifier window
		SalvageNodes = 2, -- lawful gathering
	}),
})
