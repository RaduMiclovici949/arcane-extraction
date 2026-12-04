# 0.47 founder decisions (authoritative)

Highest authority for 0.47 (DESIGN §0 "FD"). Each entry gives the decision, its interpretation as implemented, and the chapters that own it.

## FA-0.47-01: Dual spell acquisition (2026-12-04)

**Decision (founder, verbatim summary):** All ordinary researchable spells must also be obtainable through legitimate expedition loot. Research remains the reliable, deterministic route; looting is an exciting alternative that bypasses research cost and waiting time.
- Every researchable spell has at least one legitimate loot source.
- Tomes are spread across appropriate regional containers, magical libraries, hidden vaults, enemies, bosses, treasure hunts, secrets and world events.
- Rarity, regional identity and source-risk relationships are kept.
- Looted tomes stay physical, at-risk inventory items until successfully extracted.
- No permanent learning from an unsecured expedition tome; after extraction the secured tome can be consumed to learn the spell for good, without its research requirements.
- Learning never bypasses equipment, casting or expedition admission restrictions.
- Permanent knowledge, the replacement rules and normal item custody are preserved, and so are loot-exclusive spells and the Watch-issued restrictions.
- Duplicates keep value through existing economy routes.
- Drop rates must not make research obsolete.
- Required coverage: automated and runtime acceptance for discovering a tome, losing it before extraction, securing it through extraction and learning it afterward.

**Interpretation as implemented (Chapter A, commit after `fa7b1d3`):**
- *Secured* means the tome is in the stash in a safe hub, outside a run. Expedition finds sit in the run bag (`Run.Carried`) and follow the normal death / arrest rules. They reach the stash only through a successful extraction (or delivery / purchase / trade, which are already secured).
- *Study* (`RequestStudyTome(uid)`, `Util/Spellbook.studyReason`) consumes one unbound tome of an ordinary (Buy / Research) spell and learns it.
  - Refused: free-kit (bound) tomes, loot-exclusive and Watch-issued spells (their tome *is* the spell), locked items, and spells already known (the duplicate stays for sale, trade or as a spare copy).
  - UI: Menu → Spellbook "Study" rows; a reminder on arriving in a hub.
- The 0.46 automatic learning (equipping in a hub; the "Spellbook" extraction settlement step) is **removed**: learning is now an explicit choice on a secured tome. Knowledge learned before 0.47 is kept, and A10's replacement tomes are unchanged.
- A studied spell counts as researched for its home-shop offer (`ShopService` gate uses `Spellbook.isLearned`). Research, public school study and the School Starter choice still teach directly.
- Every Research spell's tome joins drop pool `ResearchTome` (`Config/Items`).
  - Loot-exclusive tomes stay in pool `Tome`; Buy tomes stay shop-only; Watch-issued spells have no tome.
  - `ResearchTome` has **no source yet**: Chapter B distributes it (regions, libraries, vaults, enemies, bosses); D/E/F complete the treasure-hunt, secret, world-event and boss sources.

**Ownership:**
- **A** (done): knowledge, study eligibility, custody, research integration, the pool contract.
- **B**: loot distribution and rates, plus the runtime acceptance of the full chain (discover → lose on death → discover → extract → study → learned).
- **D/E/F**: hunts, secrets, bosses and events as their content lands.
- **H**: final verification that every `ResearchTome` has ≥ 1 live source.

**Coverage so far:**
- Automated: `tests/TomeLearning047.spec.luau`.
- Runtime: `runtime/A-BENCH-3_tome_study.md` covers the hub legs.
- The discover → lose → extract legs run in B's benchmark, because they need a live source.

## FA-0.47-02: No silent fallbacks; registered cross-chapter obligations (2026-12-04)

**Decision (founder, verbatim summary):**
- Continue Chapter E normally.
- During the Chapter E integration pass, resolve the eight missing hazard site placements against Chapter D's authoritative world specifications. Generic district route points are not kept as permanent substitutes for authored locations.
- Register the nine missing caravan stock materials as explicit Chapter F implementation obligations, including the later caravan stock integration and its runtime verification.
- Verify both dependencies before Chapter H acceptance. No temporary fallback, disconnected content or unresolved cross-chapter obligation may be silently accepted as complete.

**Interpretation as implemented:**
- The obligations live in [`OBLIGATIONS.md`](OBLIGATIONS.md). Each one has an owner chapter, a verification method and a status, and it is closed only with evidence (a test name and/or a `runtime/*-BENCH-*` record).
- H acceptance requires every row to be `VERIFIED`. Any `[DEFAULT]` fallback that stands in for authored content is listed there, never only in a design note.
- The hazard sites are placed from the bible's `Chapters/0.47D_*/Data/Buildings_280.json` (placement, footprint, rooms, access) through the D03 site framework (`Config/Exploration047`). `Util/HazardRules` stops falling back to `<district>.route`: a contract without its authored site fails closed and is caught by a test.

**Ownership:** E (hazard sites, integration pass); F (the nine materials plus caravan stock); H (verification of the whole register).

## FA-0.47-03: Full-catalogue closure standard before each chapter transition (2026-12-04)

**Decision (founder, verbatim summary):** Before transitioning from E to F:
- Reconcile all 280 building records, including the 53 remaining site briefs not directly required by Chapter E.
- Audit every enemy, boss, event, quest finale, hazard and wildlife definition against its authoritative source and its actual runtime binding.
- Verify every boss reward has a legitimate acquisition path.
- Audit all event chains against their canonical activation and completion rules.
- Ensure no generic substitutes, unreachable rewards or undocumented temporary fallbacks remain.
- Persist all remaining obligations, and explicitly distinguish implemented, integrated, runtime-verified and fully accepted content.

The audit is not restricted to defects already discovered: it covers the entire affected catalogue. **The same closure standard applies to Chapters F and G before H.**

**Interpretation as implemented:**
- Every chapter ends with a **catalogue audit** before the next chapter starts. The audit is generated by a script (`tools/audit/<x>047_catalogue.py`) that compares every bible record of the chapter's catalogue with its runtime binding. It produces a committed report and a fixture checked by a Lune spec, so the audit re-runs on every check.
- Each entity, and each obligation, carries one status:
  `OPEN` → `IMPLEMENTED` → `INTEGRATED` → `RUNTIME_VERIFIED` → `ACCEPTED`.
- `ACCEPTED` is never self-issued: it comes from the founder or an independent review (H).
- A chapter transition requires:
  - no entity below `INTEGRATED` without an `OBLIGATIONS.md` row;
  - every runtime-bearing system of the chapter `RUNTIME_VERIFIED` on at least one representative path;
  - zero unexplained substitutes or unreachable rewards.

## FA-0.47-04: FD46-02 stands for the 0.47 Mythical / Divine collectibles (2026-12-04): SUPERSEDED by FA-0.47-05

> **Superseded** by FA-0.47-05 (same day). Kept for history only; nothing below is implemented.

**Question:** The 0.47 bible names 48 Mythical / Divine collectibles with no live source: each boss signature pool's Mythical "Perfect Echo" and the secrets' `GDE.Flex.*` artifacts. FD46-02 keeps Mythical / Divine collectibles to the 8 jackpot items.

**Decision (founder):** keep FD46-02. The 48 stay out of the game.

**Interpretation as implemented:**
- The boss signature pools and the secret rewards drop the 48 as **accepted-blocked** content, not as a placeholder or an unreachable reward. Perfect Echo is not rolled.
- Secrets keep their district-pool reward.
- The Config/Jackpots draw (1.8 % Mythical, 0.2 % Divine through the 8 FD46-02 items) is the only Mythical / Divine source from bosses and secrets.
- `ItemSeams047` marks the 48 as `owner = "Founder"` with reason "FD46-02 / FA-0.47-04". A test checks that no live pool or reward names them.
- OB-C-01's 48 are closed by this decision. Brooms and appraisal lenses stay open (owner H).

## FA-0.47-05: Special loot must be obtainable and usable (amends FD46-02; supersedes FA-0.47-04) (2026-12-04)

**Decision (founder, verbatim summary):**
- **The eight jackpot collectibles** keep their exceptional identity, rarity and prestige, as distinct prestigious acquisitions. They are never made commonplace.
- **The 48 additional authored special collectibles** do not stay unobtainable or disabled, and are not replaced with generic district-pool rewards. This covers Perfect Echo boss rewards, `GDE.Flex.*` secret artifacts, and other approved special acquisitions affected by the earlier restriction.
- **For every special item:**
  - a legitimate, meaningful acquisition path;
  - its identity, lore and rarity kept wherever compatible with the economy;
  - its gameplay function or meaningful collectible purpose: equipment works as equipment, artifacts fulfil their authored purpose, collectibles have collection, display or other intended value;
  - it can be obtained, extracted, stored and interacted with;
  - its Grimoire entry and its discovery, collection and progression connections;
  - its binding, trading, protection and persistence rules;
  - temporary generic reward substitutes removed.
- **Perfect Echo** may join the existing boss jackpot mechanism without unnecessarily raising aggregate Mythical drop rates.
- **Secret artifacts** reward their own secret and keep the excitement of finding something unique.
- **Claude is authorized** to reconcile acquisition mechanisms, rarity classes and provisional reward weights where necessary. Each such decision is documented for founder review and 0.65 balancing.
- A contradiction is never solved by leaving authored content permanently unreachable.

**FD46-02 as amended:** the jackpot draw (Config/Jackpots: 1.8 % Mythical / 0.2 % Divine) and its 8 collectibles are unchanged. Authored special items may have their own legitimate sources, as long as those sources keep the 8 distinct and keep the aggregate Mythical / Divine rate from a source from rising unnecessarily.

**Interpretation as implemented:** recorded per item in `docs/audits/0.47/E/SPECIAL_LOOT.md`: id → acquisition path → rarity class → function / purpose → Grimoire chapter → binding / trade rules → `[DEFAULT]` weights for 0.65. Ownership: E closure pass. Obligation OB-C-01 (its 48) is reopened under this decision.

## FA-0.47-06: Boss reward depth and progression (2026-12-04)

**Decision (founder, verbatim summary):** Boss hunting must be one of the most rewarding loops in the game. Players pursue specific bosses because their rewards meaningfully improve equipment, transform builds, unlock crafting and accelerate progression. Collectibles are valuable secondary incentives, not the primary reason to fight. This supplements the Master Bible; it does not replace or duplicate approved content.

**Chapter E: direct boss rewards**
- **Boss equipment:** all 32 directly dropped boss pieces (16 Focuses, 16 Wardcoats) get a distinctive mechanical identity drawn from their boss, its abilities, environment and lore.
  - Desirable advantages within the tier; traits that enable builds; synergies with spells, specializations and lineages.
  - Each boss's pieces differ meaningfully from the others', with enough progression value to justify repeated hunts.
  - Proper gear-score accounting and PvP counterplay.
  - Not renamed generic templates or plain tier stats.
- **Challenges:** optional boss challenges give meaningful incentives beyond trophies (equipment, exclusive materials, progression or challenge-specific benefits). Existing approved rewards and mechanics are preserved.
- **Collectibles:** the approved paths (Perfect Echo, trophies, dioramas, emblems, other authored collectibles) are preserved and never sacrificed for stronger gameplay rewards.

**Chapter F: boss crafting expansion**
- **Preserved:** the 12 masterwork recipes, the boss-material commissions, profession XP / regional reputation rewards, and the crafting requirements.
- **Audit:** all 32 boss materials, their recipes and their sinks. Wherever a meaningful application is missing, add exclusive recipes, equipment upgrades or other progression applications, with particular attention to the Hollowmere, Silverport and Moonspire bosses (masterwork crafting today centres on Astral Dominion).
- **Requirements:**
  - Every boss material has a meaningful reason to be acquired, and stays distinct from ordinary Essence / Metal.
  - Lower-tier bosses give worthwhile crafting progression at their stage.
  - Repeat encounters stay valuable after the collectibles are owned.
  - No catalogue padding, duplicate recipes, or unnecessary currencies / subsystems.
- All E→F dependencies are registered before the chapter transition.

**Per-boss review:** why seek it out the first time; why repeat it; which equipment improvements it gives and which builds benefit; how its materials connect to crafting and professions; whether its challenge is worth doing; whether difficulty, risk and time justify the rewards; how it stays relevant through Ascensions. Boss hunting complements expedition looting, crafting, research, exploration and ordinary gear progression without making them obsolete.

**Authority:** executive creative authority over traits, material applications, recipes, reward structures and supporting mechanics. Numbers are provisional until 0.65, but every mechanic, interaction and progression connection must be fully implemented and functional in 0.47; no functionality is deferred to balancing.

**Acceptance:** obligation lifecycle as FA-0.47-03. Required evidence:
- a complete boss reward catalogue reconciliation;
- named behavioural tests, plus actual equipment-effect verification;
- exclusive-material acquisition and consumption tests, plus crafting integration tests;
- a representative Studio gameplay run;
- final cross-system reconciliation in H.

Never self-accepted.

**Interpretation as implemented:**
- Design and evidence go in `docs/audits/0.47/E/BOSS_REWARDS.md`: one section per boss with the review questions answered, its two signature pieces (trait mechanics, synergies, gear score, counterplay), its challenge incentive, and its two materials with their sinks.
- Obligations: OB-E-16 (32 boss pieces), OB-E-17 (challenge incentives), OB-E-18 (32 distinct boss materials and their E-side sources), OB-F-04 (boss crafting applications), OB-H-02 (cross-system reconciliation).
- Sequencing: E boss-gear work starts after the FA-0.47-05 special-loot merge, because both touch `Config/Items/Bosses047` and `tools/audit/bosses047.py`.

## FA-0.47-07: Appraisal is a specialized mechanic, not a universal identification chore (2026-12-04)

**Decision (founder, verbatim summary):**
- Appraisal stays a specialized mechanic for selected mysterious items, not a universal loot identification requirement.
- Immediate identification and exciting discovery feedback are kept for ordinary equipment, rare equipment, boss rewards, Perfect Echoes, secret artifacts and jackpot collectibles.
- Even an unidentified item immediately communicates its rarity and potential significance. Appraisal reveals its specific identity, properties or hidden value.
- The player feels the excitement of discovering valuable loot *during* the expedition, then the adrenaline of extracting with it. Appraisal adds a further moment of excitement; it never replaces the original discovery or becomes a mandatory chore after every run.
- The approved loot reveal and extraction celebration mechanics are preserved.

**Interpretation as implemented:**
- OB-E-22 is narrowed. The unidentified set is chosen from the bible's own "unidentified / appraise / mysterious" wording and listed per item with its justification in `E/SPECIAL_LOOT.md`.
- The always-identified categories above can never be flagged; a test enforces this.
- The loot reveal shows rarity, effects and a significance teaser for unidentified items.
- Selling or using ordinary loot is never gated by appraisal.

## FA-0.47-08: 3D models belong to the 0.5 visual update (2026-12-04)

**Decision (founder):** 3D models are the 0.5 visual update. A representative greybox is fine until then.

**As applied:**
- Bosses, caravan wagons and other authored bodies use a lean procedural greybox built with `server/Util/Build`.
- Each greybox is distinct and readable: silhouette, scale, palette and an optional signature prop, so players can tell them apart and read their telegraphs.
- Each also has an asset drop-in hook, so 0.5 can replace it without code changes.
- Art-only obligations (e.g. the art part of OB-E-30) are owned by the 0.5 visual update and do not block 0.47 H acceptance.
- A *shared* stand-in body for distinct authored content still counts as a generic substitute under FA-0.47-02; a distinct greybox does not.

## FA-0.47-09: fishing stays retired (2026-12-04)

**Decision (founder):** "dont build fishing its retired".

**As applied:**
- The 0.3 fishing retirement (`RetireFishing`, `Config/IdCrosswalk`) stands. Bible F04's "selectively reactivate fishing" and GDE-J fishing authorization are **not** implemented in 0.47.
- These records are ACCEPTED_BLOCKED (retired by founder decision), not OPEN gaps, and are not built:
  - `Data/Fishing_16_New_Species.json` (16 species);
  - the 6 fishing-bait item seams (`Config/ItemSeams047`, OB-F-03);
  - the `GDE.Profession.Fishing` track (`Profession_Tracks_8`).
- Any recipe, sink or research row whose only input source is fishing is recorded with this decision as its reason. It is never given a generic substitute source (FA-0.47-02).
- Existing retired fishing code and IDs stay as they are; no new fishing code.

## FA-0.47-10: public facilities never replace property ownership (2026-12-04)

**Decision (founder):** "Make sure public crafting and research facilities do not replace the need for property ownership. Some advanced recipes, research projects and services should remain exclusive to personal housing and upgraded home facilities. Preserve the existing housing progression philosophy."

**Overrides:** bible F03/F04's blanket `public_fallback: "actual public station binding at the same tier; no property ownership required"` on every recipe and research row.

**Preserved 0.46 philosophy:**
- The Tavern workbench handles basic, instant crafting (M8.22).
- Advanced crafting and research run as timed jobs at home facilities (Workshop, Cauldron, Arcane Library).
- Facilities unlock by level and gold, gated by the neighborhood tier (M8.1, M8.17: facility level 1/2/3 supports tier ≤ 2/3/4).
- The Community Hall regional facility (CAT.nb.5) and the property clerk relocation (FD46-01) stay.

**As applied (split marked `[DEFAULT] (0.47 autonomous design)`, numbers provisional):**
- **Public stations** (`SP.Public.<R>.Workshop/Cauldron/Research`) carry an explicit `access = "public"` list. It contains only:
  - (a) basic content: recipes and research with station/facility tier ≤ 2;
  - (b) anything mandatory for progression or a quest: the 21 quest craft contracts, plus any output that a mandatory quest, admission or tutorial step requires.
  - Public stations have one job slot per player and no research queue.
- **Home-exclusive** (`access = "home"`): everything else. This means:
  - every tier 3–4 recipe and research project;
  - the boss material recipes, commissions and masterwork upgrades (FA-0.47-06);
  - spell-tome inscriptions of tier ≥ 3 spells.
  
  These need the player's own home facility at the required level (M8.17), and are never available at a public station.
- **Home-only services:**
  - Trophy Gallery displays and Greenhouse cultivation slots (the public plot allows 1 slot; the Greenhouse room scales with the home);
  - Laboratory experiments for tier 3–4 research;
  - research queues (0.46).
- **Chapter A public spell study** (the Tavern School Archive) teaches tiers 1-2 only. Tier 3-4 research spells come from the home Arcane Library, or from a looted tome studied in a hub (FA-0.47-01). A study already in progress is honoured (OB-F-42).
- **Mandatory progression stays reachable without owning property:** quests, admission and tutorial never require a home-exclusive output.
- **Tests:**
  - No home-exclusive recipe or research is reachable at a public station.
  - Every mandatory/quest output has a public route.
  - The 0.46 housing tests stay unchanged.

## FA-0.47-11: house ownership unlocks crafting, gardening, research and restoration (2026-12-04)

**Decision (founder, Chapter F correction):** "Remove the public neighborhood crafting, gardening, research and restoration facilities. Purchasing and upgrading a house must be what unlocks these activities and their associated facilities. Preserve the underlying implemented mechanics, profession progression, recipes, research projects and gardening systems. Retain the School Archive and essential starter services at the Wizard's Tavern. Preserve legitimate expedition-based gathering and restoration interactions. Reconcile material acquisition, quests, progression and tutorial dependencies so no content becomes inaccessible or creates circular progression requirements. Update the relevant founder decision, obligation register, configurations and tests before Chapter F acceptance. Do not defer this correction to 0.5."

**Supersedes** the public half of FA-0.47-10 (and bible F03/F04 `public_station_id` / `public_fallback`).

**Removed public facilities (gone from the Neighborhood):**
- the public workshop and cauldron (`SP.Public.<R>.Workshop` / `.Cauldron`, Community workshop booths);
- the public reading room desk (`SP.Public.<R>.Research`);
- the public garden plot (`GDE.Site.<R>.HOME.5`);
- the Maintenance court (`GDE.Site.<R>.HOME.9`).

**Their activities move to the home:**
- **Crafting:** every 0.47 recipe runs at the player's own home Workshop / Cauldron at its facility tier.
- **Research:** runs at the home Arcane Library. The Laboratory still gates tier 3-4.
- **Gardening:** happens in the home Greenhouse only.
- **Stash restoration:** at a home facility.

**Stays as it was:**
- Every recipe, research project, garden profile, restoration profile and profession track stays, with the same ids and mechanics.
- FA-0.47-10's home-only tiers are unchanged: tier 3-4, boss forges, Laboratory, queues.

**Kept outside the home:**
- **Tavern:** the School Archive (tier 1-2 spell study) and the Tavern workbench (legacy instant starter recipes).
- **Expeditions:** gather nodes, work sources, material service desks, site-bench restoration of carried items, and quest-craft anchors (`Quest_Craft_21`).
- **0.46 baseline neighborhood features stay as accepted:** relocation clerk, showroom, travel, stash kiosk.

**Dependency rule:**
- No quest, admission, tutorial or onboarding step may require output that only a home facility makes, unless the house that unlocks it is itself reachable without that output. The Cottage is 2000 gold with no other gate, so there is no circular requirement.
- Every material keeps a live source.

**FA-0.47-11 follow-up (founder, 2026-12-04):** "Approved. Keep the 0.46 regional Community Hall benches, provided they do not bypass house-exclusive activities. Home Workshop for stash restoration is approved. Proceed with FA-0.47-11 without expanding the scope further."

- The Community Hall regional benches (CAT.nb.5) stay. They run only their 0.46 recipes. No Chapter F recipe, research project, garden profile or restoration may be offered there, and a test pins this.
- Stash restoration runs at the home Workshop. This is a founder decision, not a `[DEFAULT]`.
- The scope is exactly FA-0.47-11.

**As applied** (lane F-correction, branch `feature/0.47F-correction`): see `F/HOUSE_UNLOCK.md`, obligation rows OB-F-29 / 30 / 31 (restated) and OB-F-61 (ACCEPTED_BLOCKED), and `tests/HouseUnlock047F.spec.luau`.

## FA-0.47-12: the Cauldron Hut opens at the Cottage, house tier 1 (2026-12-04)

**Decision (founder):** "Approved: Cauldron Hut unlocks at house tier 1 (Cottage). Preserve existing construction costs, facility upgrades, recipe tier restrictions and neighborhood requirements. Record this as a founder override of the 0.46 baseline. Keep the change surgical and incorporate it into the upcoming Chapter F Studio re-check."

**Overrides:** the 0.46 baseline `Config/Buildings` CauldronHut `minHouseTier = 2`. It becomes 1.

**Unchanged:** the build cost of 3500, the levels and upgrades, the recipe tiers and facility tiers (M8.17), and the neighborhood requirements.

**Why:** after FA-0.47-11, the tier-1 Cauldron recipes would otherwise need an 8000-gold Townhouse.

## FA-0.47-13: creative redesign of incompatible mastery choices (2026-12-04)

**Decision (founder):** "You are authorized to creatively redesign incompatible mastery choices against each spell's actual implemented behavior. This is legitimate design adaptation under your executive creative authority, not a stand-in. Preserve meaningful trade-offs, school identity, spell individuality and combat balance. Do not blanket-convert all incompatible choices into generic cooldown reductions. Resolve OB-G-11 through OB-G-16 with properly designed and functional mechanics. Retain OB-G-17 for 0.5. Reconcile the mastery counts and ensure every intended choice is individually accounted for. Use a separate remediation lane if appropriate. No founder questionnaire is required for individual mastery adaptations unless they fundamentally change an approved gameplay principle."

**Applied by:** lane G-mastery-fix.
- Each adapted choice records its bible modifiers (`adapted.from`) and the reason, marked `[DEFAULT] (0.47 autonomous design, FA-0.47-13)`.

## FA-0.47-14: test execution efficiency (2026-12-04)

**Decision (founder, Execution Efficiency Directive):** stop redundant full Lune runs without lowering quality. Applies to the rest of 0.47 and to 0.48 / 0.49.

- **During implementation:** run targeted tests for the modified systems and their dependencies (`lune run tests/run <words>`).
- **Low-risk merges** (docs, isolated config edits, catalogue regeneration, lane-local features that don't touch the shared systems listed below): targeted regression specs, the static checks (StyLua, Selene, luau-lsp) and `regen047.py`. Earlier full-suite evidence is reused while the code it covered is unchanged.
- **The full suite stays mandatory** for substantive changes to:
  - save schemas and migrations;
  - shared combat and spell infrastructure;
  - economy transactions and reward settlement;
  - security, remote validation and anti-exploit;
  - cross-server persistence;
  - shared infrastructure that affects several systems.

  When unsure, run the full suite.
- **Before chapter or update acceptance:** a full run on the final integrated tree.
- **Never:** delete, weaken, skip or bypass a test; lower acceptance standards; call untested work verified. Generation must stay deterministic, and tests isolated and reproducible.
- A lightweight Lune performance investigation (lane `perf-0.47`) makes only low-risk optimizations; no infrastructure rewrite in 0.47.
- Lanes keep running in parallel while the parent does Studio, audits and integration. Avoid idle polling; account for machine load when tests run concurrently.

## FA-0.47-15: the Resonator Chip gets a repeatable source (2026-12-04)

**Decision (founder, on OB-G-69):** "Repeatable source." Keep the once-per-character quest chip from `GDE.Quest.A.D08.4`, and also bind the bible's own acquisition text ("salvage decommissioned lock component after verified repair") as a repeatable A.D08 restoration commission. The authored quantities stay unchanged: Thunder Relay 2, research 024 6, research 072 6, daily sink 1.

**Constraints:** one chip per completed verified repair (real proof: fixture restored or restoration receipt at A.D08), a weekly cap `[DEFAULT]`, payment through a receipt per cycle, no idle or free path, no rank gate beyond what the bible implies, no combat power.

**Applied by:** lane G-commissions (branch `feature/0.47G-commissions`). The salvage commission is `Prof047.Salvage.HorizonLock`:
- It is served only at the `GDE.Site.A.D08.2` service desk.
- Each `GDE.Restore.A.D08` restoration receipt committed this UTC week frees one chip.
- The cap is 3 a week, `[DEFAULT]`.
- There is one receipt per weekly slot.

With the quest chip, the 14 chips the consumers need take 5 weeks. See `G/COMMISSIONS.md` and OB-G-69.

## FA-0.47-16: Chapter A learning is gated (2026-12-04)

**Decision (founder, on OB-H-158):** "Gate it." The Chapter A learning features go behind a new feature flag, `SpellLearning047`. They are the School Starter choice, public study at the Tavern School Archive, and studying a secured tome (the FA-0.47-01 learning and custody change).

**Constraints:**
- `default = false`, so the flag is off in Release. It is on in the Studio Gameplay profile.
- With the flag off, Release behaves like 0.46/0.45:
  - the remotes refuse cleanly;
  - the free kit gives nothing new;
  - there is no Archive station and no School tutorial step;
  - the 0.46 learning applies: equipping a tome in a safe hub, or extracting with it, teaches it.
- No save change. The v28 `Spellbook.Starter` and `Study` records stay and are never written while the flag is off.
- `Features.Version` is not bumped by the lane; the parent bumps it.

**Applied by:** lane H-integrity (branch `feature/0.47H-integrity`). See OB-H-158 and `H/INTEGRITY.md`.

## FA-0.47-17: 0.47 closure; remaining runtime validation is founder-deferred (2026-12-05)

**Decision (founder):** "Close 0.47."
- Do not run the remaining S2-S7 Studio acceptance journeys or any more commission benches.
- The founder accepts the outstanding runtime-validation risk. That acceptance rests on the automated test coverage, the catalogue audits and the Studio verification already done.

**Constraints:**
- Rows whose runtime test was not run are recorded as **founder-deferred, not passed**. Their status is `OPEN (founder-deferred FA-0.47-17 -> <owner>; not passed)`, and they carry into the future testing roadmap (0.5 runtime / map / device pass, 0.6 multi-client, 0.65 balance). Rows: OB-G-18, OB-G-19, OB-H-15, OB-H-53, OB-H-55, OB-H-100, OB-H-101, OB-H-102.
- Bench steps listed under "Not run" in `runtime/*-BENCH-*` records are founder-deferred too.
- **Remaining work, and nothing more:**
  - correct the erroneous Hollowmere-only notes;
  - finish the save v33 integration;
  - finish the Release-reachability audit;
  - run the final integrated regression suite;
  - write the final acceptance report.
- Then merge into `main` and tag `v0.47`, after automated validation passes.
- No more development, optional audits or scope growth. Fix only genuine release-blocking defects.
  - So the FA-0.47-03 Chapter H catalogue audit lane is not run, and the H acceptance crosswalk (`H/ACCEPTANCE.md`) stands as the H catalogue evidence.
  - Founder-scope rows still OPEN (OB-H-16..21, OB-H-35, OB-H-104) carry to 0.48.

**Correction recorded with this decision:** regions S, M and A are not missing.
- Studio check on 2026-12-05, Gameplay profile: they are grey-box maps that `MapBuilderService` generates from the catalogue (`Util/AuthoredWorld`), with districts, containers, gates, enemies and boss arenas.
- With the Release profile, the region flags are off and nothing is built for them.
- Corrected in: OB-H-100 and `runtime/G-BENCH-3_commissions.md`.
