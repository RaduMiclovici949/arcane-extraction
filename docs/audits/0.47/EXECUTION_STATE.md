# 0.47 execution state (read first after a context reset)

Branch `integration/update-0.47`, worktree `Documents/ChatGPT/arcane extraction/worktrees/integration-0.47`. Rojo serves from this worktree.
Checks: `powershell -File tools/check.ps1 -ToolDir "<root>/shared-toolchain"` with `$env:TEMP` = shared-toolchain. Baseline 808/808; now 923/923.
Bible extract (re-extract if gone): scratchpad `bible047/`; chapter briefs `Chapters/0.47X_*/START_HERE.md`.
Founder decisions for 0.47: [`FOUNDER_DECISIONS.md`](FOUNDER_DECISIONS.md) (FA-0.47-01 dual spell acquisition).

## Chapter status
| Ch | Status | Notes |
|---|---|---|
| A | LOCAL BENCHMARK DONE; independent review pending (founder/reviewer) | engine for 66 new spells (A-BENCH-1); School Starter + public study, save v28 (A-BENCH-2); FA-0.47-01 learning/custody (A-BENCH-3); remaining seven spells (A-BENCH-4); utility magic + fixtures (A-BENCH-5); evidence JSON `evidence/evidence_047.json` |
| B | LOCAL BENCHMARK DONE; independent review pending | B-1 Research tome sources (B-BENCH-1); routes + modifiers, deep expeditions, 40 trails, kit templates, socket reconciliation + 120 district pools + acquisition registry (B-BENCH-2, fixes pinned by `BenchFixes047B`); docs `B/ROUTES.md`, `B/DEEP.md`, `B/LOOT.md`, `B/SOCKETS.md`. New flags (default off): ExtractionRoutes, ExpeditionModifiers, DeepExpeditions, TreasureTrails |
| C | NEXT | equipment/economy; consumes B seams: 611 pool items, 80 source items, deep/trail reward pools, kit items |
| D–H | not started | |

## Chapter A decisions (autonomous design, [DEFAULT] 0.47)
- Runtime tuning of the 62 inherited spells is kept (A03); new spells use catalogue numbers adapted to the engine.
- Marks are statuses with a source: Shadow `Mark` (existing), Fire `Coalbrand`, Light `Radiance`. Generic consumption by element is on the status (`consumedBy`); spell-specific consumption via `consumeMark`.
- Shaped telegraphs: `Shared/Util/SpellPatterns` (Circle/Ring/Sector/Line, rotating spokes, alternating lanes), same geometry on server hits and client markers.
- Timed beams with their own tick interval land the final partial tick; healing threads fall back to the caster; one cast's ground patches share one cap.
- School Starter (`Config/SchoolStudy`): chosen once at the Tavern School Archive; the free kit's spell follows the school (Frost swaps the two legacy starters); never choosing = 0.46 kit. No extra tome, slot or repeatable grant.
- Public school study: Research spells without a house; needs school knowledge, lesson level 1/10/35/60, extraction proof of the tier (T2+); 1.25x gold, 1.5x time of home research, same materials; one at a time; first tome by receipt `Study:<id>`.
- FA-0.47-01: learning = studying (consuming) a secured stash tome, or research / public study / starter. Automatic learning on equip/extraction removed (prior knowledge kept). Studied spells open their home-shop offer.
- GDE-G02 noncombat utility: six tier 1 Buy spells (`mode = "Fixture"`, Fire/Arcane/Shadow/Earth/Light/Storm) work only on tagged `MagicFixture` parts (`Config/Fixtures`, `Shared/Util/FixtureRules`, `FixtureService`). They are outside the SP01 combat parity (126 ordinary + 6 utility + 2 issued = 134). A Ghost may cast them even with `CrimePolicy` off (they never create a crime, touch a player or change an inventory). Rune lore = permanent unlock `Rune_<id>` (once). Conductors charge 120 s, recharge 240-360 s after settling, start charged. Hollowmere placements: 4 swamp-path lanterns, mill weight puzzle (hidden public Smuggler's Lockbox), 2 survey stones, mill footbridge (3 mends), 6 runes, Witch's Hut conductor + barrier alcove (public Witch's Shelf).

## Chapter B decisions (autonomous design, [DEFAULT] 0.47)
- Research tomes: scholarly containers give the region's tier, secure/high-risk containers the next tier (LootRoll `minTier` band); ≤6 % per search.
- Deep route risk = the owner's life: its hazard reaches an opted-in Ghost (`provoked`), and any death of the owner loses the uncashed credit (the run itself follows the accepted death rules).
- Authored trail stashes lie in public ground (legal for Ghosts); the 0.46 random hunt keeps its rule.
- Anomaly hazard pads follow the accepted environment rule (hurt Red/Watch, never Ghosts).
- Fixture (utility) spells may be cast by Ghosts; they never commit crimes (private fixtures need existing loot eligibility).

## Chapter B open seams
| Seam | Owner |
|---|---|
| 611 district-pool items, 80 acquisition-source items, deep/trail unique reward pools, kit `GDE.Item` items | C |
| 967 planned sockets placed physically; GDE.Event stage scenes; escort mechanics | D |
| 79 pending acquisition triggers; AcquisitionRoll receipt budget | D/C/E |
| Secret route with clue in a live event window; anomaly weather with LivingWorld; night/day trail clue; patrol chase of a Red player; multi-client + published schedule agreement | H |

## Open seams (declared in A, closed later)
| Seam | Owner | What closes it |
|---|---|---|
| `ResearchTome` further sources: bosses, world events, secrets, authored hunts | D/E/F | base sources closed in B-1 (containers + elites rolling VaultSafe/BuriedTreasure) |
| Multi-player spell checks (Prism Seal/Constellation wards, Hoarfrost attacker slow, Cyclone haste, Searing Halo, Purity Wave on a squadmate, False Footsteps noise) | H | multi-client Studio run |
| `SpellCrossing` / `GlyphAnchor` anchors placed in regions | D | authored placements + traversal |
| School Archive station in a hand-built Tavern (placeholder builder has it) | D/H | station placed in the real Tavern |
| Tutorial step: choose your school | H | TutorialService step |
| 21 crafted-tome recipes (`SP.Recipe.<id>`) | F | crafting recipes granting physical tomes |
| Mastery behaviour branches | G | Progression mastery unlock + persistence |
| SP04 school journeys end to end (T2–T4 sites) | B/D/H | region sites + final playthrough |
