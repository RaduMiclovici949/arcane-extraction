--!strict
-- 0.47 E closure (OB-E-15 / OB-D-02): the field kit. Data only; behind the
-- FieldKit047 flag. docs/audits/0.47/E/ITEM_SEAMS.md.
--   Wards (Warmth Elixirs, consumable effect "NaturalWard"): a timed buff
--     status that cuts the damage of a natural hazard contract whose classes
--     contain the elixir's hazardClass by `amount` % (NaturalHazardService,
--     server Util/HazardRules.warded). Never a player spell, never PvP.
--   Cleanses (Clarity Teas, effect "NaturalCleanse"): remove the Slow one
--     live natural debuff contract of a matching class put on you, and end
--     that patch's effect on you for its instance (Util/HazardRules.cleanse).
--     Nothing to cleanse = not used up.
--   Route marks (Survey / Signal Chalk, effect "RouteMark"): a mark at your
--     aim point; only you see it, or you and your squad in this run for a
--     `squad` chalk (bible "owner/squad", OB-E-19). FieldKitService sends it
--     per recipient, RouteMarkController draws it locally. duration 0 = until
--     the run ends. Cap per owner: the oldest goes when you place one more.
--   The three D vendor items sell at their site counters (Config/SiteCounters047).
--   Site tools (kind "Tool", template field siteTool): read the authored
--     site fixtures of their district (SiteToolService).
-- Hazard classes are [DEFAULT] (0.47 autonomous design): the bible names one
-- hazard per crafted item (SP.Hazard.cold, SP.Hazard.spore_dust) and "eligible
-- weather damage" / "non-control environmental debuff" for the others.

export type SiteTool = {
	id: string, -- template field siteTool
	item: string, -- the bible item that reads it
	site: string, -- GDE.Site.* (Config/Exploration047)
	room: string, -- the site room the fixtures stand in
	fixtures: number,
	readings: { string }, -- Strings keys SiteTool.<id>.Reading.<value>
	credit: string, -- Explorer standing source (Config/Factions.Gain047)
}

local cold = { "cold", "weather" }
local weather = { "weather" }
local dust = { "dust", "environment" }
local environment = { "environment" }

-- natural hazard contract (Config/NaturalHazards047) -> classes
local hazardClasses: { [string]: { string } } = {
	["SP.Hazard.cold"] = cold,
	["SP.Hazard.tidal_cold"] = cold,
	["SP.Hazard.coastal_cold"] = cold,
	["SP.Hazard.flood"] = weather,
	["SP.Hazard.mill_flood"] = weather,
	["SP.Hazard.astral_pressure"] = weather, -- the Astral Dominion's weather
	["SP.Hazard.astral_light_heat"] = weather,
	["SP.Hazard.rockfall"] = {}, -- falling rock is not weather: no ward
	["SP.Hazard.spore_dust"] = dust,
	["SP.Hazard.pollen_exposure"] = dust,
	["SP.Hazard.astral_disorientation"] = environment,
	["SP.Hazard.memory_fog"] = environment,
	["SP.Hazard.waterlogged"] = environment,
	["SP.Hazard.crypt_miasma"] = environment,
	["SP.Hazard.fermentation_sickness"] = environment,
	["SP.Hazard.starlight_glare"] = environment,
}

-- 0.47 F (lane F-items): every hazard is also its own class, so the crafted
-- Warmth Elixirs / Clarity Teas (Config/Items/Crafted047F) target exactly the
-- bible natural_hazard_id they name (hazardClass = that id).
for id, classes in hazardClasses do
	local own = table.clone(classes)
	table.insert(own, id)
	hazardClasses[id] = own
end

-- 0.47 F: the exact-hazard ward of each crafted Warmth Elixir -> its buff
-- status (Config/Statuses). SP.Hazard.rockfall (no class ward) gets its own.
local hazardWards: { [string]: string } = {
	["SP.Hazard.tidal_cold"] = "TidalColdWard",
	["SP.Hazard.coastal_cold"] = "CoastalColdWard",
	["SP.Hazard.astral_pressure"] = "AstralPressureWard",
	["SP.Hazard.rockfall"] = "RockfallWard",
	["SP.Hazard.flood"] = "FloodWard",
	["SP.Hazard.mill_flood"] = "MillFloodWard",
	["SP.Hazard.astral_light_heat"] = "AstralLightWard",
}
local wards: { [string]: string } = { cold = "ColdWard", weather = "WeatherWard" }
for id, status in hazardWards do
	wards[id] = status
end

local siteTools: { SiteTool } = {
	{
		-- bible use: "Reveal whether an eligible cargo seal is damaged; no hidden
		-- loot prediction". The Bondwake inspection alcove (S.D03 puzzle "read a
		-- seal"): three cargo seals, one damaged each server session.
		id = "CargoSeal",
		item = "GDE.Item.CargoInspectionLens",
		site = "GDE.Site.S.D03.5",
		room = "work",
		fixtures = 3,
		readings = { "Intact", "Damaged" },
		credit = "SiteTool",
	},
	{
		-- bible use: "Show orientation of marked maintenance anchors only". The
		-- Horizonward Threshold Gantry (A.D08 relay gantries): three marked
		-- maintenance anchors, each set toward a calibration plane per session.
		id = "AnchorPlumb",
		item = "GDE.Item.AnchorAlignmentPlumb",
		site = "GDE.Site.A.D08.5",
		room = "work",
		fixtures = 3,
		readings = { "North", "East", "South", "West" },
		credit = "SiteTool",
	},
}

local toolById: { [string]: SiteTool } = {}
for _, tool in siteTools do
	toolById[tool.id] = table.freeze(tool) :: SiteTool
end

return table.freeze({
	Flag = "FieldKit047",
	HazardClasses = table.freeze(hazardClasses),
	-- ward class -> its buff status (Config/Statuses); magnitude = percent / 100
	Wards = table.freeze(wards),
	-- the consumable effects this kit owns (ConsumableService delegates them)
	Effects = table.freeze({ NaturalWard = true, NaturalCleanse = true, RouteMark = true }),
	-- [DEFAULT] (0.47 autonomous design)
	MaxWardPct = 50, -- one ward never cuts more than half a tick
	CleanseGrace = 1.5, -- seconds after a debuff tick you still count as irritated
	MarkRange = 12, -- studs from you to the aim point
	MarkCap = 2, -- bible marker_cap (GDE.Utility.0017), every chalk
	AnchorRadius = 16, -- anchorOnly chalk: the mark stands this close to a built site anchor
	MarkHeightSlack = 14, -- studs above / below you
	SiteTools = table.freeze(siteTools),
	SiteToolById = table.freeze(toolById),
	FixtureReach = 8, -- studs (Util/Prompts also checks it)
	FixtureHold = 1, -- seconds
})
