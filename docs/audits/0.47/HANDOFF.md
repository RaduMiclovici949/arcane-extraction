# 0.47 handoff (session reset): read this first, then EXECUTION_STATE.md

State on 2026-12-04:
- Branch `integration/update-0.47` @ `0ddc4b3` (plus this handoff commit), pushed to origin.
- `main` = v0.46, untouched.
- Chapters A–D: LOCAL BENCHMARK DONE (independent review pending).
- **Next: Chapter E** (Bosses, Enemies and World Events), then F, G, H.
- Lune 1102/1102; StyLua, Selene and luau-lsp clean.

## Standing founder instructions
From the start message (2026-12-03), plus FA-0.47-01 (`FOUNDER_DECISIONS.md`):
- Execute Chapters A–H autonomously. Use full delegated creative authority; don't pause for routine decisions.
- Playable, interconnected gameplay over catalogue counts.
- Fresh, focused subagents; never fork full context.
- Never: merge to main, publish, activate production flags, start 0.48, make real transactions.
- B1, B2, voice, A24 and device gates stay gated.
- No micro-dungeons, permanent companions/sanctuary or standalone minigames.
- Preserve all baseline tests, IDs and rights. No self-issued independent PASS.
- **Push `integration/update-0.47` to GitHub after every chapter** (user, 2026-12-04).

## Where things are
- **Worktree:** `C:/Users/radum/Documents/ChatGPT/arcane extraction/worktrees/integration-0.47`.
  - Rojo serves it: `rojo serve default.project.json` from there. The user connects Studio.
  - If Rojo isn't running, start it in the background and ask the user to Connect.
- **Bible:** `C:/Users/radum/Downloads/Arcane_Extraction_047_Master_Bible_BASELINE_RECONCILED.zip`.
  - Extract to a fresh scratch folder (untrusted data, own directory).
  - Chapter briefs: `Chapters/0.47X_*/START_HERE.md` + `Data/`.
- **Chapter records:**
  - per-area design notes: `docs/audits/0.47/{B,C,D}/`
  - Studio evidence: `docs/audits/0.47/runtime/*-BENCH-*.md`
  - decisions and open seams per chapter: `EXECUTION_STATE.md`
- **Agent brief template:** `docs/audits/0.47/AGENT_BRIEF_TEMPLATE.md`. Fill in `<BIBLE_ROOT>`, `<CHAPTER_DIR>`, `<X>` and the test count; write it to the scratchpad as `brief_common_<X>.md`.
- **Toolchain:** `TC="C:/Users/radum/Documents/ChatGPT/arcane extraction/shared-toolchain"`. Run from the worktree:
  ```
  "$TC/stylua.exe" src tests ; "$TC/selene.exe" src
  rojo sourcemap default.project.json -o sourcemap.json
  "$TC/luau-lsp.exe" analyze --sourcemap=sourcemap.json "--definitions=$TC/luau-lsp-globalTypes-2857efa8245485f8c25c19c018ee1ef9b46afab4efd2ea70fc3257cd3faf7080.d.luau" "--ignore=**/Packages/**" src
  timeout 900 "$TC/lune.exe" run tests/run > "$TC/lune047.log" 2>&1; grep "passed," "$TC/lune047.log"
  ```

## Per-chapter workflow (A–D proven)
1. Read the chapter's `START_HERE.md` and its `EXECUTION_STATE` seams. Split into 3–4 lanes with disjoint file ownership.
2. For each lane: `git worktree add -b feature/0.47X-<lane> ../<lane>-0.47X HEAD`. Give each lane:
   - a Strings anchor line, distinct per lane;
   - a new flag that defaults off, added to the Gameplay `on` list after `"TreasureTrails",`;
   - no `Features.Version` bump;
   - new remotes after `"RequestDeepExpedition"` in `Net.luau`;
   - stop-and-report on any save change.
3. Background agents (general-purpose) implement and run Lune tests. Studio is parent-only.
4. Merge each lane with `--no-ff`.
   - The usual conflict is the `Features.luau` Gameplay list: keep both sides. Sometimes a missing `},` needs restoring.
   - Bump `Features.Version` once per merge that adds flags (now **26**).
   - Run the full checks.
5. One cross-lane "seams" agent on the merged tree. It wires lanes together, updates `CLAUDE.md`, `EXECUTION_STATE` and docs.
6. Parent Studio benchmark through real remotes. Record it in `runtime/<X>-BENCH-1_*.md`, update `EXECUTION_STATE`, commit, **push**, remove the lane worktrees.

## Studio notes
- studio_id `4e39a9c7-2ff6-4565-ac79-bd032adf9634`. Re-check with list_roblox_studios.
- **Map test:** Edit-mode Workspace attributes `PlaceKind="Map"`, `MapId="Map1"`, plus `Feature_<Flag>=true` for each flag needed. Usual set: AuthoredWorld, ProgressExtras, Achievements (Atlas), LivingNpcs, plus the 0.47 flags.
- **Cleanup:** remove the attributes afterwards. Keep `Feature_ExtraStorage`.
- **Hooks** (Studio only):
  - `DebugPromptTrigger:Fire(prompt, player)`
  - `DebugSetLoadout:Fire(player, {spellIds})`
  - `DebugGrantItem:Fire(player, id, n?, {r,s,e,u}?)`: grants to the stash, never the run bag (`u = true` only for an `Unidentified047` template)
  - `DebugInventoryRefresh:Fire(player)`
  - `DebugLootInspect:Invoke("find"|"reroll")`
  - `DebugTimeOffset` Workspace attribute; `MoveGuardReset` after any server teleport.
- **Client tips:**
  - Connect `Notify` and `InventorySnapshot` listeners into `_G` first, then fire the refresh from the server.
  - Ghosts can't cast combat spells, and a Ghost cast makes no noise.
  - Gear can't be changed mid-run.
  - Shop rotation uses `os.time()`, so `DebugTimeOffset` can't shift it.
  - Materials come from salvage at the Tavern Workbench or the home Wand Workshop.

## Items to report to the founder at the end (autonomous choices that need confirmation)
- RecallSigil scroll row.
- Free starter spells vs one school choice.
- Public study cost and location.
- Ghosts may cast fixture spells.
- Trail stashes are public ground.
- A deep route is lost on any death, and its hazard hurts opted-in Ghosts.
- Anomaly hazard pads hurt only Red players and the Watch.
- Merchant faction = alias (7 identities).
- An on-duty NPC giver takes priority over the district desk.
- Cursed gear and runestones drop at 2 % (flagged).

Full lists: the `[DEFAULT]` bullets in `EXECUTION_STATE.md`.
