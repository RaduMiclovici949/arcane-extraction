--!strict
-- 0.48 Adaptive spell targeting (FA-0.48-02, contract C-TGT). Data only:
-- the pure rules are Shared/Util/TargetSelect, the client is
-- TargetingController. Behind the Targeting048 flag (off = the 0.47 game).
--
-- Every spell resolves to ONE deliberate profile, by the first rule that
-- matches (TargetSelect.resolve; tests/Targeting048 proves every spell id
-- resolves and that no rule is a silent catch-all):
--   1. Overrides[spellId]            an explicit per-spell choice
--   2. allyTarget / healing beam     Friendly (the spell's real mechanics)
--   3. ByMode["<Kind>.<mode>"]       mode variants (Utility, Teleport ...)
--   4. ByCenter[kind][center]        Area / Zone: on a target or on yourself
--   5. ByKind[kind]                  the kind's real behaviour
-- A kind / mode with no rule is an error, never a default.
--
-- Profiles (what the selected spell looks for):
--   Hostile      eligible hostile combat targets (soft red). Police spells
--                use the Watch rules (only Red players, only legal prey).
--   Friendly     squadmates for healing / support (soft green)
--   Environment  puzzle pieces and environment objects the spell really
--                works on (soft blue): fixtures, doors, containers, crossings
--   Self         no external target (no highlight, no aim change)
--   Direction    keeps your own direction (dashes, blinks, summons)
--   Ground       area placement preview; it may centre on a hostile target
--                until you commit (follow = true), never after
--
-- Every number here is [DEFAULT] (0.48 autonomous design, ED-0.48-11): the
-- strengths are tuned in 0.65 from the comparative playtest
-- (docs/audits/0.48/TARGETING.md §9).

local Targeting = {}

export type ProfileId = string -- Hostile / Friendly / Environment / Self / Direction / Ground
export type HighlightKind = string -- Hostile / Friendly / Environment / Neutral
export type TargetClass = string -- Player / Npc / Ally / Fixture / Door / Container / Crossing

export type Profile = {
	highlight: HighlightKind?, -- nil = this profile never highlights
	classes: { TargetClass }, -- what it may select (empty = no target)
	assist: boolean, -- bends the aim point toward the selected target
	preview: string?, -- shows an area placement preview
	context: string?, -- strength context (PvP when the target is a player)
}

Targeting.Profiles = table.freeze({
	Hostile = table.freeze({
		highlight = "Hostile",
		classes = table.freeze({ "Player", "Npc" }),
		assist = true,
		context = "PvE",
	} :: Profile),
	Friendly = table.freeze({
		highlight = "Friendly",
		classes = table.freeze({ "Ally" }),
		assist = true,
		context = "Support",
	} :: Profile),
	Environment = table.freeze({
		highlight = "Environment",
		classes = table.freeze({ "Fixture", "Door", "Container", "Crossing" }),
		assist = true,
		context = "Puzzle",
	} :: Profile),
	Self = table.freeze({ classes = table.freeze({}), assist = false } :: Profile),
	Direction = table.freeze({ classes = table.freeze({}), assist = false } :: Profile),
	Ground = table.freeze({
		highlight = "Hostile",
		classes = table.freeze({ "Player", "Npc" }),
		assist = false, -- the preview centres on the target; the aim itself is free
		preview = "Ground",
		context = "PvE",
	} :: Profile),
} :: { [string]: Profile })

-- 5. The kind's real behaviour.
Targeting.ByKind = table.freeze({
	Projectile = "Hostile", -- flies at your aim; travel time stays
	Status = "Hostile", -- a projectile whose payload is a status
	Beam = "Hostile", -- held channel at your aim (turn rate limits it)
	Wall = "Ground", -- placed at your aim within castRange
	Shield = "Self",
	Dash = "Direction",
	Teleport = "Direction",
	Self = "Self",
	Summon = "Direction",
	SingleUse = "Self",
} :: { [string]: ProfileId })

-- 4. Area / Zone: centred on the aim point (Target) or on the caster (Self).
Targeting.ByCenter = table.freeze({
	Area = table.freeze({ Target = "Ground", Self = "Self" }),
	Zone = table.freeze({ Target = "Ground", Self = "Self" }),
} :: { [string]: { [string]: ProfileId } })

-- 3. Mode variants ("<Kind>.<mode>").
Targeting.ByMode = table.freeze({
	["Teleport.Blink"] = "Direction",
	["Teleport.ShadowStep"] = "Direction",
	["Teleport.PhaseDoor"] = "Direction",
	["Teleport.Rewind"] = "Self", -- back to where you were; no aim
	["Summon.Decoy"] = "Direction", -- Illusion walks the way you face
	["Summon.Owl"] = "Direction",
	["Summon.MimicTrap"] = "Ground", -- placed near you at your aim
	["Utility.Knock"] = "Environment",
	["Utility.Telekinesis"] = "Environment",
	["Utility.Crossing"] = "Environment",
	["Utility.Fixture"] = "Environment",
	["Utility.Dispel"] = "Self", -- around the caster
	["Utility.Illuminate"] = "Ground", -- hidden glyphs near the aim: never highlighted
	["Utility.Decoy"] = "Ground", -- False Footsteps: a sound at the aimed spot
	["SingleUse.Recall"] = "Self",
	["SingleUse.Phoenix"] = "Self",
	["Police.Bind"] = "Hostile", -- Watch rules: a nearby Red player
	["Police.Siren"] = "Self", -- around the caster
} :: { [string]: ProfileId })

-- Environment classes per Utility mode (what that spell really works on).
Targeting.EnvironmentClass = table.freeze({
	Knock = "Door",
	Telekinesis = "Container",
	Crossing = "Crossing",
	Fixture = "Fixture",
} :: { [string]: TargetClass })

export type Override = {
	profile: ProfileId,
	follow: boolean?, -- Ground: may centre on a target (default true)
	reason: string,
}

-- 1. Explicit per-spell choices (each with its reason).
Targeting.Overrides = table.freeze({
	-- Ground spells that place an object or a sound, not a strike: the
	-- preview stays where you aim and never centres on an enemy
	FlameWall = { profile = "Ground", follow = false, reason = "a wall is placed, not aimed at someone" },
	IceWall = { profile = "Ground", follow = false, reason = "a wall is placed, not aimed at someone" },
	ThornBarrier = { profile = "Ground", follow = false, reason = "a wall is placed, not aimed at someone" },
	GlacierSentinel = { profile = "Ground", follow = false, reason = "a wall is placed, not aimed at someone" },
	LivingBastion = { profile = "Ground", follow = false, reason = "a wall is placed, not aimed at someone" },
	MimicTrap = { profile = "Ground", follow = false, reason = "a trap is placed near you" },
	FalseFootsteps = { profile = "Ground", follow = false, reason = "a sound is thrown at a spot" },
	BeaconGlyph = { profile = "Ground", follow = false, reason = "lights hidden glyphs; never reveals them first" },
	MistVeil = { profile = "Ground", follow = false, reason = "a vision screen, not an attack" },
} :: { [string]: Override })

-- Per-device x per-context assistance (ED-0.48-11). cone = degrees around
-- your aim inside which the aim bends toward the selected target; bend =
-- share of the gap closed (1 = onto the target's CURRENT position, never a
-- predicted one); acquire = degrees within which a soft target is chosen.
-- PvP is capped lower than PvE; touch gets a wider cone than the mouse.
export type Strength = { cone: number, bend: number, acquire: number }

Targeting.Strengths = table.freeze({
	Mouse = table.freeze({
		PvE = { cone = 6, bend = 0.6, acquire = 12 },
		PvP = { cone = 3, bend = 0.3, acquire = 8 },
		Support = { cone = 8, bend = 0.8, acquire = 14 },
		Puzzle = { cone = 10, bend = 1, acquire = 16 },
	}),
	Touch = table.freeze({
		PvE = { cone = 14, bend = 1, acquire = 22 },
		PvP = { cone = 7, bend = 0.5, acquire = 14 },
		Support = { cone = 16, bend = 1, acquire = 24 },
		Puzzle = { cone = 18, bend = 1, acquire = 26 },
	}),
	Gamepad = table.freeze({
		PvE = { cone = 12, bend = 0.9, acquire = 20 },
		PvP = { cone = 6, bend = 0.45, acquire = 12 },
		Support = { cone = 14, bend = 1, acquire = 22 },
		Puzzle = { cone = 16, bend = 1, acquire = 24 },
	}),
} :: { [string]: { [string]: Strength } })

-- Hard PvP ceiling, whatever the device, mode or strength setting.
Targeting.PvpCap = table.freeze({ cone = 7, bend = 0.5, acquire = 14 } :: Strength)

-- A locked target keeps the aim bending inside this wider cone (degrees),
-- still under the context's bend share and the PvP cap.
Targeting.LockCone = table.freeze({ Mouse = 20, Touch = 30, Gamepad = 26 } :: { [string]: number })

-- Selection stability.
Targeting.Selection = table.freeze({
	switchMargin = 0.15, -- a new soft target must score this much better
	minDwell = 0.35, -- seconds a soft target is held before another may replace it
	rangeMargin = 1.15, -- a selected target is dropped beyond range x this
	sightGrace = 0.5, -- seconds a soft target may be out of sight before it is dropped
	lockSightGrace = 1.2, -- the same for a locked target
	angleWeight = 0.7, -- score = angle share x angleWeight + distance share x (1 - angleWeight)
	tapRadius = 70, -- touch: pixels from a tap to a target to lock it
	update = 0.1, -- seconds between candidate scans
})

-- Ground preview: it centres on the target while your aim stays within
-- this many studs of it (at least `breakMin`); aim further away and the
-- preview stays where you put it until the next placement.
Targeting.Placement = table.freeze({ breakShare = 0.75, breakMin = 4 })

-- Highlight colours (soft, FA-0.48-02 §2). With a colour-blind setting the
-- palette (Shared/Util/SettingsRules.palette) is used instead, and every
-- kind also has a shape glyph (colour-independent).
Targeting.Colors = table.freeze({
	Hostile = Color3.fromRGB(235, 110, 110),
	Friendly = Color3.fromRGB(120, 220, 140),
	Environment = Color3.fromRGB(120, 170, 255),
	Neutral = Color3.fromRGB(240, 200, 110),
} :: { [string]: Color3 })

Targeting.Glyphs = table.freeze({
	Hostile = "Diamond",
	Friendly = "Cross",
	Environment = "Square",
	Neutral = "Ring",
} :: { [string]: string })

Targeting.Modes = table.freeze({ "Assisted", "LockOn", "Manual" })

return table.freeze(Targeting)
