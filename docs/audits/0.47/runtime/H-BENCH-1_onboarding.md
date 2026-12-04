# H-BENCH-1: H01 onboarding (Flood Bell, Compare, School), Studio run

**Run:** 2026-12-04, Studio, mock profiles only.
**Tree:** `integration/update-0.47` at `517b8dc`, served by Rojo. Studio's scripts matched `src/` at `3aae15b`; between then and `517b8dc` only docs changed.
**Script:** `H/ONBOARDING.md` §Studio script.
**How it was driven:**
- Real remotes, called from a Client `execute_luau`.
- Waygate and door prompts fired through `ServerStorage.DebugPromptTrigger` after `MoveGuardReset`.

## A. Hollowmere, PC (`PlaceKind = Map`, `MapId = Map1`, `FeatureProfile = Gameplay`)

| Step | Driven | Observed | Result |
|---|---|---|---|
| A1 | Spawn, then `RequestTutorial("Decide","Legal")` | Panel "Tutorial 2/17" (Expedition completes early when the run starts); Notify "Good choice. Legal loot, quests and contracts are always open to Ghosts."; snapshot `crime = Legal` | PASS |
| A3 | North Gate `H.G1` (0, 0, -432); Extract prompt; 8 s channel | "Channeling... stay close and don't get hit!", then the extraction ("Achievement: First Escape!") | PASS |
| A4 | After the settlement | Notify "The Flood Bell rings once. It is safe in your stash: keep it for your collection or sell it later."; `InventorySnapshot.stash` holds exactly **one `H.I1`**; timeline `Move, Expedition, Bell, Crime, Extract` | PASS |
| A5 | Studio run restart (3 s), extract again at `H.G1` | still one `H.I1`; exactly one Bell Notify in the whole session | PASS |
| A6 | Fresh session: `Decide "Red"`, consent to the crime kinds, "Break in" at the Witch's Hut door (`RunState = Red`, Wanted 1), then death | Notify "The Flood Bell was not banked this time. It still waits: extract through a Waygate to bring it home."; no `H.I1`; timeline `Move, Expedition, Crime` (Bell still open) | PASS |

**Not driven:** A2, the panel's Bell title and Waygate highlight once Loot and Crime are done. In A1 to A4 the Bell completed early, on the extraction, before the Loot step. That is the intended early completion; the `after` ordering of the display is pinned by `tests/Onboarding047H`.

## B. Tavern, PC (`FeatureProfile = Gameplay`)

| Step | Driven | Observed | Result |
|---|---|---|---|
| B1 | `DebugGrantItem(player, "Wand_Oak")`, then `RequestEquipPreview(uid, "Wand")` (the stash Compare button's remote) | `EquipPreview` returned (kind Wand); timeline `Compare`, an early fact before the bell | PASS |
| B2 | `RequestSchoolStarter("Storm")`, then `("Fire")` | "You joined the Storm school! You know Spark, and your free Starter Kit now gives it."; timeline `Compare, School`; the second choice gives "You have already chosen your school." | PASS |
| B3 | Console | Clean: the server booted with "Ready (77 services)". No TutorialService, InventoryService or SpellbookService output. The only entries come from Studio itself or from my own test script (an Assistant-plugin notice, the plugin's asset warning `203785492`, and one typo in my bench script). | PASS |

## C. Mobile (Device Simulator): NOT RUN

The touch panel lines, tap targets and screenshots need an interactive Device Simulator session. OB-H-15 therefore stays OPEN for the mobile leg. The physical phone stays gated under H04 (OB-H-159).

## Rows
- RUNTIME_VERIFIED: OB-H-10, OB-H-11, OB-H-12 and OB-H-13 (PC).
- OB-H-14 (the 14 original steps preserved): the IDs and order shown in the timeline are consistent with it; the test (`Tutorial046`) stays the evidence.
- OB-H-15: PC done; the mobile leg is open.

**Studio afterwards:** only `Feature_ExtraStorage` is left set.
