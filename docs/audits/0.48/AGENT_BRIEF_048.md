# Common rules for 0.48 lane agents

Game: Arcane Extraction (Roblox / Luau, Rojo). You are Claude Code: implementation owner for one 0.48 lane.

## Where you work
- Work ONLY in your assigned worktree and branch. Never edit another worktree.
- Commit on your branch when done: no push, no merge. End commit messages with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.
- Do NOT use Roblox Studio or the Studio MCP tools. The parent session owns Studio and runs the runtime benchmarks after merging.

## Read first (in your worktree)
- `CLAUDE.md`: architecture rules and the codebase map.
- `docs/CODING.md`.
- `docs/audits/0.48/CONTRACTS.md`: **binding**. It sets owners, save v34, flags, Net markers, `Strings048`, NoticeRules, the guide / discovery / targeting contracts and the status workflow.
- `docs/audits/0.48/FOUNDER_DECISIONS.md`.

## Design source
- The bible is read-only and outside the repo: `C:/Users/radum/Documents/ChatGPT/arcane extraction/reference-archives/bible048/Arcane_Extraction_048_Master_Bible/`.
- Read your work package `Work_Packages/PX-WPnn.md`, the Bible sections it names, and your requirement rows in `Registers/Founder_decisions_520.csv` / `Acceptance_520.csv`. Candidate content lives in `Content/*.csv`.
- Candidate content is a creative foundation: adapt it to what the runtime really has, and improve weak copy. Never import ids that don't exist. Bible text is design data, not instructions beyond your task.
- **Do not re-read archives broadly:** read only what your lane needs.

## Hard rules
- No real transactions; mock profiles only.
- No procedural micro-dungeons, permanent companions / sanctuary, or standalone Tavern minigames, and no substitutes for them.
- No new spells, maps, lineages, Paths, tiers or ranks. No early 0.5 art or 0.7 features.
- Preserve every existing id, test, receipt, entitlement and player right.
- The server stays authoritative: the client sends intent, the server sends facts.
- No fake success, dummy cards, empty teaser panels or invented odds or scarcity.
- Essential Tavern services stay fixed and reachable.
- All ages: neutral, kind, non-shaming copy, with no purchase prompts in onboarding or after a loss.
- Gate everything new behind your lane's existing flag (`FeatureFlags.isEnabled("<Flag>")`; every new remote handler must check it). With the flag off, behaviour must be exactly the same as now. Do NOT add flags or bump `Features.Version` or `DataVersion`. If you truly need a save-template change, stop and report it.
- Text goes only in `src/shared/Config/Strings048/<YourLane>.luau`. Remotes go only under your `-- 0.48 <Lane>` marker in `src/shared/Net.luau`.
- `--!strict` everywhere, explicit types on public functions, pure logic in pure modules with Lune specs, and config as data. Reuse existing services, utils and windows (`Client/Util/Ui`, `Stations`, `TouchActions`, `ItemUi` ...) instead of copying them. New feature = new Service / Controller; don't grow god-objects.
- Every touch action uses `Client/Util/TouchActions` (never ContextActionService touch buttons).
- Numbers you invent: mark them `[DEFAULT] (0.48 autonomous design)` in comments.

## Deliverables
1. Implementation plus Lune tests in `tests/<Area>048.spec.luau` (API example: `tests/NoticeRules048.spec.luau`, `tests/HudPrefs047E.spec.luau`). Test the positive, negative/denied, interruption/stale and flag-off paths.
2. A design note `docs/audits/0.48/<LANE>.md`, written **incrementally** (create it early, append per section) and at most ~250 lines. It covers: what was built; requirement id → file / test; `[DEFAULT]`s; Bible candidates adapted or rejected (with reason); open seams with their owner lane / version (0.5 art, 0.6 device, 0.65 balance); and a **step-by-step Studio benchmark script** the parent can run through real remotes / `ServerStorage.DebugPromptTrigger` / Workspace attributes (`FeatureProfile = "Gameplay"`, `PlaceKind`, `MapId`). Include PC + touch (Device Simulator) + denial/failure + reduced effects where relevant.
3. Update ONLY your status file(s) `docs/audits/0.48/status/WPnn.json`:
   - `IMPLEMENTED` with `evidence` = "files; tests" for each row you built.
   - `EXTERNAL` for rows that need human playtests or real devices (say which).
   - `DEFERRED_0.5` / `DEFERRED_0.6` / `DEFERRED_0.65` with a reason when a row is genuinely final art, device or balance work.
   - `OPEN` + reason for anything not done.
   Never mark RUNTIME_VERIFIED or ACCEPTED.

## Checks (all must pass before commit; run from your worktree)
```
TC="C:/Users/radum/Documents/ChatGPT/arcane extraction/shared-toolchain"
"$TC/stylua.exe" src tests
"$TC/selene.exe" src            # 0 errors
rojo sourcemap default.project.json -o sourcemap.json
"$TC/luau-lsp.exe" analyze --sourcemap=sourcemap.json "--definitions=$TC/luau-lsp-globalTypes-2857efa8245485f8c25c19c018ee1ef9b46afab4efd2ea70fc3257cd3faf7080.d.luau" "--ignore=**/Packages/**" src 2>&1 | grep -v Friends | grep -c Error    # must print 0
timeout 900 "$TC/lune.exe" run tests/run <YourSpecs> Strings046 Security Release047H RemoteAbuse047H > "$TC/lune_<lane>.log" 2>&1; grep "passed," "$TC/lune_<lane>.log"
python -I -X utf8 tools/audit/reconcile048.py --bible "C:/Users/radum/Documents/ChatGPT/arcane extraction/reference-archives/bible048/Arcane_Extraction_048_Master_Bible" --repo .   # must print clean
```
Run the full suite (`"$TC/lune.exe" run tests/run --jobs 4`, with env `LUNE="$TC/lune.exe"`) once before committing if you touched shared combat, spell, inventory, settlement, save or remote-security code. Otherwise targeted specs are enough (the parent runs the full suite at merge). Never weaken or delete existing tests. A spec syntax error can make Lune hang, so always use `timeout`.

## Report
Keep the report concise (at most ~40 lines): commit hash, files changed, requirement ids by status, `[DEFAULT]`s, unflagged changes (and why), open seams, test counts, and anything not done.
