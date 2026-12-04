# Update 0.47: final acceptance report

**Branch:** `integration/update-0.47`.
**Founder closure decision:** FA-0.47-17 (2026-12-05).
**Bible:** Arcane Extraction 0.47 Master Bible, reconciled against `docs/BASELINE_0.46/`.
**Working records:** `docs/audits/0.47/`:
- `EXECUTION_STATE.md`
- `FOUNDER_DECISIONS.md`
- `OBLIGATIONS.md`
- the chapter folders `A`–`H`
- `runtime/` (Studio bench records)

## 1. Conclusion

0.47 is implemented in code across Chapters A–H and closed by founder decision FA-0.47-17.

- **Gating:** every 0.47 system is behind a feature flag that defaults off. The Release profile behaves like the 0.46 baseline (H04, FA-0.47-16, the Release-reachability audit in §6). The Studio **Gameplay** profile turns 0.47 on.
- **Automated validation:** on the final tree, the full Lune suite passes, along with StyLua, Selene, luau-lsp strict, the 0.47 generators (`tools/audit/regen047.py` "clean"), the catalogue audits and the acceptance crosswalk. See §8.
- **Runtime validation:** this is partial. 18 Studio bench records cover Chapters A–H in Hollowmere, the Tavern and the Neighborhood. The founder deferred the remaining runtime checks; they are **not passed**, and §9 carries them into the testing roadmap.

Nothing was published. No production flag was activated. Purchases stay MOCK. The B1 / B2 / voice / A24 / device gates are untouched.

## 2. Checkpoints

| | Commit |
|---|---|
| Start | `main` = tag `v0.46` (`b7544cb`) |
| Final | `integration/update-0.47` at the merge commit; `main` = tag `v0.47` (see §11) |
| Size | 176 commits, 551 files changed vs `v0.46` (mostly generated catalogue config and audit tables) |
| Save | `DataVersion` 27 → **33**. Each step has a `Util/SaveMigrations` step, a `SaveGuard` rule and a fixture under `tests/fixtures/Saves`; the v20 → v33 migration matrix is in `tests/Integrity047H` |
| Features.Version | **40** |

**Save steps:**
- v28: `Spellbook.Starter` / `Study`
- v29: custody
- v30: `Professions`
- v31: `Extras.MasteryChoice`
- v32: `Identity.Secondary`
- v33: `Expedition.Recent`, plus the settlement `Evidence` / `LossClass` / `LostReal`

## 3. What 0.47 adds (by chapter)

| Ch | Content | Main records |
|---|---|---|
| A | Spells: 66 new spells on the engine, the School Starter, public school study and tome study (FA-0.47-01), and utility / fixture magic. **Release: gated** (`SpellLearning047`, FA-0.47-16) | `A-BENCH-1..5`, `evidence/evidence_047.json` |
| B | Extraction routes and modifiers, deep expeditions, 40 treasure trails, kit templates, 120 district loot pools, the acquisition registry | `B/*.md`, `B-BENCH-1/2` |
| C | 431 catalogue item templates; gear progression (runestones, fixed traits with a bounded reroll, cursed gear, masterwork projects); economy (appraiser FA-0.47-07, rare flex, vendors) | `C/*.md`, `C-BENCH-1` |
| D | 79 roster NPCs, 180 quests with a legal branch and a criminal branch, 102 exploration sites, 409 sockets, 44 secrets, factions | `D/*.md`, `D-BENCH-1` |
| E | 32 enemy families, 8 new permanent bosses (16 total; boss reward depth FA-0.47-06), 40 district events and 12 chains, caravans, natural hazards, special loot (FA-0.47-05) | `E/*.md`, `E-BENCH-1` |
| F | 149 item templates, housing furniture and rooms, 169 recipes + 28 boss forges, 68 research definitions, 7 professions (fishing retired, FA-0.47-09), house ownership unlocks crafting (FA-0.47-10/11/12) | `F/*.md`, `F-BENCH-1/2` |
| G | Regional collections, the endgame ladders, spell mastery (FA-0.47-13), identity evolution, dual lineage (founder rules: primary 100 %, secondary 50 %, both scored), profession commissions, the Resonator Chip salvage (FA-0.47-15) | `G/*.md`, `G-BENCH-1..3` |
| H | The onboarding keepsake (Flood Bell), social features (community restoration, exhibitions, cups), integrity work (migrations, remote abuse, receipt replay, Release gates), the open obligations closed, boss reconciliation, the [DEFAULT] audit, and the acceptance crosswalk | `H/*.md`, `H-BENCH-1..3` |

## 4. Founder decisions applied

FA-0.47-01 … FA-0.47-17 in `docs/audits/0.47/FOUNDER_DECISIONS.md`:
- dual spell acquisition;
- no silent fallbacks;
- a full-catalogue closure audit at each chapter transition;
- special loot must be obtainable and usable;
- boss reward depth;
- appraisal is a specialised mechanic;
- 3D models belong to 0.5;
- fishing stays retired;
- public facilities never replace a house; house ownership unlocks the work stations; the Cottage gets the Cauldron Hut;
- mastery redesign;
- test efficiency;
- the chip gets a repeatable source;
- Chapter A learning is gated;
- the closure decision.

## 5. Evidence

| Evidence | Result |
|---|---|
| E catalogue audit | 1104 records: 1062 INTEGRATED, 26 RUNTIME_VERIFIED, 16 ACCEPTED_BLOCKED, 0 unregistered findings |
| F catalogue audit | 1330 records: 1248 INTEGRATED, 11 RUNTIME_VERIFIED, 71 ACCEPTED_BLOCKED (fishing, FA-0.47-09), 0 unregistered |
| G catalogue audit | 1334 records: 129 IMPLEMENTED, 1169 INTEGRATED, 12 RUNTIME_VERIFIED, 24 ACCEPTED_BLOCKED, 0 unregistered |
| H acceptance crosswalk (`H/ACCEPTANCE.md`) | 484 SP / crafting acceptance tests: 113 AUTOMATED_COVERED, 2 RUNTIME_VERIFIED, 228 PARTIAL, 0 GAP, 121 GATED, 20 ACCEPTED_BLOCKED |
| Boss reconciliation (`H/BOSS_RECONCILIATION.md`) | 16 bosses, 0 findings |
| Obligations (`OBLIGATIONS.md`) | 168 rows: 117 IMPLEMENTED, 18 RUNTIME_VERIFIED, 5 ACCEPTED_BLOCKED, 28 OPEN. Each OPEN row has an owner (§9, §10) |
| Studio benches | 18 records in `runtime/` (A×5, B×2, C, D, E, F×2, G×3, H×3) |

The FA-0.47-03 catalogue audit for Chapter H was not run as a separate lane; FA-0.47-17 made the H acceptance crosswalk the Chapter H catalogue evidence.

The 228 PARTIAL crosswalk records are mostly runtime or balance legs: the SP04 school journeys, measured spell numbers and recipe comparisons. They are founder-deferred (§9), not failures.

## 6. Release profile (H04)

With `FeatureProfile = "Release"`, every 0.47 flag is off:
- no 0.47 remote owner is ungated (`tests/Integrity047H`);
- Chapter A learning falls back to the 0.46 rules (FA-0.47-16);
- the Studio debug hooks exist only in Studio.

**Release-reachability audit** (H04 follow-up: can 0.47 content reach a player through a 0.46 owner?):
- **Gate rule:** a shared rule, `Shared/Util/ReleaseGates`, names the flag that releases each spell, tome, offer, recipe or research. The 0.46 owners treat gated content as unknown.
- **Test:** `tests/Release047H` builds the 0.47 content set from the generated configs, then lists everything the Release consumers offer, craft, research or roll and checks none of it is in the set.
  - **Consumers checked:** shops, research, recipes, every container at every region tier, 0.46 quests, free claims, Hollowmere spawns, the cosmetic pool.
  - **Real services:** it drives the real Shop, Crafting and Research services. Release refuses, Gameplay accepts, and the 0.46 controls work in both.

The audit found five leaks and fixed them:

| Row | What reached Release | Fix |
|---|---|---|
| OB-H-160 | The 72 Chapter A spells: 15 Tavern tomes, 72 home-shop offers, 57 research projects, 57 `ResearchTome` loot entries, the Hollowmere utility fixtures | New flag `Spells047` |
| OB-H-161 | 197 recipes (169 + 28 boss forges) and 68 research projects through the 0.46 Crafting and Research services | New flag `Recipes047` |
| OB-H-162 | 16 runestone recipes at the home Workshop | Existing flag `GearProgression` |
| OB-H-163 | 11 `ResearchTome` loot extras. Under the 0.46 rules, extracting one taught a spell for free | `SpellLearning047`. When off, the roll skips them with no random draw, so Release rolls exactly the 0.46 tables |
| OB-H-164 | The Appraiser stations, the Greenhouse, the neighborhood site row and the property-rooms panel | `RareProvenance`, `Professions047` and the new flag `Housing047` |

**Remaining rows:**
- **OB-H-165:** proof-gated recipes have no dead end in either profile.
- **OB-H-168 (OPEN, founder question):** the Release Grimoire counts every catalogue entry, 0.47 entries included, whatever the flags.
  - It grants no item.
  - 0.46 Release already counted unreachable entries.
  - It is not release-blocking.
  - The question: should Release count only live content?
- **OB-H-169:** the Studio proof of this audit is founder-deferred (§9).

**Flag dependencies (Studio-only caveat):** three of the gates depend on each other. A single `Feature_` override turns on one flag without the others:
- `SpellLearning047` needs `Spells047`;
- the `Quests047` fixture steps need `Spells047`;
- `Recipes047` needs the proof that `SpellLearning047` records.

The Release and Gameplay profiles switch them together.

## 7. Defects found and fixed during closure

- **Merge artifacts:** duplicated obligation rows and a moved Endgame ladder hook in the G catalogue checker. These were check-side only.
- **GardenService rate-limit order (OB-H-153).**
- **SaveGuard `REQUIRED_SINCE` entries (OB-H-154).**
- **Remote-abuse coverage** for 5 new remote / owner pairs.
- **Earlier chapters' bench defects:** recorded in their bench records (for example E-BENCH-1 boss RetreatHeal; F-BENCH-1 display removal and the profession clock).

## 8. Final automated validation

Final integrated tree, 2026-12-05:

| Check | Result |
|---|---|
| Lune full suite, **serial** (`lune run tests/run`) | **2095 passed, 0 failed** (5 min 27 s). Baseline 0.46: 808 |
| StyLua (`src`, `tests`) | clean |
| Selene (`src`) | 0 errors |
| luau-lsp strict (`src`) | 0 errors |
| `tools/audit/regen047.py` | "clean": every 0.47 generator reproduces the committed files |

Every merge on the way had a full suite (`--jobs 4`). The last merges were:
- the integrity merge: 2051 / 2051;
- the v33 merge: 2072 passed, 2 failed. Both failures were merge artifacts, fixed in the merge (§7).

## 9. Runtime validation the founder deferred (FA-0.47-17): not passed

None of these were run, and none count as passed. They carry into the testing roadmap:

| Row / item | What was not run | Roadmap owner |
|---|---|---|
| OB-H-100 | Acceptance journeys S2–S7 (the regions are generated grey-box maps under Gameplay and were runnable) | 0.5 runtime test pass |
| OB-H-101 | Studio measurement of the 0.47 spell numbers | 0.65 balance pass |
| OB-H-102 | A measured, viable same-budget build | 0.65 (solo leg) / 0.6 (duel leg) |
| OB-H-15 | Mobile / Device Simulator legs of onboarding | 0.5 device pass |
| OB-H-53 | Single-client spell / route seams; multi-client items | 0.5 / 0.6 |
| OB-H-55 | Waypoint pad collision, rooftop traversal, dusk clue windows | 0.5 map pass |
| OB-G-18 | GDE site trials in region maps | 0.5 runtime test pass |
| OB-G-19 | G Studio verification (Tavern equip gates, XP in a map, no in-run respec) | 0.5 runtime test pass |
| G-BENCH-3 "Not run" | Rank 4 commission payout, the Resonator Chip quest grant, the salvage payout at A.D08 | 0.5 runtime test pass (Lune evidence: `Commissions047G`) |
| G-BENCH-1 remainder | Region trial step 5; identity archive, journey and flag-off steps; collections; endgame scripts | 0.5 runtime test pass |
| H-BENCH-3 death leg | Separating "kit lost and re-claimed" from "kept" | 0.5 runtime test pass (0.46 baseline tests) |
| OB-H-169 | Studio proof of the Release-reachability audit (Lune proof: `tests/Release047H`) | 0.5 runtime test pass |
| OB-H-36, OB-H-159 | Multi-client cups and galleries; B1 / B2 / voice / A24 / device external evidence | 0.6 / 0.7 (gated) |

## 10. Open items for founder review

**Founder-scope rows** (OPEN, carried to 0.48):
- OB-H-16: the protected Hollowmere opening scene;
- OB-H-17: marking the intro bell instance;
- OB-H-18: a catch-up keepsake claim for players who finished the 0.46 tutorial;
- OB-H-19: the enhanced-wand trial;
- OB-H-20: the Arcane Ward practice lane and a Path recommendation in the tutorial;
- OB-H-21: a tutorial replay;
- OB-H-168: should the Release Grimoire count only live content (§6)?
- OB-H-35: co-op puzzles (the bible names none, so nothing was invented);
- OB-H-104: the shop sells an already-learned spell at full price (150) while the Spellbook replacement costs 25.

**Deferred to 0.5 / 0.65:**
- art: OB-E-30b boss models, OB-G-17 masterwork looks, OB-H-50 evolution visuals;
- OB-H-52: spell crossing and glyph placements;
- OB-H-51: Chronicle calibration;
- OB-H-54: the mutation rule;
- OB-H-56: catalogue gear traits;
- OB-H-103: recipe comparisons.

**[DEFAULT] values to review:** 347 markers in 153 files, listed in `H/DEFAULTS_AUDIT.md` by chapter and kind. Notable ones:
- the shard economy (OB-G-47): veteran contracts pay 5 earned shards, at most 2 a week, so Mythical and Divine lineages become earnable without paid shards;
- dual-lineage admission calibration (OB-G-65; G-BENCH-2 observed admission factors of 1.0558 and 1.0283);
- the journey finale sites and texts, the loss-streak recovery numbers, and the ceremony site;
- the Chronicle pacing model (level 30 at 19 sessions);
- gathered sample quality as information only (OB-F-52);
- the relic chance of 0.001;
- the 28 boss forges;
- the School Archive teaching tiers 1–2 only.

**Region maps:** Silverport, Moonspire and the Astral Dominion are catalogue-generated grey boxes: district tiles, empty room shells, chests, gates and spawn markers. The art and level design are 0.5 work from scratch, but the tagged gameplay layer can stay. Hollowmere, the Tavern and the neighborhoods only need their visuals swapped (`MapAssets`, or a hand-built place with tagged stations).

**Test performance recommendations** (`TEST_PERFORMANCE.md`; each needs a founder decision):
- prune ReceiptLedger to a low-water mark, saving about 80 s of the suite;
- make Identity03's 7,000-world uniformity test cheaper, saving about 37 s.

## 11. Merge

After automated validation passed, `integration/update-0.47` was merged into `main` and tagged `v0.47`, as FA-0.47-17 authorizes.

0.48 does not start until the founder authorizes it.
