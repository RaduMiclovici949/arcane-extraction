--!strict
-- The staged first-session tutorial (0.46 WP16; RB.3, MON.10, IP.6). Data
-- only: rules in Shared/Util/TutorialSteps, owner TutorialService, panel
-- TutorialController. Text lives in Config/Strings under "Tutorial.<id>.*".
-- All numbers are [DEFAULT] (0.46 autonomous design).
--
-- Step fields:
--   id        stable key (saved in Onboarding.Tutorial.Steps)
--   place     "Hub" (Tavern / neighborhood), "Map" (an expedition) or "Any"
--   signal    the fact that completes it: a server signal name (TutorialService
--             observes it), "client" (the client reports it; nothing is
--             granted, so a lie only skips a lesson) or "decision" (an
--             explicit choice from `choices`)
--   early     a server signal also completes it before it is the current step
--   ackAfter  seconds after the step is shown when "Got it" may complete it
--             (steps that can't always be performed: full health, no broom)
--   estimate  seconds a new player needs (the sum is the 3-5 min target)
--   station   a Tavern station (Station attribute) to highlight
--   target    "TrainingDummy" | "PublicContainer" | "Channel" to highlight
--   touch     a Util/TouchActions button name to highlight on touch devices
--   after     0.47 H01: steps that must be done before this one is SHOWN
--             (display order only; an `early` fact still completes it at
--             any time). The list order itself is the 0.46 contract: the 14
--             original steps keep their ids and order and Extract stays last,
--             so the 0.47 steps sit before Loot and wait through `after`.
--   flag      FA-0.47-16: a feature flag the step teaches; while it is off
--             the step is never shown (TutorialService passes it as done,
--             TutorialSteps.passGated)
--
-- Rewards: none, except the one 0.47 H01 first-extraction keepsake below.
-- The authored TUTORIAL.001-008 quests already pay the one-time FB.29 XP;
-- this panel only teaches (never grants power or gold).
--
-- 0.47 H01 (bible "First Extraction", founder ballot: one-time profile
-- Flood Bell): the Bell step completes only inside a real run settlement
-- of an 8 s Waygate extraction (RaidService:OnSettle, summary.gateId) and
-- pays one Flood Bell (H.I1, the inherited Hollowmere collectible) through
-- ReceiptService, once per profile (`FirstBank.receipt`; the step itself is
-- the durable second guard). Death, arrest or a trip home without a
-- Waygate leave it open and pay nothing. Compare and School teach the
-- existing equip comparison (RequestEquipPreview) and the School Archive's
-- one-time School Starter (SpellbookService), after the bell is banked.

export type Step = {
	id: string,
	place: "Hub" | "Map" | "Any",
	signal: string,
	early: boolean?,
	ackAfter: number?,
	estimate: number,
	station: string?,
	target: string?,
	touch: string?,
	flag: string?,
	choices: { string }?,
	after: { string }?,
}

local steps: { Step } = {
	{ id = "Move", place = "Any", signal = "client", estimate = 15 },
	{ id = "Cast", place = "Any", signal = "Cast", early = true, ackAfter = 45, estimate = 15 },
	{ id = "Sprint", place = "Any", signal = "Sprint", early = true, ackAfter = 30, estimate = 10, touch = "Sprint" },
	{ id = "Crouch", place = "Any", signal = "Crouch", early = true, ackAfter = 30, estimate = 10, touch = "Crouch" },
	{ id = "Dodge", place = "Any", signal = "Dodge", early = true, ackAfter = 30, estimate = 10, touch = "Dodge" },
	{ id = "Mana", place = "Any", signal = "Mana", early = true, ackAfter = 20, estimate = 15 },
	{
		id = "Attack",
		place = "Any",
		signal = "Attack",
		early = true,
		ackAfter = 40,
		estimate = 20,
		target = "TrainingDummy",
	},
	{ id = "Armor", place = "Hub", signal = "Armor", ackAfter = 8, estimate = 15, station = "Stash" },
	{ id = "Expedition", place = "Hub", signal = "JoinMap", early = true, estimate = 40, station = "MapBoard" },
	{ id = "Heal", place = "Map", signal = "Heal", early = true, ackAfter = 8, estimate = 10, touch = "UseHeal" },
	{
		id = "Broom",
		place = "Map",
		signal = "Broom",
		early = true,
		ackAfter = 25,
		estimate = 20,
		touch = "ToggleBroom",
	},
	-- 0.47 H01 (estimates [DEFAULT] (0.47 autonomous design); the extraction
	-- itself is timed in Extract). Bell: shown after the loot lesson and the
	-- Ghost-or-Red choice. Compare / School: the hub lessons after the bell is
	-- home; "Got it" after ackAfter when the player owns no wand to compare
	-- or wants to choose a school later (never blocks).
	{
		id = "Bell",
		place = "Map",
		signal = "Banked",
		early = true,
		estimate = 5,
		target = "Channel",
		after = { "Loot", "Crime" },
	},
	{
		id = "Compare",
		place = "Hub",
		signal = "CompareWand",
		early = true,
		ackAfter = 20,
		estimate = 10,
		station = "Stash",
		after = { "Bell" },
	},
	{
		id = "School",
		place = "Hub",
		signal = "School",
		early = true,
		ackAfter = 30,
		estimate = 10,
		station = "SchoolArchive",
		flag = "SpellLearning047",
		after = { "Bell" },
	},
	{
		id = "Loot",
		place = "Map",
		signal = "Loot",
		early = true,
		ackAfter = 90,
		estimate = 35,
		target = "PublicContainer",
	},
	{ id = "Crime", place = "Map", signal = "decision", estimate = 15, choices = { "Legal", "Red" } },
	{ id = "Extract", place = "Map", signal = "Extract", early = true, estimate = 45, target = "Channel" },
}

local byId: { [string]: Step } = {}
for index, step in steps do
	byId[step.id] = table.freeze(step)
	steps[index] = byId[step.id]
end

return table.freeze({
	Version = 2, -- 0.47 H01: + Bell, Compare, School
	-- The 0.47 H01 first-extraction keepsake: one Flood Bell (H.I1), once per
	-- profile, receipt kind "Tutorial".
	FirstBank = table.freeze({ item = "H.I1", receipt = "tutorial:FloodBell", kind = "Tutorial" }),
	Steps = table.freeze(steps),
	ById = table.freeze(byId),
	-- MON.10 targets (seconds): the tutorial runs 3-5 min, the first
	-- expedition starts within 10 min of joining.
	TargetMin = 180,
	TargetMax = 300,
	FirstExpeditionMax = 600,
	-- A blocked crime re-shows the Crime lesson; the reminder toast repeats
	-- at most this often (seconds).
	CrimeNoticeEvery = 5,
})
