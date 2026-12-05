--!strict
-- 0.48 WP07 Recovery and pacing (docs/audits/0.48/RECOVERY.md; Bible §21,
-- §22, §28). Data only: Shared/Util/RecoveryRules decides, the server's
-- RecoveryService reads the real owners. Text lives in Strings048/Recovery.
--
--   Reasons    recorded run-end reason (RaidService / DeathService text) ->
--              the recap's reason class. Unlisted Died reasons are a
--              recorded defeat cause (DeathCause.describe), shown as-is.
--   Technical  reason classes caused by the connection, not by play (PX05-51)
--   Choices    what the recap offers after a run (PX05-09): never a store
--   NextAction existing refusal key -> the legitimate next action (PX05-56)
--   Timers     the waiting-time audit (PX05-41): every significant timer,
--              where its value lives and its purpose class (Bible §22)
--   Friction   technical-friction categories for the WP12 analytics hook

export type TimerRow = {
	id: string,
	source: string, -- owner / config where the value lives
	config: { string | number }?, -- Shared/Config path to the number (checked by tests)
	seconds: number?, -- only when the value is not in a config table
	-- Bible §22 classes, plus Safety: a wait that protects the save or the
	-- player (not shortened, not "needless")
	purpose: "Tension" | "Anticipation" | "Relaxation" | "Decision" | "Needless" | "Safety",
	visible: string, -- how the remaining time / progress is shown to the player
	keep: boolean, -- true = intentional, not shortened without founder authority
}

-- Recorded reasons (the exact strings RaidService / MapSessionService /
-- PoliceService / DisconnectService write) -> reason class.
local Reasons = table.freeze({
	["Disconnected while Red"] = "Disconnected",
	["Left the game while Red"] = "LeftWhileRed",
	["your body was found while you were away"] = "FoundAway",
	["Left the map"] = "ConnectionReturn",
	["Map closing"] = "MapClosed",
	["Police cap reached"] = "PoliceCap",
	["Cancelled"] = "Cancelled",
})

local timers: { TimerRow } = {
	{
		id = "Extraction",
		source = "ExtractionService",
		config = { "Maps", "ChannelSeconds" },
		purpose = "Tension",
		visible = "channel bar (ExtractEndsAt)",
		keep = true,
	},
	{
		id = "Unstuck",
		source = "UnstuckService",
		config = { "Unstuck", "ChannelSeconds" },
		purpose = "Decision",
		visible = "channel bar (UnstuckEndsAt)",
		keep = true,
	},
	{
		id = "UnstuckCooldown",
		source = "UnstuckService",
		config = { "Unstuck", "CooldownSeconds" },
		purpose = "Decision",
		visible = "refusal names the seconds left",
		keep = true,
	},
	{
		id = "Reentry",
		source = "Util/Admission (A14)",
		config = { "Expedition", "ReentryCooldownSeconds" },
		purpose = "Decision",
		visible = "readiness preview + recovery status",
		keep = true,
	},
	{
		id = "FrostBoltClaim",
		source = "InventoryService FreeClaims",
		config = { "Player", "FreeClaims", "FrostBolt", "cooldown" },
		purpose = "Decision",
		visible = "recovery status",
		keep = true,
	},
	{
		id = "StarterKitClaim",
		source = "InventoryService FreeClaims",
		config = { "Player", "FreeClaims", "StarterKit", "cooldown" },
		purpose = "Relaxation",
		visible = "always claimable (0 s): bound, never sellable, 0 gear score",
		keep = true,
	},
	{
		id = "CraftJob",
		source = "CraftingService jobs",
		config = { "Crafting" :: string | number, "TimedSeconds", 3 },
		purpose = "Anticipation",
		visible = "recovery status (read only) + CraftJobs",
		keep = true,
	},
	{
		id = "Research",
		source = "ResearchService",
		purpose = "Anticipation",
		visible = "recovery status (read only) + HomeSnapshot",
		keep = true,
	},
	{
		id = "SchoolStudy",
		source = "SchoolStudyService",
		purpose = "Anticipation",
		visible = "recovery status (read only) + StudySnapshot",
		keep = true,
	},
	{
		id = "Garden",
		source = "GardenService (Professions047)",
		purpose = "Relaxation",
		visible = "recovery status (read only)",
		keep = true,
	},
	{
		id = "BossRespawn",
		source = "EncounterService",
		config = { "Encounters", "PermanentRespawnSeconds" },
		purpose = "Anticipation",
		visible = "arena notice + map status (this server only; no cross-server list)",
		keep = true,
	},
	{
		id = "Bleedout",
		source = "DownedService",
		config = { "Expedition", "BleedoutSeconds" },
		purpose = "Tension",
		visible = "downed bar",
		keep = true,
	},
	{
		id = "Surrender",
		source = "DownedService",
		config = { "Expedition", "SurrenderSeconds" },
		purpose = "Decision",
		visible = "surrender bar",
		keep = true,
	},
	{
		id = "ArrivalSafeSpawn",
		source = "ArrivalService",
		config = { "Arrival", "MaxWaitSeconds" },
		purpose = "Safety",
		visible = "only waits while every spawn point is unsafe; then the farthest is used",
		keep = true,
	},
	{
		id = "TravelSaveWait",
		source = "MapSessionService",
		seconds = 15,
		purpose = "Safety",
		visible = "'Saving your run before travelling' notice; travel only after a confirmed save",
		keep = true,
	},
	{
		id = "MapClose",
		source = "MapSessionService",
		config = { "Maps", "CloseAfterSeconds" },
		purpose = "Safety",
		visible = "closing notice; everyone extracted with what they carry",
		keep = true,
	},
}

return table.freeze({
	Reasons = Reasons,
	-- PX05-51: these classes are the connection's fault, not the player's play
	Technical = table.freeze({
		Disconnected = true,
		LeftWhileRed = false, -- the player chose to leave; still a rule, shown neutrally
		FoundAway = true,
		ConnectionReturn = true,
		MapClosed = true,
		Cancelled = true,
	}),
	-- PX05-09: the recap's options, in display order. None is pre-selected,
	-- none starts by itself, and none is a store, offer or purchase (PX05-10).
	Choices = table.freeze({ "Recover", "Practice", "ChangeActivity", "Leave" }),
	-- [DEFAULT] (0.48 autonomous design)
	MaxRows = 40, -- recap item rows kept per list (the rest is a count)
	AckTimeoutSeconds = 8, -- client: no answer by then = "not confirmed yet" (never "rejected")
	RequestSeconds = 0.4, -- RequestRecovery rate limit
	LoadingSlowSeconds = 12, -- client: profile still loading after this = the honest "still loading" line
	-- PX05-56 action-specific errors: an existing refusal key -> the next
	-- legitimate action (Strings048/Recovery "Recovery.Next.*"). Applied by
	-- Shared/Util/Refusal at the audited call sites while Recovery048 is on.
	NextAction = table.freeze({
		["Inventory.YouCantClaimGear"] = "Recovery.Next.ClaimAfterRun",
		["Inventory.CanBeClaimedAgain"] = "Recovery.Next.ClaimWait",
		["Inventory.NothingToClaimThose"] = "Recovery.Next.ClaimSlots",
		["Inventory.YourBagIsFull"] = "Recovery.Next.BagFull",
		["Queue.ThatRegionIsntOpen"] = "Recovery.Next.RegionClosed",
		["Queue.BuildATeleportCircle"] = "Recovery.Next.TeleportCircle",
		["Queue.OnlyTheSquadLeader"] = "Recovery.Next.SquadLeader",
		["Queue.CouldntReachTheMap"] = "Recovery.Next.Retry",
		["Raid.JoinMapsFromThe"] = "Recovery.Next.MapBoard",
		["ReservedDrop.ThisIsReservedFor"] = "Recovery.Next.Reserved",
		["ReservedDrop.BagFullMakeRoom"] = "Recovery.Next.BagFull",
		["Extraction.ExtractionInterrupted"] = "Recovery.Next.Extract",
		["Encounter.WasDefeatedRecentlyIt"] = "Recovery.Next.BossResting",
		["MapSession.WeCouldntConfirmYour"] = "Recovery.Next.SaveWait",
		["Unstuck.YouCantDoThat"] = "Recovery.Next.Unstuck",
	}),
	-- Admission verdict kind (Util/Admission.verdict, QueueService) -> next action
	VerdictNext = table.freeze({
		Closed = "Recovery.Next.RegionClosed",
		Level = "Recovery.Next.Level",
		Gear = "Recovery.Next.Gear",
		Cooldown = "Recovery.Next.Cooldown",
		Busy = "Recovery.Next.Busy",
	}),
	-- PX05-41 waiting-time audit (Bible §22 purpose classes). Nothing here was
	-- shortened: every intentional timer keeps its approved value.
	Timers = table.freeze(timers),
	-- PX05-60: the friction category of each hook kind (WP12 reads OnFriction)
	Friction = table.freeze({
		Disconnected = "Technical",
		FoundAway = "Technical",
		ConnectionReturn = "Technical",
		MapClosed = "Technical",
		Cancelled = "Technical",
		SettlementPending = "Technical",
		AckUnknown = "Technical",
		ClaimRejected = "Rule",
		AdmissionRefused = "Rule",
		Defeated = "Gameplay",
		Arrested = "Gameplay",
		LeftWhileRed = "Gameplay",
		RepeatedLoss = "Experience",
	}),
})
