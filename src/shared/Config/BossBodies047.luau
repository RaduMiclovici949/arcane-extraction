--!strict
-- 0.47 E OB-E-30a: one representative greybox body per permanent boss (the
-- 8 inherited H.B1..A.B2 + the 8 new GDE.Boss.01-08), replacing the shared
-- Config/Guards stand-in body. Data only; built by server Enemies/BossBody
-- (welded Util/Build parts on the AI root). The boss's Config/Guards type
-- still drives its AI (melee, ranges, speed): only the body changes.
-- Founder FA-0.47-08: real 3D models are the 0.5 visual update; until then a
-- lean greybox with a distinct silhouette, scale, palette and one signature
-- prop is accepted. Drop-in: a Model named by the boss key (e.g.
-- "GDE.Boss.01", "H.B1") in ServerStorage.BossAssets (or MapAssets) replaces
-- the greybox automatically (Enemies/BossBody: its PrimaryPart, else its
-- pivot, stands on the boss's ground point, front = the model's -Z).
--
-- Part coordinates: studs at scale 1, ground point under the body = origin,
-- y up, front = -Z; `scale` multiplies sizes and positions. Cylinders run
-- along X (vertical ones are tilted 90 degrees about Z). Exactly one part is
-- `focal`: it is built as "Head" (the client intent / telegraph markers sit
-- on it) and is the bible's named focal point. `prop` marks the signature
-- prop. `source` = the bible art_identity (new bosses) or
-- presentation_and_counterplay (inherited); the silhouette, palette and prop
-- are read from it.
-- [DEFAULT] (0.47 autonomous design): every shape, size, scale and color.

export type Tone = "primary" | "secondary" | "accent" | "glow"
export type Part = {
	name: string,
	shape: "Block" | "Ball" | "Cylinder" | "Wedge",
	size: Vector3,
	at: Vector3,
	tilt: Vector3?, -- degrees (X, Y, Z)
	tone: Tone,
	focal: boolean?,
	prop: boolean?,
}
export type Body = {
	id: string,
	silhouette: string,
	scale: number,
	material: string, -- Enum.Material name of the non-glowing parts
	palette: { primary: Color3, secondary: Color3, accent: Color3, glow: Color3 },
	source: string,
	prop: string, -- the signature prop's part name
	parts: { Part },
}

local V = Vector3.new
local rgb = Color3.fromRGB
local UP = V(0, 0, 90) -- tilt that stands a cylinder upright

local function block(name: string, size: Vector3, at: Vector3, tone: Tone, tilt: Vector3?): Part
	return { name = name, shape = "Block", size = size, at = at, tone = tone, tilt = tilt }
end
local function ball(name: string, d: number, at: Vector3, tone: Tone): Part
	return { name = name, shape = "Ball", size = V(d, d, d), at = at, tone = tone }
end
local function vcyl(name: string, height: number, d: number, at: Vector3, tone: Tone): Part
	return { name = name, shape = "Cylinder", size = V(height, d, d), at = at, tone = tone, tilt = UP }
end
local function hcyl(name: string, length: number, d: number, at: Vector3, tone: Tone, tilt: Vector3?): Part
	return { name = name, shape = "Cylinder", size = V(length, d, d), at = at, tone = tone, tilt = tilt }
end
local function wedge(name: string, size: Vector3, at: Vector3, tone: Tone, tilt: Vector3?): Part
	return { name = name, shape = "Wedge", size = size, at = at, tone = tone, tilt = tilt }
end
local function focal(part: Part): Part
	part.focal = true
	return part
end
local function prop(part: Part): Part
	part.prop = true
	return part
end
local function palette(primary: Color3, secondary: Color3, accent: Color3, glow: Color3)
	return { primary = primary, secondary = secondary, accent = accent, glow = glow }
end

local bodies: { Body } = {
	-- inherited permanent bosses (bible presentation_and_counterplay)
	{
		id = "H.B1",
		silhouette = "bell",
		scale = 1.5,
		material = "Slate",
		palette = palette(rgb(181, 140, 60), rgb(96, 104, 108), rgb(60, 66, 70), rgb(120, 200, 230)),
		source = "Bell silhouette, damp stone and brass; make each ring, high-water mark, wheel and clapper exposure distinct.",
		prop = "Release wheel",
		parts = {
			vcyl("Bell", 4.5, 5, V(0, 4.5, 0), "primary"),
			vcyl("Bell lip", 0.8, 6.2, V(0, 2.4, 0), "primary"),
			block("Crown", V(2, 1.2, 2), V(0, 7.3, 0), "secondary"),
			focal(ball("Clapper", 1.6, V(0, 1.4, 0), "glow")),
			prop(hcyl("Release wheel", 0.5, 3.4, V(3.4, 4, 0), "accent")),
		},
	},
	{
		id = "H.B2",
		silhouette = "hound",
		scale = 1.4,
		material = "Basalt",
		palette = palette(rgb(38, 38, 44), rgb(110, 110, 120), rgb(150, 82, 40), rgb(255, 90, 60)),
		source = "Anchor collar and broken gate tell the story; charge and unclipping must be unmistakable.",
		prop = "Anchor collar",
		parts = {
			block("Body", V(3, 2.6, 6.5), V(0, 3, 0.5), "primary"),
			block("Forelegs", V(2.6, 2, 1.2), V(0, 1, -2), "primary"),
			block("Hindlegs", V(2.6, 2, 1.2), V(0, 1, 3), "primary"),
			focal(block("Muzzle", V(2, 2, 2.6), V(0, 4, -3.6), "glow")),
			prop(hcyl("Anchor collar", 0.8, 3.6, V(0, 4, -2.3), "accent", V(0, 90, 0))),
			wedge("Anchor fluke", V(0.6, 1.6, 2), V(0, 1.6, -2.6), "secondary"),
		},
	},
	{
		id = "S.B1",
		silhouette = "diver",
		scale = 1.4,
		material = "Fabric",
		palette = palette(rgb(92, 110, 96), rgb(190, 150, 70), rgb(50, 54, 60), rgb(90, 220, 190)),
		source = "Snagged weights, diving line and safe rock posts; separate water spectacle from hazard.",
		prop = "Diving line",
		parts = {
			block("Suit", V(3, 3.4, 2), V(0, 3.4, 0), "primary"),
			block("Boots", V(2.8, 1.6, 2.2), V(0, 0.8, 0), "accent"),
			ball("Helmet", 3, V(0, 6.4, 0), "secondary"),
			focal(hcyl("Porthole", 0.4, 1.6, V(0, 6.4, -1.4), "glow", V(0, 90, 0))),
			block("Lead weights", V(3.6, 0.8, 2.4), V(0, 2.2, 0), "accent"),
			prop(vcyl("Diving line", 7, 0.3, V(0, 11.3, 0), "secondary")),
		},
	},
	{
		id = "S.B2",
		silhouette = "ledger golem",
		scale = 1.6,
		material = "Marble",
		palette = palette(rgb(70, 96, 78), rgb(205, 175, 80), rgb(120, 112, 100), rgb(255, 236, 140)),
		source = "Serial stamp, floor seals and open audit window; readable evidence rather than arbitrary invulnerability.",
		prop = "Serial stamp",
		parts = {
			block("Ledger torso", V(4.4, 3.6, 2.6), V(0, 4.4, 0), "primary"),
			block("Ledger legs", V(3.6, 2.6, 2.2), V(0, 1.3, 0), "accent"),
			block("Pagehead", V(2.2, 1.8, 2), V(0, 7.1, 0), "secondary"),
			focal(block("Audit window", V(2.4, 1.6, 0.3), V(0, 4.6, -1.4), "glow")),
			prop(vcyl("Serial stamp", 2.4, 2, V(3, 3, 0), "secondary")),
		},
	},
	{
		id = "M.B1",
		silhouette = "three-cowl choir",
		scale = 1.5,
		material = "Fabric",
		palette = palette(rgb(40, 52, 96), rgb(226, 214, 180), rgb(170, 40, 50), rgb(170, 190, 255)),
		source = "Three distinct citations, lecterns and credited shelves; audio has readable non-audio equivalent.",
		prop = "Citation page",
		parts = {
			wedge("Choir robe", V(5.6, 5, 3), V(0, 2.5, 0), "primary"),
			block("Left cowl", V(1.6, 1.8, 1.6), V(-1.9, 5.6, 0), "primary"),
			focal(block("Middle cowl", V(1.8, 2, 1.8), V(0, 6.1, 0), "glow")),
			block("Right cowl", V(1.6, 1.8, 1.6), V(1.9, 5.6, 0), "primary"),
			prop(block("Citation page", V(2.4, 3, 0.2), V(0, 4, -2), "secondary", V(-15, 0, 0))),
			block("Erratum seal", V(0.8, 0.8, 0.3), V(0, 4.3, -2.2), "accent"),
		},
	},
	{
		id = "M.B2",
		silhouette = "relay pylon",
		scale = 1.7,
		material = "Metal",
		palette = palette(rgb(176, 104, 60), rgb(236, 232, 220), rgb(230, 190, 40), rgb(90, 170, 255)),
		source = "Marked contacts, dry isolation lever and return-light exposure; distinguish safe and live circuit.",
		prop = "Isolation lever",
		parts = {
			vcyl("Pylon", 6.5, 1.8, V(0, 3.25, 0), "primary"),
			vcyl("Insulator", 0.6, 3.4, V(0, 4.2, 0), "secondary"),
			vcyl("Upper insulator", 0.6, 3, V(0, 5.4, 0), "secondary"),
			block("Contact arms", V(5.6, 0.6, 0.6), V(0, 6.2, 0), "accent"),
			focal(ball("Return light", 1.8, V(0, 7.3, 0), "glow")),
			prop(block("Isolation lever", V(0.5, 2.6, 0.5), V(1.6, 2.2, -0.8), "accent", V(0, 0, -25))),
		},
	},
	{
		id = "A.B1",
		silhouette = "crowned proxy",
		scale = 1.8,
		material = "Marble",
		palette = palette(rgb(96, 52, 130), rgb(222, 218, 210), rgb(212, 176, 70), rgb(255, 235, 180)),
		source = "Public lecterns, restricted lanes and delegation completion; no implication of defeating all palace authority.",
		prop = "Delegation scepter",
		parts = {
			wedge("Mantle", V(4.8, 5.2, 3), V(0, 2.6, 0.2), "primary"),
			block("Shoulders", V(4.4, 1, 2), V(0, 5.3, 0), "primary"),
			focal(block("Mask", V(1.6, 2, 1.4), V(0, 6.6, 0), "secondary")),
			block("Crown", V(2, 0.8, 1.8), V(0, 8, 0), "accent"),
			prop(vcyl("Delegation scepter", 6, 0.4, V(2.6, 3.6, -0.6), "accent")),
			ball("Scepter light", 0.9, V(2.6, 6.8, -0.6), "glow"),
		},
	},
	{
		id = "A.B2",
		silhouette = "anchorage keeper",
		scale = 1.8,
		material = "Metal",
		palette = palette(rgb(36, 54, 90), rgb(60, 170, 170), rgb(196, 150, 70), rgb(200, 60, 60)),
		source = "Berth tones, flags, counterweights and neutral-tension strike window; show public retreat.",
		prop = "Berth flag",
		parts = {
			block("Hull torso", V(4, 3.6, 2.6), V(0, 4, 0), "primary"),
			block("Legs", V(3.2, 2.2, 2), V(0, 1.1, 0), "primary"),
			focal(ball("Tone lantern", 1.8, V(0, 6.6, 0), "secondary")),
			block("Port counterweight", V(1.4, 2, 1.4), V(-2.9, 2.6, 0), "accent"),
			block("Starboard counterweight", V(1.4, 2, 1.4), V(2.9, 2.6, 0), "accent"),
			prop(block("Berth flag", V(0.2, 1.6, 2.4), V(-1.2, 8.4, 1.4), "glow")),
			vcyl("Flag pole", 4, 0.25, V(-1.2, 7.4, 2.6), "accent"),
		},
	},
	-- new permanent bosses (bible art_identity)
	{
		id = "GDE.Boss.01",
		silhouette = "waterwheel",
		scale = 2.2,
		material = "WoodPlanks",
		palette = palette(rgb(120, 86, 52), rgb(84, 62, 40), rgb(70, 140, 200), rgb(110, 220, 255)),
		source = "A colossal wooden waterwheel held together by glowing river chains, with a heart visible through the spokes.",
		prop = "River chain",
		parts = {
			hcyl("Wheel rim", 1.2, 7, V(0, 3.6, 0), "primary", V(0, 90, 0)),
			block("Spokes", V(0.6, 6.4, 0.6), V(0, 3.6, -0.3), "secondary"),
			block("Crossed spokes", V(6.4, 0.6, 0.6), V(0, 3.6, -0.3), "secondary"),
			focal(ball("River heart", 1.6, V(0, 3.6, -0.8), "glow")),
			prop(block("River chain", V(7.2, 0.35, 0.35), V(0, 3.6, -0.9), "accent", V(0, 0, 45))),
		},
	},
	{
		id = "GDE.Boss.02",
		silhouette = "spectral yew",
		scale = 2.4,
		material = "Wood",
		palette = palette(rgb(70, 58, 50), rgb(46, 84, 66), rgb(40, 40, 46), rgb(200, 240, 170)),
		source = "An immense spectral yew tree with lanterns containing forgotten names.",
		prop = "Name lantern",
		parts = {
			vcyl("Trunk", 4.5, 2, V(0, 2.25, 0), "primary"),
			ball("Canopy", 5.5, V(0, 6, 0), "secondary"),
			wedge("Roots", V(4, 1, 2), V(0, 0.5, -1.4), "primary"),
			focal(block("Knot face", V(1.4, 1.4, 0.4), V(0, 3.4, -1.05), "glow")),
			prop(ball("Name lantern", 0.9, V(2.2, 4.2, -1.6), "glow")),
		},
	},
	{
		id = "GDE.Boss.03",
		silhouette = "brass regulator serpent",
		scale = 1.9,
		material = "Metal",
		palette = palette(rgb(184, 140, 64), rgb(118, 80, 46), rgb(210, 230, 235), rgb(150, 230, 255)),
		source = "A serpentine wind elemental trapped inside a brass tidal regulator.",
		prop = "Pressure valve",
		parts = {
			vcyl("Regulator", 4.5, 4, V(0, 2.25, 0), "primary"),
			vcyl("Regulator cap", 0.8, 4.6, V(0, 4.9, 0), "secondary"),
			ball("Wind coil", 1.6, V(0.8, 5.9, 0), "accent"),
			focal(ball("Serpent head", 1.4, V(-0.3, 7, -0.4), "glow")),
			prop(hcyl("Pressure valve", 0.4, 1.8, V(2.2, 2.6, 0), "secondary")),
		},
	},
	{
		id = "GDE.Boss.04",
		silhouette = "crowned sea elemental",
		scale = 2.6,
		material = "Glass",
		palette = palette(rgb(40, 110, 150), rgb(30, 70, 110), rgb(150, 150, 160), rgb(200, 240, 255)),
		source = "A colossal sea elemental crowned with shattered storm bells.",
		prop = "Storm bell",
		parts = {
			wedge("Wave body", V(5, 5.4, 3.6), V(0, 2.7, 0.4), "primary"),
			ball("Shoulders", 4, V(0, 5.2, 0), "secondary"),
			focal(ball("Sea face", 2, V(0, 6.9, -0.4), "glow")),
			prop(vcyl("Storm bell", 1, 1.2, V(-0.9, 8.3, 0), "accent")),
			vcyl("Shattered bell", 0.8, 0.9, V(0.9, 8.2, 0), "accent"),
		},
	},
	{
		id = "GDE.Boss.05",
		silhouette = "orbiting star construct",
		scale = 2,
		material = "Glass",
		palette = palette(rgb(40, 40, 90), rgb(120, 120, 170), rgb(20, 20, 30), rgb(255, 240, 160)),
		source = "A celestial construct with six orbiting stars and one missing seventh.",
		prop = "Missing seventh",
		parts = {
			focal(ball("Core", 2.6, V(0, 4.5, 0), "primary")),
			hcyl("Orbit", 0.2, 7, V(0, 4.5, 0), "secondary", UP),
			vcyl("Plinth", 3.2, 1, V(0, 1.6, 0), "secondary"),
			ball("Star", 0.8, V(3.5, 4.5, 0), "glow"),
			ball("Star", 0.8, V(-3.5, 4.5, 0), "glow"),
			ball("Star", 0.8, V(1.75, 4.5, 3.03), "glow"),
			ball("Star", 0.8, V(-1.75, 4.5, 3.03), "glow"),
			ball("Star", 0.8, V(-1.75, 4.5, -3.03), "glow"),
			ball("Star", 0.8, V(0, 4.5, -3.5), "glow"),
			prop(ball("Missing seventh", 0.8, V(1.75, 4.5, -3.03), "accent")),
		},
	},
	{
		id = "GDE.Boss.06",
		silhouette = "suspended arch",
		scale = 2.5,
		material = "Cobblestone",
		palette = palette(rgb(150, 140, 120), rgb(110, 102, 90), rgb(90, 70, 50), rgb(255, 190, 110)),
		source = "A towering guardian composed of suspended fragments of an ancient arch.",
		prop = "Arch fragment",
		parts = {
			block("Left pier", V(1.4, 4.4, 1.4), V(-1.8, 2.2, 0), "primary"),
			block("Right pier", V(1.4, 4.4, 1.4), V(1.8, 2.2, 0), "primary"),
			block("Lintel", V(5.4, 1.2, 1.6), V(0, 5.4, 0), "secondary", V(0, 0, 8)),
			focal(wedge("Keystone", V(1.4, 1.6, 1.4), V(0, 7, 0), "glow", V(0, 0, 180))),
			prop(block("Arch fragment", V(1.2, 1, 1.2), V(2.6, 7.4, 0.4), "secondary", V(20, 0, 30))),
		},
	},
	{
		id = "GDE.Boss.07",
		silhouette = "astral wyrm",
		scale = 2.4,
		material = "Glass",
		palette = palette(rgb(200, 196, 214), rgb(70, 60, 110), rgb(40, 34, 60), rgb(255, 160, 220)),
		source = "A spectral astral wyrm whose ribs contain dying stars.",
		prop = "Dying star",
		parts = {
			hcyl("Spine", 9, 1.4, V(0, 2.6, 1), "primary", V(0, 90, 0)),
			block("Ribs", V(4, 3, 0.4), V(0, 2.6, 0), "primary"),
			block("Hind ribs", V(3.4, 2.6, 0.4), V(0, 2.6, 2.6), "primary"),
			focal(wedge("Skull", V(2, 1.8, 3), V(0, 3.2, -4.6), "secondary", V(0, 180, 0))),
			prop(ball("Dying star", 1.2, V(0, 2.6, 1.2), "glow")),
		},
	},
	{
		id = "GDE.Boss.08",
		silhouette = "threshold sentinel",
		scale = 2.7,
		material = "DiamondPlate",
		palette = palette(rgb(70, 74, 90), rgb(46, 48, 60), rgb(150, 156, 170), rgb(255, 180, 90)),
		source = "A colossal threshold sentinel with a sunrise trapped behind its chest plates.",
		prop = "Trapped sunrise",
		parts = {
			block("Legs", V(3, 2.6, 1.8), V(0, 1.3, 0), "secondary"),
			block("Torso", V(4.4, 3.4, 2.2), V(0, 4.3, 0), "primary"),
			block("Chest plates", V(3.2, 2.4, 0.4), V(0, 4.4, -1.2), "accent"),
			prop(hcyl("Trapped sunrise", 0.3, 2.2, V(0, 4.4, -1.45), "glow", V(0, 90, 0))),
			focal(block("Helm", V(1.8, 1.8, 1.8), V(0, 6.9, 0), "secondary")),
		},
	},
}

local byId: { [string]: Body } = {}
for _, body in bodies do
	assert(byId[body.id] == nil, `BossBodies047: duplicate {body.id}`)
	byId[body.id] = body
end

return table.freeze({
	List = bodies,
	ById = byId,
	-- ServerStorage folders searched (in order) for a drop-in Model named by the boss key
	AssetFolders = { "BossAssets", "MapAssets" },
})
