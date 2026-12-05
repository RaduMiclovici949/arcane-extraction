--!strict
-- 0.48 WP05 magical world (World048 flag; docs/audits/0.48/WORLD.md).
-- Presentation data only: every reaction, prop, moment and phenomenon here is
-- cosmetic. Nothing in this file can grant a reward, open a door, change a
-- permission, collide, damage, move an NPC or reveal a hidden secret.
--
-- Reactive decorations are BaseParts tagged WorldReactive (Shared/Util/MapTags)
-- with attribute React = a Reactions key. WorldMomentService tags them:
--   * TavernTags: existing Tavern builder parts, found by name;
--   * ExperimentRack: small greybox props beside every PracticeDummy stand
--     (Tavern training corner, Neighborhood Practice Yard) (PX03-040);
--   * Config/WorldMoments048: the 46 vignette props at real catalog anchors;
--   * Roadside: approved roadside decorations in the empty stretches the
--     route-density audit found (PX05-31 / 33; tools/audit/route048.luau).
-- A hand-built 0.5 map tags its own decorations the same way.
-- Utility-magic fixtures (MagicFixture, FixtureService) are consequential:
-- they are never tagged WorldReactive; their presentation comes from the
-- server fact WorldMoment { kind = "Fixture" } after a valid use.
--
-- Numbers are [DEFAULT] (0.48 autonomous design) unless noted; 0.65 tunes them.

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local V = Vector3.new

export type Reaction = {
	elements: { string }, -- Config/Spells element schools that wake it (empty = not by spells)
	motif: string, -- Config/Feedback.Motifs
	color: Color3,
	seconds: number, -- how long the decoration stays changed
	light: boolean?, -- a local PointLight while changed
	tint: Color3?, -- the decoration's local colour while changed
	lift: number?, -- studs a local copy rises (Levitate)
}

local Reactions: { [string]: Reaction } = {
	-- PX03-032 ignition: braziers, candles, lanterns
	Ignite = { elements = { "Fire" }, motif = "Ember", color = rgb(255, 150, 60), seconds = 10, light = true },
	-- PX03-033 freezing: water and frost targets
	Freeze = {
		elements = { "Frost" },
		motif = "Frost",
		color = rgb(170, 225, 255),
		seconds = 8,
		tint = rgb(200, 235, 255),
	},
	-- PX03-034 lightning: rods, relays, mechanisms
	Spark = { elements = { "Storm" }, motif = "Fork", color = rgb(190, 200, 255), seconds = 2, light = true },
	-- PX03-035 levitation spectacle (a local, non-colliding copy rises; the real part never moves)
	Levitate = { elements = { "Arcane" }, motif = "Sparkle", color = rgb(200, 170, 255), seconds = 3, lift = 2.5 },
	-- PX03-036 illumination: carvings and lenses that glow under light
	Illuminate = { elements = { "Light" }, motif = "Radiance", color = rgb(255, 240, 190), seconds = 6, light = true },
	-- PX03-038 cleaning: dusty displays brighten
	Clean = {
		elements = { "Light", "Earth" },
		motif = "Sparkle",
		color = rgb(255, 250, 225),
		seconds = 12,
		tint = rgb(245, 240, 225),
	},
	-- PX03-037 doors greet on approach (no spell)
	Door = { elements = {}, motif = "Seal", color = rgb(255, 210, 140), seconds = 2 },
	-- PX03-081 animated Tavern objects (idle, no spell)
	Animate = { elements = {}, motif = "Motes", color = rgb(255, 220, 160), seconds = 2 },
	-- PX03-085 reactive architecture: rings when a world event starts or the eclipse opens
	Chime = { elements = { "Storm" }, motif = "Toll", color = rgb(255, 225, 150), seconds = 3 },
}
for _, def in Reactions do
	table.freeze(def.elements)
	table.freeze(def)
end

-- Presentation of a valid utility-magic use (server fact, FixtureService:OnUsed)
-- and of the state it changes (replicated fixture attributes).
local FixtureLooks: { [string]: { motif: string, color: Color3, done: string? } } = {
	Illuminate = { motif = "Lantern", color = rgb(255, 200, 120) }, -- PX03-032 / 036
	Levitate = { motif = "Sparkle", color = rgb(200, 170, 255), done = "Crown" }, -- PX03-035 / 045 (Solved)
	Detect = { motif = "Lens", color = rgb(170, 255, 220) }, -- PX03-036 / 043
	Restore = { motif = "Sparkle", color = rgb(255, 240, 200), done = "Path" }, -- PX03-038 (Repaired)
	RuneRead = { motif = "Runes", color = rgb(190, 170, 255) }, -- PX03-039
	Ground = { motif = "Fork", color = rgb(190, 200, 255), done = "Shutdown" }, -- PX03-034 (Grounded)
}

-- Existing Tavern builder parts (TavernBuilderService) that become reactive.
-- Stations are never tagged (cosmetic and consequential stay apart).
local TavernTags: { [string]: string } = {
	Candle = "Ignite", -- table candles
	FireGlow = "Ignite", -- the hearth flares
	Bottle = "Animate", -- shelf bottles clink (PX03-081 / 084)
	Lintel = "Door", -- the front door (PX03-037)
}

-- Existing parts of a built layout (Config/Layouts props, by name) that become
-- reactive: the Hollowmere bell tower bell rings for world events (PX03-085).
local LayoutTags: { [string]: { [string]: string } } = {
	Hollowmere = { Bell = "Chime" },
}

-- PX03-040: a harmless experiment rack beside every PracticeDummy stand.
export type RackProp = {
	name: string,
	react: string,
	offset: Vector3,
	size: Vector3,
	color: Color3,
	shape: string?,
}
local ExperimentRack: { RackProp } = {
	{
		name = "PracticeCandle",
		react = "Ignite",
		offset = V(3, 0, -4),
		size = V(0.5, 1.2, 0.5),
		color = rgb(240, 225, 190),
	},
	{
		name = "FrostBasin",
		react = "Freeze",
		offset = V(3, 0, 4),
		size = V(2, 0.6, 2),
		color = rgb(120, 160, 200),
		shape = "Cylinder",
	},
	{ name = "StormRod", react = "Spark", offset = V(6, 0, -2), size = V(0.3, 3, 0.3), color = rgb(150, 150, 165) },
	{
		name = "PracticeTome",
		react = "Levitate",
		offset = V(6, 0, 2),
		size = V(1, 0.3, 0.8),
		color = rgb(110, 70, 140),
	},
	{
		name = "DustyShield",
		react = "Clean",
		offset = V(0, 0, -6),
		size = V(1.4, 1.4, 0.2),
		color = rgb(120, 115, 100),
	},
	{
		name = "SunGlass",
		react = "Illuminate",
		offset = V(0, 0, 6),
		size = V(0.8, 0.8, 0.8),
		color = rgb(230, 220, 160),
		shape = "Ball",
	},
}

-- Report names of the Hollowmere layout roads (Config/Layouts/Hollowmere.roads order).
local RoadNames = {
	"main road north-south",
	"east-west road",
	"west lane",
	"farm track",
	"chapel path",
	"mill path",
	"Market Street to the docks",
	"manor road",
	"mine road",
	"trail to the bandit camp",
	"swamp path",
}

-- PX05-33 approved roadside decorations (greybox), one per empty stretch the
-- audit found worth filling; placed beside the road, never on it. Kinds:
-- Lantern (an Ignite lamp post), Milestone (an Illuminate carved stone),
-- Shrine (a wayside shrine that glows at dusk). No encounter, no loot.
export type Roadside = { id: string, layout: string, kind: string, at: Vector3, road: string }
local RoadsideKinds: { [string]: { react: string, size: Vector3, color: Color3, shape: string? } } = {
	Lantern = { react = "Ignite", size = V(0.6, 6, 0.6), color = rgb(70, 60, 50) },
	Milestone = { react = "Illuminate", size = V(1.6, 2.4, 0.8), color = rgb(150, 145, 135) },
	Shrine = { react = "Clean", size = V(2, 3, 1.2), color = rgb(160, 150, 130) },
}
local Roadside: { Roadside } = {
	-- The one empty stretch at the default reach: the north road between the
	-- mine-road junction and the manor-road junction (0, -380) -> (0, -279).
	{
		id = "H.Roadside.NorthMilestone",
		layout = "Hollowmere",
		kind = "Milestone",
		at = V(10, 0, -329),
		road = "main road north-south",
	},
	-- The longest stretch of the tighter look (reach 30): the manor road.
	{
		id = "H.Roadside.ManorLantern",
		layout = "Hollowmere",
		kind = "Lantern",
		at = V(-90, 0, -277),
		road = "manor road",
	},
}

-- PX03-046 rooftop / high viewpoints (Hollowmere): standing here shows the
-- view caption once per session. `y` = the lowest root height that counts.
local Viewpoints = {
	{ id = "BellTower", layout = "Hollowmere", at = V(137, 41, -150), radius = 8, y = 38 },
	{ id = "InnTerrace", layout = "Hollowmere", at = V(-40, 13, -30), radius = 14, y = 11 },
	{ id = "WatchtowerHill", layout = "Hollowmere", at = V(-92, 26, -196), radius = 18, y = 20 },
}

-- PX03-047 underground identities, by Config/Layouts building type
-- (shape "underground"): a gentle local colour tint and an occasional motif.
local Underground: { [string]: { tint: Color3, motif: string, color: Color3 } } = {
	Crypt = { tint = rgb(255, 228, 200), motif = "Motes", color = rgb(255, 210, 150) },
	MillBasement = { tint = rgb(240, 230, 205), motif = "Dust", color = rgb(220, 200, 160) },
	Sewer = { tint = rgb(205, 230, 210), motif = "Haze", color = rgb(150, 190, 160) },
}

-- PX03-083 / 089 / PX05-35 regional and neighborhood phenomena (place key:
-- T = Tavern, H / S / M / A = region, <hub> = neighborhood).
local Phenomena: { [string]: { motif: string, color: Color3 } } = {
	T = { motif = "Embers", color = rgb(255, 170, 90) },
	H = { motif = "Pollen", color = rgb(255, 240, 160) },
	S = { motif = "Wisp", color = rgb(200, 235, 255) },
	M = { motif = "Crystal", color = rgb(220, 240, 255) },
	A = { motif = "Stars", color = rgb(255, 245, 210) },
	["H.HOME"] = { motif = "Motes", color = rgb(255, 220, 150) }, -- Willowbrook
	["S.HOME"] = { motif = "Ray", color = rgb(210, 240, 255) }, -- Silvergrove
	["M.HOME"] = { motif = "Frost", color = rgb(220, 240, 255) }, -- Mooncrest
	["A.HOME"] = { motif = "Stars", color = rgb(235, 225, 255) }, -- Aetherhaven
}

-- PX03-086 / 048 weather transitions (Workspace Weather, WorldService).
local Weather: { [string]: { motif: string, color: Color3 } } = {
	Clear = { motif = "Ray", color = rgb(255, 245, 200) },
	Rain = { motif = "Haze", color = rgb(180, 200, 225) },
	Fog = { motif = "Haze", color = rgb(220, 220, 220) },
	Thunderstorm = { motif = "Crackle", color = rgb(190, 195, 255) },
	Aurora = { motif = "Wisp", color = rgb(170, 255, 220) },
}

-- PX03-087 rare night spectacles: chosen per world day and place (WorldRules.rare),
-- never announced, never rewarded.
local Rare = {
	{ id = "Starfall", motif = "Stars", color = rgb(255, 250, 220) },
	{ id = "Comet", motif = "Comet", color = rgb(200, 230, 255) },
	{ id = "Lanternmoths", motif = "Lantern", color = rgb(255, 210, 140) },
}

-- PX03-049 wildlife ambience by Config/Wildlife047 behavior.
local Wildlife: { [string]: { motif: string, color: Color3 } } = {
	shy = { motif = "Leaves", color = rgb(150, 190, 110) },
	flee = { motif = "Dust", color = rgb(200, 185, 150) },
	path = { motif = "Motes", color = rgb(240, 230, 170) },
	anomaly = { motif = "Wisp", color = rgb(190, 170, 255) },
}

local Caps = table.freeze({
	ReactRadius = 7, -- studs from a spell's end point (or burst edge) to a reactive decoration
	PropCooldown = 2, -- seconds before the same decoration reacts again
	MaxReactions = 6, -- decorations reacting at once (client)
	FixtureRadius = 90, -- server: players this close see a fixture's reaction
	BeatGap = 20, -- seconds between ambient beats; one foreground beat at a time
	MomentRadius = 45, -- studs from a vignette anchor
	MomentCooldown = 90, -- bible initial tuning: 90 s local per-event cooldown
	CombatQuiet = 8, -- seconds after taking damage or casting with no ambience
	DoorRadius = 12,
	DoorCooldown = 60,
	AnimateMin = 25, -- Tavern animated objects, seconds between
	AnimateMax = 45,
	PhenomenonMin = 50,
	PhenomenonMax = 90,
	WildlifeRadius = 40,
	WildlifeGap = 25,
	MysteryRadius = 40,
	LandmarkRadius = 70,
	DisplayRadius = 14,
	DisplayCooldown = 60,
	RareOneIn = 5, -- one world night in five has a rare spectacle per place
	RareSeconds = 25,
	CardSeconds = 6, -- discovery moment card
	PropOffset = V(5, 0, 3), -- vignette prop beside its anchor
})

return table.freeze({
	Version = 1,
	Reactions = table.freeze(Reactions),
	FixtureLooks = table.freeze(FixtureLooks),
	TavernTags = table.freeze(TavernTags),
	LayoutTags = table.freeze(LayoutTags),
	ExperimentRack = table.freeze(ExperimentRack),
	RoadNames = table.freeze(RoadNames),
	RoadsideKinds = table.freeze(RoadsideKinds),
	Roadside = table.freeze(Roadside),
	Viewpoints = table.freeze(Viewpoints),
	Underground = table.freeze(Underground),
	Phenomena = table.freeze(Phenomena),
	Weather = table.freeze(Weather),
	Rare = table.freeze(Rare),
	Wildlife = table.freeze(Wildlife),
	Caps = Caps,
})
