# 0.48 WP07: Recovery and pacing (Recovery lane)

Branch `feature/0.48-recovery`. Flag `Recovery048` (Release off = exactly the 0.47 behaviour; Gameplay on). Scope: PX01-29, PX05-01..30, PX05-41..60 (51 rows). Bible: `Work_Packages/PX-WP07.md`, §21, §22, §28. Contracts: C-OWN, C-SAVE, C-NOTE, C-PROJ, C-GUIDE.

No save bump: the only new persisted data is the optional, lazily created `Experience.Recovery = { Last = Recap }` (owner RecoveryService) with two `SaveGuard.RECORDS` entries, as C-SAVE allows.

## 1. What was built

| Piece | File | What it does |
|---|---|---|
| Rules (pure) | `src/shared/Util/RecoveryRules.luau` | reason class of a recorded run end, recap projection of ONE settlement record, read model (`view`), voluntary choices, evidence-only tip, session meaning, read-only timers, friction category, `kitDue`. |
| Config (data) | `src/shared/Config/Recovery048.luau` | recorded reasons → class, technical classes, choices, `NextAction` / `VerdictNext` refusal map, timer audit, friction categories, `[DEFAULT]`s. |
| Ack (pure) | `src/shared/Util/TxAck.luau` | pending / success / rejected / unknown / stale; only a server answer makes success or rejection. |
| Refusal (shared) | `src/shared/Util/Refusal.luau` | existing refusal text + next legitimate action while `Recovery048` is on; byte-identical text when off. |
| Readiness (pure) | `src/server/Util/Readiness048.luau` | the owner's admission verdict as is (`Admission.verdict` / `QueueService:Admission`) + the real rules of the build. |
| Service | `src/server/Services/Common/RecoveryService.luau` | settlement step "Recovery" (StartAfter SigilService), recap push, `RequestRecovery`, guide row, `:AttachDebrief`, `:OnFriction`. |
| Client | `src/client/Util/RecapView.luau`, `Controllers/Common/RunResultController.luau` (flag branch), `Controllers/Common/RecoveryController.luau` | recap screen; Status window (L / touch "Status"); map session line; honest loading line; readiness block in the deploy preview. |
| Text | `src/shared/Config/Strings048/Recovery.luau` | all player text. |
| Net | `RequestRecovery`, `RecoveryState` under `-- 0.48 Recovery (WP07)` | |
| Tests | `tests/Recovery048.spec.luau` (23) | see §3. |

### Recap (PX05-01..10, PX01-29)
- A required settlement step ("Recovery") receives `summaryOf(record)`, the authoritative settlement record, and writes `Experience.Recovery.Last`. Started after SigilService, so a Restoration Sigil's give-back is already done: **Lost** = record items not owned after every give-back, **Back** = given back, **Kept** = brought home (extract / safe return) or kept on arrest (brought uids still owned). Gold = banked / lost / confiscated per outcome. Bound free-kit losses are counted (`InventoryService:OnRunItemsLost`, same frame).
- Reason: the recorded string → class (`Config/Recovery048.Reasons`); an unlisted Died reason is a recorded defeat cause (`DeathCause.describe`), shown as is. Technical classes (Disconnected, FoundAway, ConnectionReturn, MapClosed, Cancelled) show "Connection problem, not a mistake in play" and never get a cause or tip.
- The step is wrapped in `pcall` (it can never block travel) and writes once per run id. Stale runs resolved on load (no observers) get their recap too.
- `DebriefService` attaches the XP split in its observer (same frame, before `MapSessionService` saves and sends the player home).
- The read model adds the current retained facts after a loss (bank gold, stash count, level, house), the settlement state (Pending hides XP: PX05-54), the tip (lossClass Fall / Hostile / Self only), repeated-failure guidance (loss streak ≥ `Activities.LossStreakRecovery`) and choices: Recover (kit or recovery inbox), Practice (Tavern training corner), Do something else (Adventure Guide), Done for now. **No rematch button, no store, offer or purchase.** The client no longer trusts the teleport summary with the flag on; it shows only the server recap.

### Readiness (PX05-12, 21..30)
The map board's deploy preview gets a block (via `MapBoardWindow.previewHooks`): "Checking your readiness..." then the server's model: the queue's own verdict + next action (Level / Gear / Cooldown / Closed / Busy), gear rows (nothing equipped, kit gap, below-tier warning; never a win claim), honest danger ("Nowhere outside the hubs is safe"), loss rule, Ghost protection, crime consent, arrest, leaving while Red, the 8 s extraction, route profiles (ExtractionRoutes), bosses (Encounters).

### Pacing (PX05-41..50)
- Status window (key L, touch "Status"): own timers read only (reentry, Frost Bolt claim, craft jobs, research, study, garden), counted down locally; in a map, this server's fighting / resting bosses (`EncounterService:Availability`, never another server's); "While you wait" pointer to the guide; "Last expedition" re-opens the recap.
- Nothing was shortened. The timer audit (§4) is data in `Config/Recovery048.Timers`.

### Technical (PX05-51..60)
- Map session line: Ghost (leave = safe return, bag kept), Red (leave = defeat; extract to keep loot; arrest keeps gear; wanted level), Police.
- Honest loading: "Loading your wizard..." until `DataLoaded`; after 12 s the real reason (the previous server may still be saving).
- Kit claim via `RequestRecovery("Claim", "StarterKit", seq)` → `InventoryService:ClaimFree` (the existing rules, refactored out of `RequestClaim` with identical notices) → `Ack { seq, ok, key }`. Silence after 8 s = "We couldn't confirm this yet" (never rejected).
- 15 audited refusal sites now append the next action (§5). `RecoveryService:OnFriction(fn(player, kind, category))` is the WP12 hook (Technical / Rule / Gameplay / Experience).

## 2. Unflagged changes (both profiles, behaviour identical)
- `InventoryService:ClaimFree`: the body of `onRequestClaim` moved into a public owner API; same checks, same order, same notices (Refusal returns the old text with the flag off).
- `EncounterService:Availability()`, read only. `QueueService`: `blockedReason` replaced by `blockedWhy` (same text). `DebriefService` calls `RecoveryService:AttachDebrief` (no-op with the flag off). `MapBoardWindow.previewHooks` (empty with the flag off). `RaidService`: one notice through `Refusal.text`, unused `Text` require removed. `SaveGuard.RECORDS`: optional `Experience.Recovery` entries.

## 3. Requirement map (tests in `tests/Recovery048.spec.luau`)

| Ids | Where | Test |
|---|---|---|
| PX05-01..04, PX01-29 | RecoveryRules.recap / reasonClass, settle step | "a defeat ...", "an extraction ... an arrest ...", "technical ends ..." |
| PX05-05, 08 | suggestion, RecapView details, AttachDebrief | "long lists are capped ... tip needs evidence", "settlement step saves ..." |
| PX05-06, 09, 10, 13, 20 | choices, Strings048/Recovery | "after any loss the choices ...", "no Recovery text sells anything ...", "no rematch button" |
| PX05-11, 15..19 | choices Recover / Practice, ClaimFree, KitNote | "recovery can't be farmed", "registers a valid ... practice row" |
| PX05-14 | view.repeated, guide row Recovery.Practice | "view: ...", "registers a valid ..." |
| PX05-12, 21..23, 25..30 | Readiness048, session | "the verdict is Admission.verdict exactly", "states loss, Ghost protection ...", "session ..." |
| PX05-41..43, 47, 49, 50 | Timers, waits, Availability | "timer audit ...", "waits are read-only facts", "readiness ... status is read only" |
| PX05-51..60 | Technical, TxAck, Refusal, view state, OnFriction | "technical ends ...", "only a server answer ...", "every audited refusal ...", "the audited call sites ...", "friction categories ..." |
| flag off | service inert, Refusal = old text | "flag off: inert ...", "every audited refusal ... flag off" |

Statuses: 48 IMPLEMENTED, PX05-24 DEFERRED_0.5 (signage art), PX05-44 / 46 OPEN (see §6). PX05-45 / 48 are audits of existing direct merchant prompts and the 0.46 event banner (no change).

## 4. Timer audit (PX05-41; Bible §22 classes + Safety)

| Timer | Value (config) | Purpose | Shown |
|---|---|---|---|
| Extraction channel | Maps.ChannelSeconds 8 | Tension | channel bar |
| Unstuck channel / cooldown | Unstuck 10 / 120 | Decision (anti-escape) | bar / refusal names seconds |
| Reentry (A14) | Expedition.ReentryCooldownSeconds 120 | Decision (anti-farm) | readiness + Status |
| Frost Bolt claim | FreeClaims 30 min | Decision | Status |
| Starter kit claim | FreeClaims 0 | Relaxation (always free) | - |
| Craft jobs | Crafting.TimedSeconds 60/300/900 | Anticipation | Status (read only) + CraftJobs |
| Research / study / garden | Research, SchoolStudy, Gardening047 | Anticipation / Relaxation | Status (read only) |
| Boss respawn | Encounters.PermanentRespawnSeconds 1800 | Anticipation | arena notice + Status (this server) |
| Bleed-out / surrender | Expedition 30 / 60 | Tension / Decision | downed bars |
| Safe arrival wait | Arrival.MaxWaitSeconds 30 | Safety | only while every spawn is unsafe |
| Travel save wait | MapSession 15 s | Safety | "Saving your run before travelling" |
| Map close | Maps.CloseAfterSeconds 300 | Safety | closing notice |

No timer was classified Needless; none was shortened or tied to a purchase (PX05-50).

## 5. Refusal audit (PX05-56)
`Config/Recovery048.NextAction`: Inventory (can't claim in a run, claim cooldown, nothing to claim, bag full), Queue (region closed, Teleport Circle, squad leader, couldn't reach the map), Raid (join from the Tavern), ReservedDrop (reserved, bag full), Extraction interrupted, boss resting, travel save not confirmed, Unstuck; plus the admission verdict kinds (`VerdictNext`) on the queue's member refusal. Notices that already name their next step (stash full → recovery inbox, route closed → nearest gate, Unstuck "walk a little first") stay as they are. Merchants (PX05-45) sell with one prompt or "Choose items" (no greeting step). Events (PX05-48): the 0.46 EventBanner already shows event, goal and your contribution.

## 6. `[DEFAULT]`s, adapted / rejected, open seams
- `[DEFAULT] (0.48 autonomous design)`: MaxRows 40 per recap list; ack timeout 8 s; RequestRecovery rate 0.4 s; slow-loading line after 12 s; guide row base 12; Status key L, touch order 62; session line at 36 % height on the left.
- Adapted: PX-COPY-07 / 14 / 17 / 21 / 22 as "Securing your treasure...", the readiness loss row, the kit choice, "This wasn't completed." and "Confirming...". "YOU DIED" becomes "Expedition lost" (neutral) with the flag on.
- Rejected: any "try again now" button (forced rematch), compensation or auto-restoration (Bible §21), a cross-server boss list (server-hop incentive), shortening any timer.
- Open seams: **PX05-44** crafting flow consolidation → WP08 Ui lane screen register (crafting is already one click; no change here). **PX05-46** repeated-loot feedback → Loot lane (LootRevealController / ItemUi, not ours to edit). **PX05-24** signage art → 0.5. World lane: NPC lines must not add a greeting step before merchant service. WP12: subscribe to `RecoveryService:OnFriction`. WP08 / WP09: final placement of the session line, the Status touch button and the recap on small screens (0.6 device check). 0.65: boss server-hop fix. The stale-run notice in `RaidService.describe` stays (now joined by the recap). Arrest pouch confiscation (StorageService "Storage" step, ExtraStorage flag, Gameplay profile) is not part of the record items, so the recap does not list it; the owner (RaidService / StorageService) should add it to the record.

## 7. Studio benchmark script (parent-run; not run by this lane)
1. Edit mode: Workspace `FeatureProfile = "Gameplay"` (or `Feature_Recovery048 = true`). Play in the Tavern. Output clean; a "Loading your wizard..." line shows only until the profile loads.
2. Fresh mock profile: press L (touch: "Status"): the Status window lists nothing on a timer (or the Frost Bolt claim if claimed), "While you wait" line; X closes.
3. Map Board: Join on Hollowmere → the deploy preview shows "Checking your readiness..." then "You can enter Hollowmere." and the rows (danger, loss, Ghost, crime, arrest, leave, extract). Unequip everything → "You have nothing equipped. The free starter kit is ...". Silverport (level 1) → "Not yet: Silverport needs wizard level 10 ... Gain levels through quests ...".
4. Map run: Workspace `PlaceKind = "Map"`, `MapId = "Map1"`, Play. The left session line reads "Ghost: protected ...". Break in (`ServerStorage.DebugPromptTrigger`) → it turns "Red: leaving the game now counts as a defeat ... extract at a Waygate ...".
5. Defeat while Red (let an enemy hit you): the recap shows "Expedition lost", "You were defeated while Red.", "Recorded cause: Killed by ...", the Lost list = exactly the bag + equipped items (free kit marked "· free kit"), "Still yours: ...", choices (kit claim disabled outside the Tavern with its note), no store anywhere. Details shows region, run time, counts, XP.
6. Arm a Restoration Sigil (mock credit) and repeat: covered items appear under "Given back by your Restoration Sigil", not under Lost.
7. Extract: recap "Extracted", "N gold banked", "Brought home" list. Hit the extraction channel mid-way: notice "Extraction interrupted: ... Find cover and start the channel again."
8. Tavern after a loss (fire `RequestRecovery:FireServer("View")` from a Client `execute_luau`): "Claim the free starter kit" → "Confirming..." → "Done: the starter kit is equipped." Click again → "This wasn't completed." with the owner's notice + next action. Disconnect test: with Studio network sim drop the client while Red (or fire `RaidService:Die(player, "Disconnected while Red")` from a Server `execute_luau`) → recap shows the connection line.
9. Two losses in a row (Hostile, > `Endgame047.Recovery.MinLossSeconds`): the recap adds the repeated-failure line; the Adventure Guide (Guide048) suggests "Practise at the training dummy".
10. Bag full: pack the bag, pick up a reserved drop → "Bag full: make room ... Drop or use an item to make room." `RequestUnstuck` in combat → refusal + "Still stuck? ...".
11. Boss: defeat a boss (`DebugStartEncounter`), open Status in the map → "<boss>: returns in mm:ss"; re-trigger its arena → notice + "Explore or take another route meanwhile."
12. Touch (Device Simulator, phone): the "Status" touch button opens the window; the recap buttons fit (5 buttons, 100 px), nothing covers Cast; the session line is readable. Reduced effects: no animation is used.
13. Flag off (Release): the old result screen ("YOU DIED" / "EXTRACTED!") from the teleport summary, the old notices without next actions, no Status button, no session line, no readiness block; `Experience.Recovery` never written.
