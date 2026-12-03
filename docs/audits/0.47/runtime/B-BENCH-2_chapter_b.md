# B-BENCH-2: Chapter B benchmark (routes, modifiers, deep expeditions, trails, loot sockets, kits), Studio 2026-12-04

Build: `integration/update-0.47` @ 79534e9, plus the fixes below.

Setup:
- Hollowmere map runs (`PlaceKind=Map`, `MapId=Map1`) with `Feature_AuthoredWorld`, `Feature_ExtractionRoutes`, `Feature_ExpeditionModifiers`, `Feature_DeepExpeditions` and `Feature_TreasureTrails` on (all default off for release).
- Solo, mock saves, playing as a **Ghost**.
- Every action went through the real prompts (`DebugPromptTrigger`) or remotes. `DebugTimeOffset` moved the modifier schedule.

## Results
| Area | Expected | Observed |
|---|---|---|
| Route profiles bound | H.G5 emergency_recovery, H.G6 conditional, H.G7 secret_route, each with a sign | as expected; H.G6/H.G7 `Open=false`, sign "CLOSED · USE North Gate" |
| Closed conditional / secret | no channel; prompt disabled | forced trigger: no `ExtractEndsAt` for either |
| Conditional open | channel inside the inherited window | H.G6 cadence opened at t≈240 s; channel → RunEnded `Extracted`, gate `H.G6` |
| Window closes mid-channel | cancel + fallback hint | "Extraction interrupted: the channel closed" (the hint was missing on the cadence path → **fixed**) |
| Deep route (GDE.DeepRoute.H.1) | opt-in, staged objectives, escalating hazard, payout only after extraction | started at H.D01.shelter; deliver (take → public intake) cleared stage 1; Continue → search cleared stage 2; stage 3 defeat prompt; extraction: "2 stage reward(s) went to your stash" (stash filled from Lockbox/Safe rolls) |
| Deep hazard | hurts the owner, stronger per stage | stage-2 hazard live but **did nothing to a Ghost** (environment never hurts Ghosts) → **fixed** with `provoked` (opted-in risk, as for hunted creatures): plates 25 → 0, then death after ~100 s |
| Deep death | uncashed credit lost | a Ghost death doesn't end the run (accepted rule), so the route never noticed → **fixed**: "Your deep expedition credit (1 stage(s)) was lost with the run.", run continues |
| Treasure trail (GDE.Trail.H.D07 / H.D08) | authored clues; ordered marks; stash; journal after extraction | landmark riddle; wrong mark order "Wrong mark…"; right order → next clue; last mark reveals the stash; **a Ghost could not dig it** ("Ghosts can't loot") → **fixed** (trail stash = public ground; the 0.46 hunt is unchanged); after the fix it was dug as a Ghost, stayed Ghost, stash consumed; after extraction the journal shows `trails.completed = GDE.Trail.H.D08` |
| Anomaly Watch (H.1) | weather window, 3 hazards, 4 nodes, 1 cache once per run | parts 3/4/1; cache: loot, then "You already tried an anomaly cache this expedition."; node +15 run gold; Ghost stays Ghost. Weather not shown with LivingWorld off (known seam) |
| Heightened Watch (H.2) | two patrol constables on catalog routes | 2 `ModifierPatrol` constables spawned and moving; removed when the window ended |
| Roaming Infestation (H.3) | one elite per habitat, gone with the window | Bandit (rank 3) and Bandit Brute (rank 4). They outlived the window until their next roam tick → **fixed**: 2 → 0 at window end |
| Recovery Shift (H.4) | 4 damaged fixtures, 2 repairs per player | +25, +25, third: "You have done your share of repairs this shift." |
| Map board (Tavern) | modifier announced before entry | `ExpeditionModifier_Map1 = GDE.Modifier.H.1` published by QueueService |
| Moved sockets (B02) | H.C5/H.C8 outside the Fish Market / Chapel, searchable | 27 sockets, none inside; public H.C5.3 searched by a Ghost (1 → 0), still Ghost |
| District pool hook | `GDE.Pool.H.D10.Rare` rolls through LootService; unknown pool falls back | 12 parts: 2 empty, the rest Uncommon–Legendary; unknown pool rolled as a plain SealedVault, no warning |
| Kit templates (Tavern) | template written into an existing preset; 3 slots | "Preset 1 now follows the kit template Hollowmere Recovery Preset…"; preset 1 = Armor_PaddedVest + consumables; slot 4 ignored; `presetSlots = 3` |

Fixes in this commit are pinned by `tests/BenchFixes047B.spec.luau`:
- `DeepExpeditionService`: hazard `provoked`; owner death loses the route.
- `TreasureMapService`: trail stash `AuthoredLootAccess = "public"`.
- `ExpeditionModifierService`: immediate elite cleanup.
- `ExtractionService`: `closedCancel` on both close paths.

Not exercised (recorded as seams):
- Secret route with its clue: an H.G7 window needs a live field event, and there is no Studio hook to start one (H, with LivingWorld on).
- Heightened Watch chasing a Red player.
- A roaming elite's kill drops: these use the inherited AIService kill path.
- The night/day trail clue window: needs LivingWorld.
