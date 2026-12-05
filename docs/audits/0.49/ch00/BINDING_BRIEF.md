# CH00 source-binding brief (shared by the six chapter agents)

Repo (read-only for you except your two output files): `C:/Users/radum/Documents/ChatGPT/arcane extraction/worktrees/integration-0.49` = tag `v0.48` (accepted 0.48 game). Read its `CLAUDE.md` "Codebase reference" first: it names every service, config and util, so use it to find code instead of broad reading.

Bible (0.49 design, read-only): `C:/Users/radum/Documents/ChatGPT/arcane extraction/reference-archives/049_bible_R4/Arcane_Extraction_049_Master_Bible/`
- decision text: `docs/audits/0.49/registers/decision_register.csv` in the repo (columns id, title, binding_direction, acceptance, scope)
- loop text: `docs/audits/0.49/registers/loop_register.csv` in the repo
- your chapter: `implementation/CHxx_*.md` in the Bible (read only the sections for your IDs; the EN specs are under "Operative final enjoyment specifications").

## Task
For each decision ID and loop ID assigned to you, find what the ACTUAL game at v0.48 already does for it and classify it. You are binding design to source, not designing and not coding.

Write two CSV files (UTF-8, comma, quote fields containing commas), **appending rows as you go (every 5 IDs at most)** so partial work survives:
1. `docs/audits/0.49/ch00/<WP>_decisions.csv` header:
   `id,disposition,actual_source,actual_ids,evidence,deficiency_to_check,blocker,notes`
2. `docs/audits/0.49/ch00/<WP>_loops.csv` header:
   `loop_id,disposition,actual_source,actual_ids,evidence,deficiency_to_check,blocker,notes`

Columns:
- `disposition` one of: `SATISFIED` (existing behavior meets the binding direction; verify in play), `PARTIAL` (exists, gap named), `MISSING` (no implementation of the binding outcome), `PROTOTYPE` (Bible says bounded prototype), `FUTURE` (Bible scope 0.5/0.6/0.7), `REJECTED` (EN04 only), `BLOCKED` (essential rule absent from both repo and Bible; name it).
- `actual_source`: repo paths of the owning service/config/util (space separated, max ~5).
- `actual_ids`: stable content ids or counts actually in config (e.g. `Config/Spells: 62 spells`, `Config/Quests047: 180`). Count with grep/Lune-free means (e.g. `grep -c`); never guess a number.
- `evidence`: existing tests (`tests/X.spec.luau`) and runtime records (`docs/audits/0.4x/runtime/...`) that cover it.
- `deficiency_to_check`: one short line: the concrete player-experience weakness to verify in baseline Studio play (what the player sees/does that may be shallow, confusing, chore-like). This is a hypothesis, label it as such; do not claim enjoyment either way.
- `blocker`: only real missing rules/sources.
- Feature flags: say whether the behavior is behind a flag that is off in Release (`Config/Features`; Gameplay profile has the 0.47/0.48 flags on).

## Rules
- Budget: aim for under ~120k tokens total. Use Grep/Glob and read file headers (first ~40 lines: each service header states what it owns) or specific functions; do not read whole large files or configs end to end.
- Never invent ids, counts, tests or results. If unsure, say `unverified` in notes.
- Do not edit any other file. Do not run Studio, rojo or git commands that change state.
- Final message: <= 120 words: counts per disposition, the 3-5 most important deficiencies/blockers, file paths written.
