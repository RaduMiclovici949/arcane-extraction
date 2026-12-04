# 0.47 H: obligations lane

Branch `feature/0.47H-obligations` (base `e02e7f2`). This lane closes the H-owned OPEN rows of [`OBLIGATIONS.md`](../OBLIGATIONS.md). It is the only lane with a save change: **v32 → v33**. Spec: `tests/Obligations047H.spec.luau`.

## Rows

| Row | Outcome | Where |
|---|---|---|
| OB-H-02 | IMPLEMENTED: generated reconciliation, 16 bosses, 0 findings | [`BOSS_RECONCILIATION.md`](BOSS_RECONCILIATION.md) |
| OB-H-01 | IMPLEMENTED: founder `[DEFAULT]` table; every A-G seam mapped (below); new rows OB-H-50..56 | [`DEFAULTS_AUDIT.md`](DEFAULTS_AUDIT.md) |
| OB-G-24 | IMPLEMENTED: 5 relics bound at their B02 sources | `tools/audit/items047.py` |
| OB-G-26 | IMPLEMENTED: 4 journey finales at authored sites gate the journey | `JourneyFinaleService` |
| OB-G-46 | IMPLEMENTED: save v33 run history, intentional-death guard, `W.Vet.Recovery.1` | `Util/RunHistory` |
| OB-G-52 | IMPLEMENTED: run evidence persisted in the settlement record (fail closed) | `RaidService:OnCapture` |
| OB-G-50 | IMPLEMENTED (model); alpha calibration → OB-H-51 (0.65) | `Endgame047.ChroniclePacing` |
| OB-G-63 | IMPLEMENTED (site + confirm + greybox cue); family visuals → OB-H-50 (0.5) | `Identity047.Evolution.Ceremony` |
| OB-F-52 | IMPLEMENTED: information only, calibrated and pinned (founder review) | `Gathering047.Qualities` |
| OB-G-65 | Confirmed IMPLEMENTED by G-dual: `Dual047G` "EffectivePower counts both lineages"; no change here | `G/IDENTITY.md` §9.4 |

## Save v33 (OB-G-46 / OB-G-52)

- **`Expedition.Recent`** is a list of up to `Endgame047.Recovery.HistoryKept` entries `{ R = run id, O = outcome, At = settled, L = counted loss? }`. Its only writer is ExpeditionService, in its settle step, once per run id.
  - Migration 32 → 33 writes it if absent.
  - SaveGuard rule: `Expedition.Recent` is `arrayOf(record{R, O, At, L?})`.
  - Fixture: `Saves.v33`.
  - Pins: `SaveData` shape, `Characterization` ADDED, `Security045` (only an empty `Recent` is added).
- **Settlement record** fields, all optional:
  - `LossClass`: `Util/DeathCause.lossClass`.
  - `LostReal`: the count of unbound items the death took.
  - `Evidence`: what `RaidService:OnCapture` providers return:
    - `Endgame`: `EndgameRules.captureTracker`, which holds counts and flags only;
    - `Deep`: the route id and start time.

  SaveGuard checks the types.

### Intentional-death guard (OB-G-46)

A loss counts only if **all** of these hold:
- the run ended `Died`, and it was not a police run;
- the killing blow was **Hostile**: a recent hit by another player, an enemy or a hazard;
- at least one unbound item was lost;
- the run lasted at least `MinLossSeconds`.

These never count:
- your own spell (`Self`);
- a fall (`Fall`);
- no recent hit (`Unknown`: a reset, the void, leaving);
- a death that only cost the free kit;
- a death in the first 120 s.

The recovery contract `W.Vet.Recovery.1` (weekly, veteran) counts an extraction that meets all of these:
- the run was observed from entry, wearing no gear above the region's tier;
- it came right after **2** counted losses, with no extraction in between and the newest within 7 days.

The numbers live in `Endgame047.Recovery`, all `[DEFAULT] (0.47 autonomous design)`.

### Cross-server evidence (OB-G-52)

Decision: **persist**, not fail closed.
- Before, ladders and veteran facts needed the map server that ran the expedition.
- Now each settle step reads `summary.evidence`. The ladder is the RaidService settle step `EndgameLadder`, which replaces the in-memory `OnRouteSettled` hook. It is verified the same way on any server that settles the run.
- Missing, foreign-run or malformed evidence pays nothing.
- The deep route's stage receipts exist before the ladder step: `DeepExpeditionService` starts before `EndgameService` (name order, no StartAfter), and both register before any yield. This order is pinned.

## Decisions [DEFAULT] (0.47 autonomous design)

| Decision | Where |
|---|---|
| Recovery: history 10, min loss 120 s, 2 losses, 7-day window | `Endgame047.Recovery` |
| Journey finale sites: H Waxwatch Bell Stair (`GDE.Site.H.D07.3` archive), S Breakwatch Breakwater Workshop (`S.D10.3` archive), M Starwatch Observation Hall (`M.D05.2` service_gallery), A Horizonward Lock Control Hall (`A.D08.1` public_hall); reach 12 | `Config/JourneyFinales047` |
| Finale scene lines and prompt texts | `Config/Strings` `JourneyFinale.*` |
| Evolution ceremony: Tavern School Archive, reach 14, cue 4 s | `Identity047.Evolution.Ceremony` |
| Chronicle model: 20 sessions, 1 daily + 3 expeditions per session, 2 weeklies per week → level 30 at 19 sessions | `Endgame047.ChroniclePacing` |
| Gathered quality information only (W 30 / F 55 / P 15 unchanged) | `Gathering047.Qualities` |
| Relic chance: the bible candidate chance 0.001 per refill / contributor (Config/Jackpots has no Rare–Legendary rate) | `tools/audit/items047.py` |

## OB-F-52: why information only

Quality (`c` = W / F / P) is seeded per node spawn and shown from profession rank 2 ("quality information"). Here is what each alternative would do:
- **A recipe output condition** would change crafted gear's sale value. That is an economy lever with no authored calibration.
- **A sink bonus** would double-dip the material sink rewards.
- **Combat power** is excluded by the obligation.

The bible names no effect. So quality stays information only. This is pinned:
- recipes, sinks and research take inputs by template, whatever their condition;
- a gathered material has no merchant price;
- the seeded weights match the config.

If the founder wants an effect, that is a config change plus a new row.

## OB-H-01: EXECUTION_STATE seams (A–G)

**[DEFAULT] audit.** Every marker is in [`DEFAULTS_AUDIT.md`](DEFAULTS_AUDIT.md) by chapter and kind. The founder reviews the **content** rows first.

**Seams.**

| Seam (EXECUTION_STATE) | Status |
|---|---|
| E: authored sites for hazards / habitats / event phases / arenas; wildlife habitats; defense phases; caravan materials | Rows OB-E-01/03/07/09/13/14, OB-F-01 (closed in E / F) |
| D: finales S.D06.4 / M.D06.4; site briefs, sockets, secrets, rites | Closed (OB-D-01, E SITES); neighborhood briefs = OB-F-02 |
| D: finale branch enemies, wildlife NPCs | Closed (OB-E-04 / 05) |
| D: finale furniture / title rewards, `GDE.Flex.*` artifacts; faction discounts / sidegrade offers; work verbs; commission desks | Covered by the FA-0.47-03 catalogue audits (`E/CATALOGUE_AUDIT.md`, `F/CATALOGUE_AUDIT.md`: every record has a status, 0 findings without a row) and OB-G-04 |
| D: route waypoint pads, rooftop traversal, dusk / midnight clue windows | **OB-H-55** (parent H-BENCH) |
| D / C: Studio benchmark of the merged chapter; multi-client squad credit | **OB-H-53** (parent) |
| C: pool sockets live, acquisition triggers, vendor items, brooms / flex / lenses, boss pools, furniture / materials / recipes | Closed by D / E / F (OB-C-01, OB-D-02, OB-E-15, OB-F-03 / 05; catalogue audits); the last 5 pending relics = OB-G-24 (this lane); 28 `pending` sources remain recorded in `AcquisitionSources` and in the catalogue audits |
| C: distinct candidate traits for catalogue / cursed gear | **OB-H-56** (0.65) |
| C: projects 03 / 06-12 | Closed by G-endgame (`Config/GearProjects`, `G/ENDGAME.md`) |
| C: mutation rule | **OB-H-54** (0.65) |
| C: numeric calibration | 0.65 (every value is in `DEFAULTS_AUDIT.md`) |
| B: pool / source / kit items; sockets placed; event stage scenes; escort; acquisition triggers | Closed by C / D / E (OB-C-01, OB-D-02, OB-E-02, catalogue audits) |
| B: live-event clue route, anomaly weather, trail clue, patrol chase, published schedule (multi-client) | **OB-H-53** (parent) |
| A: `ResearchTome` further sources | Closed in B-1 (containers + elites; `B/LOOT.md`) |
| A: multi-player spell checks | **OB-H-53** (parent) |
| A: `SpellCrossing` / `GlyphAnchor` placements | **OB-H-52** (0.5 map pass) |
| A: School Archive in a hand-built Tavern | The placeholder Tavern has it, and the evolution ceremony now uses it (OB-G-63); the hand-built Tavern is 0.5 art |
| A: tutorial step "choose your school" | Owner: the H-onboarding lane (Tutorial*), not this lane |
| A: 21 crafted-tome recipes | Closed (OB-F-32, `Recipes047F`) |
| A: mastery behaviour branches | Closed by G mastery (`Mastery047`, FA-0.47-13) |
| A: SP04 school journeys end to end | **OB-H-53** (parent playthrough) |

## Studio script (parent; Rojo synced, mock profile)

1. **Save v33.** Load a mock profile, then read `DataService:GetData(player).Expedition.Recent` from a Server `execute_luau`. Expect `{}`, and `DataVersion` 33.
2. **Loss streak (OB-G-46).**
   - Map Hollowmere, `Feature_Endgame047 = true`, Studio level 60.
   - Run 1: pack one unbound item, wait 2 minutes, then die to a guard. `Recent` gains `L = true`.
   - Run 2: the same, but die by your own fall. `Recent` gains no `L`.
   - Run 3: the same as run 1, then extract with tier-1 gear. The contract `W.Vet.Recovery.1` progresses (the Contracts tab).
3. **Evidence (OB-G-52).** On extraction, the settlement record in `data.Settlements` (before it is cleared) carries `Evidence.Endgame` and, on a deep route, `Evidence.Deep`. Then complete a ladder's deep route (G/ENDGAME.md script): the title is paid by the `EndgameLadder` step.
4. **Journey finale (OB-G-26).**
   - `Feature_Collections047 = true`, Hollowmere.
   - Walk to the Waxwatch Bell Stair archive room (folder `workspace.JourneyFinales.JourneyFinaleH`, a bell). Hold the prompt: "complete the journey's five steps first".
   - From a Server `execute_luau`, complete the steps: quest `Quests.Done`, challenge title unlock, collection records, deep receipt and `Research.Done`, as in `Collections047G`.
   - Hold the prompt again: "The memorial bell rings ...". The journey title is granted, and the Grimoire collections tab shows the finale done.
5. **Evolution ceremony (OB-G-63).**
   - Tavern, `Feature_Identity047 = true`, Ascension rank 1.
   - Press Evolve in the identity tab away from the School Archive: "Evolutions are confirmed at the School Archive ...". Nothing changes.
   - Stand at the archive and press it again: the lineage evolves, and a rarity-coloured ring with "<name> evolved into <form>" shows at the archive for 4 s.
6. **Relics (OB-G-24).**
   - With `ServerStorage.DebugPromptTrigger`, open the puzzle cache at `GDE.Socket.H.D04.06` after solving `GDE.Secret.H.D04.1`. The Clockless Mill Dial lands, and the Grimoire Artifacts counter counts it.
   - The Cache / Event relics roll at 0.001, so verify them through `SpecialLoot047` rules, not by farming.

## Tests and checks

- New spec: `tests/Obligations047H.spec.luau`.
- Updated specs, invariants kept: `Endgame047G` (OB-G-52 cross-server ladder), `Identity047G` and `Dual047G` (ceremony site in the harness, OB-G-63 test), `Collections047G` (finale gate), `Seams047G` (candidate 7 live), `SpecialLoot047` (202 / 20), `SaveData`, `Characterization`, `Security045`.
- Generators: `regen047.py` now also runs `h047.luau bosses` and `defaults047.py`.
