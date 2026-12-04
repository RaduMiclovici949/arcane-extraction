# 0.47 E seams pass (cross-lane obligations)

Branch `feature/0.47E-seams`. Closes OB-E-02, 04, 05, 06, 08, 10, 11, 12 (status IMPLEMENTED in
[`OBLIGATIONS.md`](../OBLIGATIONS.md); tests `tests/Seams047E.spec.luau` + the updated lane specs). No save
change, no new remote, no new flag (wildlife reuses `Enemies047`). The placement obligations (OB-E-01, 03, 07,
09) belong to the parallel integration pass and are not touched here.

## What was built

| Obligation | Change |
|---|---|
| OB-E-02 | New Map service `EventLinkService047` (OptionalDependencies World / Caravan / NaturalHazard / Encounter; pure rules `server/Util/EventLink047`). Departure -> `WorldService:StartEvent047(GDE.Event.<R>.Chain.1, trip end - DwellSeconds)` (ready rule, no force); chain success / failure -> `CaravanService:OnEscortResult`; hazard contracts `StartForEvent` on `started`, `StopForEvent` on `success` / `ended` (a failure keeps it through the aftermath); `TryStartWandering` on `GDE.Event.<R>.Chain.2` `started` (bible 5 %). Lanes only gained `WorldService:StartEvent047` and `endsAt` in `CaravanService:Active()` rows. |
| OB-E-10 | `DistrictEvents047.ready`: a chain opens when both predecessors **resolved** (success or failure), consumed on start. `origins(def, history)` = predecessor outcome per phase; a phase whose predecessor failed needs `World.DistrictEvents.ChainFailedExtra` (+1) targets. Shown as the event folder attribute `Origins`. |
| OB-E-08 | `tools/audit/events047.py`: a `GDE.Enemy.nn` candidate is its own `Config/Guards` type (source `enemies047`); a candidate with no type stops the generator. `DistrictEventField047.guardTypeFor` returns the named type. 32 named, 8 catalog, 0 stand-ins. |
| OB-E-04 | `tools/audit/quests047.py`: `GDE.Enemy.NN` -> its Guards type (spawned by the existing confront prompt); `GDE.Boss.NN` -> `boss = true` (6 branches): the branch commits when the player is an eligible contributor of a successful defeat of that permanent boss (`EncounterService:OnSucceeded(userIds, encounterId)` -> `DistrictQuestService`), offered only with `Bosses047` (`QuestRules047.Context.bosses047`). 0 branches left as a seam. |
| OB-E-05 | `Config/Wildlife047` (generated, `tools/audit/wildlife047.py`), rules `Shared/Util/Wildlife047`, `WildlifeService` (Map; flags Enemies047 + AuthoredWorld + Exploration047 + region). Home beside the habitat site `Exploration047.SiteById[habitat]` only (absent = not placed, warned, `Unplaced` attribute). Behaviors flee / shy / path / anomaly; rare variant 5 %; observation spot tagged `Anchor` = `<id>.observe` with an Observe prompt -> `GrimoireService:BestiaryObserved` + `BestiaryVerified` (`Enemy:<id>`). No Humanoid, no combat. |
| OB-E-06 | `tools/audit/enemies047.py` `live = True`; `EncounterService` calls `BestiaryObserved` (damage, phase action) and `BestiaryVerified` (each eligible contributor of a defeat) with the boss id. |
| OB-E-11 | `AuthoredArena.begin(..., hooks)`: `mechanic(player, phase)` on every verified control / summon / divert, and for the warning phase when the player stood in the arena for every marked lane and was never hit; `hit(player)` on a warning-lane hit. `EncounterService` gives the 8 inherited permanent bosses the `BossRules047` challenge (Bosses047 on). Title only for the new 8 (inherited bosses have none); the Witness Trophy entry is the reward. |
| OB-E-12 | `bosses047.py` no `sourcePending`; `items047.py` counts caravan stock as a live seller (FloodlineReedFiber, Material 0059 / 0099 / 0100, ThresholdGlass). Grimoire: Armory v4, Artifacts v6, Arcana v6, Bestiary v3 (sizes in `Config/Grimoire`). |

## [DEFAULT] (0.47 autonomous design)

Escort = the caravan's departure starts its chain only if the chain is ready, until the wagon reaches its last
stop (trip end - 60 s); not ready = the trip travels without an escort event. Hazard patch upper bound = event
seconds + failure aftermath. Wandering roll on the eligible chain's start. ChainFailedExtra = 1. Wildlife:
home 14 studs out of the door + 10 to the side, observation spot 18 further out, range 40, hold 1.5 s, rare 5 %,
flee on approach <= 14 studs at >= 18 studs/s for 10 s, shy radius 9, path ring 8 every 4 s, move 10 studs/s,
variant looks. Warning-phase receipt = present for every marked lane and never hit. Inherited bosses get no
challenge title (superseded by the catalogue audit: they grant their bible title, `Bosses047.InheritedTitles`).

## Open seams (all registered)

| Seam | Row |
|---|---|
| 18 wildlife habitat sites (`GDE.Site.S/M/A.Dxx.4`) are not built yet: those creatures are not placed (fail closed) and not Grimoire entries; placing them bumps Bestiary again | OB-E-13 |
| Event defense phases brace ward posts when no living hostile of the named type is near (e.g. `Enemies047` off) | OB-E-14 |
| Studio benchmark of this pass (script below) | parent / H |

## Studio benchmark script (parent; Rojo synced, mock profile)

Setup (Edit mode, Workspace attributes): `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_AuthoredWorld`,
`Feature_LivingWorld`, `Feature_Exploration047`, `Feature_Encounters`, `Feature_Enemies047`, `Feature_Bosses047`,
`Feature_WorldEvents047`, `Feature_Caravans047`, `Feature_NaturalHazards047` = true. Play. Move the player with
`root.CFrame = ...` + `player:SetAttribute("MoveGuardReset", root.Position)`; prompts via
`ServerStorage.DebugPromptTrigger:Fire(prompt, player)`; casts via `ServerStorage.DebugSetLoadout` + client
`RequestCast`. Remove the attributes afterwards.

1. **Boss, three phases solo, reward, no duplicate draw.** `DebugStartEncounter:Fire("GDE.Boss.01", pos)` and run
   `E/BOSSES.md` steps 3-7 (ground the gear while charged, two handles, break the axle, kill). Expect one
   `activity:<guid>` receipt, at most one signature + one jackpot notice, `EncounterPhase` 1 -> 2 -> 3. Client
   `RequestGrimoire`: `entries["Enemy:GDE.Boss.01"] == true`. Inherited boss: `DebugStartEncounter:Fire("H.B1", pos)`,
   stand in the arena through the three bell lanes without being hit, operate the high-water marker and both
   wheels, kill -> Output has no error; with a forced roll in the challenge band the Witness Trophy can drop
   (`BossJackpot`), `entries["Enemy:H.B1"] == true`.
2. **Event success + failure + cleanup.** `DebugStartEvent:Fire("GDE.Event.H.D02", 900, true)`, complete it
   (`E/EVENTS.md` step 3) -> `Outcome = "success"`, `DistrictState_H_D02 = "Restored"`. `DebugStartEvent:Fire(
   "GDE.Event.H.D10", 20, true)`, idle -> `Outcome = "failure"`, `HazardZone` + `SafeDetour`; after 300 s the
   folder is gone.
3. **Chain after a predecessor (failure state).** Let `GDE.Event.H.D05` fail (start with 20 s, idle) and complete
   `GDE.Event.H.D09`; then `DebugStartEvent:Fire("GDE.Event.H.Chain.2")` (no force) -> it starts; its folder has
   `Origins = "failure,success"` and `Required` of phase 1 is one more than the solo base. Firing again -> nothing.
4. **Escort caravan success + failure fallback.** Resolve `GDE.Event.H.D01` and `H.D06` (any outcome), then
   `DebugCaravan:Fire("GDE.Caravan.H.1")` -> `workspace.AuthoredEvents` gains the "Hunger Beneath the Scales" chain
   (`ActivityId = GDE.Event.H.Chain.1`, `EndsAt` = trip end - 60). Complete it -> the wagon keeps driving. Repeat
   (resolve the predecessors again, depart again) and let it fail (`DebugStartEvent` cannot shorten it: kill the
   run so nobody is in a run for 90 s, or wait for `EndsAt`) -> wagon gone, `Caravans.CaravanSupply` appears and
   sells the unsold stock with the same `TripId`; bag items unchanged.
5. **Hazard with its event.** `DebugStartEvent:Fire("GDE.Event.H.D05", 120, true)` -> `workspace.NaturalHazards`
   gains `SP.Hazard.coastal_cold` (`EventId = GDE.Event.H.D05`); complete the event -> the patch is removed at
   `success`. Start it again and let it fail -> the patch stays until the folder ends (`ended`), then is removed.
6. **Rare elite spawn.** Workspace `Enemy047Elite = "GDE.Elite.Warded"` before Play: enemy 01 / 08 carry
   `EliteProfile`, `Shielded = true` (`E/ENEMIES.md` step 5). Wandering: Workspace `Debug047WanderAlways = true`,
   start `GDE.Event.H.Chain.2` (force) -> "Reedwheel ... wanders near ..." (no player position).
7. **Wildlife observation.** `workspace.Wildlife047` has 8 creature models in Map1 (`Placed = 8`, `Unplaced = 0`)
   and 8 `ObservationSpot` parts (tag `Anchor`, `Anchor = "GDE.Wildlife.H.n.observe"`). Run toward
   `GDE.Wildlife.H.1` (Hearthmouse) fast -> `Fleeing = true`, back after 10 s. Stand on its spot, trigger the
   Observe prompt -> "You observed the Hearthmouse." and `entries["Enemy:GDE.Wildlife.H.1"] == true`; a second
   observe gives no second notice. Workspace `Wildlife047Rare = true` before Play -> names start with the variant
   ("Ancient Hearthmouse"). No creature ever damages or can be targeted (no Humanoid).
8. **Quest finale boss branch.** With `Quests047` on, accept `GDE.Quest.H.D08.4` (prerequisites via the D script),
   reach its finale: two branch markers, one "Defeat Mournroot ... at its arena". Defeat GDE.Boss.02 as a
   contributor -> the step commits (journal advances). With `Feature_Bosses047 = false` only the ritual branch shows.
