--!strict
-- 0.48 WP11 welcome-back recap (Bible §27 / §28; docs/audits/0.48/RETURN.md).
-- Presentation defaults only: none of these durations gates progression, a
-- reward or access to any activity (Bible §27 "config presentation defaults").
-- Rules: Shared/Util/ReturnRules. Owner: ReturnService.

local Return048 = {}

-- Absence tiers by time away (seconds). Below MinAbsence there is no recap at
-- all (a trip to an expedition and back, a quick rejoin).
-- [DEFAULT] (0.48 autonomous design): 12 h / 7 d / 30 d / 90 d.
Return048.MinAbsence = 12 * 3600
Return048.Tiers = table.freeze({
	{ id = "Day", from = 12 * 3600 },
	{ id = "Week", from = 7 * 86400 },
	{ id = "Month", from = 30 * 86400 },
	{ id = "Months", from = 90 * 86400 },
})

-- Which groups a tier shows prominently (Bible §27: one day = goal and real
-- pending claim; a week = relevant status; a month = optional practice and
-- changes; months = optional guided reacquaintance). "Returning" = a profile
-- that played before this recap existed (no LastSeen yet): length unknown,
-- treated like a long absence. Everything else goes to "More" (on demand).
Return048.Show = table.freeze({
	Day = table.freeze({ Claim = true, Goal = true, Done = true }),
	Week = table.freeze({ Claim = true, Goal = true, Done = true, Status = true }),
	Month = table.freeze({ Claim = true, Goal = true, Done = true, Status = true, Update = true, Refresher = true }),
	Months = table.freeze({
		Claim = true,
		Goal = true,
		Done = true,
		Status = true,
		Update = true,
		Refresher = true,
		Veteran = true,
	}),
	Returning = table.freeze({
		Claim = true,
		Goal = true,
		Done = true,
		Status = true,
		Update = true,
		Refresher = true,
		Veteran = true,
	}),
})
-- The player's preference (Settings pref ReturnRecap): Brief = claims and the
-- goal only; Off = no card (nothing else changes: owners still answer).
Return048.BriefGroups = table.freeze({ Claim = true, Goal = true })

-- Priority order of the groups (Bible §27: unresolved claim -> valid pinned
-- goal -> completed research / craft -> relevant update -> optional refresher).
Return048.Order = table.freeze({ "Claim", "Goal", "Done", "Status", "Update", "Refresher", "Veteran" })

-- At most three prominent ordinary entries plus a critical claim (Bible §27).
Return048.MaxProminent = 3
Return048.MaxMore = 12 -- [DEFAULT] longest "More" list
Return048.MaxNotes = 4 -- [DEFAULT] update notes per recap (the rest wait for the next one)

-- Client: the "Summary" chip after a dismiss, so the recap stays on demand.
Return048.ChipSeconds = 120 -- [DEFAULT] (0.48 autonomous design)
Return048.RequestSeconds = 0.5 -- [DEFAULT] RequestRecap rate limit

-- Client actions a recap entry may carry. Each maps to the OWNER's own remote
-- (ReturnController); the owner still decides.
Return048.Actions = table.freeze({
	Login = true, -- RequestLoginReward (ProgressExtrasService)
	Inbox = true, -- RequestRecoveryClaim("all") (InventoryService)
	Keepsake = true, -- RequestRecap("Keepsake") -> TutorialService:ClaimKeepsake (ED-0.48-05)
	Recap = true, -- RequestRecovery("View") (RecoveryService: the last expedition)
	Lessons = true, -- RequestPrologue("Lessons") (PrologueService lesson replay)
})

-- Crafting facility -> where the finished job is collected (text key suffix).
Return048.Facilities = table.freeze({ Tavern = true, Workshop = true, Cauldron = true })

-- PX07-59 veteran motivation diversity: ways to play beyond levels, each
-- shown only while its feature is live (flag) and, if set, its fact holds.
export type Motivation = { id: string, flag: string?, fact: string?, notFact: string? }
Return048.Motivations = table.freeze({
	{ id = "Mastery", flag = "ProgressExtras" },
	{ id = "CollectionNear", fact = "grimoireNear" },
	{ id = "Collection", notFact = "grimoireNear" },
	{ id = "Builds", flag = "GearProgression" },
	{ id = "Professions", flag = "Professions047" },
	{ id = "Social" },
} :: { Motivation })

-- Phrases that pressure or shame (PX07-56 / PX07-58). No player text may
-- contain them; tests/Return048 audits every string table.
Return048.BannedPhrases = table.freeze({
	"last chance",
	"limited time",
	"limited-time",
	"don't miss",
	"do not miss",
	"miss out",
	"act now",
	"only today",
	"today only",
	"hurry up",
	"ends soon",
	"before it's gone",
	"while supplies last",
	"we missed you",
	"you abandoned",
	"you were gone",
	"don't break your streak",
	"streak lost",
	"lost your streak",
	"come back tomorrow or",
})

return table.freeze(Return048)
