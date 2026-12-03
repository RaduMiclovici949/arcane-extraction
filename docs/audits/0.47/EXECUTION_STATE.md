# 0.47 execution state (read first after a context reset)

Branch `integration/update-0.47`, worktree `Documents/ChatGPT/arcane extraction/worktrees/integration-0.47`. Rojo serves from this worktree.
Checks: `powershell -File tools/check.ps1 -ToolDir "<root>/shared-toolchain"` with `$env:TEMP` = shared-toolchain. Baseline 808/808.

## Chapter status
| Ch | Status | Notes |
|---|---|---|
| A | IN PROGRESS | engine extension for 66 new spells; school starter route; public school study |
| B–H | not started | |

## Chapter A decisions (autonomous design, [DEFAULT] 0.47)
- Runtime tuning of the 62 inherited spells is kept (A03); new spells use catalogue numbers adapted to the engine.
- Marks are statuses with a source: Shadow `Mark` (existing), Fire `Coalbrand`, Light `Radiance`. Generic consumption by element is on the status (`consumedBy`); spell-specific consumption via `consumeMark`.
- Shaped telegraphs: `Shared/Util/SpellPatterns` (Circle/Ring/Sector/Line, rotating spokes, alternating lanes), same geometry on server hits and client markers.

## Open seams (declared in A, closed later)
- (filled as declared)
