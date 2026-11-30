# Update 0.3 "The Living World": implementation record

Source: `Arcane_Extraction_0.3_FINAL_HANDOFF_v1.1` (ZIP SHA-256 `95defb8e…96ca6d`), mainly FINAL_DECISIONS, APPROVED_DEFAULTS_A01_A24, CURRENT_EXECUTION_AND_COORDINATION, CROSS_UPDATE_CONTRACTS_0.4.2 and specifications/IMPLEMENTATION_PLAN. Owner: Claude, branch `feature/update-0.3`, worktree `worktrees/claude-0.3`. Shared contracts: `docs/coordination/v1` (Codex-owned; read-only here).

## G0 (entry gate): waived by the founder

- **2026-11-30, founder (in session): "skip g0 consider it done".** Recorded as a founder waiver, not as evidence.
- Baseline: 0.25 `main` = `46c274b13d59ca2b5e83b8541175afbf2daf0e90` (GitHub checks passed). 0.3 branch base `0fbacae` (coordination setup).
- **Still NOT RUN:** B1 (published test universe: travel, persistence, rejoin) and B2 (2-3 client Studio). Consequences we keep regardless of the waiver:
  - every new high-risk system ships behind a flag that defaults **off** (`Config/Features`);
  - nothing is enabled outside Studio until its own gate (tests plus the runtime evidence named on the flag) passes;
  - no production data, no publishing, no real purchases.

## Feature flags

`Config/Features` (version 1), read through `Shared/Util/FeatureFlags`.
- An unknown name is an error.
- A config entry with `retiredBy = "<Flag>"` is retired while that flag is on.
- Studio-only override: Workspace attribute `Feature_<Name>` (boolean).

| Flag | Default | Gate to turn on outside Studio |
|---|---|---|
| RetireFishing | **on** | approved removal (rollback = off) |
| RegionSilverport / RegionMoonspire / RegionAstralDominion | off | WP3 admission, published travel test, bound content |
| CrimePolicy | off | WP5 action matrix and a 2-3 client Studio run |

## WP1: shared foundation (0.3.0)

**Scope delivered**

- **Seven rarities** (`Config/Rarity`): Mythical and Divine have a color, a reveal effect and default weight 0. The 0.25 loot odds are unchanged until calibration.
  - Rarity belongs to the item template, not the saved instance, so no save migration is needed.
  - "Epic and above" (salvage Essence) and "Legendary and above" (the server-wide announcement) now use rarity order.
- **Regions** (`Config/Regions`): H Hollowmere T1 L1 (Map1), S Silverport T2 L10, M Moonspire T3 L35, A Astral Dominion T4 L60. Only H has a map; the other three are flagged off.
- **Stable-ID crosswalk** (`Config/IdCrosswalk` v1, `Shared/Util/StableIds`), with statuses bound, pending, retired and legacyOnly. Unlisted ids keep their 0.25 identity.
  - Map1→H is **bound**.
  - Map2 and Map3 are **pending**: they are 0.2 placeholders and are not inferred from their names.
  - The FishingForDinner quest and the FishingPond building are **retired**.
  - Fish-theme items are **legacyOnly**: they still sell but can no longer be caught.
- **Startup config validator** (`Util/ConfigCheck`, run by `ConfigCheckService` Init). It checks cross-module references and value ranges: items, rarities and weights, loot extras, quests, shops, free claims, buildings, regions, flags and the crosswalk. Any problem fails Init, so the boot fails: no profiles load and players are kicked (0.25 BootGuard).
- **Crime-policy stub** (`Util/CrimePolicy` v1): the 0.25 rules expressed as data. Unknown actions, and WP5 actions that aren't built yet, are denied. Nothing calls it until the CrimePolicy flag is on (WP5).
- **Ledger and telemetry event contract** (`Util/LedgerEvents` v1): ItemCreated, ItemDestroyed, ItemMoved, GoldChanged, ReceiptCommitted and SettlementCommitted. Each event is validated and fanned out to subscribers after the change commits.
- **Receipts:** `Util/ReceiptLedger` (pure) and `ReceiptService` (owner of `Receipts`).
  - `Claim(player, key, kind, apply)` returns `committed`, `duplicate` or `rejected`.
  - `apply` runs non-yielding against a snapshot of the whole save, so an error or a yield restores everything and records nothing.
  - This is the receipt and claim primitive for quests (F01/F05), bosses (F02) and events (F03).
- **Save v9:** adds `Receipts = {}`. The v8→v9 migration step, SaveGuard `REQUIRED_SINCE` (Receipts = 9), the v9 fixture and the v9 shape are all recorded.
- **Fishing retired** (flag on):
  - FishingService and FishingController don't start, and no fishing spots or pond are built.
  - FishingForDinner isn't offered or accepted. Existing active entries and history stay, and the player can still abandon it.
  - New Fishing Ponds can't be built; existing ones stay in saves.
- **Not in WP1** (later WPs): marketplace, monetization, new maps, balance edits, final visuals.

**Migration and rollback**
- v8→v9 only adds a field.
- A 0.25 (v8) server **refuses** v9 saves as "future", so once a v9 save is written, 0.25 code must not serve it.
- Rollback means a forward fix on 0.3, or a v9-aware 0.25 hotfix that ignores `Receipts`. There is no blind downgrade.
- Fishing rollback: set `RetireFishing` off.

**Tests:** `tests/Foundation03.spec.luau`, 26 new tests:
- flags fail closed, and retirement works both ways;
- 7 rarities, and no Mythical/Divine rolls yet;
- regions and crosswalk;
- the live config validates, and 6 broken-config cases are each reported;
- ConfigCheckService fails boot;
- crime stub and ledger-event validation;
- receipt ledger: key bounds, no double record, pruning;
- ReceiptService: exactly once; rollback after a mid-apply error or a yield; rejects without running;
- save v9: migration, unknown fields and item ids preserved, v10 refused unchanged, v9 missing Receipts is malformed.

Existing tests changed only where the schema was intentionally bumped:
- the v7→current load test now expects v9;
- the characterization field history gained the v9 Receipts entry.

**Results** (pinned toolchain `-ToolDir shared-toolchain`): StyLua 0, Selene 0 errors / 0 warnings, Rojo sourcemap 0, luau-lsp 0 errors, Lune **202 passed / 0 failed**.

**Studio:** NOT RUN. Rojo was serving the worktree, but Studio wasn't connected, so the new modules weren't in the place. Next step: Connect, Play the Tavern, and check that the Output has no ConfigCheck problems.

**CI:** NOT RUN (not pushed).

### Service dependency changes
| Module | Depends on | Notes |
|---|---|---|
| ConfigCheckService (Common) | none (Util/ConfigCheck) | Init-only; failing Init fails the boot |
| ReceiptService (Common) | DataService | owner of `Receipts` |
| FishingService, FishingController | + FeatureFlags | inert while RetireFishing is on |
| QuestService, BuildingService, HomeController, MapBuilderService, NeighborhoodBuilderService | + FeatureFlags | retirement filtering |

### Handoff to Codex (shared contract)
- Region ids `H/S/M/A`, tier numbers and level gates match `Config/Regions`.
- Rarity strings are the 7 in `Config/Rarity.Order` (case-sensitive).
- Crosswalk v1 statuses are bound, pending, retired and legacyOnly, with namespaces map, quest, building and itemTheme.
- Receipt keys match `^[%w_%.:%-]{1,120}$`; for example `quest:<QuestId>:<instance>`, `boss:<BossId>:<encounterInstance>`, `event:<EventId>:<instance>`.
- Ledger event kinds v1 are as listed above.
- These are additive to `docs/coordination/v1`, and nothing there was edited. Proposed: Codex mirrors these enums in the v1 schema (additive, so v1 stays compatible).

## Next
WP2: identity (random Common lineage, Path choice), combat and equipment data, built on this foundation.
