--!strict
-- 0.48 WP01 protected prologue (ED-0.48-03..08, PX01-01..18; flag Prologue048).
-- Data only: rules in Shared/Util/PrologueRules, state owner TutorialService
-- (Onboarding.Tutorial.Prologue / .Extra), world PrologueService (Tavern),
-- practice lane + wand trial PracticeLessonService (Tavern), HUD
-- PrologueController. Text: Config/Strings048/Prologue.
--
-- The opening is a protected COPY of the Hollowmere Town Hall forecourt
-- (H.D02, bible 08 / FE01-FE09), built per player in the Tavern place as a
-- greybox (final art 0.5). It is not a map admission: it consumes none of
-- the five protected ordinary expeditions (decision 507) and never starts a
-- run. The sentry is H.E2 Holt's Training Sentry; its sweep is its real
-- authored pattern (Config/Enemies047 H.E2: Sector radius 12, width 90).
-- The arch channel is the inherited 8 s (Config/Expedition.ExtractionSeconds).
--
-- Every number marked [DEFAULT] is (0.48 autonomous design), tuned in 0.65.

local Enemies047 = require(script.Parent.Enemies047)
local Expedition = require(script.Parent.Expedition)

-- the inherited catalogue binding (Enemies047.CatalogById); no fallback numbers
local sentry = Enemies047.CatalogById["H.E2"]
local strike = assert(sentry and sentry.pattern.strikes[1], "Prologue048: H.E2 sentry binding missing")
assert(strike.radius and strike.width, "Prologue048: H.E2 sweep needs radius + width")

export type Extra = {
	id: string,
	signal: string, -- the server fact that completes it
	ackAfter: number, -- "Got it" after this many seconds shown (never blocks)
	after: { string }, -- tutorial steps (or extras) done before it is shown
	station: string?, -- a Tavern station to highlight
	target: string?, -- "TrainingDummy" | "WardLane"
	flag: string?, -- skipped (never shown) while this feature flag is off
}

export type Lesson = { id: string, kind: "Forecourt" | "Ward" | "WandTrial" }

-- Optional tutorial steps (ED-0.48-07). They live outside Config/Tutorial.Steps
-- (that list is the 0.46 / 0.47 contract) and are stored in
-- Onboarding.Tutorial.Extra[id]. Shown in the hub once their `after` are done,
-- before the remaining main steps; a fact or "Got it" completes them.
local extras: { Extra } = {
	{ id = "Ward", signal = "WardCaught", ackAfter = 30, after = { "Bell" }, target = "WardLane" }, -- [DEFAULT] 30 s
	{ id = "Path", signal = "PathChosen", ackAfter = 20, after = { "Bell", "Ward" }, flag = "Identities" }, -- [DEFAULT] 20 s
}
local extraById: { [string]: Extra } = {}
for _, extra in extras do
	extraById[extra.id] = table.freeze(extra)
end

-- Zero-economy lesson replay (ED-0.48-08): Grimoire "Lessons" + training corner.
local lessons: { Lesson } = {
	{ id = "Forecourt", kind = "Forecourt" },
	{ id = "Ward", kind = "Ward" },
	{ id = "WandTrial", kind = "WandTrial" },
}
local lessonById: { [string]: Lesson } = {}
for _, lesson in lessons do
	lessonById[lesson.id] = table.freeze(lesson)
end

return table.freeze({
	Version = 1,
	SentryId = "H.E2",
	-- Durable stages (Onboarding.Tutorial.Prologue.Stage), in order.
	Stages = table.freeze({ "Fight", "Recess", "Carry", "Done" }),

	-- Per-player forecourt copies, far from the Tavern hall. [DEFAULT]
	Origin = Vector3.new(0, 0, 1600),
	SlotSpacing = 180,
	MaxSlots = 40,

	Sentry = table.freeze({
		radius = strike.radius :: number, -- H.E2 authored
		width = strike.width :: number, -- degrees, H.E2 authored
		hitsToYield = 3, -- [DEFAULT] confirmed hits; the yield also needs one finished sweep
		firstSweepAfter = 12, -- [DEFAULT] s after the fight starts (or the first accepted cast)
		sweepEvery = 7, -- [DEFAULT] s between sweeps
		telegraph = 1.6, -- [DEFAULT] s the cone is painted before it lands
		leash = 14, -- [DEFAULT] studs the sentry may step from its post to reach the player
		missWindow = 1.2, -- [DEFAULT] s after an accepted cast with no hit = a miss
	}),

	-- Adaptive help (PX01-07/08, bible 08 "one hint at a time"). [DEFAULT]
	Hints = table.freeze({
		aimAfter = 8, -- s into the fight with no accepted cast: "Aim at the pennant. Cast."
		missesForClarify = 2, -- misses before the clearer aim hint
		sweepHitsForClarify = 2, -- sweep hits before the clearer dodge hint
		recessIdle = 15, -- s idle after the yield before pointing at the recess
		archIdle = 20, -- s carrying before the arch marker appears
	}),

	ChannelSeconds = Expedition.ExtractionSeconds, -- F07: the full 8 s
	Segments = 8, -- one per second (FE08)
	ArchRadius = 8, -- [DEFAULT] studs (horizontal) the wizard must stay within
	KeepsakeTag = "PrologueKeepsake", -- the counter ledger part (ED-0.48-05)
	SearchHold = 1, -- [DEFAULT] s hold on the salvage crate prompt
	PromptRange = 10, -- [DEFAULT] studs

	-- Ward lesson lane next to the Tavern training dummy (ED-0.48-07). [DEFAULT]
	Ward = table.freeze({
		claim = "WardLesson", -- Config/Player.FreeClaims (bound, lessonOnly)
		spell = "ArcaneWard",
		pulseDamage = 8, -- what the practice pulse would deal (shields really absorb it)
		pulseEvery = 4,
		pulseTravel = 0.8,
		lessonSeconds = 120,
		laneOffset = Vector3.new(0, 0, 12), -- from the PracticeDummy stand
		laneSize = Vector3.new(8, 0.2, 10),
		leaveRange = 22,
	}),

	-- Same-target wand trial (ED-0.48-06): two loaners, never items. [DEFAULT]
	WandTrial = table.freeze({
		loaners = table.freeze({
			table.freeze({ key = "Oak", item = "Wand_Oak", e = 0 }),
			table.freeze({ key = "OakPlus", item = "Wand_Oak", e = 1 }),
		}),
		leaveRange = 30,
		seconds = 120,
	}),

	Extras = table.freeze(extras),
	ExtraById = table.freeze(extraById),
	Lessons = table.freeze(lessons),
	LessonById = table.freeze(lessonById),

	-- Measure points (TutorialService:OnMilestone; analytics is WP12).
	Milestones = table.freeze({
		"Join",
		"Control",
		"CastAccepted",
		"Hit",
		"Victory",
		"BellTaken",
		"GateStart",
		"GateLeft",
		"GateComplete",
		"Skipped",
	}),
})
