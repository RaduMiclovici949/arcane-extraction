--!strict
-- 0.48 WP04 gameplay feedback (flag Feedback048; docs/audits/0.48/FEEDBACK.md).
-- Presentation data only: nothing here changes a rule, damage, crowd control,
-- reward or timing. The client draws these motifs from facts the server
-- already sends (SpellCast / SpellEnded / CastRejected / DamageFact /
-- SpellFx / EnemyTelegraph / attributes) plus the FeedbackFact facts
-- (FeedbackService). Pure resolution: Shared/Util/FeedbackRules.
--
-- Placeholder art: Util/FeedbackFx draws every motif with plain parts.
-- Sounds: `Sounds` lists the named slots 0.5 fills; every slot is empty
-- ("" = no sound yet), and every critical one already has a visual cue and a
-- caption (Util/Captions), so nothing depends on audio.
-- Numbers marked [DEFAULT] are (0.48 autonomous design), tuned in 0.5 / 0.65.

export type School = {
	color: Color3,
	accent: Color3,
	gesture: string, -- how the hand moves on release (FeedbackFx gesture)
	motif: string, -- particle shape that carries the school (never colour alone)
	impact: string, -- confirmed hit / blast reaction
	miss: string, -- environmental mark where a miss lands on a surface
	sound: string, -- Sounds slot
}

export type Tier = {
	scale: number, -- size of release / impact motifs
	count: number, -- motif pieces at full intensity
	windup: number, -- seconds of visible gathering before release (0 = none)
	ring: boolean, -- an extra release ring (tier III-IV distinction)
	double: boolean, -- a second, slower ring (tier IV)
}

export type Level = {
	id: string,
	glyph: string, -- shape redundancy: the number of marks never relies on colour
	outlines: number, -- concentric telegraph outlines
	pulseHz: number, -- outline pulse (0 = static); always 0 under Reduced motion
	caption: string, -- Strings key for the audio-independent caption
	captionAt: number, -- captions from this level up
}

local Feedback = {}

local rgb = Color3.fromRGB

-- PX03-001: seven school identities (Bible §18: Fire ember / scorch, Frost
-- crystals, Storm branches, Arcane geometric runes, Shadow spectral smoke,
-- Earth heavy stone, Light warm radiance) + the Watch-issued pair.
Feedback.Schools = table.freeze({
	Fire = {
		color = rgb(255, 120, 40),
		accent = rgb(255, 210, 120),
		gesture = "Flick",
		motif = "Ember",
		impact = "Scorch",
		miss = "Scorch",
		sound = "School.Fire",
	},
	Frost = {
		color = rgb(140, 210, 255),
		accent = rgb(235, 250, 255),
		gesture = "Draw",
		motif = "Shard",
		impact = "Crystal",
		miss = "Frost",
		sound = "School.Frost",
	},
	Storm = {
		color = rgb(150, 170, 255),
		accent = rgb(240, 240, 200),
		gesture = "Snap",
		motif = "Fork",
		impact = "Crackle",
		miss = "Char",
		sound = "School.Storm",
	},
	Arcane = {
		color = rgb(190, 120, 255),
		accent = rgb(240, 210, 255),
		gesture = "Trace",
		motif = "Rune",
		impact = "Runes",
		miss = "Glyph",
		sound = "School.Arcane",
	},
	Shadow = {
		color = rgb(90, 60, 130),
		accent = rgb(170, 150, 200),
		gesture = "Sweep",
		motif = "Wisp",
		impact = "Smoke",
		miss = "Stain",
		sound = "School.Shadow",
	},
	Earth = {
		color = rgb(150, 120, 70),
		accent = rgb(120, 190, 90),
		gesture = "Stamp",
		motif = "Chunk",
		impact = "Stone",
		miss = "Crack",
		sound = "School.Earth",
	},
	Light = {
		color = rgb(255, 225, 140),
		accent = rgb(255, 250, 225),
		gesture = "Raise",
		motif = "Ray",
		impact = "Radiance",
		miss = "Glow",
		sound = "School.Light",
	},
	Watch = {
		color = rgb(90, 150, 230),
		accent = rgb(230, 235, 245),
		gesture = "Badge",
		motif = "Seal",
		impact = "Seal",
		miss = "Seal",
		sound = "School.Watch",
	},
} :: { [string]: School })

-- Spell element -> school. A spell without an element (the Watch-issued
-- "Police" kind: Bind, Siren Light) uses the Watch profile.
Feedback.SchoolOfElement = table.freeze({
	Fire = "Fire",
	Frost = "Frost",
	Storm = "Storm",
	Arcane = "Arcane",
	Shadow = "Shadow",
	Earth = "Earth",
	Light = "Light",
} :: { [string]: string })
Feedback.WatchKind = "Police"

-- PX03-002 / PX03-007: tier I-IV intensity. [DEFAULT] (0.48 autonomous design)
Feedback.Tiers = table.freeze({
	{ scale = 1, count = 3, windup = 0, ring = false, double = false },
	{ scale = 1.15, count = 4, windup = 0.12, ring = false, double = false },
	{ scale = 1.3, count = 6, windup = 0.2, ring = true, double = false },
	{ scale = 1.5, count = 8, windup = 0.3, ring = true, double = true },
} :: { Tier })

-- Effect intensity setting -> decorative multiplier. Critical cues
-- (telegraphs, hazard warnings, boss phase) ignore it (FeedbackRules.cue).
Feedback.Intensity = table.freeze({ Full = 1, Reduced = 0.5, Minimal = 0 } :: { [string]: number })

-- PX03-017: telegraph hierarchy (greater danger = stronger readable cue).
-- [DEFAULT] (0.48 autonomous design); pulse rates stay under 2 Hz.
Feedback.Levels = table.freeze({
	{ id = "Notice", glyph = "!", outlines = 1, pulseHz = 0, caption = "Ui.Feedback.Tell.Notice", captionAt = 3 },
	{
		id = "Standard",
		glyph = "!!",
		outlines = 1,
		pulseHz = 0.8,
		caption = "Ui.Feedback.Tell.Standard",
		captionAt = 3,
	},
	{ id = "Heavy", glyph = "!!!", outlines = 2, pulseHz = 1.2, caption = "Ui.Feedback.Tell.Heavy", captionAt = 3 },
	{ id = "Deadly", glyph = "!!!!", outlines = 3, pulseHz = 1.6, caption = "Ui.Feedback.Tell.Deadly", captionAt = 3 },
} :: { Level })
-- EnemyTelegraph kind -> base level; rank 3 adds 1, rank 4 / elite adds 1,
-- a boss (model with EncounterId) adds 1 (cap 4).
Feedback.TelegraphBase = table.freeze({
	Melee = 2,
	Ranged = 2,
	Special = 2,
	Pattern = 2,
	Hazard = 2,
	Combo = 1,
} :: { [string]: number })
Feedback.TellPulseCap = 2 -- Hz, hard cap on any pulsing outline

-- Photosensitivity (Bible §24 "no hazardous flashing"): at most 3 flashes a
-- second anywhere (WCAG 2.3.1 general flash threshold); safe mode: 1 a second,
-- never white, never more opaque than SafeMinTransparency. A flash the gate
-- refuses is drawn as a soft, non-flashing mark, so no information is lost.
Feedback.Flash = table.freeze({
	MaxPerSecond = 3,
	SafeMaxPerSecond = 1,
	SafeMinTransparency = 0.55,
})

-- PX03-013: personalities the canon already gives (Enemies047 behaviour
-- families; legacy Config/Guards types). Shown as one line on the intent board.
Feedback.Personalities = table.freeze({
	"Aggressive",
	"Cowardly",
	"Territorial",
	"Defensive",
	"Ambusher",
	"Pack",
	"Distant",
	"Relentless",
})
-- Enemies047 family -> personality, hit reaction and the tell motif.
Feedback.Families = table.freeze({
	caster = { personality = "Distant", reaction = "Recoil", tell = "Rune" }, -- a rune circle gathers
	guardian = { personality = "Defensive", reaction = "Brace", tell = "Shield" }, -- the guard plate rises
	skirmisher = { personality = "Aggressive", reaction = "Stagger", tell = "Streak" }, -- a lunge line
	ambusher = { personality = "Ambusher", reaction = "Stagger", tell = "Leaves" }, -- rustling cover
	hunter = { personality = "Relentless", reaction = "Recoil", tell = "Lens" }, -- the sight locks
	pack = { personality = "Pack", reaction = "Stagger", tell = "Pulse" }, -- the call to the pack
	fleer = { personality = "Cowardly", reaction = "Flinch", tell = "Motes" }, -- a nervous flutter
} :: { [string]: { personality: string, reaction: string, tell: string } })
-- Legacy Config/Guards types (no Enemies047 family) -> family look.
Feedback.LegacyGuards = table.freeze({
	Bandit = "skirmisher",
	BanditArcher = "caster",
	BanditBrute = "guardian",
	BanditChief = "skirmisher",
	ConstableT1 = "guardian",
	ConstableT2 = "guardian",
	ConstableT3 = "guardian",
	ConstableT4 = "guardian",
	GiantRat = "fleer",
	GoldenGoblin = "fleer",
	GuardHound = "pack",
	ManorGuard = "guardian",
	Mimic = "ambusher",
	MineGolem = "guardian",
	MoonRat = "fleer",
	NightBandit = "ambusher",
	Nightstalker = "hunter",
	PatrolCaptain = "guardian",
	RestlessBones = "skirmisher",
	SwampWitch = "caster",
	Toad = "fleer",
	VaultKeeper = "guardian",
	Warden = "guardian",
} :: { [string]: string })
-- Territorial guards (they hold a post: the leash), shown instead of the family word.
Feedback.Territorial = table.freeze({
	ConstableT1 = true,
	ConstableT2 = true,
	ConstableT3 = true,
	ConstableT4 = true,
	ManorGuard = true,
	PatrolCaptain = true,
	Warden = true,
} :: { [string]: boolean })

-- PX03-018 / PX03-019: boss phase and defeat identity. One defeat style per
-- boss (the 16 permanent bosses + the 4 event bosses). Styles are motifs in
-- Util/FeedbackFx; the boss's own colour comes from `color`.
Feedback.BossDefeats = table.freeze({
	["H.B1"] = { style = "Toll", color = rgb(200, 180, 120) }, -- Bellkeeper Under the Weir
	["H.B2"] = { style = "Crumble", color = rgb(70, 70, 80) }, -- The Blackstone Hound
	["S.B1"] = { style = "Toll", color = rgb(90, 150, 200) }, -- The Bell Diver
	["S.B2"] = { style = "Coins", color = rgb(230, 190, 80) }, -- The Exchequer Golem
	["M.B1"] = { style = "Pages", color = rgb(235, 225, 200) }, -- The Errata Choir
	["M.B2"] = { style = "Sparks", color = rgb(150, 190, 255) }, -- Relay Custodian
	["A.B1"] = { style = "Crown", color = rgb(220, 190, 255) }, -- The Crown's Proxy
	["A.B2"] = { style = "Anchor", color = rgb(160, 200, 220) }, -- Keeper of Last Anchorage
	["GDE.Boss.01"] = { style = "Wheel", color = rgb(110, 170, 160) }, -- Reedwheel
	["GDE.Boss.02"] = { style = "Petals", color = rgb(120, 160, 90) }, -- Mournroot
	["GDE.Boss.03"] = { style = "Vent", color = rgb(150, 200, 220) }, -- The Galeheart
	["GDE.Boss.04"] = { style = "Calm", color = rgb(120, 140, 220) }, -- Tempest
	["GDE.Boss.05"] = { style = "Stars", color = rgb(250, 240, 180) }, -- Asterion
	["GDE.Boss.06"] = { style = "Keystone", color = rgb(170, 160, 140) }, -- The Gatekeeper
	["GDE.Boss.07"] = { style = "Embers", color = rgb(230, 110, 60) }, -- Vharax
	["GDE.Boss.08"] = { style = "Shutdown", color = rgb(130, 120, 200) }, -- The Horizon Sentinel
	["EB.EV11.M"] = { style = "Crumble", color = rgb(120, 120, 140) }, -- Slate Warden (M)
	["EB.EV11.A"] = { style = "Crumble", color = rgb(150, 140, 190) }, -- Slate Warden (A)
	["EB.EV14.H"] = { style = "Crown", color = rgb(160, 150, 120) }, -- The Hollow King (H)
	["EB.EV14.M"] = { style = "Crown", color = rgb(150, 170, 200) }, -- The Hollow King (M)
} :: { [string]: { style: string, color: Color3 } })

-- World events: one motif per Events047 kind; the 0.46 events EV1-14 get the
-- kind their objective reads as (Bible Event_feedback_80 objectives).
Feedback.EventKinds = table.freeze({
	rescue = { motif = "Beacon", color = rgb(255, 200, 120) },
	containment = { motif = "Seal", color = rgb(170, 130, 255) },
	defense = { motif = "Shield", color = rgb(120, 170, 255) },
	traversal = { motif = "Path", color = rgb(130, 220, 170) },
	investigation = { motif = "Lens", color = rgb(240, 230, 150) },
	restoration = { motif = "Bloom", color = rgb(140, 220, 120) },
	escort = { motif = "Lantern", color = rgb(255, 180, 90) },
	purification = { motif = "Radiance", color = rgb(255, 245, 210) },
	chain = { motif = "Links", color = rgb(200, 200, 230) },
} :: { [string]: { motif: string, color: Color3 } })
Feedback.ExistingEvents = table.freeze({
	EV1 = "containment", -- Bramble Squall: recharge ground rods in calm pockets
	EV2 = "escort", -- Dry Run: keep the wagon on its signed route
	EV3 = "investigation", -- Meadow Fall: locate impact marks
	EV4 = "restoration", -- Mire Cure: timed ingredient exchange
	EV5 = "rescue", -- Lowwater Team: supply bundle to a refuge
	EV6 = "traversal", -- Wax Wings: survey marked perches
	EV7 = "investigation", -- Lowwater Broker: follow the whispered clue
	EV8 = "defense", -- Bramble Watch: protect a relief station
	EV9 = "escort", -- Bonded Run: guarded cargo
	EV10 = "defense", -- Mill Muster: recover supply lanes
	EV11 = "containment", -- Slate Warden: synchronise relic contacts
	EV12 = "traversal", -- Snowline Split: close portals with return routes
	EV13 = "escort", -- Canal Procession: public escort lane
	EV14 = "purification", -- Crypt Muster: break seals, banish the King
} :: { [string]: string })

-- Natural hazards (Config/NaturalHazards047 `kind`): warning level + motif.
Feedback.HazardKinds = table.freeze({
	damage = { level = 3, motif = "Pulse" },
	debuff = { level = 2, motif = "Haze" },
} :: { [string]: { level: number, motif: string } })

-- PX03-021..024: brooms (Config/Brooms ids). Trails are cosmetic only.
Feedback.Brooms = table.freeze({
	Broom_T1 = { trail = "Twigs", color = rgb(170, 130, 80) },
	Broom_T2 = { trail = "Leaves", color = rgb(130, 170, 90) },
	Broom_T3 = { trail = "Motes", color = rgb(220, 230, 240) },
	Broom_T4 = { trail = "Comet", color = rgb(160, 200, 255) },
} :: { [string]: { trail: string, color: Color3 } })
Feedback.DefaultBroom = "Broom_T1"
Feedback.Flight = table.freeze({
	ApproachStuds = 16, -- [DEFAULT] landing ring appears below this height while descending
	ImminentStuds = 5, -- [DEFAULT] ring turns solid
	DescendSpeed = 2, -- [DEFAULT] studs/s down before the ring shows
	StreakSpeed = 18, -- [DEFAULT] studs/s before speed streaks show
	StreakEvery = 0.12, -- [DEFAULT] seconds between streaks at full intensity
})

-- PX03-030: movement transitions (motifs at the feet).
Feedback.Movement = table.freeze({
	Sprint = "Dust",
	Jump = "Puff",
	Land = "Dust",
	Dodge = "Afterimage",
	Mount = "Sparkle",
	Dismount = "Dust",
	LandAfterSeconds = 0.4, -- [DEFAULT] seconds of free fall before a landing puff
})

-- PX03-061..069: production presentation. Facility / station -> motif.
Feedback.Stations = table.freeze({
	Workbench = { motif = "Sparks", color = rgb(255, 190, 110) },
	Workshop = { motif = "Sparks", color = rgb(255, 190, 110) },
	Cauldron = { motif = "Bubbles", color = rgb(120, 220, 150) },
	Enchanting = { motif = "Runes", color = rgb(190, 140, 255) },
	Library = { motif = "Pages", color = rgb(240, 225, 180) },
	Laboratory = { motif = "Bubbles", color = rgb(150, 200, 255) },
	Greenhouse = { motif = "Pollen", color = rgb(190, 230, 120) },
	Appraiser = { motif = "Lens", color = rgb(255, 230, 150) },
	SchoolArchive = { motif = "Pages", color = rgb(240, 225, 180) },
} :: { [string]: { motif: string, color: Color3 } })
Feedback.DefaultStation = "Workshop"
-- Gathering: material family (Items `materialId`) -> harvest motif.
Feedback.Gather = table.freeze({
	Metal = "Chips",
	Bone = "Chips",
	Gem = "Shards",
	Glass = "Shards",
	Wood = "Splinters",
	Cloth = "Threads",
	Essence = "Motes",
} :: { [string]: string })
Feedback.DefaultGather = "Motes"
-- PX03-065: appraisal reveals the report's real fields in this order,
-- one step apart (instant under Reduced motion). Absent fields are skipped.
Feedback.Appraisal = table.freeze({
	Order = { "rarity", "condition", "merchantValue", "tradable", "curse", "certificate" },
	StepSeconds = 0.35, -- [DEFAULT]
})

-- Placeholder motif pieces drawn by Util/FeedbackFx (0.5 replaces them with
-- real particles). shape: Ball / Block / Wedge / Line / Disc / Ring;
-- motion: Rise / Fall / Burst / Drift / Spin / Still (Reduced motion = Still);
-- size in studs at scale 1; spread = radius the pieces scatter in.
export type Motif = {
	shape: string,
	motion: string,
	size: number,
	spread: number,
	transparency: number,
	neon: boolean,
}
local function m(
	shape: string,
	motion: string,
	size: number,
	spread: number,
	transparency: number,
	neon: boolean
): Motif
	return table.freeze({
		shape = shape,
		motion = motion,
		size = size,
		spread = spread,
		transparency = transparency,
		neon = neon,
	})
end
Feedback.Motifs = table.freeze({
	-- school release motifs (PX03-001)
	Ember = m("Ball", "Rise", 0.35, 1.2, 0.2, true),
	Shard = m("Wedge", "Burst", 0.45, 1.4, 0.25, false),
	Fork = m("Line", "Burst", 0.18, 1.6, 0.1, true),
	Rune = m("Ring", "Spin", 1.6, 0, 0.35, true),
	Wisp = m("Ball", "Drift", 0.7, 1.2, 0.55, false),
	Chunk = m("Block", "Fall", 0.5, 1.2, 0.05, false),
	Ray = m("Line", "Burst", 0.12, 1.8, 0.2, true),
	Seal = m("Ring", "Still", 1.8, 0, 0.3, true),
	-- confirmed impacts (PX03-004 / PX03-005)
	Scorch = m("Ball", "Rise", 0.4, 1.6, 0.15, true),
	Crystal = m("Wedge", "Burst", 0.6, 1.6, 0.2, false),
	Crackle = m("Line", "Burst", 0.2, 2, 0.05, true),
	Runes = m("Ring", "Spin", 2.4, 0, 0.3, true),
	Smoke = m("Ball", "Drift", 1, 1.5, 0.5, false),
	Stone = m("Block", "Fall", 0.6, 1.6, 0, false),
	Radiance = m("Line", "Burst", 0.16, 2.2, 0.15, true),
	-- miss marks on a surface (PX03-006): flat, fading, no hit or loot signal
	Frost = m("Disc", "Still", 2.2, 0, 0.45, false),
	Char = m("Disc", "Still", 1.8, 0, 0.35, false),
	Glyph = m("Ring", "Still", 1.8, 0, 0.45, true),
	Stain = m("Disc", "Still", 2, 0, 0.5, false),
	Crack = m("Line", "Still", 0.12, 1.4, 0.2, false),
	Glow = m("Disc", "Still", 2, 0, 0.6, true),
	Fizzle = m("Ball", "Drift", 0.3, 0.6, 0.5, false),
	-- combat states
	Absorb = m("Ball", "Still", 6, 0, 0.75, false),
	Afterimage = m("Block", "Drift", 2, 0, 0.7, false),
	Combo = m("Ring", "Spin", 3, 0, 0.25, true),
	-- enemy reactions (PX03-012)
	Recoil = m("Ball", "Burst", 0.3, 1.2, 0.3, false),
	Brace = m("Wedge", "Still", 0.5, 1.4, 0.3, false),
	Stagger = m("Ball", "Burst", 0.35, 1.5, 0.3, false),
	Flinch = m("Wedge", "Rise", 0.3, 1.2, 0.3, false),
	-- boss defeat styles (PX03-019)
	Toll = m("Ring", "Spin", 5, 0, 0.3, true),
	Crumble = m("Block", "Fall", 1, 3, 0, false),
	Coins = m("Disc", "Fall", 0.6, 3, 0, true),
	Pages = m("Block", "Drift", 0.5, 2.5, 0.1, false),
	Sparks = m("Ball", "Burst", 0.25, 3, 0.05, true),
	Crown = m("Ring", "Rise", 3, 0, 0.2, true),
	Anchor = m("Block", "Fall", 1.2, 2, 0, false),
	Wheel = m("Ring", "Spin", 6, 0, 0.3, false),
	Petals = m("Wedge", "Drift", 0.5, 3, 0.15, false),
	Vent = m("Ball", "Rise", 0.9, 2.5, 0.45, false),
	Calm = m("Ring", "Still", 8, 0, 0.5, false),
	Stars = m("Ball", "Rise", 0.4, 3.5, 0, true),
	Keystone = m("Block", "Fall", 1.6, 1, 0, false),
	Embers = m("Ball", "Rise", 0.4, 3.5, 0.1, true),
	Shutdown = m("Ring", "Still", 4, 0, 0.4, true),
	-- events / hazards
	Beacon = m("Line", "Rise", 0.4, 0.5, 0.3, true),
	Shield = m("Ring", "Still", 6, 0, 0.5, true),
	Path = m("Ring", "Still", 5, 0, 0.5, false),
	Lens = m("Ring", "Spin", 3, 0, 0.4, true),
	Bloom = m("Wedge", "Rise", 0.6, 3, 0.2, false),
	Lantern = m("Ball", "Rise", 0.6, 2, 0.2, true),
	Links = m("Ring", "Spin", 4, 0, 0.4, true),
	Pulse = m("Ring", "Still", 1, 0, 0.35, true),
	Haze = m("Ball", "Drift", 1.4, 2, 0.6, false),
	-- traversal (PX03-021..030)
	Dust = m("Ball", "Drift", 0.6, 1.2, 0.55, false),
	Puff = m("Ball", "Burst", 0.4, 0.8, 0.6, false),
	Sparkle = m("Ball", "Rise", 0.25, 2, 0.1, true),
	Twigs = m("Line", "Fall", 0.12, 0.6, 0.2, false),
	Leaves = m("Wedge", "Drift", 0.3, 0.8, 0.2, false),
	Motes = m("Ball", "Drift", 0.2, 1, 0.2, true),
	Comet = m("Ball", "Still", 0.4, 0.4, 0.2, true),
	Landing = m("Ring", "Still", 4, 0, 0.45, true),
	Streak = m("Line", "Still", 0.08, 2, 0.4, true),
	-- production (PX03-061..069)
	Bubbles = m("Ball", "Rise", 0.35, 1.2, 0.35, false),
	Pollen = m("Ball", "Drift", 0.18, 1.6, 0.2, true),
	Chips = m("Block", "Burst", 0.25, 1, 0.05, false),
	Shards = m("Wedge", "Burst", 0.3, 1, 0.2, false),
	Splinters = m("Line", "Burst", 0.12, 1, 0.05, false),
	Threads = m("Line", "Drift", 0.06, 1, 0.2, false),
	Milestone = m("Ring", "Rise", 3, 0, 0.25, true),
} :: { [string]: Motif })

-- 0.5 audio request list: named slots, empty until 0.5 supplies the assets.
Feedback.Sounds = table.freeze({
	["School.Fire"] = "",
	["School.Frost"] = "",
	["School.Storm"] = "",
	["School.Arcane"] = "",
	["School.Shadow"] = "",
	["School.Earth"] = "",
	["School.Light"] = "",
	["School.Watch"] = "",
	["Spell.Windup"] = "",
	["Spell.Hit"] = "",
	["Spell.Miss"] = "",
	["Spell.Absorb"] = "",
	["Spell.Dodge"] = "",
	["Spell.Combo"] = "",
	["Tell.Heavy"] = "",
	["Tell.Deadly"] = "",
	["Boss.Phase"] = "",
	["Boss.Defeat"] = "",
	["Hazard.Warning"] = "",
	["Event.Stage"] = "",
	["Broom.Mount"] = "",
	["Broom.Wind"] = "",
	["Broom.Land"] = "",
	["Craft.Start"] = "",
	["Craft.Done"] = "",
	["Enchant.Done"] = "",
	["Appraise.Step"] = "",
	["Research.Done"] = "",
	["Gather.Harvest"] = "",
	["Profession.Rank"] = "",
	["Waygate.Channel"] = "",
} :: { [string]: string })

-- Bible candidate rows -> runtime ids (Content/Spell_feedback_128.csv,
-- Encounter_feedback.csv, Event_feedback_80.csv). Spell and encounter keys
-- are the runtime ids; "EVn:R" events map to Events047.Existing runtime
-- "EVn.R". tests/Feedback048 proves every one resolves to real config.
Feedback.Candidates = table.freeze({
	Spells = table.freeze({
		"EmberSpray",
		"Fireball",
		"CinderGuard",
		"FireBomb",
		"FlameWall",
		"CinderStep",
		"Coalbrand",
		"ScorchingRay",
		"Ignite",
		"AshenRing",
		"Cinderfall",
		"FurnaceBreath",
		"SearingHalo",
		"Meteor",
		"PhoenixRebirth",
		"InfernoCrown",
		"PhoenixArc",
		"SolarRupture",
		"FrostBolt",
		"IceShards",
		"HoarfrostMantle",
		"FrostNova",
		"GlacialWard",
		"IceWall",
		"IceBridge",
		"RimeDisk",
		"Blizzard",
		"FrozenTomb",
		"IcicleRain",
		"ShatterOrb",
		"WhiteoutVeil",
		"PermafrostLance",
		"AbsoluteZero",
		"CometOfWinter",
		"GlacierBloom",
		"GlacierSentinel",
		"FeatherFall",
		"Gust",
		"Spark",
		"LightningDash",
		"StaticField",
		"Slipstream",
		"Thunderclap",
		"WindShear",
		"ChainLightning",
		"Overcharge",
		"Thunderbolt",
		"CycloneWard",
		"ForkedJavelin",
		"StormCall",
		"CelestialConductor",
		"EyeOfTheTempest",
		"Skybreak",
		"ThunderRelay",
		"ArcaneWard",
		"Knock",
		"AetherDart",
		"ArcaneMissile",
		"Blink",
		"Dispel",
		"Illusion",
		"ManaSiphon",
		"ArcaneBarrage",
		"MimicTrap",
		"MirrorShield",
		"Telekinesis",
		"PrismSeal",
		"GravityWell",
		"PhaseDoor",
		"RecallSigil",
		"Rewind",
		"AstralFracture",
		"NightEyes",
		"ShadowBolt",
		"UmbralScreen",
		"CurseOfFrailty",
		"MistVeil",
		"DuskNeedle",
		"FalseFootsteps",
		"GraspingShade",
		"Glamour",
		"Hex",
		"Silence",
		"SoulLeech",
		"Vanish",
		"ShadowStep",
		"EclipseBlade",
		"MoonlessScythe",
		"NightfallPrison",
		"SpectralExchange",
		"EarthSpike",
		"BarkWard",
		"StoneShard",
		"CatForm",
		"Entangle",
		"OwlFamiliar",
		"Regrowth",
		"StoneSkin",
		"Quake",
		"ThornBarrier",
		"BoulderRoll",
		"LivingBastion",
		"Rootbridge",
		"WildGrowth",
		"MountainHeart",
		"SeismicFault",
		"TitansHand",
		"Worldroot",
		"LanternWard",
		"MercyTouch",
		"Sunlance",
		"BeaconGlyph",
		"DawnCircle",
		"GuidingStar",
		"PrismaticRay",
		"PurityWave",
		"RadiantBeam",
		"JudgmentRing",
		"RadiantSpear",
		"RestoringThread",
		"SolarAegis",
		"Sanctuary",
		"AuroraCovenant",
		"ConstellationWard",
		"Daybreak",
		"SeraphicVerdict",
	}),
	WatchIssued = table.freeze({ "Bind", "SirenLight" }),
	Encounters = table.freeze({
		"H.E1",
		"H.E2",
		"H.E3",
		"H.E4",
		"H.E5",
		"H.E6",
		"H.E7",
		"H.E8",
		"S.E1",
		"S.E2",
		"S.E3",
		"S.E4",
		"S.E5",
		"S.E6",
		"S.E7",
		"S.E8",
		"M.E1",
		"M.E2",
		"M.E3",
		"M.E4",
		"M.E5",
		"M.E6",
		"M.E7",
		"M.E8",
		"A.E1",
		"A.E2",
		"A.E3",
		"A.E4",
		"A.E5",
		"A.E6",
		"A.E7",
		"A.E8",
		"H.B1",
		"H.B2",
		"S.B1",
		"S.B2",
		"M.B1",
		"M.B2",
		"A.B1",
		"A.B2",
		"GDE.Enemy.01",
		"GDE.Enemy.02",
		"GDE.Enemy.03",
		"GDE.Enemy.04",
		"GDE.Enemy.05",
		"GDE.Enemy.06",
		"GDE.Enemy.07",
		"GDE.Enemy.08",
		"GDE.Enemy.09",
		"GDE.Enemy.10",
		"GDE.Enemy.11",
		"GDE.Enemy.12",
		"GDE.Enemy.13",
		"GDE.Enemy.14",
		"GDE.Enemy.15",
		"GDE.Enemy.16",
		"GDE.Enemy.17",
		"GDE.Enemy.18",
		"GDE.Enemy.19",
		"GDE.Enemy.20",
		"GDE.Enemy.21",
		"GDE.Enemy.22",
		"GDE.Enemy.23",
		"GDE.Enemy.24",
		"GDE.Enemy.25",
		"GDE.Enemy.26",
		"GDE.Enemy.27",
		"GDE.Enemy.28",
		"GDE.Enemy.29",
		"GDE.Enemy.30",
		"GDE.Enemy.31",
		"GDE.Enemy.32",
		"GDE.Boss.01",
		"GDE.Boss.02",
		"GDE.Boss.03",
		"GDE.Boss.04",
		"GDE.Boss.05",
		"GDE.Boss.06",
		"GDE.Boss.07",
		"GDE.Boss.08",
	}),
	Events = table.freeze({
		"EV1:H",
		"EV1:M",
		"EV2:H",
		"EV2:S",
		"EV3:H",
		"EV3:A",
		"EV4:H",
		"EV4:M",
		"EV5:S",
		"EV5:M",
		"EV6:H",
		"EV6:A",
		"EV7:S",
		"EV7:A",
		"EV8:H",
		"EV8:M",
		"EV9:S",
		"EV9:A",
		"EV10:H",
		"EV10:S",
		"EV11:M",
		"EV11:A",
		"EV12:M",
		"EV12:A",
		"EV13:S",
		"EV13:A",
		"EV14:H",
		"EV14:M",
		"GDE.Event.H.D01",
		"GDE.Event.H.D02",
		"GDE.Event.H.D03",
		"GDE.Event.H.D04",
		"GDE.Event.H.D05",
		"GDE.Event.H.D06",
		"GDE.Event.H.D07",
		"GDE.Event.H.D08",
		"GDE.Event.H.D09",
		"GDE.Event.H.D10",
		"GDE.Event.S.D01",
		"GDE.Event.S.D02",
		"GDE.Event.S.D03",
		"GDE.Event.S.D04",
		"GDE.Event.S.D05",
		"GDE.Event.S.D06",
		"GDE.Event.S.D07",
		"GDE.Event.S.D08",
		"GDE.Event.S.D09",
		"GDE.Event.S.D10",
		"GDE.Event.M.D01",
		"GDE.Event.M.D02",
		"GDE.Event.M.D03",
		"GDE.Event.M.D04",
		"GDE.Event.M.D05",
		"GDE.Event.M.D06",
		"GDE.Event.M.D07",
		"GDE.Event.M.D08",
		"GDE.Event.M.D09",
		"GDE.Event.M.D10",
		"GDE.Event.A.D01",
		"GDE.Event.A.D02",
		"GDE.Event.A.D03",
		"GDE.Event.A.D04",
		"GDE.Event.A.D05",
		"GDE.Event.A.D06",
		"GDE.Event.A.D07",
		"GDE.Event.A.D08",
		"GDE.Event.A.D09",
		"GDE.Event.A.D10",
		"GDE.Event.H.Chain.1",
		"GDE.Event.H.Chain.2",
		"GDE.Event.H.Chain.3",
		"GDE.Event.S.Chain.1",
		"GDE.Event.S.Chain.2",
		"GDE.Event.S.Chain.3",
		"GDE.Event.M.Chain.1",
		"GDE.Event.M.Chain.2",
		"GDE.Event.M.Chain.3",
		"GDE.Event.A.Chain.1",
		"GDE.Event.A.Chain.2",
		"GDE.Event.A.Chain.3",
	}),
})

return table.freeze(Feedback)
