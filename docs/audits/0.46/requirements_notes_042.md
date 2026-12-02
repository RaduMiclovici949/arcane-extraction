# req_042 notes: 0.4.2 + 0.45 requirement extraction

Source worktree: `worktrees/integration-0.46` @ 657fba4 (read only). Output: `req_042.json`, 487 rows, every quote machine-verified as an exact substring of its source file (JSON quotes checked against raw text or parsed string values). Builder scripts: `build_req.py` + `rows.py` (scratchpad).

Id conventions: FD42.n (with .a/.b splits), F01–F07 (FINAL_VERIFICATION), FR.Fxx, IC.n / IC.Fxx.n / IC.S.n, WS.n / WS.P1–P9 (peaceful activities), QOL.n, WPK.n, UD.<register id>, RH.<case id>, CL.n, README.n, INDEX.n, U45.n / U45.Dn (defects), FD45.F01–F05 (0.45 closure founder decisions, quoted from KI / U45), KI.n (0.45 follow-ups), DL.n, CAT.<file>.n (system rules encoded in catalog JSON; src "CAT"), QA46-01 (new 0.46 decision; src "QA46" = the task prompt, no repo document yet).

Scope rules applied: 0.4/0.4.2 content + QOL + 0.45 decisions = existing (approval, not implementation status). Process decisions (FD42.61/62/66/67) kept as `other`/existing. Closed external playtests (FD42.63) and B1 published-universe verification = future-other. Balance (FD42.64) and calibration telemetry (WPK.4) = future-0.65. Provisional = source says candidate/default/provisional/unset tuning or "subject to".

Superseded rows (10): FR.F07.hist→F07; IC.3→IC.4; DL.5→IC.4; DL.6→U45.13; DL.4→FD45.F01; U45.D8→FD45.F03; U45.KI05→FD45.F05.a; U45.KI06→FD45.F04.a; FD45.F04.g→QA46-01; U45.D9→QA46-01 (see conflict 3: D9's 7-day pending expiry only exists because of the pending-retry mechanism).

## Catalog enumerations (content/0.4.2/catalog)

- **Quest categories (8, 220 quests):** side 80, main 40, contract 30, merchant 20, watch 15, hand 15, hidden 12, tutorial 8
- **Objective kinds (17):** deliver 38, inspect 32, recover 24, survey 22, craft 21, repair 18, talk 14, gather 12, defeat 12, escort 12, discover 4, solve 4, extract 3, practice 1, transfer 1, restore 1, assist 1
- **Evidence sources (25 types, 259 predicates):** handoff.commit 43, inspection.confirm 38, survey.record 38, craft.complete 23, quest_item.acquire 21, fixture.restore 18, gather.commit 12, encounter.participation 12, escort.arrive 12, dialogue.choice_commit 12, puzzle.step_commit 7, quest_branch.commit 5, discovery.reveal 4, expedition.settle 3, onboarding.dummy_hit 1, inventory.transfer 1, equipment.compare 1, marker.place 1, marker.clear 1, loadout.equip 1, watch.qualify 1, market.sale_settle 1, order.settle 1, job.claim 1, event.contribution_settle 1
- **Reward policy values (3):** first completion 189, repeatable board budget 30, one-time onboarding completion grant 1
- **Claim scopes (2):** character 190, character_offer 30
- **Progress rewards (4):** wizard XP 170, trade reputation 20, Watch reputation 15, Hollow Hand reputation 15
- **Credit modes (2):** individual 177, eligible present squad participants with accepted step 43
- **Replay modes (2):** Journal review 180, Review journal; replay flagged scenes for zero economy rewards 40
- **Recovery modes (5):** Resume the active step at the authorized location or board. 133, Reissue an untradeable quest token at giver once prior token is invalidated; restart the unfinished step. 62, Keep accepted quest; retry on next eligible live spawn. 12, Authorized route steward restarts at last approved checkpoint after failure. 12, Keep the clue and active step across reconnects and missed windows. Show the next reachable window. Preserve committed legal dust credit. 1
- **Activation sources (5):** eligible_provider 176, issued_board_offer 30, discovery_or_continuation 12, auto_arm_in_tavern_after_free_kit 1, auto_arm_when_ready 1
- **Aggregate / branch rules:** all_distinct 215, ordered_all 5; none 215, one_authorized_branch_proof 5
- **Story sections:** Hollowmere 8, Silverport 8, Moonspire 8, Astral Dominion 8, Prologue 4, Ascension Epilogue 4
- **Quests by region:** H 60, S 51, M 48, A 48, T 13
- **NPC roles: 94 distinct roles over 101 NPCs** (T 13, H/S/M/A 22 each). Repeated: property clerk 4, facility keeper 4, registrar 2. All roles: Black Market trader, Exchange clerk, Watch archivist, Watch commander, alchemist, anchor keeper, anchor smith, archaeologist, archivist, assayer, astronomer, auditor, baker, blacksmith, bookbinder, bridge guide, case clerk, cataloguer, chapel keeper, conservator, cooper, copyist, courier, criminal contact, curator, dean, dockmaster, duel instructor, estate steward, expedition coordinator, facility keeper, farmer, ferrier, foundry tester, gardener, gate examiner, gate guard, gate steward, glazier, gravedigger, healer, herbalist, housekeeper, innkeeper, investigator, jeweler, lamplighter, lens maker, librarian, line tender, lock keeper, lock tender, lumber merchant, market patrol, mayor, mediator, merchant, miller, mirror surveyor, moorings runner, noble, palace attendant, palace courier, patrol lead, patrol supervisor, petition clerk, pilot, proctor, property agent, property clerk, record keeper, reflection tender, registrar, relay keeper, rescuer, researcher, rigger, salvage broker, scribe, seed keeper, signal keeper, surveyor, tailor, tavern keeper, technician, trail guide, traveling merchant, tunnel guide, vault keeper, wandmaker, weather reader, weighmaster, witch, wright
- **NPC schedule profiles (9):** office 24, trade 20, scholar 12, transport 11, care 10, watch 8, field 7, night 5, hospitality 4; activities (5): rest 202, work 202, socialize 202, travel 101, return 101
- **NPC fallback:** provider server_staffed_intake 101; acts offer/reissue/turn_in/service_redirect 100, quest_offer/quest_reissue/quest_turn_in 1
- **Service providers (90):** kinds public 45, restricted 45; implementation: server staffed desk or transaction/escrow endpoint 90; 45 sites (TAVERN, 40 districts, 4 HOME) x {public-intake, sealed-intake}; runtimeBinding all pending
- **Events (14; 7 minor, 7 major; 28 variants; 12 ordinary with personalSettlement, EV11/EV14 encounter-scoped):**
  - EV1 Arcane Storm (minor): H=Bramble Squall @H.D09; M=Snowline Static @M.D10
  - EV2 Merchant Caravan (minor): H=Dry Run @H.D03; S=High Water @S.D01
  - EV3 Starfall (minor): H=Meadow Fall @H.D03; A=Anchor Fall @A.D10
  - EV4 Wandering Witch (minor): H=Mire Cure @H.D09; M=Frost Ink @M.D04
  - EV5 Lost Expedition (minor): S=Lowwater Team @S.D07; M=Snow Survey @M.D04
  - EV6 Fairy Migration (minor): H=Wax Wings @H.D07; A=Filament Flock @A.D03
  - EV7 Smuggler Arrival (minor): S=Lowwater Broker @S.D07; A=Berth Broker @A.D10
  - EV8 Crimson Moon (major): H=Bramble Watch @H.D09; M=Errata Night @M.D01
  - EV9 Treasury Transfer (major): S=Bonded Run @S.D03; A=Crown Reserve @A.D06
  - EV10 Goblin Invasion (major): H=Mill Muster @H.D04; S=Wharf Muster @S.D03
  - EV11 Relic Awakening (major): M=Slate Warden @M.D08; A=Filament Warden @A.D09
  - EV12 Arcane Rift (major): M=Snowline Split @M.D10; A=Horizon Split @A.D08
  - EV13 Royal Visit (major): S=Canal Procession @S.D05; A=Petition Walk @A.D02
  - EV14 The Hollow King (major): H=Crypt Muster @H.D08; M=Snowline Echo @M.D09
- **Event bosses (4):** EB.EV11.M Slate Warden, EB.EV11.A Filament Warden, EB.EV14.H The Hollow King (Crypt Muster), EB.EV14.M Snowline Echo
- **Permanent bosses (8):** H.B1 Bellkeeper Under the Weir (H.D07), H.B2 The Blackstone Hound (H.D10), S.B1 The Bell Diver (S.D05), S.B2 The Exchequer Golem (S.D04), M.B1 The Errata Choir (M.D07), M.B2 Relay Custodian (M.D10), A.B1 The Crown's Proxy (A.D06), A.B2 Keeper of Last Anchorage (A.D10)
- **Secrets (20):** H.X1 The Bell Beneath Hollowmere, H.X2 The Roof That Floats, H.X3 A Field without Crows, H.X4 The Widow's Boundary, H.X5 Dinner for Nobody, S.X1 The Stair beneath the Stair, S.X2 The Coin That Weighed Less, S.X3 The Lamp with No Water, S.X4 The Unpaid Ferry, S.X5 Berth Zero, M.X1 The Missing Shelf, M.X2 A Room Measured Twice, M.X3 The Star under Snow, M.X4 The North Lock's Other Name, M.X5 Four Lines in Winter, A.X1 The Seat without a Seal, A.X2 Garden with Four Roots, A.X3 The Bridge behind the Face, A.X4 The Public Key, A.X5 Where a Rope Ends
- **Enemy tactical roles (8 x 4 regions = 32):** ambush 4, patrol 4, pressure 4, caster 4, armor 4, control 4, flee 4, elite 4
- **Regions (4):** H Hollowmere L1 (H.HOME Willowbrook), S Silverport L10 (S.HOME Silvergrove), M Moonspire L35 (M.HOME Mooncrest), A Astral Dominion L60 (A.HOME Aetherhaven); admission = level + "configured accepted 0.3 gear range"; entries D01 + D05 per region; 10 districts each (40), each with public desk / work bay / shelter sites.
- **Containers (630):** access public 120, permit or public commission 200, guarded 160, restricted 150; cooldownKey standard 260, guarded 250, public 120; reuseBaseline true 58 (Hollowmere aliases) / false 572.
- **Gates (28):** 20 permanent (5/region, "always available subject to standing extraction eligibility"), 8 temporary (2/region, event-window gates with closeOn event_closed / event_reset / route_hazard, permanent fallback, requiresSafeLane); H.G6 Old Oak Shrine also carries a pendingG0 legacy window (open 120 s every 360 s). All gates `standardChannelSeconds` 8.
- **Loot pools (16):** 4 per region, each = one local item + "accepted ordinary tier pool".
- **Local items (16):** per region a trade collectible (Uncommon), graded crafting material (Uncommon), repair ingredient (Common), documented survey sample (Rare) — rarities are candidates.
- **Quest encounters (5):** QE.SIDE.038, QE.SIDE.054, QE.SIDE.078, QE.CONTRACT.011, QE.CONTRACT.025.
- **Neighborhood services (all 4):** Arrival {signs, safe Return to Tavern}; Property Row {searchable directory, visiting controls, construction preview, public showcase}; Community Hall {noticeboard, business collect-all, crafting/research overview, + 2 regional fixtures: Willow drying rack / Apprentice furnishing trial (H), Shared gasket bench / Merchant stock board (S), Cold binding station / Research reading room (M), Anchor brass sample bench / Public charter gallery (A)}. Lots: visitor access sample, available lot, occupied showcase, owner facility fixture.
- **Anchors (1,241, all runtimeBinding "pending"):** quest_target 259, objective 220, home/work/leisure 101 each, quest_handoff 88, puzzle 60, shelter/boundary/public_intake/sealed_intake/route 45 each, quest_escort 36, quest_dialogue 14, event_phase 12, quest_branch 10, event_control 10, event_recovery 4.
- **Historical migration:** 12 quest records (11 preserve, FishingForDinner→RiverDelivery), 58 container records (all `pendingG0` in the archive; bound in runtime `Config/IdCrosswalk` v3 by 0.45), 5 gate records (North Gate→H.G1, Mill Dock→H.G3, Old Oak Shrine→H.G6, Harbor Boat and Sewer Outfall with no target).
- **Final rules:** F01 proof (10 proof fields, claimKey MAIN.038.completion), F04 A.eclipse at A.D09 (clue SIDE.079.eclipseClue via A.N19 or A.D09 public intake), F05 board (3/5/5/1, tiers Apprentice–Archmage, candidate 50 × tier), F07 (8 s, supersedes 5 s).

## Conflicts between sources (ranked)

1. **Secret award scope.** catalog secrets.json / IC "Quest receipts" use **character-scoped** claim keys (`scope: character`); KI-045-06 / FD45 F04 says secret discoveries are **once-per-account** Grimoire/Atlas awards to the stash. Rows IC.21 and FD45.F04.c disagree on character vs account.
2. **Disconnected / ended-run event rewards.** IC F03 settles "including eligible disconnected players" and IC F02 "resumes a pending grant" on reconnect; FD45 F04 forfeits the item when the earning run ended before settlement. Personal-claim semantics of 0.4.2 are now bag-at-risk.
3. **QA46-01 overflow ground drop vs 0.45 behavior.** KI-045-06 and the U45 closure review ("a full bag waits instead of dropping"; claim fails without spending the receipt; pending retried every minute; D9 7-day expiry) are superseded. Open: whether QA46-01 also covers ordinary container loot with a full bag, and it overrides QOL "First collector controls the item" (QOL.57) for reserved drops; reservation lifetime / what happens on recipient death is unspecified.
4. **Neighborhood completeness.** FD42.5 ("All four neighborhoods fully functional") and WPK.6 (every neighborhood service reachable) vs KI-045-08: Silvergrove, Mooncrest, Aetherhaven have no player route; tier progression deferred to "0.47" in KI while the user memory says neighborhood progression is a 0.46 investigation.
5. **Boss respawn vs instance claims.** F02/IC.F02.5 ("a genuine new spawn uses a new encounter instance") + FD45 F03 per-server in-memory 30-min timer: server hop / restart yields a fresh spawn and reward (KI-045-07). U45.D8 global default was replaced by per-boss config.
6. **Old Oak Shrine cadence.** CL / historical_migration: legacy gate opens 120 s every 360 s; regions.json makes H.G6 an EV8 event gate; UD WP4-01 "conflict to reconcile" (event window additive, cannot remove legacy cadence). Also the 5+2 gate plan vs retained Harbor Boat / Sewer Outfall (Studio shows 9 Hollowmere gates: 7 + 2 legacy aliases).
7. **Trade of regional collectibles.** items.json says local collectibles (Uncommon Flood Bell, Tideglass, Frost Ink, Aether Filament) are for "trade or Grimoire" and WS names the Grand Exchange as the public player market, but FD45 F02 refuses market listing / direct offers of ordinary valuables (only Mythical/Divine listable); all-rarity collectible market is 0.7 scope.
8. **0.7-scoped systems already referenced in 0.4.2.** WS lore lists "professions" as an advancement path; merchant quests / EV2 / contracts use paid orders, buyer receipts, `order.settle`, `job.claim` (NPC customer orders); FD42.57 / QOL business collect-all assumes owned businesses (commercial plots are 0.7). Scoped as existing where they are quest/0.3 mechanics, WS.9 professions as future-0.7.
9. **Stale Ghost-timer text.** DECISION_LOG still says the built 180 s timer is "not changed by 0.45"; UPDATE_0.45 R4.5 says Studio confirmed it; C-F01 / KI-045-01 say it was removed. Ghost Lantern / Nightshade `ghostTime` trait now has no effect (KI.1, 0.47).
10. **Squad credit vs event credit.** quests.json credits "eligible present squad participants with accepted step" (43 quests, FD42.23) while IC F03 says "squad membership ... confer[s] no credit" for events. Consistent if scoped (quest vs event), but quest objectives that are event actions (CONTRACT.026/029, EV2 delivery) need a single rule.

Other noted inconsistencies: U45 final handoff says `main = f34e9d2 untouched` while git main is 657fba4 (0.45 accepted) — repo-status only; INDEX says "80 expedition residents ... eight neighborhood service roles" while npcs.json homes all 88 non-Tavern NPCs in regions (22 each, incl. 4 property clerks + 4 facility keepers); FINAL_VERIFICATION's paid reroll path vs DL "Daily and Weekly only" (consistent, Grand/Career never reroll); the archive `historical_migration.json` still marks the 58 aliases `pendingG0` by design (runtime binding lives in Config/IdCrosswalk); U45 notes pre-F02 market listings are not re-checked on purchase (Market flag off).

## Missing referenced documents

- `content/0.4.2/references/Arcane_Extraction_0.3_FINAL_HANDOFF.zip` (embedded 0.3 archive) — not in the worktree (a copy exists outside the repo in `arcane extraction/reference-archives/`; not read).
- `source_reference/src/shared/Config/Layouts/Hollowmere.luau`, `source_reference/.../Quests.luau`, `balance/FINAL_BALANCE_AND_ECONOMY.md` (UD G0-02) — archive paths, absent.
- 0.3 v1.1 governing docs: `APPROVED_DEFAULTS_A01_A24.md`, `specifications/GAMEPLAY_CONTRACTS.md` ("GC §B", source of "No neutral timer"), `FINAL_DECISIONS.md`, `design/MASTER_DESIGN.md` — not in the repo (zip only).
- Codex Pre045 handoffs (02_REPOSITORY_AUDIT, 04_DOCUMENTATION_AUDIT, 05_PRE045_READINESS, 06_POST045_CONSOLIDATION_PLAN, 08_CLAUDE_PRE045_HANDOFF) — outside the repo (`arcane extraction/Arcane_Extraction_Codex_Pre045_Handoff/`), not read.
- The separate "full 0.45 execution prompt" — never received (UPDATE_0.45.md).
- Original 67-decision approval messages (UD G0-04 source gap).
- QA46-01 — exists only in this task's prompt; no DECISION_LOG / KNOWN_ISSUES entry yet.
- Present but not in the source list (not mined): `content/0.4.2/BASELINE.md`, `CODEX_REVIEW.md`, `AUDIT_REPORT.md`, `CHANGELOG.md`, `docs/coordination/v1/runtime.md`, `docs/DESIGN.md` §0 (holds the fuller FD45 wording).

## Could not scope cleanly / judgment calls

- FD42.59 / QOL.65 housing presets: approved only "if compatible with existing housing architecture"; scoped existing + provisional; implementation status unknown.
- FD42.63 closed external playtests: scoped future-other (roadmap puts Closed Alpha after 0.6); could be future-0.6.
- U45.D9 (pending activity 7-day expiry) marked superseded by QA46-01; if pending records are still used for server-died-before-settling, it stays existing.
- FD45.F02.e (all-rarity collectible market, future-0.7) is inferred from the F02 listing rule plus the task's 0.7 scope list; no source names it.
- FD45.F03 30 min is "provisional for 0.47 balance" — scoped existing + provisional rather than future-0.47.
- WS.P1–P9 peaceful activities: areas chosen per activity (quests / exploration / events).
- Generic process text (WPK exit evidence, RH tooling commands, CL validator instructions) intentionally not turned into rows.
- Arrest, death, downed, Ghost protection and combat core rules are mostly defined in 0.3 docs outside this source set, so those areas have few rows here.
