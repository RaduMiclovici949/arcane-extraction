--!strict
-- 0.46 WP16 Arcane Watch law data (A16, GC.B.18, GC.B.20, GC.B.22, GC.B.23,
-- GC.B.25, M4.6, M4.15). [DEFAULT] numbers (autonomous design) except the
-- approved rank thresholds 0/100/400/1000/2500/5000 and -100 corruption.

export type Rank = { threshold: number, title: string, cosmetic: string }

return table.freeze({
	-- GC.B.23: Watch reputation thresholds -> rank titles (cosmetic only, no bonus)
	Ranks = table.freeze({
		{ threshold = 0, title = "Recruit", cosmetic = "TitleWatchRecruit" },
		{ threshold = 100, title = "Constable", cosmetic = "TitleWatchConstable" },
		{ threshold = 400, title = "Sergeant", cosmetic = "TitleWatchSergeant" },
		{ threshold = 1000, title = "Inspector", cosmetic = "TitleWatchInspector" },
		{ threshold = 2500, title = "Captain", cosmetic = "TitleWatchCaptain" },
		{ threshold = 5000, title = "Commander", cosmetic = "TitleWatchCommander" },
	} :: { Rank }),
	-- GC.B.20 / A16 corruption
	CorruptionReputation = -100,
	BribeRange = 12,
	BribeShare = 0.5, -- the server offers this share of the briber's carried coins (never a client number)
	BribeSeconds = 15, -- an offer lapses after this
	RemediationQuest = "WatchRemediation",
	-- M4.6 the district marker fades without fresh evidence
	MarkerSeconds = 30,
	SightingInterval = 2,
	-- GC.B.22 / GC.B.25
	SurrenderHoldSeconds = 3,
	SurrenderRange = 40, -- an on-duty officer must be this close
	SurrenderMoveTolerance = 4,
	FinishHoldSeconds = 2,
	-- M4.15 remains
	CorpseSeconds = 300,
	CorpseRange = 10,
})
