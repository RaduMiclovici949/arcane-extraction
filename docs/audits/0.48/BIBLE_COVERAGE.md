# 0.48 Master Bible coverage and omission audit (PX08-59)

Every one of the Bible's 42 deliverable sections is mapped to where 0.48 realizes it. The requirement-level evidence lives in `status/*.json`: 540 rows, generated into `RECONCILIATION_TABLES.md` by `tools/audit/reconcile048.py`, which must print "clean". Future-version obligations are in `HANDOFFS.md` (`tools/audit/handoff048.py`). "Input" marks a research or reference section that shapes decisions and has no runtime deliverable of its own. This audit is a desk mapping, not acceptance (PX08-58).

## 1. Section map

| § | Section | Realized by | Evidence |
|---|---|---|---|
| 01 | Executive player-experience strategy | FA-0.48-01, ED-0.48-01..11, all WPs | `FOUNDER_DECISIONS.md`, `status/DECISIONS.json` |
| 02 | External research archive | Input (carried unchanged; §42 notes it is not certified) | - |
| 03 | Roblox competitor benchmarking | Input | - |
| 04 | Non-Roblox transferable design research | Input | - |
| 05 | Public statistics and evidence register | Input; no public statistic is claimed as a 0.48 result (PX08-60) | `PLAYTEST_KIT.md` |
| 06 | Player psychology research | Input; ethics rules in WP11 | `RETURN.md` |
| 07 | Audience and persona definitions | WP12 persona sheets and cohorts | `PLAYTEST_KIT.md`, `Config/Analytics048` |
| 08 | First 60 seconds | WP01 protected prologue | `PROLOGUE.md`, `tests/Prologue048` |
| 09 | First five minutes | WP01 (wand trial, Ward lesson, Path card) | `PROLOGUE.md` |
| 10 | First session | WP01 + WP02 + the WP12 onboarding funnel | `GUIDE.md`, `ANALYTICS.md` |
| 11 | Post-tutorial direction | WP02 Adventure Guide | `GUIDE.md`, `tests/Guide048` |
| 12 | Progressive feature exposure | WP03 | `DISCOVERY.md`, `tests/Discovery048` |
| 13 | Cognitive load and overwhelm register | WP03 §13 register + WP08 notice budget | `DISCOVERY.md`, `UI.md` |
| 14 | Gameplay fun audit | WP04 + WP05 (PX03 fun-opportunity rows) | `FEEDBACK.md`, `WORLD.md` |
| 15 | Humor and NPC personality | WP05 NPC lines | `WORLD.md`, `Config/NpcLines048` |
| 16 | Magical wonder and environmental interaction | WP05 world reactions and props | `WORLD.md` |
| 17 | Memorable moments | WP05 world moments + WP06 ceremonies | `Config/WorldMoments048`, `LOOT.md` |
| 18 | Game feel and feedback | WP04 | `FEEDBACK.md`, `tests/Feedback048` |
| 19 | Loot excitement and collection | WP06 + ED-0.48-02 | `LOOT.md`, `tests/Loot048` |
| 20 | Goal hierarchy and motivation | WP02 | `GUIDE.md` |
| 21 | Failure and recovery | WP07 | `RECOVERY.md`, `tests/Recovery048` |
| 22 | Pacing and friction | WP07 + WP05 route density | `RECOVERY.md`, `WORLD.md` §6 |
| 23 | Interface information hierarchy | WP08 + the 138-surface register | `UI.md`, `SCREENS.md` |
| 24 | Mobile and accessibility | WP09 + FA-0.48-02 adaptive targeting | `ACCESS.md`, `TARGETING.md` |
| 25 | Social experience | WP10 + ED-0.48-09 | `SOCIAL.md`, `tests/Social048` |
| 26 | Identity and emotional attachment | WP08 identity-before-stats, WP10 player stories | `UI.md`, `SOCIAL.md` |
| 27 | Returning player experience | WP11 + ED-0.48-05 | `RETURN.md`, `tests/Return048` |
| 28 | Ethical engagement and retention | WP11 ethics audit + WP10 safety | `RETURN.md`, `SOCIAL.md` |
| 29 | Persona journey maps | 12 manual test sheets | `PLAYTEST_KIT.md` |
| 30 | Personalized activity recommendation | WP02 Guide sources and ranking | `GUIDE.md` |
| 31 | Fun opportunity register (100) | PX03-001..100 rows in WP04 / WP05 / WP10 | `status/WP04.json`, `WP05.json`, `WP10.json` |
| 32 | Player-experience analytics plan | WP12 | `ANALYTICS.md`, `tests/Analytics048` |
| 33 | Playtesting program | WP12 external kit (no in-game survey) | `PLAYTEST_KIT.md` |
| 34 | Founder-approved decision register | 520 requirement rows + ED / FA rows | `status/*.json`, `RECONCILIATION_TABLES.md` |
| 35 | Technical implementation requirements | WP00 contracts (owners, save v34, flags, Net, strings) | `CONTRACTS.md` |
| 36 | 0.5 artistic production | Handoff | `HANDOFFS.md` §0.5 |
| 37 | 0.6 device and multiplayer validation | Handoff + real-device plan | `HANDOFFS.md` §0.6, `ACCESS.md` §6 |
| 38 | 0.65 balancing and refinement | Handoff + `[DEFAULT]` inventory | `HANDOFFS.md` §0.65 |
| 39 | Acceptance criteria and testing matrix | Status register + lane tests + Studio benchmark scripts | `status/*.json`, `runtime/` |
| 40 | Claude implementation handoff | Lane brief and execution state | `AGENT_BRIEF_048.md`, `EXECUTION_STATE.md` |
| 41 | Dependency and version boundaries | Flags off in Release (ED-0.48-10), wave order, handoffs | `CONTRACTS.md`, `tests/Release047H` |
| 42 | Final omission and consistency audit | This file + `reconcile048.py` | below |

## 2. Omission and consistency checks

- **Requirements:** every one of the 520 requirement ids has a status row. `reconcile048.py` exits 1 on a missing, unknown or duplicate id.
- **GDE trace:** 132 rows: 128 active, 4 inactive. Inactive rows get an exclusion check only.
- **Catalogues:** all 65 active catalogue files are bound to a 0.47 generator or audit; 3 bind through a crosswalk and Social_Activities is authorized-N/A.
- **Removed scope stays removed** (`Registers/Removed_scope.csv`). No row gets a PASS for the exclusion itself; the checks are tests:
  - micro-dungeons: none (0.47 crosswalk);
  - standalone minigames (GDE-M03): `tests/Social048`;
  - permanent companions and the sanctuary: `tests/World048`, `tests/Loot048`;
  - no in-game survey: `PLAYTEST_KIT.md` is external.
- **Essential Tavern services:** the 12 essential NPCs stay at their workstations with service open at every hour (`tests/World048`).
- **Opening:** the prologue is protected and can be skipped with two taps (pays nothing; the keepsake becomes an opt-in catch-up, ED-0.48-05; `PROLOGUE.md`). It adds no admission gate, so the 0.47 free routes before ordinary admission are unchanged (§42; runtime check in the Prologue benchmark).
- **Release boundary:** every 0.48 system is behind a `*048` flag that is off in Release. Two exceptions are documented:
  - ED-0.48-01, the Grimoire live denominator;
  - ED-0.48-02, the replacement tome quote.

  Both are decided fixes to inherited player-facing defects (`FOUNDER_DECISIONS.md`).
- **No live commerce, publishing, production flag activation or profile reset.**
- **Contradictions resolved by authority order** (FA-0.48-02 over the Bible on targeting; FA-0.47-09 fishing retired; FA-0.47-08 art in 0.5):
  - PX03-067 is excluded because fishing is retired;
  - PX03-028 and PX04-07 are excluded as conditional on systems that don't exist;
  - PX04-39's display pieces are deferred to 0.5.
- **Escalations for the founder** (PX08-56): the material items are listed in `docs/UPDATE_0.48.md` §"Founder review"; nothing material was decided silently.
