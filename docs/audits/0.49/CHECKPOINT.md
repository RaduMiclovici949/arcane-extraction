# 0.49 checkpoint: suspended 2026-12-05

The founder stopped 0.49 development at this point. The CH01–CH07 roadmap is suspended. Next comes **collaborative Hollowmere production** in a fresh session, which combines the applicable 0.49 gameplay fixes with 0.5 visual production. Nothing is merged into `main`, and there is no `v0.49` tag.

- **Branch:** `integration/update-0.49` (worktree `worktrees/integration-0.49`), cut from `v0.48` (`bacf326`).
- **Code checkpoint:** `48aed5e`. This record is committed on top of it.
- **No unfinished changes:** every agent lane finished and is committed. The working tree is clean.

## Completed

- **CH00** (`CH00_BASELINE.md`): source lock to v0.48, the 212-remediation crosswalk (`REMEDIATION_212.csv`), baseline run, D49-00 Selene clean, D49-01 arrival camera. FA-0.49-01 (the founder approved E-1..E-4).
- **CH01 first fixes** (`c7eac43`, `CH01_EXPEDITION.md`):
  - crime consent performs the act;
  - guarded sites read as guarded;
  - the map shows open Waygates;
  - the Strings049 lane.
- **FA-0.49-02 founder playtest** (`48aed5e`): all 20 findings have a root cause and a shared fix. Evidence per finding is in `FA02_FINDINGS.md`. In short:
  - movement and broom (F1);
  - prompt sight (F2);
  - loot capacity, risk and discovery (F3, F4);
  - spells landing and the crime question (F5);
  - cast timing (F6);
  - enemy leash and healing, readable state, one label stack (F7, F14, F19);
  - quests, the pointer and The Last Harvest (F8–F11, F17);
  - permits (F12);
  - window entry (F13);
  - signs and atmosphere (F15, F16);
  - NPC spacing and falls (F18, F20);
  - HUD items D49-11 and D49-20.

## Outstanding defects and unfinished requirements

- **Needs replay:**
  - F2 Farmhouse back-wall case with the final `PromptSightController` (only the sunk-marker case was played with it);
  - F3/F4 hauls in play (offline audit only);
  - The Last Harvest stages 2–3;
  - buying a permit;
  - F14 overhead stack against the boss cue.
- **Known issues:**
  - a nearby NPC's Talk can take the E key from an objective;
  - all deep-site stage prompts are enabled at once;
  - an EncounterService boss reset heals to full;
  - Witch's Hut difficulty for a starter (about 29 DPS);
  - beams, cones and zones don't offer the crime question;
  - QuestCopy Details wording.
- **Loot risks** (`LOOT_AUDIT.md`):
  - rides on the `Loot048` flag;
  - `TopRarity` is replicated;
  - bag pressure;
  - loot gold is guarded only by the cottage-growth bound.
- **CH01, still open:** D49-10 (the Path chooser sits over the tutorial card), D49-16, the extraction result total, the EN03 heist choice, an arrest run, a spatial survey, and the core-experience benchmark journey end to end (including the Tavern return).
- **Not started:** CH02–CH07 and the rest of the 213 R4 requirements (`registers/`). Unresolved human-enjoyment hypotheses still transfer to the 0.495 private alpha.

## Validation

- **Done:**
  - StyLua, Selene (0/0) and luau-lsp strict (clean apart from the existing Friends deprecation warning) on all of `src`;
  - targeted specs `*049*`, Loot046–048, Strings046, Language048 and CatalogEnemies047E: 206 passed, 0 failed;
  - Studio play of F1, F2 (diagnostic placement), F5, F6, F7/F19, F9 stage 1 and F10, F11/F17, F12, F13, F15/F16, F18/F20 and F3, as listed in `FA02_FINDINGS.md`.
- **Pending:**
  - the **full suite / `tools/check.ps1` gate was not run** at this checkpoint (founder instruction); the last full gate predates `c7eac43`;
  - the replays above;
  - mobile/touch play of the changed controls;
  - profiling of `PromptSightController` on mobile;
  - all human-enjoyment judgements (0.495).

## Studio state

- Workspace `PlaceKind` / `MapId` were removed after testing.
- Still set, and present before this session: `FeatureProfile = Gameplay`, `Feature_ExtraStorage = true`.
- Rojo serve for this worktree was stopped. Reconnect it from the Studio plugin when work resumes.
