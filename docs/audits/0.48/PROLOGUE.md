# 0.48 WP01: the protected prologue (Prologue lane)

Branch `feature/0.48-prologue`. Flag `Prologue048` (Release off = the 0.47 tutorial exactly; Gameplay on). Scope: PX01-01..18 and ED-0.48-03..08 (OB-H-16..21). No save bump: the new state is optional inside `Onboarding.Tutorial` (owner TutorialService) with `SaveGuard.RECORDS` entries, as the contract C-OWN allows. Item field `o` (origin tag) was recorded by v34 (WP00).

## What was built


A new Tavern tutorial (flag on, no run, `PlaceInfo.kind() == "Tavern"`) gets `Onboarding.Tutorial.Prologue = { Stage, StartedAt, Carried? }` and opens in a **per-player protected copy of the H.D02 Town Hall forecourt** built in the Tavern place (`PrologueService`, greybox, slots at `Prologue048.Origin` + 180-stud spacing). Not a map admission: no run, no admission use (decision 507), no gold, XP or Raids count. The Tavern has no environment damage, so nothing in it can hurt or kill.

Beats (stages `Fight → Recess → Carry → Done`, pure machine `PrologueRules.advance`):
1. **Arrival** (FE01–FE03): the player lands in the forecourt with the wand already equipped, sees one identity line (lineage + family, no numbers), the Town Hall facade, the warded arch and a vista spire (wider fantasy, no store). Holt (Bible canon guide) greets.
2. **Sentry** (FE04, PX01-07/09): H.E2 Holt's Training Sentry. Its sweep is H.E2's authored Sector (radius / width read from `Enemies047.CatalogById["H.E2"]`, asserted, no fallback). The pennant rises (tell), a striped cone is painted for `telegraph` seconds, then lands. A landed sweep only pushes a reaction event (no damage). Dodge i-frames come from `StatusService:IsInvulnerable`. The first miss scorches the wall (harmless "magical accident", PX01-04). The first hit singes the pennant (PX-MOM-002). It yields after `hitsToYield` hits **and** one finished sweep (`PrologueRules.concedes`).
3. **Recess** (FE05–FE07): the public salvage recess lights up (lamp + beam). A server-checked prompt (`Util/Prompts`) opens the crate. "Inspect" shows the card: name, "First expedition keepsake", short story, sale value (`ItemRules.sellPrice`), and Take / Close. Take is range-checked (`MovementGuard.withinRange`). The stage becomes Carry and the bell is shown on the character. The chip reads "Carried · bring to the arch" and the clapper swings. The bell is not an item yet, so a full bag cannot block it.
4. **Arch** (FE08–FE09): the arch prompt runs the full 8 s channel (`Expedition.ExtractionSeconds`) with eight rim segments lit in the world and on the HUD. Leaving `ArchRadius` cancels it ("GateLeft" hint). On completion, `TutorialService:BankIntroBell` pays the one bell through `ReceiptService:Claim("tutorial:FloodBell")`: `CreateItem(..., origin "intro")` + `Deliver` (stash, or the recovery inbox when the stash is full), `Steps.Bell`, and Stage Done in the same claim.
5. **Home** (PX01-11/14/15): the player is moved to the warm Tavern counter, the same bell appears on the counter (client model), and a Keep card shows the story, the value and "sold on expeditions" (the Tavern has no valuable sale; no forced sale). Welcome toast. The 0.47 tutorial continues (store, then the Map steps).

Adaptive help (PX01-08): one hint at a time from `PrologueRules.hint`. Nothing is shown to a player who is doing fine. Hints escalate to the "Clear" versions after `missesForClarify` misses or `sweepHitsForClarify` sweep hits, and there are idle nudges for the recess and the arch.

Muted / reduced motion: every sound beat has a visual (clapper, rim segments, "Banked" card, Holt text lines). When `ReducedMotion` is on: no clapper swing and a half-transparent hit edge (no flash). Touch: every interaction is a ProximityPrompt (tap) or a `Ui.button`, with no ContextActionService. Two-tap Skip (`RequestTutorial("Skip")`) ends the opening (Stage Done, milestone Skipped), pays nothing, and makes the profile keepsake-eligible.

**ED-0.48-04 intro tag:** item field `o = "intro"` on the bell from the arch, the keepsake claim, and the Map route's Waygate bank (flag on). `ItemUi.name` appends "· First expedition keepsake". Older bells are not retro-tagged.

**ED-0.48-05 keepsake catch-up:** `TutorialService:KeepsakeEligible` / `ClaimKeepsake`, under the same receipt. The ledger prompt on the Tavern bar is enabled client-side only for eligible players (`Offer` event); the server re-checks. Not offered during an active tutorial, in a run or outside the hub. A veteran with no tutorial record gets a closed record (`DoneAt`, `Steps.Bell`, `Keepsake`) as the durable second guard, so even a pruned receipt never gives a second bell.

**ED-0.48-06 wand trial:** the LoanerRack at the training corner. `GearService:SetLoanerWand` applies Oak Wand (e0), then Oak Wand +1 (e1). It is **not an item**, and `WandMultiplier(player, target)` applies it only to the dummy that has `WandTrialTarget`. Same spell required. The readout shows real server damage for each phase and both multipliers. The loaner is cleared on leaving the lane, on timeout, or on PlayerRemoving.

**ED-0.48-07 optional steps:** `Config/Prologue048.Extras` run after Bell, outside `Tutorial.Steps` (the 0.47 step contract is unchanged), and are stored in `Onboarding.Tutorial.Extra`.
- **Ward:** the bound Arcane Ward comes through the existing claim rules (`InventoryService:GrantLessonClaim("WardLesson")`, lesson-only, never via RequestClaim). A harmless pulse is absorbed only by shields (`CombatService:AbsorbPractice`) and signals WardCaught.
- **Path:** the card shows the persisted lineage, family and `PathRecommended`. It is done when `PathChosen` is set (IdentityService:OnChanged; one free choice as before). Skipped while `Identities` is off.
- Both have a "Got it" countdown (`ackAfter`) and show "Optional" instead of n/N.

**ED-0.48-08 replay:** the LessonBoard at the training corner sends the Lessons list, and `RequestPrologue("Replay", id)` runs Forecourt / Ward / WandTrial. Replays keep state in memory only: no receipt, item, XP or `Steps` changes, and no Ward claim in a replay. The entry inventory is untouched, so nothing needs restoring. Leaving the lane or the forecourt cancels the replay.

**Measure points:** `TutorialService:OnMilestone(cb)` fires Join, Control, CastAccepted, Hit, Victory, BellTaken, GateStart, GateLeft, GateComplete and Skipped with `{ at, sinceJoin, ... }`. No analytics are implemented here (WP12 subscribes).

## Requirement → file / test

| Req | Where | Test (`tests/Prologue048.spec.luau` unless named) |
|---|---|---|
| PX01-01 control, first spell fast | PrologueService (arrival, wand ready, Control/CastAccepted milestones) | "a new Tavern tutorial opens in the forecourt", milestones list |
| PX01-02 arrival at Hollowmere | PrologueService.buildScene (H.D02 facade, arch) | static world checks |
| PX01-03 personality before stats | PrologueController identity line; IdentityController Path panel deferred while `Prologue` attr | Strings046; Path extra tests |
| PX01-04 magical accident | PrologueService scorch + pennant singe | static |
| PX01-05 wider fantasy | vista spire/tower in the scene; no purchase words | "touch and accessibility ... no purchase prompt" |
| PX01-06 Flood Bell + Tavern return | TutorialService.BankIntroBell, PrologueService endScene | "the arch pays exactly one bell", reconnect, duplicate |
| PX01-07 teach through situations | sentry target, telegraphed sweep, arch channel | PrologueRules sweep / segments |
| PX01-08 adaptive help | PrologueRules.hint | "hints: none for a competent player ..." |
| PX01-09 meaningful first combat | pennant tell, hit reaction, yield rule | "yields only after enough hits and one full sweep" |
| PX01-10 first artifact | Inspect card, Carried chip, carried vs banked | stage tests, "a full stash cannot block" |
| PX01-11 extraction climax | 8 s / 8 segments, warm counter transition | data contract (8 s) |
| PX01-12 five-minute target | milestones with `sinceJoin` | EXTERNAL (playtest) |
| PX01-13 no commercial interruption | no MarketplaceService/purchase in prologue files | static |
| PX01-14 keep-or-sell | Home Keep card (value + where to sell) | Strings046 |
| PX01-15 Tavern welcome | counter bell + welcome; final art 0.5 | static |
| PX01-16 intro character | Holt lines (`Prologue.Holt.*`) | Strings046 |
| PX01-17 no bombardment | tutorial + Path panels hidden; scene is private | OPEN: ordinary toasts are not held (seam) |
| PX01-18 first useful upgrade | Ward lesson (bound claim) + wand trial; no bell-sale prerequisite | Ward claim tests, loaner static checks |
| ED-0.48-03..08 | as above | sections "opening's state", "optional", "Ward lesson claim", static |

## [DEFAULT] (0.48 autonomous design)
All are in `Config/Prologue048` (tuned in 0.65): hitsToYield 3, firstSweepAfter 12 s, sweepEvery 7 s, telegraph 1.6 s, leash 14, missWindow 1.2 s; hints aimAfter 8 s, missesForClarify 2, sweepHitsForClarify 2, recessIdle 15 s, archIdle 20 s; ArchRadius 8, SearchHold 1 s, PromptRange 10; slot spacing 180 / 40 slots; extras ackAfter Ward 30 s / Path 20 s; Ward pulse 8 every 4 s, lesson 120 s, leaveRange 22; wand trial 120 s, leaveRange 30. In `Config/Player`: WardLesson cooldown 30 min. All forecourt geometry and placement is greybox.

## Bible candidates
- **Adapted:**
  - FE01–FE09 are built in the Tavern place as a protected copy, not on the live Hollowmere map. Reason: no admission, no run, no PvP or Red risk.
  - The sentry's "defeat" is a yield. It is not a kill: no loot, no XP, no Grimoire enemy key.
  - The keep-or-sell card points to expedition merchants, because the Tavern has no valuable sale.
  - The Ward and Path steps are extras outside `Tutorial.Steps`, because the 0.47 step contract tests forbid changing them.
- **Rejected:**
  - A lore cinematic (PX01-01 forbids it).
  - Selling the bell as a prerequisite for anything (PX01-18).
  - Retro-tagging older bells (ED-0.48-04: no guessing).

## Changes outside the flag (behaviour unchanged with it off)
- `CombatService:AbsorbPractice` is new and only called by the lesson.
- `GearService:WandMultiplier(player, target?)`: the target is only used when a loaner exists. `Spells/Context` passes the humanoid.
- `InventoryService:CreateItem(..., origin?)`: nil = as before.
- RequestClaim refuses `lessonOnly` claims (only WardLesson has it).
- The `DataService` / InventoryService `ItemInstance.o` type was added.
- SaveGuard RECORDS were added: optional `Onboarding.Tutorial.Prologue` and `.Extra`.
- TutorialController / IdentityController only react to fields and attributes that are nil while the flag is off.
- ItemUi shows the tag only for `o == "intro"`.

## Open seams
- **WP02/WP11 (Guide, Return):** offer the keepsake from `TutorialService:KeepsakeEligible` and call `ClaimKeepsake` or `PrologueService:TryKeepsake`; ED-0.48-05 says the Adventure Guide / recap.
- **WP03 Grimoire:** a "Lessons" section sends `RequestPrologue("Lessons")` / `("Replay", id)`.
- **WP12:** subscribe to `TutorialService:OnMilestone`.
- **Ui lane (PX01-17):** NoticeRules should hold ordinary toasts while the Player attribute `Prologue` is set.
- **Loot lane:** item card label for `o == "intro"` beyond the `ItemUi.name` suffix.
- **Ward replay:** without an owned Ward, the replay shows pulse hits only (no claim in replays, by rule).
- **0.5:** art, audio, the Holt model, bell VO.
- **0.6:** real-device touch pass.
- **0.65:** tuning of every [DEFAULT].

## Studio benchmark script (not run: Studio is out of scope for this lane)
Setup: Edit mode, Workspace `Feature_Onboarding = true`, `Feature_Prologue048 = true` (or the Gameplay profile), `PlaceKind` unset (Tavern). Play with a fresh mock profile.

**PC:**
1. On spawn, you are in the forecourt within 2 s. The identity line and Holt's greeting show, the wand and starter spells are equipped, and no tutorial panel or Path panel is visible.
2. Cast at the wall: the scorch appears and the Miss line shows. Cast at the sentry 3 times: the pennant singes on the first hit.
3. Wait for a sweep: the pennant rises, the cone is painted, and stepping out avoids the reaction. The sentry yields after 3 hits plus 1 sweep, and the recess lights.
4. Hold the crate prompt, then Inspect → card → Take. The "Carried · bring to the arch" chip shows.
5. Use the arch prompt: the 8 segments fill. Step out at about 4 s and it cancels (hint). Re-enter and finish.
6. You arrive at the Tavern counter: bell on the counter, Keep card, stash has one Flood Bell "· First expedition keepsake". Check the Output for milestones.
7. Ward step: go to the training corner, use the PulseEmitter prompt. The Ward is granted (bound), cast it, the pulse is caught, and the step completes. The Path card names the lineage and the suggestion. Choose a Path and the step completes.
8. LoanerRack: hit the dummy with the same spell under Oak, then Oak +1. The readout shows two damage numbers and multipliers. Walk away: the loaner is cleared.
9. LessonBoard → Forecourt replay: the full forecourt runs, the arch completes, and the stash still has exactly one bell, with no gold or XP change.

**Denial:**
- Fire `RequestPrologue("Take")` before the yield, or from more than 10 studs away: refused.
- Fire Take twice: one carry.
- Spam the remote: rate limited.
- After banking, fire `RequestPrologue("Keepsake")`: "None".
- Skip with two taps on a fresh profile: the forecourt closes. Use the counter ledger once → one bell; a second use → refused.
- Set `Feature_Prologue048 = false`: the 0.47 tutorial exactly (no forecourt, no extras, untagged bell on the Map route).

**Touch** (Device Simulator, phone):
- Every prompt is tappable. Skip / Take / Keep / lesson buttons are at least 32 px. Cast with the touch Cast button. No overlap with the hotbar.

**Reduced effects:**
- Settings Reduced Motion on: the clapper is static and there is no hit flash.
- Mute audio: every beat is still readable (segments, chip, cards, Holt text).
