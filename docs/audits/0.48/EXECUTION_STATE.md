# 0.48 execution state (volatile; the single status page for 0.48)

Branch: `integration/update-0.48` (worktree `worktrees/integration-0.48`), based on `main` = `v0.47` `07373bf`.
Bible: `reference-archives/bible048/Arcane_Extraction_048_Master_Bible` (with the original ZIP next to it).
Decisions: `FOUNDER_DECISIONS.md`. Contracts: `CONTRACTS.md`. Lane rules: `AGENT_BRIEF_048.md`.
Status register: `status/*.json` → `tools/audit/reconcile048.py` → `RECONCILIATION_TABLES.md`.

## Gates (Registers/Milestone_gates_10.csv)
| Gate | State |
|---|---|
| PX-G0 Entry | MET: v0.47 `07373bf` accepted (FA-0.47-17), closure report `docs/UPDATE_0.47.md`, founder authorization FA-0.48-01 |
| PX-G1 Architecture | WP00 contracts committed; independent review pending |
| PX-G2..G9 | NOT EXECUTED |

## WP00 (done on integration)
- Save **v34**: `Settings.Layout` plus the `Experience` block (Discovery / Guide / Favorites / Return); a migration step, SaveGuard records, `REQUIRED_SINCE`, the v34 fixture, and the shape / history pins.
- `Features.Version` **41**: 13 flags `*048` (Release off, Gameplay on).
- `Config/Strings048/<Lane>` merged text; Net lane markers.
- `Shared/Util/NoticeRules` + NotifyController queue (Ui048), with tests in `NoticeRules048`.
- Reconciliation: 132 GDE rows (128 active / 4 inactive), 65 of 65 catalogue files bound to a 0.47 module or generator, and 520 + 20 status rows (`reconcile048.py` clean).
- Full suite on the WP00 tree: 2100 passed and 4 failed. All 4 were save-history pins for v34; they were fixed and re-run green in the targeted specs.

## Waves (dependency order, Registers/Work_packages_14.csv)
| Wave | Lane (branch `feature/0.48-<lane>`) | WPs / items | State |
|---|---|---|---|
| 1 | prologue | WP01 + ED-0.48-03..08 (OB-H-16..21) | launched |
| 1 | targeting | FA-0.48-02 + WP09 combat input PX06-01..10, 16, 19 | launched |
| 1 | guide | WP02 (Adventure Guide, goals) | launched |
| 1 | feedback | WP04 (spell / encounter / event / hazard / flight / profession / extraction feedback) | launched |
| 2 | discovery | WP03 + ED-0.48-01 (Grimoire live denominator) | waits for wave 1 merge |
| 2 | world | WP05 (NPC lines, magical world) | waits |
| 2 | loot | WP06 + ED-0.48-02 (replacement quote) | waits |
| 2 | recovery | WP07 | waits |
| 3 | ui | WP08 (menu groups, HUD, screen register) | waits |
| 3 | access | WP09 remainder (touch layout, accessibility settings) | waits |
| 3 | social | WP10 + ED-0.48-09 | waits |
| 3 | return | WP11 + ED-0.48-05 recap entry | waits |
| 4 | analytics | WP12 | waits |
| 4 | parent | WP13 integration, Studio benchmarks, handoffs, final report | - |

## Parent duties per merge
1. Merge the lane, then run `stylua` / `selene` / `luau-lsp`, the targeted specs and `reconcile048.py`.
2. Run the full suite when the lane touched save, combat, security or shared infra (FA-0.47-14).
3. Move the lane's rows to INTEGRATED.
4. Run its Studio benchmark (Gameplay profile) and record it in `runtime/`; rows go to RUNTIME_VERIFIED only from that record.

## Founder-deferred / external (carried, not passed)
- Every 0.47 §9 row stays carried. 0.48 EXTERNAL rows are human playtests (WP12 PX08-21..40), real devices (PX06-69, PX08-35) and platform policy (PX07-38/39); they are listed in the final report and never marked passed.
