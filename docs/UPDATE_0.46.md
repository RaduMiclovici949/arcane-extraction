# Update 0.46: completeness audit and remediation, final acceptance report

Branch `integration/update-0.46`. Written by Claude, 2026-12-03.

> **Founder acceptance (2026-12-03).** The founder accepted the technical closure at `c09b778`, including the documentation follow-up `a307f87`, and approved every documented autonomous design decision as a **provisional development default**, subject to future design reconciliation and balance calibration. External gates, approved deferrals and remaining limitations stay explicitly tracked (§26–§28, KNOWN_ISSUES). The acceptance does not authorize publication, live monetization, production feature-flag activation, or bypassing any external verification gate. 0.46 is merged into `main` and tagged `v0.46`. The accepted baseline for future design is [`docs/BASELINE_0.46/`](BASELINE_0.46/README.md). Recorded in `DECISION_LOG.md`.

Tables marked "generated" come from the register (`docs/audits/0.46/requirements.json` + `entities/*.json`) through `tools/audit/report.py`; regenerate them, do not edit them by hand.

## 1. Executive conclusion

0.46 audited every approved requirement of 0.3 v1.1, 0.4.2 (F01–F07) and 0.45 as **984 atomic requirements**, plus every authored entity (220 quests, 101 NPCs, 384 items, 32 enemies, 8 bosses + 9 event variants, 28 event variants, 20 secrets, 62 spells, 36 recipes). The audit opened with **212 gaps** (MISSING / PARTIAL / INCORRECT / DISCONNECTED). WP16 closed them with working gameplay: client and server connected, persisted through save migrations v21 → v27, validated remotes, Lune tests, and Studio runs where a mechanic can be driven in Studio. The gap count at closure is in §6.

What stays closed is closed for an external reason only: real-money products (A24 release gate), native voice (real eligible accounts, 0.6), published-universe travel and multi-client multiplayer (B1/B2), and the later-update items the sources themselves defer (§26, §27).

**Recommendation for 0.47: CONDITIONALLY READY** (§29).

## 2. Exact starting checkpoint

`657fba4` = `main` = tag `v0.45` ("0.45 closure WP08: final checkpoint and closure report"). Baseline `tools/check.ps1`: all checks pass, Lune 461 passed / 0 failed. Save DataVersion 20.

## 3. Exact final checkpoint

The commit that adds this report on `integration/update-0.46`, pushed to `origin/integration/update-0.46`. Its hash is recorded in `docs/audits/0.46/EXECUTION_STATE.md` and in `CLAUDE.md` (a file cannot contain its own commit hash). Save DataVersion **27**. Not merged into `main`.

## 4. Authoritative sources used

Full list with SHA-256 prefixes: [`docs/audits/0.46/SOURCES.md`](audits/0.46/SOURCES.md). In order of authority (DESIGN §0):

1. Founder decisions: the 2026-12-02 feedback register (QA46-01, QA02, F02a/b; BF/CD/ENV/SA boundaries), the FD46-01..06 answers and the delegated creative authority (2026-12-03).
2. 0.4.2 handoff `07549bff…`: FOUNDER_DECISIONS (67), FINAL_VERIFICATION (F01–F07), INTEGRATION_CONTRACTS, WORLD_AND_SYSTEMS, QOL and the content catalogs (`content/0.4.2/catalog`, structurally identical to the archive).
3. 0.3 FINAL HANDOFF v1.1 `95defb8e…`: A01–A24, FINAL_DECISIONS, MASTER_DESIGN, GAMEPLAY_CONTRACTS, CONTENT_CATALOGUE, QA_ACCEPTANCE, RESEARCH_AND_BALANCE, FINAL_BALANCE_AND_ECONOMY, MONETIZATION_AND_LAUNCH, RESEARCH_AND_JOURNEY_ADDENDUM, CROSS_UPDATE_CONTRACTS, FOUNDER_DECISION_LOG, IMPLEMENTATION_PLAN.
4. Repository records: DESIGN §0, ARCHITECTURE, UPDATE_0.3, UPDATE_0.45, KNOWN_ISSUES, DECISION_LOG.

## 5. Missing authoritative sources

- The verbatim founder approval transcript for A01–A24 (the A register itself notes it is absent).
- The original 67-decision approval messages behind FOUNDER_DECISIONS (UD G0-04).
- Archive paths named inside 0.4.2 but absent from it: `source_reference/.../Layouts/Hollowmere.luau`, `source_reference/.../Quests.luau`.
- The separate "full 0.45 execution prompt" (never received; noted in UPDATE_0.45).
- QA46-01 exists only in the founder register, not in DECISION_LOG.

None of these blocked a requirement: every row has a status from the sources that do exist (BLOCKED_SOURCE count in §6).

## 6. Requirement accounting

Final statuses are mutually exclusive: each requirement has exactly one. Evidence categories overlap: a row verified in Studio usually also has automated tests, but it is counted once, under its strongest evidence (Runtime > Automated > Static).

<!-- gen:accounting -->
| Final status (mutually exclusive) | Requirements |
|---|---|
| VERIFIED_RUNTIME | 119 |
| VERIFIED_AUTOMATED | 500 |
| VERIFIED_STATIC | 267 |
| IMPLEMENTED_UNVERIFIED | 0 |
| INTENTIONALLY_GATED | 8 |
| DEFERRED_APPROVED | 56 |
| BLOCKED_EXTERNAL | 0 |
| BLOCKED_SOURCE | 0 |
| NOT_APPLICABLE | 34 |
| PARTIAL | 0 |
| MISSING | 0 |
| DISCONNECTED | 0 |
| INCORRECT | 0 |
| no status | 0 |
| **Total audited atomic requirements** | **984** |

| Required count | Value |
|---|---|
| Total audited atomic requirements | 984 |
| Verified in runtime (Studio) | 119 |
| Verified through automated execution | 500 |
| Verified through static analysis | 267 |
| Intentionally gated | 8 |
| Intentionally deferred (approved for a later update) | 56 |
| Partially implemented | 0 |
| Missing | 0 |
| Disconnected / incorrect | 0 / 0 |
| Corrected in 0.46 (audit verdict MISSING / PARTIAL / INCORRECT / DISCONNECTED, now verified) | 212 of 212 audit gaps (DISCONNECTED 8, INCORRECT 14, MISSING 84, PARTIAL 106) |
| Re-verified in WP16 without having been a gap (stronger evidence) | 4 |
| Blocked externally | 0 (plus 8 gated rows whose gate is external) |
| Blocked by missing sources | 0 |
| Not applicable (superseded) | 34 |

Rows by source document: A 28, CAT 53, CC 14, CE 1, CL 3, CU 11, D 23, DL 7, F 7, FB 36, FD42 112, FDL 24, FR 5, GC 81, IC 74, INDEX 4, IP 6, KI 17, M 230, MON 11, QA 7, QA46 1, QOL 65, RB 6, README 5, RH 7, RJ 19, U45 44, UD 5, WPK 8, WS 70.

The corrected audit gaps now stand at: Runtime 75, Automated 110, Static 27.
<!-- /gen -->

By work package (generated):

<!-- gen:bywp -->
| Area | Rows | Runtime | Automated | Static | Gated | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|---|
| WP03 | 121 | 9 | 68 | 36 | 2 | 3 | 3 | 25 |
| WP04 | 32 | 8 | 13 | 11 | 0 | 0 | 0 | 2 |
| WP05 | 96 | 7 | 48 | 39 | 0 | 1 | 1 | 4 |
| WP06 | 116 | 23 | 48 | 37 | 2 | 2 | 4 | 38 |
| WP07 | 72 | 8 | 35 | 18 | 1 | 4 | 6 | 12 |
| WP08 | 62 | 2 | 42 | 14 | 0 | 1 | 3 | 1 |
| WP09 | 74 | 4 | 49 | 16 | 0 | 2 | 3 | 11 |
| WP10 | 101 | 9 | 56 | 22 | 1 | 8 | 5 | 30 |
| WP11 | 62 | 16 | 27 | 14 | 0 | 2 | 3 | 23 |
| WP12 | 75 | 14 | 43 | 11 | 0 | 5 | 2 | 21 |
| WP13 | 46 | 14 | 12 | 16 | 0 | 4 | 0 | 27 |
| WP14 | 62 | 3 | 28 | 18 | 2 | 11 | 0 | 16 |
| WP15 | 65 | 2 | 31 | 15 | 0 | 13 | 4 | 2 |
| **Total** | **984** | **119** | **500** | **267** | **8** | **56** | **34** | **212** |
<!-- /gen -->

Open rows at closure (generated; every row here is explained in §28):

<!-- gen:open -->
_None._
<!-- /gen -->

## 7. Historical integration findings

- **D13 lesson (0.45).** Buyers were missing in Moonspire and the Astral Dominion although every report said done. 0.46 therefore trusted only evidence: each requirement needed a test, a Studio run or a code read naming the exact path.
- **Regional tier shift (WP02).** Containers in tier 2–4 regions could roll empty when a theme had no valuable at the shifted tier. Fixed by a theme-aware shift (31a0890). The register now checks that no container type has an empty pool.
- **Source conflicts recorded, not silently resolved** (`docs/audits/0.46/README.md`, 10 items). Examples: secret award scope (character in the catalog vs account in FD45 F04; account wins, FD46-03); QA46-01 overflow ground drops superseding the 0.45 pending-retry; neighborhood progression (KI-045-08, resolved by FD46-01 relocation); stale Ghost-timer text in DECISION_LOG.
- **0.45 systems that existed but were unreachable** (DISCONNECTED at audit): signed-only Community Hall and Property Row buildings, `Title_` unlocks no UI could wear, Watch ranks with no visible effect, a hub bounty board referenced but absent. All are now reachable through a station, window or prompt.
- **Rules implemented differently from the approved numbers** (INCORRECT at audit, WP12): level gold, rested XP, history size, spell mastery ranks, Path mastery and spells while flying. All were corrected to the source rule.

## 8. Feature flag matrix

Generated. "Release default" is what a published server runs. "Gameplay profile" is the intended 0.46 configuration, used in Studio (`FeatureProfile = "Gameplay"`). No release default changed in 0.46.

<!-- gen:flags -->
| Flag | Since | Release default | Gameplay profile | Gate / reason off |
|---|---|---|---|---|
| Achievements | 0.3.9 | off | on | achievement tests + Studio run |
| Admission | 0.3.2 | off | on | WP3 admission tests + published travel test (B1) |
| Ascension | 0.3.6 | off | on | founder approval of the reset policy + full dry run + interrupted-reset recovery test |
| AuthoredWorld | 0.4 | off | on | isolated Studio runtime bindings and B1 published travel |
| AutoFill | 0.3.10 | off | on | Studio fill run (deferred multiplayer verification: 0.6) |
| CombatModel | 0.3.9 | off | on | combat calibration: human 1v1/3v3 TTK in Studio + founder approval of the damage change |
| Contracts | 0.3.6 | off | on | WP7 contract tests + Studio accept/complete/claim run |
| CrimePolicy | 0.3.0 | off | on | WP5 action matrix + 2-3 client Studio run |
| DisconnectBody | 0.3.10 | off | on | B1 published universe (real DataStore marker + reconnect) |
| Downed | 0.3.9 | off | on | 2-3 client Studio run (revive, finish, arrest, bleedout races) + B2 |
| Duels | 0.3.9 | off | on | 2-client Studio duel run (consent, no death, no rewards) |
| Encounters | 0.3.9 | off | on | encounter tests + Studio boss run + bound arena anchors (crosswalk G0-02) + multi-client contribution run |
| Enhancement | 0.3.9 | off | on | enhancement tests + Studio enhance run + economy sign-off on costs |
| ExtraStorage | 0.3.9 | off | on | storage tests + Studio move run + load-time ledger audit clean on migrated profiles |
| GearRarity | 0.3.10 | off | on | rarity tests + Studio loot run + economy sign-off |
| HollowmereAdditionalGates | 0.4 | off | on | verify the three new gate routes and completed extraction in the isolated test universe |
| Identities | 0.3.1 | off | on | WP2 identity tests + Studio roll/choose run + combat calibration sign-off |
| Leaderboards | 0.3.10 | off | on | published test universe run (B1: real ordered stores) |
| LivingNpcs | 0.3.9 | off | on | NpcRoutine tests + Studio walk run on bound anchors + server budget check (WP3-01) |
| LivingWorld | 0.3.3 | off | on | WP4 scheduler/contribution tests + Studio event run + low-population check |
| Market | 0.3.5 | off | on | escrow on real DataStore profiles + crash-at-every-step test in the published test universe + security review |
| Monetization | 0.3.8 | off | **off** | real-money products are a release gate (A24); mock purchases are a separate Studio check |
| Onboarding | 0.3.7 | off | on | WP8 tests + fresh PC and mobile Studio run + formative playtest |
| ProgressExtras | 0.3.10 | off | on | progression tests + Studio run |
| Property | 0.3.10 | off | on | property tests + Studio Neighborhood run + migrated-profile ledger audit |
| RegionAstralDominion | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| RegionMoonspire | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| RegionSilverport | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| RestorationSigils | 0.3.2 | off | on | WP3 sigil tests + multi-client death/extract race run (B2) |
| RetireFishing | 0.3.0 | on | on | founder decision (approved) |
| Social | 0.3.9 | off | on | 2-3 client Studio run (squad-only pings, inspect privacy) |
| SquadComms | 0.45.0 | off | on | Studio channel run + 2-3 client membership test (multiplayer: 0.6) |
| Voice | 0.3.10 | off | **off** | native voice eligibility needs real eligible accounts (0.6) |
| VoiceChannels | 0.45.0 | off | **off** | custom voice wiring needs real eligible accounts (0.6) |

34 flags: 1 on by release default, 31 on in the intended gameplay profile, 3 off with an external reason.
<!-- /gen -->

## 9. Regional functionality matrix

Studio boot evidence for all nine locations (Tavern, four regions, four neighborhoods): [`runtime/boots.json`](audits/0.46/runtime/boots.json). Each region boots its own containers, NPCs, guards, enemy spawns, extraction channels, arenas, quest prompts and secret controls. Silverport, Moonspire and the Astral Dominion stay behind their region flags for release until the B1 published travel test.

Region loot (generated):

<!-- gen:regions -->
| Region | Tier | Container types | Containers | Valuables by tier (T1-T4) | Valuables by rarity |
|---|---|---|---|---|---|
| H | 1 | 33 | 212 | 61 / 43 / 20 / 0 | Common 29, Uncommon 41, Rare 27, Epic 12, Legendary 9, Mythical 3, Divine 3 |
| S | 2 | 23 | 150 | 38 / 43 / 32 / 21 | Common 31, Uncommon 39, Rare 24, Epic 19, Legendary 13, Mythical 4, Divine 4 |
| M | 3 | 23 | 165 | 38 / 9 / 32 / 31 | Common 26, Uncommon 31, Rare 18, Epic 14, Legendary 13, Mythical 4, Divine 4 |
| A | 4 | 23 | 180 | 38 / 9 / 0 / 31 | Common 22, Uncommon 23, Rare 10, Epic 7, Legendary 10, Mythical 3, Divine 3 |

| Area | Rows | Runtime | Automated | Static | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|
| region | 13 | 4 | 5 | 3 | 0 | 1 | 0 |
| travel | 8 | 2 | 4 | 1 | 1 | 0 | 4 |
| extraction | 34 | 0 | 20 | 13 | 0 | 1 | 2 |
| **Total** | **55** | **6** | **29** | **17** | **1** | **2** | **6** |
<!-- /gen -->

## 10. NPC and service coverage

Entity checks (generated):

<!-- gen:entities -->
| Entity | Total | Checks |
|---|---|---|
| Quests | 220 | bound 220, anchors 220, givers 220, prerequisites 220, reward items 220; by category: contract 30, hand 15, hidden 12, main 40, merchant 20, side 80, tutorial 8, watch 15 |
| NPCs | 101 | quest givers 76, service providers 46, neither 0 |
| Items | 384 | without a source 0, valuables without a source 0, retired (source only) 9; Armor 16, Bag 5, Consumable 26, Key 5, Material 1, Spell 60, Tool 2, Trinket 14, Unlock 47, Valuable 196, Wand 12 |
| Enemies | 32 | archetype bound 32 |
| Bosses | 8 permanent + 9 event variants | bound 17 |
| Quest encounters | 5 | |
| Events | 28 variants | with a branch 28 |
| Recipes | 36 | with an unobtainable input 0 |
| Secrets | {"total": 20, "withPuzzle": 20} | |
| Spells | {"acquirable": 62, "total": 62, "withHandler": 62} | |
| Research | {"total": 27, "withUnobtainableInput": 0} | |
<!-- /gen -->

All 101 NPCs have a quest, a service or both (none has neither). 0.46 added:
- FD46-06 functions for the investigator, the gate guard and the duel instructor;
- the ambient roster and noise reactions;
- route networks with pathfinding;
- simulation only near players (24 of 24 far NPCs dormant in Studio, active within 20 studs);
- danger responses (shelter / flee > observe / report > investigate > routine).

Requirements (generated):

<!-- gen:npcs -->
| Area | Rows | Runtime | Automated | Static | Corrected in 0.46 |
|---|---|---|---|---|---|
| npcs | 32 | 8 | 13 | 11 | 2 |
<!-- /gen -->

## 11. Quest coverage

All 220 catalog quests are bound to runtime anchors, givers, prerequisites and reward items (§10 table). 0.46 added or fixed:
- journal + scene replay, prerequisite chains, optional hints and waypoints;
- cooperative squad credit for the 43 squad-creditable quests;
- quest pins;
- authored-quest relevance on item inspection ("Needed by / Reward of");
- Ascension trials A.Trial1–10;
- the legal/criminal branch rule (FD42.20, see the autonomous-design log).

<!-- gen:quests -->
| Area | Rows | Runtime | Automated | Static | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|
| quests | 54 | 4 | 20 | 30 | 0 | 0 | 1 |
| contracts | 28 | 0 | 23 | 4 | 0 | 1 | 0 |
| tutorial | 7 | 1 | 2 | 4 | 0 | 0 | 1 |
| onboarding | 7 | 2 | 3 | 1 | 1 | 0 | 2 |
| **Total** | **96** | **7** | **48** | **39** | **1** | **1** | **4** |
<!-- /gen -->

## 12. Item and loot coverage

384 items, none without a source. Mythical/Divine collectibles (FD46-02) drop by source risk, and each now carries a provenance certificate (M7.12). 0.46 added or fixed:
- QA46-01 owner-reserved overflow drops;
- container refresh;
- tier-up gear;
- in-run equip;
- item drops with ground-bag lifetime;
- disclosed curses;
- bulk sell / salvage / move with versioned quotes;
- View All Storage;
- equip compare + undo;
- favorites / locks;
- vault expansions;
- the recovery inbox;
- multi-stage treasure hunts.

<!-- gen:items -->
| Area | Rows | Runtime | Automated | Static | Gated | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|---|
| loot | 22 | 1 | 15 | 5 | 0 | 0 | 1 | 4 |
| containers | 17 | 1 | 6 | 8 | 0 | 0 | 2 | 1 |
| inventory | 33 | 11 | 6 | 15 | 0 | 0 | 1 | 16 |
| equipment | 23 | 4 | 11 | 5 | 1 | 2 | 0 | 6 |
| storage | 9 | 2 | 4 | 2 | 1 | 0 | 0 | 2 |
| enhancement | 5 | 0 | 5 | 0 | 0 | 0 | 0 | 0 |
| consumables | 3 | 0 | 2 | 1 | 0 | 0 | 0 | 2 |
| **Total** | **112** | **19** | **49** | **36** | **2** | **2** | **4** | **31** |
<!-- /gen -->

## 13. Combat and spell coverage

All 62 spells are config-driven. 0.46 added:
- spell knowledge + replacement tomes (A10);
- wind-ups and heavy-hit interrupts;
- crowd-control diminishing returns;
- heal-over-time;
- sprint / crouch / dodge;
- wand strike when out of mana;
- the stat sheet;
- spells allowed while flying;
- spell mastery ranks;
- damage numbers;
- the death recap.

<!-- gen:combat -->
| Area | Rows | Runtime | Automated | Static | Gated | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|---|
| combat | 18 | 1 | 7 | 6 | 1 | 2 | 1 | 6 |
| spells | 14 | 2 | 4 | 3 | 0 | 2 | 3 | 1 |
| status | 2 | 0 | 2 | 0 | 0 | 0 | 0 | 1 |
| downed | 5 | 0 | 5 | 0 | 0 | 0 | 0 | 1 |
| death | 14 | 0 | 12 | 1 | 0 | 0 | 1 | 2 |
| brooms | 3 | 0 | 2 | 1 | 0 | 0 | 0 | 1 |
| **Total** | **56** | **3** | **32** | **11** | **1** | **4** | **5** | **12** |
<!-- /gen -->

## 14. Enemy and boss coverage

All 32 enemies are archetype-bound. All 17 boss bindings (8 permanent + 9 event variants) are bound and scale with participants.
- Shared enemy state machine: Idle → Chase → Telegraph → Attack → Leash. In Studio, a Bandit Soldier ran the full loop and the client received ground telegraphs.
- Ranks Minion / Soldier / Veteran / Elite add tactics.
- Hazard combos.
- Night enemies.
- Individual respawn.

<!-- gen:enemies -->
| Area | Rows | Runtime | Automated | Static | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|
| bosses | 23 | 1 | 17 | 3 | 2 | 2 |
| encounters | 15 | 4 | 5 | 6 | 0 | 2 |
| **Total** | **38** | **5** | **22** | **9** | **2** | **4** |
<!-- /gen -->

## 15. Event and secret coverage

28 event variants with branches, 20 secrets with controls in their regions. Also covered:
- world clock (20 min day) and the weather set;
- event contribution and the district shown in announcements;
- Star Shard (FD46-04);
- secrets once per account across Ascension (FD46-03);
- Grimoire chapters, entry states and milestone rewards.

<!-- gen:events -->
| Area | Rows | Runtime | Automated | Static | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|
| events | 43 | 1 | 33 | 5 | 1 | 3 | 0 |
| secrets | 19 | 1 | 9 | 9 | 0 | 0 | 1 |
| world | 14 | 0 | 11 | 2 | 1 | 0 | 6 |
| exploration | 12 | 3 | 3 | 6 | 0 | 0 | 5 |
| **Total** | **88** | **5** | **56** | **22** | **2** | **3** | **12** |
<!-- /gen -->

## 16. Civilian, criminal and Watch coverage

- Crime consent: the first crime of each kind asks for confirmation.
- Legal hunting of wild creatures.
- Individual crime and visible hostile-zone boundaries.
- Lootable remains.
- Corrupt-officer path.
- 3 s surrender hold.
- Watch admission at level 20, Watch ranks with the issued kit (Studio: Recruit armband).
- Hub bounty board: districts only, no names (Studio: one row for a Red player).
- Arrest bounty.

<!-- gen:law -->
| Area | Rows | Runtime | Automated | Static | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|
| crime | 27 | 2 | 14 | 11 | 0 | 0 | 1 |
| watch | 14 | 2 | 9 | 2 | 1 | 0 | 6 |
| arrest | 8 | 0 | 5 | 1 | 1 | 1 | 1 |
| law | 6 | 0 | 4 | 1 | 0 | 1 | 0 |
| ghost | 6 | 0 | 4 | 1 | 0 | 1 | 0 |
| reputation | 4 | 2 | 0 | 2 | 0 | 0 | 2 |
| **Total** | **65** | **6** | **36** | **18** | **2** | **3** | **10** |
<!-- /gen -->

## 17. Economy and commerce coverage

- Gold-bought Sigils.
- Shop rotation.
- Shard grants and redemption.
- The Veiled Exchange.
- Two-sided trades, gifts, buy orders, saved searches, price context, scam warnings.
- Trade privacy and purchase history.
- Businesses.
- Mock monetization (kits, boosts, gold packs, cosmetics, club, season pass, spend limit). It is behind the `Monetization` flag, and no real purchase path exists: a test enforces that no receipt callback or purchase prompt exists in `src`.

<!-- gen:economy -->
| Area | Rows | Runtime | Automated | Static | Gated | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|---|
| economy | 17 | 3 | 4 | 5 | 0 | 5 | 0 | 4 |
| market | 21 | 0 | 14 | 5 | 0 | 1 | 1 | 5 |
| merchant | 17 | 4 | 10 | 2 | 0 | 0 | 1 | 4 |
| trade | 13 | 0 | 10 | 3 | 0 | 0 | 0 | 5 |
| monetization | 33 | 2 | 18 | 7 | 1 | 2 | 3 | 12 |
| **Total** | **101** | **9** | **56** | **22** | **1** | **8** | **5** | **30** |
<!-- /gen -->

## 18. Housing and facility coverage

- Neighborhood relocation through the property clerk (FD46-01).
- Themes.
- Free furniture placement with move / rotate / undo, and furniture from crafting and loot.
- Timed crafting and research queues.
- Businesses with level unlocks and a shared cap.
- Showcase and the property directory with visiting controls.
- A working Community Hall (noticeboard, collect-all, jobs overview, regional facility station).

Studio-verified (`runtime/wp16-housing.md`).

<!-- gen:housing -->
| Area | Rows | Runtime | Automated | Static | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|
| housing | 27 | 12 | 5 | 6 | 2 | 2 | 11 |
| property | 12 | 1 | 9 | 2 | 0 | 0 | 4 |
| facilities | 10 | 3 | 5 | 1 | 0 | 1 | 5 |
| crafting | 8 | 0 | 5 | 3 | 0 | 0 | 2 |
| research | 5 | 0 | 3 | 2 | 0 | 0 | 1 |
| **Total** | **62** | **16** | **27** | **14** | **2** | **3** | **23** |
<!-- /gen -->

## 19. Progression coverage

- Corrected XP rules: level gold, rested XP, records, mastery.
- Path unlocks.
- The Essence Archive and identity switching.
- Lineage tickets and shard redemption.
- Ascension ranks I–X with titles, tickets and XP growth.
- 24 achievements and wearable titles.
- Five factions with scaled reputation.
- Leaderboards.

Studio-verified journeys: `runtime/wp16-batch3.md`.

<!-- gen:progression -->
| Area | Rows | Runtime | Automated | Static | Gated | Deferred | N/A | Corrected in 0.46 |
|---|---|---|---|---|---|---|---|---|
| progression | 13 | 2 | 7 | 2 | 0 | 2 | 0 | 4 |
| ascension | 28 | 1 | 20 | 5 | 0 | 1 | 1 | 3 |
| lineage | 7 | 2 | 3 | 1 | 0 | 1 | 0 | 2 |
| path | 6 | 2 | 3 | 0 | 0 | 0 | 1 | 3 |
| identity | 4 | 3 | 0 | 0 | 0 | 1 | 0 | 2 |
| collections | 8 | 4 | 3 | 1 | 0 | 0 | 0 | 7 |
| admission | 16 | 0 | 9 | 4 | 2 | 1 | 0 | 0 |
| expedition | 18 | 0 | 12 | 6 | 0 | 0 | 0 | 8 |
| **Total** | **100** | **14** | **57** | **19** | **2** | **6** | **2** | **29** |
<!-- /gen -->

## 20. Player interface coverage

- Saved settings: text scale, colour-blind mode, captions, camera, notification categories, HUD toggles.
- Key remaps, gamepad and touch layout.
- Map, minimap, compass and markers.
- Deploy preview and unstuck.
- Quests / Grimoire / Atlas / Chronicle tabs and event progress.
- Stash search / compare.
- Context menu and drag-and-drop.
- A mobile touch action bar: every action has a reachable touch button, and nothing covers Cast.

<!-- gen:ui -->
| Area | Rows | Runtime | Automated | Static | Deferred | Corrected in 0.46 |
|---|---|---|---|---|---|---|
| ui | 46 | 14 | 12 | 16 | 4 | 27 |
<!-- /gen -->

## 21. End-to-end journey results

All runs were Studio Play through the real remotes, with mock profiles only.

| Journey | Result | Evidence |
|---|---|---|
| Boot every place (Tavern, 4 regions, 4 neighborhoods) with the gameplay profile | pass | `runtime/boots.json` |
| Tavern → map as Ghost → crime consent → Red → loot → sell → extract or die | pass | 0.45 record + `wp16-npc-enemy.md` (camp crime, death, restart) |
| Settings, Sigil shrine, shop rotation, buy-missing, boosts / spend limit, minimap, damage numbers, death recap, unstuck | pass (text-scale bug found and fixed) | `wp16-batch2.md` |
| Path unlock and switch, Ascension rank 1, ticket roll, shard redemption, archive claim, emotes, inspect, Red extraction reputation | pass | `wp16-batch3.md` |
| Bulk salvage / move, stale-quote refusal, compare, undo, sprint / dodge | pass (quote-version bug found and fixed) | `wp16-batch4.md` |
| Drop / pickup, ground bag, Grimoire discover → catalogue, in-run equip, curses | pass | `wp16-batch5.md` |
| House, themes, furniture place / move / rotate / undo with refusals, business, showcase, directory, noticeboard; treasure hunt 3 clues → stash; mobile run | pass (clue-prompt and quest-index bugs found and fixed) | `wp16-housing.md` |
| Enemy loop, ranks, NPC simulation, bounty board, Watch kit | pass (leash bug found and fixed) | `wp16-npc-enemy.md` |
| Staged tutorial: 14 steps in the Tavern and Hollowmere, the crime lock before the Ghost-or-Red choice, extraction, Skip | pass (missing Tavern training dummy found and fixed) | `wp16-tutorial.md` |
| Player-facing text from `Config/Strings` (no raw keys on screen during the runs above) | pass | `wp16-tutorial.md`, `tests/Strings046.spec` |

## 22. All defects identified

| Id | Defect | Found by | Severity | State |
|---|---|---|---|---|
| D46-01 | Containers in T2–T4 could roll empty (tier shift ignored the theme) | WP02 register | P1 | fixed 31a0890 |
| D46-02 | 212 requirement gaps (MISSING / PARTIAL / INCORRECT / DISCONNECTED) across all areas | WP03–WP15 audit | P1–P3 | fixed in WP16 (§23) |
| D46-03 | Wearable titles (`Title_` unlocks) had no UI to equip them | WP12 | P2 | fixed 3318f73 |
| D46-04 | Text scale stopped applying to some screens (weak key while the gui lived) | Studio batch 2 | P2 | fixed 815c9f9 |
| D46-05 | Bulk-action quote version included skipped items, so confirmation never matched | Studio batch 4 | P1 | fixed db401f5 + regression test |
| D46-06 | Authored quest items indexed only when "needed", not when they are a reward | Studio housing pass | P3 | fixed 41799c9 |
| D46-07 | Treasure clue prompts created without `maxDistance` (runtime error per clue) | Studio treasure run | P2 | fixed 41799c9 |
| D46-08 | Mobile: the Roblox touch-button limit left Dodge, Surrender, Bribe and the stat sheet without buttons; minimap and consumables covered Cast | Studio mobile run | P1 (mobile is a primary platform) | fixed 41799c9 (TouchActions) |
| D46-09 | Idle enemies reported `Leash` forever (3D distance to a ground-level post) | Studio NPC pass | P3 (badge only; leash itself worked) | fixed 1fdca93 |
| D46-10 | Provenance line used a broken string literal (caught by the check before commit) | check.ps1 | — | fixed before commit |
| D46-11 | The tutorial's Attack step had no training dummy in the Tavern, so it could only time out to "Got it" | Studio tutorial run | P2 | fixed: `Util/TrainingDummy`, Tavern training corner |

**Unresolved defects at closure: P0 0, P1 0, P2 0, P3 0.** The Studio console shows one recurring warning, "rbxassetid://203785492 … Asset type does not match". That asset id appears nowhere in `src`; it comes from Studio or a plugin, not from the game.

## 23. All corrections implemented

Every corrected requirement carries `resolvedIn` in the register (count in §6). The WP16 batches are listed in the order they landed. Commits are on `integration/update-0.46`; `git log 657fba4..` lists them all.

| Batch | Scope |
|---|---|
| WP02–WP08 | gameplay profile; regional tiers; founder decisions FD46-01..06; NPC audit fixes; quest journal / replay / prerequisites / hints / waypoints / tutorial XP / loading screen; item favorites / locks / filters; spell knowledge + tomes (save v21); enemy tells; encounter scaling |
| WP09 | crime confirmation, legal hunting, individual crime, Watch admission, arrest bounty (save v22) |
| WP16 batch 1 | XP rules, mastery, rested XP, records, world clock + weather, squads of 3, broom spells, cleansing, mock vitality, Veiled Exchange (save v23) |
| UI batch | settings, remaps, gamepad, touch layout, captions, map / minimap / compass / markers, damage numbers, death recap, XP debrief, deploy preview, unstuck, quest pins, menu tabs, event contribution |
| batch 2 | gold Sigils, shop rotation, shards, two-sided trades, gifts, buy orders, price context, saved searches, privacy, recent / nearby players, block checks, mock monetization set, analytics (save v24) |
| batch 3 | Paths, Essence Archive, lineage tickets, shard redemption, identity switching, Ascension I–X, achievements + titles, stat counters, factions (save v25) |
| combat + law | wind-ups, interrupts, CC diminishing returns, plates, heal over time, sprint / crouch / dodge, wand strike, stat sheet, bosses by group size, remains, corrupt officer, surrender hold, district markers |
| social + world | squad quest credit, loot requests, team duels, trials, leaderboards, night enemies, Waygate camping, safe arrival, destructible doors / windows |
| batch 4 | bulk sell / salvage / move, View All Storage, compare + undo, sorts, NEW marks |
| batch 5 + Grimoire | container refresh, tier-up gear, in-run equip, item drops + ground bag, disclosed curses, consumable refill, presets, announcements; Grimoire states, chapters, rewards |
| WP11 housing | themes, placement, timed crafting, research queues, businesses, showcase, directory, visiting, Community Hall (save v26) |
| batch 6 | vault expansions, storage UI, quest relevance, treasure hunts, Ascension trials, recovery inbox, cosmetic slots (save v27), mobile touch bar |
| NPC + enemy | enemy states / telegraphs / intent badges, ranks + hazard combos, route networks + pathfinding, near-player simulation, danger responses, hub bounty board, Watch kit |
| closure | provenance certificates (M7.12), story branch rule (FD42.20), staged tutorial, string centralization |

## 24. Test results

`tools/check.ps1` on the final checkpoint: StyLua clean, Selene 0 errors / 0 warnings, luau-lsp strict 0 errors, **Lune 808 passed / 0 failed** (v0.45 baseline: 461). `rojo build default.project.json` builds the place (1.4 MB). Permanent completeness tests (`tests/Completeness046.spec.luau` and the `*046.spec.luau` family) fail if a catalog row loses its runtime binding, a flag leaves the gameplay profile, a container pool goes empty, or a save migration step is skipped.

## 25. Runtime evidence

All Studio evidence is under `docs/audits/0.46/runtime/`:
- `boots.json` (9 locations);
- `wp16-batch2.md`, `wp16-batch3.md`, `wp16-batch4.md`, `wp16-batch5.md`;
- `wp16-housing.md` (housing, batch 6, treasure hunt, mobile run);
- `wp16-npc-enemy.md`.

Rules followed:
- mock profiles only;
- no user ids ("the player");
- Studio-only debug hooks (`DebugPromptTrigger`, `DebugSetLoadout`, `DebugInventoryRefresh`, `DebugTreasureMap`, `DebugMockPurchase`, `DebugStartEncounter`, `DebugStartEvent`) used only for setup;
- Workspace attributes restored to `Feature_ExtraStorage=true` after every session.

A requirement is VERIFIED_RUNTIME only when that file records the run. Anything not driven in Studio is listed there as such and keeps an automated or static status.

## 26. External limitations

Generated: requirements whose gate is outside this repository.

<!-- gen:external -->
| Id | Area | Requirement | Status note |
|---|---|---|---|
| D.CT.2 | comms | Voice uses only native Roblox eligibility/APIs; module stays off when unsupported; no custom bypass or recording; no gameplay gated behind voice. | VoiceChannels off; only native VoiceChatService eligibility is used; real voice eligibility is a 0.6 gate |
| M3.12 | admission | Matchmaking prioritizes region/latency, then score within limits; if no compatible match, wait or offer other activity, never silently widen limits. | server selection by region/latency needs published multiplayer matchmaking (0.6 gate B1) |
| M5.11 | combat | Random critical hits only through specialized crit wands/trinkets (cap 20% chance, 1.5x). | CombatMath.rollCrit capped at 20% / 1.5x, only with the CombatModel flag (Completion03 'real crits never happen while the combat model is off') |
| M7.22 | storage | Eternal Vault: Robux-only one-time purchase with 10 slots, permanent paid expansions (+5, max 50). | Eternal Vault entitlement is mock-only behind Monetization (A24 release gate); storage rules tested (Completion03) |
| M12.1 | monetization | Transparent costs; Robux prices fetched at runtime (regional pricing), never hardcoded. | prices are displayPrice placeholders in mock-only products; runtime price fetch belongs to the A24 live gate |
| GC.A.8 | admission | At low CCU use an existing compatible or sparse server with meaningful NPC activity; no bots pretending to be players. | low-CCU server choice is published matchmaking (B1 / 0.6) |
| MON.5 | equipment | Purchasable selected secondary modifier shows the exact allocation, never exceeds rarity budget, and a free material route also exists. | paid selected modifiers are mock-only behind Monetization; free route is the Enchanting Table reroll (EnchantingService) |
| QOL.60 | comms | Voice uses the platform-native voice where supported and only for policy-eligible players. | same as D.CT.2 |
<!-- /gen -->

## 27. Deferred requirements

Generated: requirements the sources assign to a later update (0.47 CD01–CD15, 0.5 ENV, 0.6 multiplayer / voice, 0.65 BF balance, 0.7 SA). Nothing was deferred by Claude's choice.

<!-- gen:deferred -->
| Id | Area | Requirement | Status note |
|---|---|---|---|
| A24.2 | monetization | Real Robux products activate only after purchase/receipt, ownership and safety tests plus founder beta gate. |  |
| D.R14.12 | comms | Proximity voice in eligible areas only (~35 stud attenuation), using native Roblox voice eligibility. |  |
| D.R14.13 | comms | Optional server-wide voice only in social hubs. |  |
| D.CT.1 | admission | No production gear-score bands until full-build PvP calibration; internal QA bands T1 0–145, T2 105–185, T3 145–235, T4 185+; tier and level max enforced separately. |  |
| D.OG.3 | combat | Combat calibration (burst spell nerfs, defensive windows, rotations, TTK) before public PvP; no universal damage nerf or global cooldown without founder approval. |  |
| D.OG.4 | economy | Economy calibration of routes, drops, source/sink rates, kit replacement and high-tier insurance sensitivity before public economy/market. |  |
| M1.1 | combat | Comparable-bracket 1v1 time-to-kill target of 8–15 seconds. |  |
| M1.2 | equipment | Fully equipped T4 has 3–5x the effective strength of T1 (power proxy, not a literal damage multiplier). |  |
| M2.2 | social | Guilds/Arcane Orders (creation, hall, treasury, recruitment, guild voice) are deferred to a later update. |  |
| M2.3 | world | Seasonal environment changes and festivals are a future update. |  |
| M2.4 | housing | Additional home leisure (cooking, gardening recreation, familiar care) deferred; herb business remains. |  |
| M4.12 | economy | Income targets: criminal highest on average, police safer/more consistent, legal lower but meaningful (legal 250/650/1200/2200, police 300/750/1450/2400 g/h). |  |
| M5.22 | spells | Higher-tier spells are more powerful, expensive and situational; T1 spells stay viable in specialized builds. |  |
| M6.4 | progression | Playtime targets: T2 in 1–3 h, T4 in 20–40 h, first Ascension in 40–60 h. |  |
| M7.8 | ui | Final loot cards and reveal cinematics (0.3 provides functional reveal metadata/events only). |  |
| M7.11 | ui | Full skippable post-extraction cinematic for Legendary+ finds. |  |
| M11.6 | other | Familiars: direct purchase only, separate rarity, combat/utility abilities, one active, permanent through death/Ascension, no progression. |  |
| M11.7 | duels | Ranked PvP and tournaments come later. |  |
| M12.14 | ui | Live 3D cosmetic previews with final visuals. |  |
| M13.3 | ui | Live cinematic main-menu scene and final interface art. |  |
| GC.B.19 | watch | Bribery: explicit offer of banked gold within range, accepted atomically into escrow (gold destroyed, officer gets capped ~20% share); disabled until founder accepts and anti-collu |  |
| CC.3 | lineage | Lineage visuals: distinct humanoid silhouettes, customizable features, higher-rarity anatomy/markings/optional aura/animations. |  |
| CC.14 | other | Photo mode, puzzle dungeons, boss intros, cosmetic presets and other original-proposal ideas remain unapproved candidates. |  |
| QA.T2 | performance | Device/server budgets: 30 FPS minimum on low/mid mobile (60 target), server p95 frame ≤33 ms at 20-player event stress, no memory growth over 30–60 min. |  |
| FDL.R12.1 | other | Enchanted medieval stylized-AAA art direction with art bible, palette and modular buildings. |  |
| FDL.R12.3 | identity | Custom gear-compatible humanoid models with hair, face, skin and body customization. |  |
| FDL.R12.10 | other | Custom equipment-aware animations: sprint, blending, broom lean/mounting, casting bases, hit reactions. |  |
| FDL.R12.26 | onboarding | Short skippable first-time cinematic and animated race reveal. |  |
| FDL.R12.35 | ascension | Grand skippable Ascension cinematic. |  |
| FDL.R12.42 | other | Original orchestral music with dynamic exploration/combat/safe transitions and layered elemental/rarity/spatial SFX. |  |
| FDL.R12.36 | spells | Spectacular but readable spell VFX: visible runes/charge telegraphs, distinct high-tier effects, differentiated crit impacts. |  |
| FD42.2.b | other | The full visual overhaul (production art for characters, environments, interface) moves entirely to 0.5. |  |
| FD42.63 | other | Closed playtests progress from internal tests to 50-100 external testers. |  |
| FD42.64 | economy | Numerical values are adjusted using evidence; fundamental design changes need founder approval. |  |
| FD42.65.a | social | Guilds are deferred (not in 0.4). |  |
| FD42.65.b | other | Permanent familiars are deferred. |  |
| FD42.65.c | duels | Ranked PvP is deferred. |  |
| FD42.65.d | duels | Tournaments are deferred. |  |
| WS.9 | progression | Professions as an advancement path (alongside legal work, expeditions and Ascension). |  |
| WS.48 | economy | No guessed price table goes live; costs, drop rarity, market value, sinks and XP need calibration validation. | economy calibration is BF / 0.65 (founder register); current values are [DEFAULT] placeholders |
| WPK.4 | other | Calibration telemetry is minimized, never records chat, and uses aggregated cohorts. |  |
| README.1 | other | Production animation, visual effects and audio arrive in 0.5. |  |
| README.3 | other | Fishing gameplay is deferred (retired in 0.4). |  |
| README.4 | arrest | Prison is deferred; arrest does not send players to a prison. |  |
| INDEX.1 | economy | Reward currency, XP, cadence, cutoffs and drop weights come from the configuration owner and calibration, not catalog guesses. | calibration owner = BF / 0.65 |
| U45.10 | comms | Channel voice (VoiceChannels) stays off until real voice-eligible accounts verify Roblox eligibility rules. |  |
| U45.25 | travel | Published cross-place travel and persistence verification (B1) gates activation of flagged systems. |  |
| U45.26.a | squad | External multiplayer and published concurrency validation. |  |
| U45.26.b | performance | Physical mobile performance and device optimization. |  |
| U45.26.c | monetization | External (real-money) commerce. |  |
| U45.27 | events | Two-client escort control hand-over verification. |  |
| FD45.F02.e | market | Player-market listing of collectibles below Mythical (all-rarity collectible market). |  |
| KI.1 | equipment | Ghost Lantern / Nightshade Cloak "ghost time" traits need new effects (currently do nothing). |  |
| KI.2 | housing | Neighborhood-tier progression (price, requirement, move rules) giving players a route to Silvergrove, Mooncrest and Aetherhaven. |  |
| KI.3 | comms | Real voice eligibility (age/communication groups) on custom channel wiring. |  |
| KI.4 | squad | Real multi-client runs for channel membership, player trades and 2-20 player runs. |  |
<!-- /gen -->

## 28. Remaining risks

- **B1 / B2 not run.** Published-universe travel, real teleports, cross-server persistence under load and real multi-client multiplayer have not run. Studio simulates teleports, and MemoryStore features (hub bounties, universe announcements) use their Studio fallback.
- **Provisional balance.** Every `[DEFAULT] (0.46 autonomous design)` number (prices, rates, timings, caps) is a first value, for the founder and for 0.65 balance.
- **Placeholder art.** Houses, NPCs, enemies and effects are greybox or simple parts. Map art drops in through `ServerStorage.MapAssets`.
- **Content volume vs Studio coverage.** 220 quests and 28 event variants are checked mechanically (bindings, anchors, rewards). Only representative ones were played in Studio.
- **Mythical / Divine certificates** are automated-only: those drops are too rare to drive in Studio on demand.
- **Mobile.** Verified in the Studio device emulator, not on a physical phone.
- **Tutorial flags.** The tutorial (`Onboarding`) belongs with the gameplay profile. With `CrimePolicy` off, a Ghost cannot search in a map, so the map Loot step can only time out to "Got it". Turn both on together at release.
- **String centralization (MON.11).** All Notify and UI-label text is in `Config/Strings`. Reason strings returned by rule helpers and data display names stay inline (about 55 helpers), for the localization pass.

## 29. Explicit 0.47 readiness recommendation

**CONDITIONALLY READY.**

Technically, every in-scope 0.3 / 0.4.2 / 0.45 requirement has a final status backed by evidence, and the code base passes every automated check. 0.47 can start from this branch.

The conditions are founder actions, not engineering work:
1. Founder review and acceptance of 0.46 (this report and the autonomous-design log below), then the merge into `main`.
2. Founder review of the provisional values marked `[DEFAULT] (0.46 autonomous design)`. They are safe to ship as they are, but they are not founder decisions.
3. B1 (published travel / persistence) before any region flag is turned on outside Studio; this gate predates 0.46.

## Autonomous-design log

Under the founder's delegated creative authority (2026-12-03), Claude decided the following where the sources left the detail open. Each is marked `[DEFAULT] (0.46 autonomous design)` or "Claude 0.46" in the code, and the numbers live in config.

| Topic | Decision | Where |
|---|---|---|
| Relocation (FD46-01) | level gates 1/10/35/60; prices 6000 / 20000 / 55000 per tier entered; one receipt per target per Ascension lineage | `Config/Housing`, `Util/Relocation` |
| Mythical / Divine rates (FD46-02) | rates per source risk; bosses and event bosses give one major-source draw per eligible participant | `Config/Jackpots`, `Config/Items/Valuables` |
| Star Shard (FD46-04) | one per eligible Starfall contributor; five forge the Meteor tome | `Config/Crafting` |
| FD46-06 NPC functions | investigator cases, gate-guard checks, duel-instructor sparring | `Util/NpcDuties` |
| Provenance (M7.12) | certificate number from the uid; owner, discovery date and region; last 5 holders; names only, never user ids | `Shared/Util/Provenance` |
| Story branches (FD42.20) | every post-Prologue story *recover* quest has a legal and an ordinary-crime branch converging on one proof; Prologue quests stay legal-only (new-player safety); deliveries to public institutions are civic, with no crime path | catalog branches + `tests/Progression046.spec` |
| Treasure hunts | 3 clue sites, 60–200 studs apart, 15 min | `Util/TreasureHunt` |
| Vault expansions | +10 slots per step, 250 g + 100 g per earlier step, cap 300 | `Shared/Util/VaultRules` |
| Enemy behaviour | rank tactics, telegraph timings, hazard combos, intent icons | `Config/EnemyBehavior`, `Config/Guards` |
| NPC simulation / routes / noise | 160 / 200-stud hysteresis; route graph; spell noise mapping inside the approved 25 / 60+ | `Util/NpcSimulation`, `Util/RouteNetwork`, `Util/Noise` |
| Hub bounties | district-level rows, 90 s expiry | `Util/HubBounties` |
| Watch kit | one visible piece per rank | `Config/Watch` |
| Housing set | themes, furniture prices / sizes / sources, placement rules, businesses, Community Hall numbers, research queue level | `Config/HouseThemes`, `Furniture`, `Businesses`, `Community`, `Research` |
| Progression set | achievement counts, faction gains, identity shard costs, leaderboard formulas, Ascension trials, Grimoire chapter split and rewards | `Config/Achievements`, `Factions`, `Identity`, `Leaderboards`, `Contracts`, `Grimoire` |
| Cosmetic slots (M12.9) | wand skins and cast / impact / extract effects; three free + paid mock SKUs | `Config/Cosmetics`, `Config/Products` |
| World / arrival / camping / destructibles | arrival timings, Waygate camping beyond 90 s / 25 studs, door and window values | `Config/Arrival`, `Camping`, `Destructibles` |
| Announcements | universe-wide find announcements, 300 s cooldown | `Util/Announce` |
| Expedition / squads / trials | deploy filter, squad play limits, trial layout | `Config/Expedition`, `SquadPlay`, `Trials` |
| Small talk / dialogue / loading screen | household small talk, extra NPC lines, loading text | `Util/AmbientRoster`, `Util/NpcDialogue`, `first/LoadingScreen` |
