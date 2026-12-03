# 0.47 startup preflight (EX01) — recorded once, 2026-12-03

| Check | Result |
|---|---|
| Accepted checkpoint | `b7544cb84af989a19763d5b2eb5d4bf86bbd6f8f` = `main` = tag `v0.46` (founder-accepted 2026-12-03, `docs/UPDATE_0.46.md`, `docs/BASELINE_0.46/`) |
| Worktree / branch | `worktrees/integration-0.47`, branch `integration/update-0.47` created from b7544cb; clean at start (main checkout's local `.serena/project.yml` + `error.log` noise untouched) |
| `Planning/Baseline_0.46/verify_pinned_baseline.py --repo <worktree>` | `PINNED BASELINE PASS` (tag match, ancestry, every pinned source blob, not dirty) |
| `rojo build default.project.json` | built, exit 0 |
| `tools/check.ps1` (StyLua, Selene, luau-lsp strict, Lune) | all passed; **808 passed, 0 failed** |
| Audit registers | `docs/audits/0.46/` (984 requirements, 0 gaps) — reused, not re-audited |
| Crosswalk | Bible `Planning/Baseline_0.46/047_Obligation_Crosswalk.csv`, `Entity_Reconciliation.csv`, `Design_Reconciliation_Register.csv` (35 rules) — active, used as delivered |
| Founder authorization | 0.47 Master Bible (accepted-baseline edition, 3 Dec 2026) + founder instruction to begin Chapter A and run A–H autonomously; no merge to main, no publish, no production flags, no 0.48 |
| Preserved regression evidence | the 808-test suite stays the floor; every chapter re-runs it |
| Remaining scope / conflicts | none blocking. Bible candidate numbers that differ from accepted runtime tuning (e.g. Fireball 22 vs runtime 25) follow A03: runtime baseline wins |

Bible archive: `Downloads/Arcane_Extraction_047_Master_Bible_BASELINE_RECONCILED.zip` (extracted to a session scratchpad; re-extract after a reset).
