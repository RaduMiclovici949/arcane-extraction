# 0.47 G04: contracts and endgame (lane G-endgame)

Branch `feature/0.47G-endgame` (base `c162884`). Flag **`Endgame047`** (default off, in the Gameplay profile). No save-schema change: every reward goes through the existing owner (ReceiptService, UnlockService, InventoryService, ProgressionService, ContractService). Obligations `OB-G-40` .. `OB-G-52`. Spec `tests/Endgame047G.spec.luau`.

## What was built

| Area | Runtime | Notes |
|---|---|---|
| Expedition ladders | `Config/Endgame047` (12), `Server/Util/EndgameRules`, `Services/Common/EndgameService` (settle step `EndgameLadder`, 0.47 H) | Reuses Deep Expeditions, expedition modifiers, Admission, Ascension rank of the run, ReceiptService, UnlockService titles. |
| Veteran contracts | `Config/Contracts` veteran block (5 templates), `ContractBoard` (qualified facts, legacy board excludes variants), `AuthoredContractBoard.veteranAllows`, `ContractService:AddFactSource`, `EndgameService` run tracker | Existing F05 framework: same kinds, same board slots and offer counts, baseline rewards. No new contract type, currency or board. |
| Shard earnability | `Config/Endgame047.Shards`, `EndgameRules.earnModel`, `EndgameService:OnContractCompleted` | Prices kept; one bounded earned source added. Redemption unchanged (`IdentityService`). |
| Equipment projects | `Config/GearProjects` +7 rows | Upgrade routes of the remaining gear projects; project 08 (broom) stays recipe-only. |
| Quiet-server Watch | `EndgameRules.runFacts` (`Duty`) | Solo duty shift, no other player. |
| Arcane Chronicle | unchanged (`Config/Season`) | Evaluated only (no season expansion). |
| Client | `MenuController` Contracts tab (rows), `EndgameSnapshot` | Display only. Ordinary menu rows, so it works on touch. Needs the Contracts flag, because the rows are shown in the Contracts tab. |

Remotes (after `RequestMaterialSink`): `RequestEndgame("Status")` → `EndgameSnapshot`. Strings block: `-- 0.47 G endgame`.

## Bible ids → runtime

### Expedition ladders (`Data/Expedition_Ladders_12.json`)
`GDE.Ladder.<R>.<n>` (R = H/S/M/A, n = 1..3) → `Config/Endgame047.ById`.

Each ladder keeps the bible's name, `ascension_min`, modifier, route, title and pool. `tests/fixtures/Ladders047G.json` is the bible file, and the spec compares the config against it field by field.

| Bible field | Runtime |
|---|---|
| `ascension_min` = n | The run record's `AscensionRank` (F01 rule: the rank the run was admitted at) is at least n. |
| `normal_level_and_gear_admission` | `Admission.check` for the ladder's region, using `ExpeditionService:AdmissionMember` and the reentry cooldown ignored. The highest gear tier the run tracker saw is added to the equipped tiers, so swapping gear mid-run cannot bypass the check. |
| `GDE.Modifier.<R>.<n>` | `Config/ExpeditionModifiers` id: n=1 Anomaly Watch, n=2 Heightened Watch, n=3 Roaming Infestation. The modifier must be active in the region's `ModifierRules` schedule (the same clock the Tavern board announces) at the moment the deep route starts. |
| objective `complete GDE.DeepRoute.<R>.<n> with n distinct verified ... receipts and successful extraction` | (1) The route settles with outcome `Extracted`. (2) For at least n distinct stages of that route, `ReceiptService:Has(deep:<runId>:<stage receipt>)` is true. These receipts are written only by the deep settlement after extraction. The `paid` count in the callback is never trusted. |
| reward title `<Region> Trial n Witness` | `Cosmetics.TitleLadder<R><n>`, granted through UnlockService. |
| reward pool `GDE.Pool.<R>.D10.Rare` + `additional_rolls` 1 | One `LootRoll.roll` of the route's final-stage container, using that district pool and 1 bonus roll, delivered to the stash or recovery inbox. |
| "optional; no infinite power scaling" | Ladders are never required. Each pays once: receipt `ladder:<id>`, plus a second guard on title ownership (a pruned receipt still refuses). No stat or rank growth. |

Admission is exactly the normal one. There is no extra power and no ladder-only buff.

**Modifier interpretation [DEFAULT] (0.47 autonomous design):** the existing modifier rule is one modifier per region server, picked by the clock, and it cannot be forced for one player. A ladder therefore counts only when its route was started inside its modifier's window. The menu shows whether the modifier is active now, or the time until its next window (about 1 window in 6).

### Veteran contracts (bible R18 / D05, `MASTER_BIBLE` "Eight existing-activity aspirations")

| Candidate | Runtime |
|---|---|
| 1. Legal extraction with a lower-value entry snapshot | `D.Vet.LowGear.1` and `W.Vet.LowGear.3` (`ExtractRuns:LowGear`). The run must end `Extracted` and never Red, in a region of tier 2 or higher. The highest tier worn or carried during the run must be at most region tier − 1. That tier is taken from the entry snapshot when the run loads on this server, and again at every equip change, so swapping gear mid-run cannot bypass it. |
| 2. Boss contribution without being downed | `W.Vet.BossClean.1` (`Kills:BossClean`). The player is among the `EncounterService:OnSucceeded` eligible contributors and has had no down (`Downed` attribute) or death earlier in the run. |
| 3. Event phase action | `W.Vet.Event.1` (`ExtractRuns:EventAction`, G seams, OB-G-42). An accepted phase action in a world or district event during the run, then extraction. The fact comes from `ActivityAwardService:OnTracked`, which fires only when an event runtime commits a contribution (AuthoredFieldEvents qualifying action, DistrictEventField047 phase commit). Boss encounter sources do not count (candidate 2 covers them). Passive attendance never calls Track. |
| 4. Regional survey | `D.Vet.Survey.1` (`ExtractRuns:Survey`, OB-G-43). At least `Veteran.SurveyMinPoints` (3) [DEFAULT] distinct authored points recorded in the run, then extraction. Points: the site of every accepted trail step (`ExplorationService:OnSurveyPoint`: in a run, in order, not already known) and every authored `survey.record` anchor (`QuestService:OnAuthoredRecorded`). The permanent Atlas is not read. |
| 5. Legal dispatch | `D.Vet.Dispatch.1` (`ExtractRuns:Dispatch`, OB-G-44). An authored `handoff.commit` step accepted with its provenance and its exact recipient (`QuestService:OnAuthoredRecorded`, e.g. CONTRACT.005 Parish Dispatch), in a run that never turned Red, then extraction. The runtime has no separate courier profession: the bible courier dispatches are these authored handoffs. |
| 6. Repair / commission | `W.Vet.Repair.2` (`ExtractRuns:Repair`, OB-G-45). One proof in the run, then extraction: a Restore fixture made whole (`FixtureService:OnUsed`, last repair step), a site desk commission or restoration (committed `MaterialSink` / `Restoration` receipt, `LedgerEvents`), or an authored `fixture.restore` / `craft.complete` / `job.claim` step. |
| 7. Repeated-loss recovery on the ordinary kit | `W.Vet.Recovery.1` (`ExtractRuns:Recovery`, 0.47 H OB-G-46, save v33 `Expedition.Recent`). The run is observed and tier-matched (no gear above the region tier). It must come right after `Endgame047.Recovery.LossesNeeded` counted losses. Intentional-death guard: only a hostile killing blow that took an unbound item, at least 120 s into the run, counts (`Util/RunHistory`, `DeathCause.lossClass`). See `H/OBLIGATIONS_H.md`. |
| 8. Practice | Never rewarded (bible: "no rewarded practice"). |
| Quiet-server Watch | `D.Vet.Duty.1` and `W.Vet.Duty.3` (`ExtractRuns:Duty`): a police run that ends `Extracted` after at least 300 s. It needs no other player. |

- **Gate [DEFAULT]:** wizard level 60 or higher, or any Ascension rank. The bible candidate gate is "Ascension V+, owner-reviewed".
- **Reward:** the reward of the baseline template with the same kind and cycle. The condition earns no extra payout.
- **Board:** the variants only enter the authored Daily / Weekly pool, and only for a veteran with the flag on, so non-veterans see exactly the old board. Offer counts (3 / 5), max active (5) and the reroll rules are unchanged. The legacy (non-authored) board never offers a variant.
- **Progress:** a conditioned template counts only its qualified fact `<kind>:<condition>`. Fact sources may only add keys that contain a colon, so the baseline facts cannot be inflated.
- **Any server (0.47 H OB-G-52, save v33):**
  - the run tracker and the deep route are captured into the settlement record (`RaidService:OnCapture`, `Settlements[i].Evidence`);
  - the facts and the ladder (settle step `EndgameLadder`) are verified from that record on whichever server settles the run;
  - missing, foreign or malformed evidence earns nothing (fail closed).
- **Run records (G seams).** The tracker keeps each record as a set of distinct proof keys (event instance guid, point id, quest + item uid, fixture / receipt key), only while `RaidService:IsInRun` on this server, and resets when the run id changes. A record outside a run, in another run, or a squadmate's shared credit never counts. Police runs earn none of the four.

### Shards (OB-G-47)

**Earned sources before this lane**, all once per character:
- level 35: 5 shards;
- level 60: 10 shards;
- level 100: 15 shards;
- 10 per Ascension rank, for 100 over ranks I–X.

That is **130 per career**. Lineage tickets never roll Mythical or Divine. So Mythical (250) and Divine (500) lineages were reachable only with mock paid shards, which is a forced premium.

**Whole Grimoire (G seams, OB-G-51).** `Config/Progression.ShardsGrimoireComplete` (5) is now granted once, when every Grimoire chapter's 100 % milestone has been paid (`GrimoireRules.complete`). GrimoireService pays it right after the chapter milestones, through `ProgressionService:GrantShards("grimoire:complete", 5, ..., "Grimoire_Complete")`: one receipt `shards:grimoire:complete` plus the permanent marker in the same claim, all or nothing. A partial Grimoire never pays, and a pruned receipt can never pay twice.

**New earned source [DEFAULT]:** a completed veteran contract pays 5 shards, at most 2 a week (10 a week). The receipt is `shards:vet:w<week>:<n>`, through `ProgressionService:GrantShards`.

**Earnable shard sources (after G seams):**

| Source | Shards | How often |
|---|---|---|
| Level 35 / 60 / 100 | 5 / 10 / 15 | once per character |
| Ascension rank I–X | 10 each (100) | once per rank |
| Whole Grimoire at 100 % | 5 | once per character |
| Veteran contract (any of the 9 templates) | 5 | at most 2 a week |

Weeks of veteran contracts needed (`EndgameRules.earnModel(10)`):

| Rarity | Price | Weeks at level 60, no Ascension (15 earned) | Weeks after Ascension X (130 earned) | Also with the whole Grimoire (135 earned) |
|---|---|---|---|---|
| Common | 5 | 0 | 0 | 0 |
| Uncommon | 15 | 0 | 0 | 0 |
| Rare | 30 | 2 | 0 | 0 |
| Epic | 60 | 5 | 0 | 0 |
| Legendary | 120 | 11 | 0 | 0 |
| Mythical | 250 | 24 | 12 | 12 |
| Divine | 500 | 49 | 37 | 37 (36.5 rounded up) |

**Time to Divine:** about 49 weeks of veteran contracts for a level-60 wizard with no Ascension, and 37 weeks after Ascension X (the Grimoire's 5 shards save half a week). The bound in `tests/Endgame047G` is at most 52 weeks after Ascension X. More veteran templates do not raise the weekly cap, so the time to Divine does not change.

The table prices a single lineage. Redemption is deterministic: you choose the lineage and pay a fixed cost (`IdentityService` RequestRedeemLineage, unchanged). There is no purchase prompt. Paid shards stay mock (`PurchaseService`). The prices stay as the bible's provisional values.

### Equipment projects (OB-G-48)
All 12 bible `GDE.EndgameProject.*` already existed as their bible recipe (`Config/Recipes047F`, lane F). The masterwork upgrade route (`Config/GearProjects`, tier-3 piece upgraded in place) existed for 01 / 02 / 04 / 05.

Added, each matching its recipe's chronicle, boss component and output:

| Project | Base | Output |
|---|---|---|
| 03 | Cloisterink Ritual Circlet (`GDE.Equipment.0350`) | 0059 |
| 06 | Quietquill Reserve Vest (0054) | 0071 |
| 07 | Frostglass Duelist Band (0058) | 0075 |
| 09 | Starwatch Field Medic Focus (0066) | 0083 |
| 10 | Cloisterink Surveyor Coat (0070) | 0087 |
| 11 | Courtscribe Reserve Vest (0170) | 0091 |
| 12 | Quietquill Duelist Band (0174) | 0095 |

- **[DEFAULT]:** the bases (same archetype name, tier 3) and the materials / gold, which follow the C02 rows of the same kind.
- **08 (Horizonward Travel Broom)** stays recipe-only: brooms have no enhancement and are not upgrade gear.
- **No crafting-station change was needed.** The projects reuse the existing Workshop L2 step.

### Arcane Chronicle (OB-G-50)
Unchanged: 30 levels × 100 XP, 30 days, 7-day grace, no paid skip. Season XP sources: daily contract 50, weekly 200, grand 100, expedition 10 (at least 5 minutes, at most 60 a day).

**Model of a regular free player** (about 20 sessions in 30 days):
- per session: 1 daily contract and 3 expeditions, 80 XP, for 1600 in total;
- about 2 weekly contracts a week for 4.3 weeks, for about 1700;
- total about 3300, so level 30 at about 18–20 sessions.

That is inside the bible's 18–22 target. Veteran variants feed the same Daily / Weekly sources, with no new season source.

0.47 H (OB-G-50) pins the model:
- it is `Endgame047.ChroniclePacing` [DEFAULT], computed from the real `Config/Season` values;
- it reaches level 30 at 19 sessions, inside the offer caps (`Obligations047H`).

Calibration with alpha data is **OB-H-51** (0.65).

## [DEFAULT] decisions (0.47 autonomous design)

| Decision | Where |
|---|---|
| Veteran gate: level 60 or Ascension rank 1 or higher. | `Endgame047.Veteran` |
| LowGear: margin 1 tier, region tier 2 or higher. | `Endgame047.Veteran` |
| Duty: at least 300 s. | `Endgame047.Veteran` |
| Veteran template difficulty: tier 2. | `Config/Contracts` |
| Veteran shards: 5 per contract, 2 a week. | `Endgame047.Shards` |
| Survey: 3 distinct authored points in one run. | `Endgame047.Veteran.SurveyMinPoints` |
| New veteran templates: `W.Vet.Event.1`, `D.Vet.Survey.1`, `D.Vet.Dispatch.1`, `W.Vet.Repair.2` (kinds, counts, cycles); every veteran template has a display title. | `Config/Contracts` |
| Ladder modifier window = route start. | `EndgameRules.verifyLadder` |
| Ladder loot = the final-stage container with the bible pool. | `EndgameService` |
| Project bases, materials and gold. | `Config/GearProjects` |

## Seams / notes for the parent
- **Merge anchors:**
  - Strings: after `en = table.freeze({`.
  - Net: after `RequestMaterialSink`.
  - Features: flag before the F professions block; `"Endgame047"` after `"TreasureTrails",` in the Gameplay list. `Features.Version` is not bumped.
  - Cosmetics: the 12 `TitleLadder*` entries go after `TitleWitnessLastAnchorage`.
- **Shared-file edits outside the brief's list, kept minimal:**
  - `ContractService` adds `AddFactSource`, and `OnCompleted` now also passes the template id.
  - `DeepExpeditionService` adds `OnRouteSettled`.
  - `tests/Gear047`: the "four projects" count pin becomes `toBeAtLeast(4)`.
  - `tests/fixtures/Catalogue047E.json` was regenerated with `tools/audit/e047_catalogue.py`. The only change: `GDE.Boss.0115` now also has a gear-project sink (projects 03, 07, 11). 1098 rows, 0 findings.
- **G seams lane** (`feature/0.47G-seams`) closed OB-G-42..45 and OB-G-51. New hooks: `ActivityAwardService:OnTracked`, `QuestService:OnAuthoredRecorded`, `ExplorationService:OnSurveyPoint`; `ProgressionService:GrantShards` takes an optional durable marker.

## Studio test script (mock profiles only)
Workspace attributes in Edit mode:
- set to `true`: `Feature_Endgame047`, `Feature_Contracts`, `Feature_AuthoredWorld`, `Feature_DeepExpeditions`, `Feature_ExpeditionModifiers`, `Feature_Ascension`;
- set `StudioStartingLevel = 60`.

1. **Tavern menu.** Open the Menu, then the Contracts tab. Check that:
   - the "Veteran contracts: offered ..." line is shown;
   - the Aether Shards line reads 0 shards and 0/2 this week;
   - all 12 ladders are listed as "locked: it needs a higher Ascension rank", each with its route, modifier and window time.

   `RequestEndgame("Status")` refreshes the list.
2. **Veteran offers.** Reroll the Daily board (`RequestContractReroll("Daily")`) until `D.Vet.Duty.1` or `D.Vet.LowGear.1` is offered, then accept it. Check the same with a level-20 profile (`StudioStartingLevel = 20`): no `*.Vet.*` offer ever appears.
3. **Quiet-server duty** (a level 60 profile has the Watch licence through WATCH.001, or use a mock profile that has it):
   1. Set `StudioRole = "Police"` and `PlaceKind = "Map"`, then press Play. You are alone on the server.
   2. Stay more than 5 minutes, then extract.
   3. Check that `ContractSnapshot` shows `D.Vet.Duty.1` complete and that a Notify reports "+5 Aether Shards (a veteran contract)".
   4. Complete a second duty contract: +5 again. A third in the same week pays gold / XP but no shards.
4. **Ascend.** Set `StudioStartingLevel = 100`, then Menu → Ascension → Confirm, so the rank is 1. Hollowmere `GDE.Ladder.H.1` is now "open".
5. **Ladder run** (Hollowmere):
   1. Set `DebugTimeOffset` so that `GDE.Modifier.H.1` (Anomaly Watch) is active. The menu's "next modifier window in ..." gives the offset.
   2. Set `PlaceKind = "Map"`, `MapId = "Map1"`.
   3. Start "The Lost River" at its first site (`DeepExpeditionSite` marker by `H.D01.shelter`). Use `DebugPromptTrigger` if Studio is not rendering.
   4. Clear stage 1 (deliver to `H.D01.public-intake`), then extract.
   5. Check that the deep payout arrives, then "Expedition ladder Hollowmere Trial 1 complete! Title earned: Hollowmere Trial 1 Witness", and that `OwnedCosmetics` contains `TitleLadderH1`.
6. **Never twice, and the gates.**
   - Repeat step 5: the deep stages pay again, the ladder pays nothing.
   - Start the route outside the modifier window: the run extracts with the notice "did not count ... modifier".
   - Die, or return without extracting: no ladder.
7. **Masterwork.** In the Neighborhood with a Wand Workshop L2, use a Server `execute_luau` to give the player `GDE.Equipment.0058` at +3 and `GDE.Boss.0115`, and mark `GDE.Quest.Region.A.2` done. Then:
   1. Run `RequestGearProject("Status")` and check that `GDE.EndgameProject.07` is ready.
   2. Run `RequestGearProject("Craft", "GDE.EndgameProject.07")`.
   3. Check that the same uid is now `GDE.Equipment.0075` at tier 4.
8. **Shards.** With 15 or more earned shards (from steps 3–4), redeem an Uncommon lineage in the Identity panel (`RequestRedeemLineage`). No purchase prompt appears at any point.
9. **G seams: veteran candidates 3-6** (`Feature_WorldEvents047`, `Feature_LivingWorld`, `Feature_Exploration047`, `Feature_Professions047` on as needed; `StudioStartingLevel = 60`). Accept each offer first: reroll the Daily / Weekly board (`RequestContractReroll`) until it appears.
   1. **Event:** with `W.Vet.Event.1` accepted, in a Hollowmere run start an event (`ServerStorage.DebugStartEvent:Fire("<GDE.Event id>", 300, true)`), perform one phase action (its prompt), then extract: `ContractSnapshot` shows the contract complete and "+5 Aether Shards" arrives (weekly cap permitting). Stand in the event without acting, then extract: nothing.
   2. **Survey:** with `D.Vet.Survey.1`, walk one 3-site trail (e.g. the first H.D01 secret: sites `GDE.Site.H.D01.1`, `.5`, `.6`; `DebugPromptTrigger` on its `ExploreStep` markers in order), then extract: complete. Two sites then death: nothing.
   3. **Dispatch:** with `D.Vet.Dispatch.1` and the authored `CONTRACT.005` (Parish Dispatch) accepted, collect the parcel and hand it to its recipient anchor, then extract without turning Red: complete. The same with a crime in the run (Red): not counted.
   4. **Repair:** with `W.Vet.Repair.2`, either cast Restore on a broken fixture until it is whole, or commission a material sink at a site desk (`RequestMaterialSink`), then extract; twice (two runs) completes it.
10. **G seams: whole Grimoire.** In a Server `execute_luau` you cannot grant unlocks directly (a fresh require cache), so this is Lune-proven (`Seams047G` "paid once ... never on partial completion"); in Studio, check only that no "the whole Grimoire catalogued" Notify appears for a fresh profile.
