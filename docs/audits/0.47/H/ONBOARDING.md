# 0.47 H01: the existing tutorial, finished (first extraction, Flood Bell, wand comparison, School Starter)

Branch `feature/0.47H-onboarding` (base `65dc89a`). There is no save change: the state stays in `Onboarding.Tutorial` (v26 shape, `SaveGuard.RECORDS` unchanged). No new remote, flag or service.

## Decision and sources

- **H01 (bible `0.47H START_HERE`, Design_Reconciliation_Register H01):** keep the staged 0.46 tutorial. Add to the existing sequence only the functional first extraction, Flood Bell, wand comparison and SP starter access. No duplicate tutorial and no 0.48 guidance overhaul. All text goes through `Config/Strings` and touch through `TouchActions`.
- **What "Flood Bell" means.** The bible defines it in `Sources/Underlying_specs/Design/Arcane_Extraction_047_First_Extraction_and_Master_Requirements.md` (FE05–FE10, decision 508 "one introductory artifact, claimable once", decision 510 "replay pays nothing"). The founder ballot confirms it ("one-time profile-economic Flood Bell"). It is the **introductory keepsake** (`H.I1` Flood Bell, the inherited Hollowmere collectible from H.D03; C audit row `H.I1 EXACT_MATCH PRESERVED`; runtime template from `content/0.4.2/catalog/items.json`, Valuable, tier 1, Uncommon, 20 g). The player carries it home, and it banks only when the extraction settles. It is **not** a flood-warning event: no bell warning or safe response exists in the H01 sources. The only H flood mechanic is the B anomaly weather "Floodline Surge", which is unrelated. So the bell is taught through its real runtime: a real item that a real Waygate settlement pays once.
- The protected opening around it (Holt's sentry, the salvage recess, the carried preview, the suspended note) is **not built**: see OB-H-16.

## Steps added (`Config/Tutorial`, 14 → 17)

The 0.46 contract (`tests/Tutorial046`, unchanged) fixes three things: the 14 original ids keep their order, `Extract` stays last, and the estimates add up to at most 300 s. A new field, `after`, therefore orders what is **shown**. The new steps sit in the list before `Loot` and wait until the steps they name are done. They are all `early`, so their fact completes them whenever it happens. The panel shows "n/17" as completed + 1 (`TutorialSteps.shownIndex`).

| Step | Place | Shown after | Completes on (real fact) | Recovery / never blocks | Estimate |
|---|---|---|---|---|---|
| **Bell** "Bring the Flood Bell home" | Map, highlights the Waygates | Loot, Crime | settlement step `Tutorial` (`RaidService:OnSettle`) of an **Extracted** run with a `gateId`. RaidService sets that only for a completed bound 8 s channel (`ExtractionService`). A map closing or a safe return has none. It pays **one Flood Bell** via `ReceiptService:Claim("tutorial:FloodBell", "Tutorial")` and marks Bell in the same save write. | No "Got it". Death or arrest: Notify `Tutorial.Bell.NotBanked`. No Waygate (map closing, returned): `Tutorial.Bell.NeedsWaygate`. Nothing is paid and the step stays open. Full stash: recovery inbox (`Deliver`). A refused claim never fails the settlement (travel is never held): `Tutorial.Bell.Failed`, and the next Waygate extraction retries. Skip is always available. | 5 s (the channel itself is in Extract's 45 s) |
| **Compare** "Compare a wand" | Hub, highlights the Stash | Bell | `InventoryService:OnEquipPreviewed` with `preview.kind == "Wand"`, i.e. the stash **Compare** button (`RequestEquipPreview`) on a wand the player owns (server-built before / after numbers, M5.E4) | A new player owns no wand (the starter kit has none), so "Got it" unlocks after 20 s | 10 s |
| **School** "Choose your school" | Hub, highlights the School Archive | Bell | `SpellbookService:OnSchoolChosen`, fired only after the committed one-time School Starter receipt (0.47A). If a school was already chosen, the step completes on load. | "Got it" after 30 s (choose later); the choice stays open at the archive | 10 s |

Total estimate: 275 + 25 = 300 s (MON.10 ceiling).

**Safety is unchanged.** The crime lock holds until the Ghost-or-Red decision. Bell is shown only after it. Skip is final. While the tutorial is active the store stays closed. A tutorial that finished in 0.46 (`DoneAt` set) never reopens: `TutorialSteps.active` treats `DoneAt` as final. Those players get no bell, because a catch-up claim is a founder decision (OB-H-18). A 0.46 save still in progress simply gains the three steps.

**No repeat payout.** The receipt is the first guard. `Steps.Bell` is the durable second guard: it survives receipt pruning, and the tutorial is inactive once finished. If the receipt is already there but the step is open, the step completes without a second bell. Replays, retried settlements, later extractions and rejoins pay nothing.

## Code

- `src/shared/Config/Tutorial.luau`: adds the 3 steps, the `after` field and `FirstBank` (`item = "H.I1"`, `receipt`, `kind`). Version is now 2.
- `src/shared/Util/TutorialSteps.luau`: adds `ready` (the `after` gate in `view`), `bankDue`, `shownIndex`, and makes `active` treat `DoneAt` as final.
- `src/server/Services/Common/TutorialService.luau`: adds `:Settle` (required settlement step "Tutorial") and the Notifies for a run that ended without banking. It hooks the comparison and school facts. It uses `ReceiptService` and `SpellbookService` from the registry.
- `src/server/Services/Common/InventoryService.luau`: adds `:OnEquipPreviewed(callback)`, fired after a successful `RequestEquipPreview`.
- `src/server/Services/Common/SpellbookService.luau`: adds `:OnSchoolChosen(callback)`, fired after the committed School Starter claim.
- `src/shared/Config/Strings.luau`: the block `-- 0.47 H onboarding` holds the Title / Pc / Touch lines and 6 Bell messages.
- The client is unchanged. `TutorialController` already renders any step from data (Pc / Touch line, station highlight, "Got it" countdown, Skip) with `Ui` buttons, never ContextActionService. The stash Compare and the School Archive window are the existing touch-ready windows.

## [DEFAULT] (0.47 autonomous design)

- New estimates: 5 / 10 / 10 s. "Got it" delays: Compare 20 s, School 30 s.
- A skipped tutorial forgoes the keepsake (it is the tutorial's reward). A profile that finished the tutorial before 0.47 gets no bell.
- The bell banks as an ordinary sellable `H.I1` (the ballot's keep / sell choice). Its intro origin is recorded by the receipt, not on the instance (OB-H-17).

## Tests

`tests/Onboarding047H.spec.luau` has 18 cases: data contract, step machine, Bell settlement (death / arrest / returned / no gate / gate / retry / rejoin / full stash / failed delivery / skipped / 0.46-finished / flag off), Compare and School facts. It uses the real `ReceiptService` and `Util/Settlement`. `tests/Tutorial046.spec.luau` (0.46 WP16 / WP17) passes unchanged.

## Studio script (parent; mock profiles only)

Use a fresh Studio session for each part (mock saves don't persist). Calls go through the real remotes from a Client `execute_luau`. Prompts go through `ServerStorage.DebugPromptTrigger` after `MoveGuardReset`, as in `docs/audits/0.46/runtime/wp16-tutorial.md`.

**A. Hollowmere, PC.** Workspace attributes: `PlaceKind = "Map"`, `MapId = "Map1"`, `FeatureProfile = "Gameplay"`.
1. Play. The panel reads "Move · Tutorial 1/17". Complete or "Got it" the any-place steps as in the WP16 record. Loot: search the highlighted public container. Crime: `RequestTutorial("Decide","Legal")`.
2. Expect `TutorialStep = "Bell"`: the title "Bring the Flood Bell home", the PC line, and a highlight on the nearest Waygate.
3. Move to North Gate `H.G1` at (0, 0, -432) (set `MoveGuardReset`) and start the channel through its prompt. Stay 8 s.
4. Expect the Notify "The Flood Bell rings once…", and `InventorySnapshot.stash` holding one `H.I1` "Flood Bell". The snapshot timeline has Bell and Extract. The map panel then shows nothing (Compare / School are hub steps).
5. The Studio map restarts the run after 3 s. Extract again at `H.G1`: no second bell, no Bell Notify.
6. Fresh session, same attributes. Decide "Red", commit a crime, then die (or get arrested). Expect the Notify "The Flood Bell was not banked this time…", `TutorialStep` still Bell or earlier, and no `H.I1`.

**B. Tavern, PC.** Remove `PlaceKind` / `MapId`; keep `FeatureProfile = "Gameplay"`.
1. `ServerStorage.DebugGrantItem:Fire(player, "Wand_Oak")` (Server). In the stash window press **Compare** on the Oak Wand: the compare popup shows "Wand power x… -> x…". The snapshot timeline now contains Compare (an early fact, even before the bell).
2. At the School Archive choose a school (`RequestSchoolStarter("Storm")` or the window button). The Notify "You joined the Storm school…" appears and the timeline contains School.
3. Console: no errors from TutorialService, InventoryService or SpellbookService.

**C. Mobile (Device Simulator, e.g. a phone in landscape).** Repeat A1–A4 and B1–B2 in the emulator.
- The panel shows the **Touch** lines ("Walk into a glowing Waygate…", "tap Compare…", "tap it and choose your school").
- The panel stays clear of the top-right touch bar.
- "Got it" and Skip respond to taps (Skip needs two taps).
- The stash Compare and the School Archive buttons are tappable.
- Screenshot each new step.

Record the result in `docs/audits/0.47/runtime/` and mark OB-H-10..15 `RUNTIME_VERIFIED`.
