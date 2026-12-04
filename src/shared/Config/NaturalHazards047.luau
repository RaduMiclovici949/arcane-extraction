--!strict
-- 0.47 Chapter E03 natural hazard contracts (bible SP.Hazard.*,
-- Chapters/0.47E/Data/Natural_Hazard_Contracts_16.json). Data only; behind
-- the NaturalHazards047 flag. server Util/HazardRules holds the rules;
-- NaturalHazardService (Map) runs them for a live event instance.
--   event / site   : the bible event and site (GDE.Event.* / GDE.Site.*);
--                    the patch stands beside the site's anchor, else beside
--                    the district route anchor, never near an exit or spawn
--   kind           : "damage" (damagePerTick every tickSeconds through
--                    CombatService) | "debuff" (movement via the existing
--                    Slow status, speed x (1 + speedPct / 100))
--   maxExposure    : seconds of effect one player can take per instance
--   duration       : seconds a pulse stays active after its warning
--   warning        : seconds the marker shows before a pulse hurts
--   radius         : patch radius in studs (bible "4-stud radius")
--   counterRecipe  : the bible counter recipe (Chapter F seam: no recipe
--                    exists; the counter without an item always works:
--                    walk around the marker or wait for it to expire)
-- Environment rule (accepted 0.47 B): hazards affect Red players and the
-- Watch, never Ghosts. Names are data; messages are in Config/Strings.

export type Contract = {
	id: string,
	name: string,
	event: string,
	site: string,
	district: string,
	region: string,
	kind: string,
	damagePerTick: number,
	tickSeconds: number?,
	maxExposure: number,
	speedPct: number,
	duration: number,
	warning: number,
	radius: number,
	counterRecipe: string,
}

local RADIUS = 4 -- bible geometry "4-stud radius"

local function contract(
	id: string,
	name: string,
	event: string,
	site: string,
	kind: string,
	damagePerTick: number,
	tickSeconds: number?,
	maxExposure: number,
	speedPct: number,
	duration: number,
	counterRecipe: string
): Contract
	-- "GDE.Site.M.D03.1" -> district "M.D03", region "M"
	local district = string.match(site, "^GDE%.Site%.(%a%.D%d%d)%.") or ""
	return table.freeze({
		id = id,
		name = name,
		event = event,
		site = site,
		district = district,
		region = string.sub(district, 1, 1),
		kind = kind,
		damagePerTick = damagePerTick,
		tickSeconds = tickSeconds,
		maxExposure = maxExposure,
		speedPct = speedPct,
		duration = duration,
		warning = 1, -- bible warning_s (all 16)
		radius = RADIUS,
		counterRecipe = counterRecipe,
	}) :: Contract
end

-- id, name, event, site, kind, damage/tick, tick s, max exposure s, speed %, duration s, counter recipe.
-- Every number is the bible value; the display names are [DEFAULT] (0.47
-- autonomous design: the bible gives none).
local list: { Contract } = {
	contract(
		"SP.Hazard.cold",
		"Biting Cold",
		"GDE.Event.M.D03",
		"GDE.Site.M.D03.1",
		"damage",
		5,
		1,
		4,
		0,
		4,
		"GDE.Recipe.003"
	),
	contract(
		"SP.Hazard.spore_dust",
		"Spore Dust",
		"GDE.Event.H.D03",
		"GDE.Site.H.D03.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.005"
	),
	contract(
		"SP.Hazard.tidal_cold",
		"Tidal Cold",
		"GDE.Event.S.D02",
		"GDE.Site.S.D02.1",
		"damage",
		5,
		1,
		4,
		0,
		4,
		"GDE.Recipe.010"
	),
	contract(
		"SP.Hazard.astral_disorientation",
		"Astral Disorientation",
		"GDE.Event.A.D04",
		"GDE.Site.A.D04.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.016"
	),
	contract(
		"SP.Hazard.coastal_cold",
		"Coastal Cold",
		"GDE.Event.H.D05",
		"GDE.Site.H.D05.1",
		"damage",
		4,
		1,
		4,
		0,
		4,
		"GDE.Recipe.017"
	),
	contract(
		"SP.Hazard.memory_fog",
		"Memory Fog",
		"GDE.Event.M.D02",
		"GDE.Site.M.D02.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.023"
	),
	contract(
		"SP.Hazard.astral_pressure",
		"Astral Pressure",
		"GDE.Event.A.D07",
		"GDE.Site.A.D07.1",
		"damage",
		7,
		1,
		4,
		0,
		4,
		"GDE.Recipe.028"
	),
	contract(
		"SP.Hazard.waterlogged",
		"Waterlogged Ground",
		"GDE.Event.S.D07",
		"GDE.Site.S.D07.1",
		"debuff",
		0,
		nil,
		6,
		-10,
		6,
		"GDE.Recipe.030"
	),
	contract(
		"SP.Hazard.rockfall",
		"Rockfall",
		"GDE.Event.M.D09",
		"GDE.Site.M.D09.1",
		"damage",
		7,
		1,
		4,
		0,
		4,
		"GDE.Recipe.035"
	),
	contract(
		"SP.Hazard.crypt_miasma",
		"Crypt Miasma",
		"GDE.Event.H.D08",
		"GDE.Site.H.D08.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.037"
	),
	contract(
		"SP.Hazard.fermentation_sickness",
		"Fermentation Fumes",
		"GDE.Event.H.D01",
		"GDE.Site.H.D01.1",
		"debuff",
		0,
		nil,
		5,
		-6,
		5,
		"GDE.Recipe.041"
	),
	contract(
		"SP.Hazard.flood",
		"Flash Flood",
		"GDE.Event.S.D07",
		"GDE.Site.S.D07.1",
		"damage",
		6,
		1,
		4,
		0,
		4,
		"GDE.Recipe.046"
	),
	contract(
		"SP.Hazard.pollen_exposure",
		"Pollen Cloud",
		"GDE.Event.A.D03",
		"GDE.Site.A.D03.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.052"
	),
	contract(
		"SP.Hazard.mill_flood",
		"Mill Race Flood",
		"GDE.Event.H.D04",
		"GDE.Site.H.D04.1",
		"damage",
		4,
		1,
		4,
		0,
		4,
		"GDE.Recipe.053"
	),
	contract(
		"SP.Hazard.starlight_glare",
		"Starlight Glare",
		"GDE.Event.M.D05",
		"GDE.Site.M.D05.1",
		"debuff",
		0,
		nil,
		6,
		-8,
		6,
		"GDE.Recipe.059"
	),
	contract(
		"SP.Hazard.astral_light_heat",
		"Astral Light Heat",
		"GDE.Event.A.D06",
		"GDE.Site.A.D06.1",
		"damage",
		7,
		1,
		4,
		0,
		4,
		"GDE.Recipe.064"
	),
}

local byId: { [string]: Contract } = {}
for _, def in list do
	byId[def.id] = def
end

return table.freeze({
	Version = 1,
	List = table.freeze(list),
	ById = table.freeze(byId),
	-- [DEFAULT] (0.47 autonomous design)
	-- a debuff contract has no tick: its effect is re-applied (and exposure
	-- counted) every DebuffInterval seconds
	DebuffInterval = 1,
	-- after a pulse (warning + duration) the patch rests this long, then warns
	-- again, until the event instance ends
	CalmSeconds = 8,
	-- the patch never stands within radius + ExitClearance studs of an
	-- extraction channel (Waygate) or a map spawn
	ExitClearance = 24,
	-- candidate spots: a ring this far from the anchor, this many points
	RingDistance = 12,
	RingPoints = 8,
})
