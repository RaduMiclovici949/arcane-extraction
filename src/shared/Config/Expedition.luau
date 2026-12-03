--!strict
-- Expedition rules (Update 0.3 WP3). Approved adjustable defaults:
-- A11 (Restoration Sigils), A12 (20 players, max 4 police), A13 (first five
-- meaningful expeditions are beginner-protected), A14 (120 s same-map
-- reentry cooldown), F07 (8-second extraction). Storage sizes from
-- GAMEPLAY_CONTRACTS / MASTER_DESIGN. Read by Util/Admission,
-- ExpeditionService, SigilService, ExtractionService (via Config/Maps).

return table.freeze({
	Version = 1,

	ExtractionSeconds = 8, -- F07: every permanent and temporary gate
	MaxPlayers = 20, -- A12
	PoliceCap = 4, -- A12, includes reservations (WP5 enforces in the map)
	ReentryCooldownSeconds = 120, -- A14, after a settled run on the same map
	DisconnectSeconds = 60, -- vulnerable body after a disconnect (needs multi-client test)

	-- A13 beginner protection: the first BeginnerRuns meaningful runs. A run
	-- is meaningful if it lasted MeaningfulSeconds, or ended in death or
	-- extraction with something (empty instant returns don't count).
	BeginnerRuns = 5,
	MeaningfulSeconds = 60,

	-- Storage (functional values; only the vault size is used in 0.3 WP3)
	PersonalVaultSlots = 50,
	PersonalVaultMax = 300,
	QuickSlots = 4,
	SoulboundSlots = 1,
	SoulboundMax = 4,
	EternalVaultSlots = 10,
	Presets = 3,
	-- 0.46 QOL.17: names a preset can take (a fixed list: no user text to
	-- filter). [DEFAULT] (0.46 autonomous design)
	PresetNames = {
		"Burglar",
		"Brawler",
		"Stealth",
		"Hunter",
		"Healer",
		"Boss fight",
		"Explorer",
		"Treasure maps",
		"Watch patrol",
		"Beginner",
	},

	-- A11 Restoration Sigils: each consumed sigil restores up to this much
	-- item value (Util/ItemRules sell value) of pre-entry items lost on death.
	SigilCoverage = 1000,

	-- Downed / revive / arrest (0.3 completion; candidate timings from the combat model)
	BleedoutSeconds = 30, -- downed this long without help = death
	ReviveHoldSeconds = 5, -- interruptible hold to revive
	ArrestHoldSeconds = 3, -- officer hold to arrest a downed / surrendered criminal
	ReviveHealthFraction = 0.25, -- health after a revive
	SurrenderSeconds = 60, -- a surrendered criminal waits this long for the Watch
})
