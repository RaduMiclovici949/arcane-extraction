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
--
-- Rewards: none. The authored TUTORIAL.001-008 quests already pay the one-time
-- FB.29 XP; this panel only teaches (never grants power, items or gold).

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
	choices: { string }?,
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
	Version = 1,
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
