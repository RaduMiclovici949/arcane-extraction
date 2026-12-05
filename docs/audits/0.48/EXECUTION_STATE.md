# 0.48 execution state (volatile; the single status page for 0.48)

**CLOSED (2026-12-05, FA-0.48-04).**
- 0.48 is accepted; `integration/update-0.48` is merged into `main` and tagged `v0.48`.
- Final corrections and evidence: `docs/UPDATE_0.48.md` §B and `runtime/B16_final_acceptance.md`.
- Baseline: `docs/BASELINE_0.48.md`. Open validation: `OUTSTANDING_VALIDATION.md`.
- Nothing further runs in 0.48.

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

## Waves (all merged on integration, 2026-12-05)
| Wave | Lane | WPs / items | Merge |
|---|---|---|---|
| 1 | prologue, targeting, guide, feedback | WP01, FA-0.48-02, WP02, WP04 | a7a1efd (full suite 2225/2225) |
| 2 | discovery, world, loot, recovery | WP03 + ED-01, WP05, WP06 + ED-02, WP07 | d87bba7 (full suite 2339/2339) |
| 3 | ui, access, social, return | WP08, WP09, WP10 + ED-09, WP11 + ED-05 | 330d190, 5985ad8, 33b35ed, df4f582 |
| 4 | analytics | WP12 | final merge |
| - | parent | WP13: integration seams, HANDOFFS.md, BIBLE_COVERAGE.md, docs/UPDATE_0.48.md | this branch |

Integration seams fixed by the parent: arrest-confiscated pouch items in the run recap; Guide key O (N = menu); rarity named in item rows; SocialHub in the input registry; screen-register rows for late surfaces; welcome-back card waits behind the run recap (recap = modal sheet).

Studio: not run. The founder must click Connect in the Rojo plugin (Rojo serves this worktree on 34872); every lane's benchmark script is listed in `HANDOFFS.md`. No row is RUNTIME_VERIFIED.

## Parent duties per merge
1. Merge the lane, then run `stylua` / `selene` / `luau-lsp`, the targeted specs and `reconcile048.py`.
2. Run the full suite when the lane touched save, combat, security or shared infra (FA-0.47-14).
3. Move the lane's rows to INTEGRATED.
4. Run its Studio benchmark (Gameplay profile) and record it in `runtime/`; rows go to RUNTIME_VERIFIED only from that record.

## Founder-deferred / external (carried, not passed)
- Every 0.47 §9 row stays carried. 0.48 EXTERNAL rows are human playtests (WP12 PX08-21..40), real devices (PX06-69, PX08-35) and platform policy (PX07-38/39); they are listed in the final report and never marked passed.

## Studio benchmarks (FA-0.48-03, 2026-12-05)
Run on PC in Studio (Rojo-synced, mock saves): B01-B12 recorded in `runtime/` (8 in depth, 4 partial); B13 social not runnable (two clients). 8 defects fixed and re-run green; 31 rows RUNTIME_VERIFIED. Full suite 2510/2510. Founder acceptance report: `docs/UPDATE_0.48.md`. Merge + tag wait for the founder.
