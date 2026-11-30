# Update 0.25: Foundation & Stability

Technical stabilization before 0.3. **No gameplay, balance, map, visual or save-schema changes.** Scope, rules and acceptance criteria: the founder's `IMPLEMENTATION_SPEC.md` (0.25 handoff). Every work package (WP) is reviewed independently (Codex) and accepted by the founder before the next one starts.

| WP | Status |
|---|---|
| WP1 Baseline and evidence | implemented (`337fb99`), awaiting review |
| WP2 Lifecycle reliability | implemented (`d15b07b`), awaiting review |
| WP3 Item ownership and local transactions | implemented (`ec1b6f1`), awaiting review |
| WP4 Persistence, economy and run settlement | implemented (`6903e20`), awaiting review |
| WP5 Movement and remote security | implemented (`aeae532`), awaiting review |
| WP6 Shared stats / effective power | implemented (`716d331`), awaiting review |
| WP7 Regression and multiplayer test infrastructure | implemented (`463d965`, single-client); multiplayer + published tests **pending** (B1, B2) |
| WP8 Integration, documentation and release | implemented (`614f579`); **release blocked** on B1 / B2 and founder acceptance |
| Corrective batch (Codex H01-H03, M01-M03) | `181a067`; M01 + M03 accepted |
| Corrective batch 2 (H01, H02, H03, M02) | implemented, awaiting targeted review |

---

## WP1. Baseline and evidence

### 1.1 Baseline
- **Accepted 0.2 baseline:** commit `46bbe940924769059a13f594f4c5e5d00cb1fa57`, annotated tag **`v0.2-baseline`** (founder decision). It is one commit after the spec's snapshot `1a0b30b`: `46bbe94` adds the townsfolk witness/bonk tweak (witness range 45 -> 80, 24 villagers, "!" and "Bonk!" bubbles, thief warning).
- **0.25 work branch:** `feature/update-0.25`, created from the tag. One commit (or PR) per WP. No force pushes.
- **`main`** is at `f7b3699` (30 commits behind). It may be fast-forwarded to `v0.2-baseline` only after WP1 review and explicit founder approval. Unfinished 0.25 work never goes to `main`.
- **Local files the spec asked about:** in this checkout `.gitattributes`, `.gitignore`, `.styluaignore` and `tools/check.ps1` were already committed (`5aca1c0`, `97033f8`, `f44f9ad`) and unmodified at baseline; the founder's archive differed from this checkout. `.claude/settings.local.json` is ignored by the user-level git ignore and is never committed. `_to_delete/ROADMAP.md` (superseded roadmap) is archived as `docs/archive/ROADMAP_2026-11-29.md`, marked not authoritative.

### 1.2 Tooling (pinned)
| Input | Pin | Where |
|---|---|---|
| Rojo | 7.7.1 | `rokit.toml` |
| StyLua | 2.6.0 | `rokit.toml` |
| Selene | 0.32.0 | `rokit.toml` |
| luau-lsp | 1.70.1 | `rokit.toml` |
| Lune | 0.11.1 | `rokit.toml` |
| Roblox type definitions | luau-lsp tag 1.70.1 = commit `0382dc76ca9b73df3c8e7c9cd85a8dd493cbd0ae`, SHA-256 `2857efa8245485f8c25c19c018ee1ef9b46afab4efd2ea70fc3257cd3faf7080` | `tools/pins.txt` |
| Rokit installer (CI) | rokit tag v1.2.0 = commit `3b803035635c29c752f6ea1d2befc1473b96c51a`, SHA-256 `4f180e0e19494c02085d43765f731d03e1ae172e00dfcce0a56fbd6598a40b30`, run as version 1.2.0 | `tools/pins.txt` |

Before WP1 both CI and `tools/check.ps1` downloaded the type definitions from luau-lsp's mutable `main` branch (and the local copy was cached in `%TEMP%` forever, so local and CI could drift), and CI installed Rokit from `main`. Now:
- `tools/check.ps1 [-ToolDir <folder>]` finds each tool in `-ToolDir`, then `PATH`, then `~/.rokit/bin`, and **fails unless the tool reports exactly the rokit.toml version**. It downloads the type definitions from the pinned commit URL, verifies SHA-256 on every run (a tampered cache is replaced and re-verified; a mismatch fails), then runs the same five checks as CI and prints each exit code.
- CI loads `tools/pins.txt`, verifies the installer and definitions with `sha256sum -c`, installs Rokit 1.2.0, prints every tool version, then runs the same five checks. No gate was removed or weakened.
- **Residual:** `rokit install --no-trust-check` still downloads the tool release binaries by version tag without its own checksum (Rokit has no lockfile); versions are verified by the version check, not by binary hash.
- **Name collision:** on the founder's machine, `rokit` on PATH is the unrelated PyPI package "Redirection Optimization Kit" 0.1.2 (`C:\Python311\Scripts`). It is not the Roblox toolchain manager. Not removed (founder decision); the official Rokit will be installed separately if needed. Until then use `-ToolDir`.

### 1.3 Check results
Machine: Windows 11, PowerShell 5.1. Tools: the pinned versions above (StyLua/Selene/luau-lsp/Lune binaries in a local tool folder passed with `-ToolDir`, Rojo from `~/.rojo/bin`).

| Command | Before WP1 (baseline 46bbe94) | After WP1 |
|---|---|---|
| `powershell -File tools/check.ps1` (no tools on PATH) | exit 1: `stylua` not recognized (raw PowerShell error) | exit 1: "Missing tool 'stylua' (pinned 2.6.0 in rokit.toml)" |
| `stylua --check src tests` | exit 0 | exit 0 |
| `selene src` | exit 0, 0 errors / 0 warnings | exit 0, 0 errors / 0 warnings |
| `rojo sourcemap default.project.json -o sourcemap.json` | exit 0 | exit 0 |
| `luau-lsp analyze` (strict) | exit 0, 0 errors (defs from `main`, SHA-256 `ca53b8cb…3ab0`) | exit 0, 0 errors (pinned defs `2857efa8…7080`) |
| `lune run tests/run` | exit 0, **45 passed, 0 failed** | exit 0, **66 passed, 0 failed** (45 unchanged + 21 new) |
| `tools/check.ps1 -ToolDir <tools>` | (not supported) | exit 0, "All checks passed." |
| CI on `46bbe94` (GitHub Actions API) | success | see the WP1 commit's run |

Self-checks of the new script: an empty `-ToolDir` with no tools elsewhere fails with exit 1 and the message above; overwriting the cached definitions file with garbage is detected, re-downloaded, re-verified (SHA-256 back to `2857efa8…`) and the run passes.

**Mutation check of the new tests:** deleting the v6 -> v7 migration step makes `SaveMigrations alone (no Reconcile) also produces the full current shape from v1` fail (65 passed, 1 failed); the file was restored from git afterwards. Note: the production path (Reconcile, then migrations) does *not* catch it, because ProfileStore's Reconcile back-fills added fields. See defect D8.

### 1.4 Characterization tests
`tests/Characterization.spec.luau` + `tests/fixtures/Saves.luau` (21 tests). Naming convention (also in the file header):
- **`Characterization | ...`**: what 0.2 does today and must keep doing through 0.25.
- **`Characterization (KNOWN DEFECT -> WPn) | ...`**: current behavior that is a known defect. WPn is expected to change it and must replace the test with a **`Regression | ...`** test for the intended behavior, never just delete it.
- **`Regression | ...`**: intended behavior enforced by a bug fix (none yet).

Covered:
- **Save fixtures for every historical DataVersion v1-v7**, each with exactly its historical template's field set (checked against key paths recorded from git history at `82db0cc`, `fcd81c0`, `de4e0aa`, `29b26ba`, `f9ec596`, `e5190c1`, `a05765e`), plus a v7 mid-run save.
- Loading like production (vendored ProfileStore Reconcile mirrored from `ReconcileTable`, then `SaveMigrations.run`): every version reaches v7 with the full current shape and **no player value lost or changed** (gold, UIDs, conditions, equipped items, house, research, stats, unlocks, materials, trophies, level, quests, mid-run `Run`); re-migrating is a no-op; Reconcile never overwrites (Stats keeps `Raids`).
- KNOWN DEFECT -> WP4: a future-version save is stamped down to v7; a save with no `DataVersion` gets v7 from Reconcile so no step runs.
- `Shared/Util/Loader` driven with fake folders (test-only `Runtime.loadFresh` injects `require`/`warn`/`task`): all Inits before any Start, one registry across folders, duplicate names error. KNOWN DEFECT -> WP2: a failed Init or Start only warns and everything else (including the failed module) still starts.

The 45 pre-existing tests are unchanged.

### 1.5 Studio smoke baseline
Studio, published place `79057599098535` (universe `10779641724`), Rojo source, mock ProfileStore (`Data.UseMockInStudio`), **one client** each. `PlaceKind` set in Edit mode and removed afterwards.

| Place kind | Expected | Observed |
|---|---|---|
| Tavern (no attribute) | boots, profile loads | `[Server] Booting as Tavern`, `DataLoaded = true`, 10 stations, Level 1, 2 spell slots |
| Neighborhood | boots, profile loads | `DataLoaded = true`, 15 stations |
| Map (`PlaceKind = Map`) | boots, Hollowmere v2 built, player arrives as Ghost | `RunState = Ghost`, 43 buildings, 135 containers, 5 channels, 33 enemies |

No script errors in any place. Every boot also logs, as expected for mock data: `DataStoreService: StudioAccessToApisNotAllowed ...` and `[ProfileStore]: Roblox API services unavailable - data will not be saved`.

**Unexplained warning (not suppressed):** `ContentId: rbxassetid://203785492 failed due to: Asset type does not match requested type` (3x per boot, all place kinds). Origin search: no reference in `src/` (`grep`), and no instance property containing that id in the Edit DataModel (2,678 instances scanned: SoundId, Texture(ID), Image, AnimationId, MeshId, sky textures, clothing templates, ...) or in the Play client DataModel (6,144 instances). It most likely comes from engine/CoreGui or avatar loading, which scripts cannot read. Left visible and tracked as D9.

### 1.6 Dependency inventory (generated from source)
62 modules. "Registry deps" = names read from `registry` in `Init`. "Cross-place refs" = registry names that do not exist in every place this module runs in (they are `nil` there). "Start yields" = a yield in `Start` before its first `task.spawn`.

| Module | Place | Registry deps (Init) | Cross-place refs (nil in other places) | Init yields | Start yields before first spawn | Subscribes |
|---|---|---|---|---|---|---|
| BroomService | server/Common | CombatService, DataService, GearService, InventoryService, RaidService, UnlockService | - | - | - | CombatService:OnDamaged, DataService:OnLoaded, RaidService:OnRunEnded |
| CombatService | server/Common | GearService, InventoryService, RaidService, StateService, StatusService | StateService | - | WaitForChild( | CombatService:OnDamaged, CombatService:OnKilled, CombatService:OnPlateBroken, InventoryService:OnEquippedChanged, RaidService:OnRunStarted |
| CraftingService | server/Common | BuildingService, DataService, InventoryService, RaidService | BuildingService | - | - | - |
| DataService | server/Common | - | - | - | - | DataService:OnLoaded, DataService:OnReleasing |
| FishingController | client/Common | - | - | - | WaitForChild( | - |
| FishingService | server/Common | BuildingService, InventoryService, RaidService, StateService, UnlockService | BuildingService, StateService | - | - | FishingService:OnCaught |
| GearService | server/Common | CombatService, InventoryService, PlayerStateService, RaidService, StateService, StatusService | StateService | - | - | CombatService:OnKilled, CombatService:OnPlateBroken, GearService:OnChanged, InventoryService:OnEquippedChanged, RaidService:OnRunEnded, RaidService:OnRunStarted, StateService:OnTurnedRed, StatusService:OnChanged |
| HudController | client/Common | InputController, SpellController | - | - | WaitForChild( | InputController:OnSlotChanged |
| InputController | client/Common | SpellController | - | - | - | InputController:OnSlotChanged |
| InventoryController | client/Common | - | - | - | - | InventoryController:OnChanged |
| InventoryService | server/Common | DataService | - | - | - | DataService:OnLoaded, InventoryService:OnChanged, InventoryService:OnEquippedChanged, InventoryService:OnInventoryLoaded |
| NameplateController | client/Common | - | - | - | - | - |
| NotifyController | client/Common | - | - | - | WaitForChild( | - |
| OwlController | client/Common | - | - | - | - | - |
| PlayerStateService | server/Common | GearService, InventoryService | - | - | - | GearService:OnChanged, InventoryService:OnEquippedChanged |
| ProgressionService | server/Common | BreakInService, CombatService, DataService, FishingService, InventoryService, LootService, PoliceService, RaidService, UnlockService | BreakInService, LootService, PoliceService | - | - | BreakInService:OnOpened, CombatService:OnKilled, DataService:OnLoaded, FishingService:OnCaught, LootService:OnFound, PoliceService:OnArrest, RaidService:OnRunEnded |
| PromptController | client/Common | - | - | - | - | - |
| QuestController | client/Common | - | - | - | WaitForChild( | - |
| QuestService | server/Common | BreakInService, CombatService, ConstableService, DataService, FishingService, InventoryService, LootService, PoliceService, ProgressionService, RaidService, StateService | BreakInService, ConstableService, LootService, PoliceService, StateService | - | - | BreakInService:OnOpened, CombatService:OnKilled, ConstableService:OnAlarmAnswered, DataService:OnLoaded, FishingService:OnCaught, LootService:OnFound, PoliceService:OnArrest, RaidService:OnRunEnded, StateService:OnTurnedRed |
| QueueService | server/Common | BuildingService, DataService, InventoryService, RaidService, SquadService, TravelService | BuildingService | - | - | - |
| RaidService | server/Common | DataService, InventoryService, TravelService | - | - | - | DataService:OnReleasing, InventoryService:OnInventoryLoaded, RaidService:OnRunEnded, RaidService:OnRunStarted |
| RunResultController | client/Common | - | - | - | WaitForChild( | - |
| ShopService | server/Common | DataService, InventoryService, RaidService | - | - | - | - |
| SpellController | client/Common | InputController | - | - | - | - |
| SpellFxController | client/Common | - | - | - | WaitForChild( | - |
| SpellService | server/Common | BreakInService, BroomService, CombatService, GearService, InventoryService, LootService, PlayerStateService, PracticeService, RaidService, SquadService, StateService, StatusService | BreakInService, LootService, PracticeService, StateService | - | - | CombatService:OnDamaged, StatusService:OnInterrupted |
| SquadService | server/Common | RaidService | - | - | - | - |
| StatusEffectsController | client/Common | - | - | - | - | - |
| StatusService | server/Common | CombatService, GearService | - | - | WaitForChild( | GearService:OnChanged, StatusService:OnChanged, StatusService:OnInterrupted |
| TravelService | server/Common | RaidService | - | - | - | - |
| UnlockService | server/Common | BuildingService, DataService, InventoryService, RaidService | BuildingService | - | - | InventoryService:OnInventoryLoaded, RaidService:OnRunEnded |
| AIService | server/Map | BreakInService, CombatService, ConstableService, InventoryService, StateService, StatusService | - | - | - | BreakInService:OnReset, CombatService:OnKilled |
| BreakInService | server/Map | RaidService, StateService | - | - | - | BreakInService:OnOpened, BreakInService:OnReset |
| BroomController | client/Map | - | - | - | - | - |
| ConstableService | server/Map | AIService, PoliceService, StateService | - | - | - | ConstableService:OnAlarmAnswered |
| ConsumableController | client/Map | InventoryController | - | - | WaitForChild( | InventoryController:OnChanged |
| ConsumableService | server/Map | CombatService, GearService, InventoryService, PlayerStateService, RaidService, SpellService, StatusService | - | - | - | CombatService:OnDamaged, RaidService:OnRunEnded, StatusService:OnInterrupted |
| DeathService | server/Map | PoliceService, RaidService | - | - | - | PoliceService:OnRedPlayerKilled |
| EntryController | client/Map | InventoryController | - | - | - | InventoryController:OnChanged |
| EntryService | server/Map | AIService, BreakInService, ConstableService, InventoryService, RaidService | - | - | - | - |
| ExtractionService | server/Map | CombatService, RaidService, StatusService | - | - | - | CombatService:OnDamaged, StatusService:OnInterrupted |
| FallDamageService | server/Map | BroomService, CombatService, GearService, StatusService | - | - | - | - |
| LootRevealController | client/Map | - | - | - | WaitForChild( | - |
| LootService | server/Map | AIService, BreakInService, GearService, InventoryService, StateService, StatusService, TreasureMapService | - | - | - | BreakInService:OnReset, LootService:OnFound |
| MapBuilderService | server/Map | - | - | require( | - | - |
| MapSessionService | server/Map | RaidService, TravelService | - | - | - | RaidService:OnRunEnded, RaidService:OnRunStarted |
| MerchantService | server/Map | GearService, InventoryService, RaidService, StateService | - | - | - | - |
| PoliceService | server/Map | CombatService, DataService, PlayerStateService, RaidService, StateService | - | - | - | PoliceService:OnArrest, PoliceService:OnRedPlayerKilled, RaidService:OnRunEnded, RaidService:OnRunStarted |
| RunHudController | client/Map | InventoryController | - | - | WaitForChild( | InventoryController:OnChanged |
| StateService | server/Map | GearService, InventoryService, RaidService, SquadService, StatusService | - | - | - | InventoryService:OnChanged, RaidService:OnRunEnded, RaidService:OnRunStarted, StateService:OnTurnedRed, StatusService:OnChanged |
| TownsfolkService | server/Map | BreakInService, CombatService, ConstableService, StateService | - | - | task.wait( | BreakInService:OnOpened, CombatService:OnKilled |
| TreasureMapService | server/Map | - | - | - | - | - |
| BuildingService | server/Neighborhood | DataService, HouseService, InventoryService | - | - | - | - |
| HomeController | client/Neighborhood | InventoryController | - | - | WaitForChild( | - |
| HomeStationsController | client/Neighborhood | InventoryController | - | - | WaitForChild( | InventoryController:OnChanged |
| HouseService | server/Neighborhood | BuildingService, DataService, ResearchService, UnlockService | - | - | - | DataService:OnLoaded |
| NeighborhoodBuilderService | server/Neighborhood | - | - | - | - | - |
| PracticeService | server/Neighborhood | BuildingService, InventoryService, PlayerStateService | - | - | - | - |
| ResearchService | server/Neighborhood | BuildingService, DataService, HouseService, InventoryService | - | - | - | DataService:OnLoaded |
| SquadController | client/Tavern | - | - | - | WaitForChild( | - |
| TavernBuilderService | server/Tavern | - | - | - | - | - |
| TavernController | client/Tavern | InventoryController | - | - | WaitForChild( | InventoryController:OnChanged |

**The 19 hidden optional (cross-place) dependencies.** Common services that reference place-specific services, `nil` in the other places. All 19 are nil-guarded at every use (checked by reading each use; QuestService's `StateService:IsGhost` runs only inside its `if StateService` block; SpellService passes BreakIn/Loot into the spell `Context`, where `Projectile`/`Utility` check them). None is declared anywhere. *(WP1 findings said 16; the generated count is 19.)*

| # | Service (Common) | References | Exists only in |
|---|---|---|---|
| 1 | CombatService | StateService | Map |
| 2 | CraftingService | BuildingService | Neighborhood |
| 3 | FishingService | BuildingService | Neighborhood |
| 4 | FishingService | StateService | Map |
| 5 | GearService | StateService | Map |
| 6 | ProgressionService | BreakInService | Map |
| 7 | ProgressionService | LootService | Map |
| 8 | ProgressionService | PoliceService | Map |
| 9 | QuestService | BreakInService | Map |
| 10 | QuestService | ConstableService | Map |
| 11 | QuestService | LootService | Map |
| 12 | QuestService | PoliceService | Map |
| 13 | QuestService | StateService | Map |
| 14 | QueueService | BuildingService | Neighborhood |
| 15 | SpellService | BreakInService | Map |
| 16 | SpellService | LootService | Map |
| 17 | SpellService | PracticeService | Neighborhood |
| 18 | SpellService | StateService | Map |
| 19 | UnlockService | BuildingService | Neighborhood |

**Observer fan-out.** Every `On*` signal runs its callbacks with `task.spawn` (CombatService, DataService, FishingService, GearService, InventoryService, RaidService, StatusService, BreakInService, ConstableService, LootService, PoliceService, StateService). Required rewards hang off some of them (D2).

### 1.7 Persistent data ownership and writers
Documented owners (DataService header):

| Save field | Owner |
|---|---|
| Gold | DataService (AddGold / TrySpendGold) |
| Stash, StashSlots, Equipped, NewPlayerItemsGiven, ClaimTimes, Packed, Run.Carried, Materials | InventoryService |
| Run (except Carried), Stats, Trophies | RaidService |
| OwnedBrooms | BroomService |
| Unlocks, Cosmetics | UnlockService |
| Level, XP, Grimoire | ProgressionService |
| Quests | QuestService |
| House.Tier, House.Furniture | HouseService |
| House.Buildings | BuildingService |
| Research | ResearchService |
| DataVersion | SaveMigrations (load only) |

Actual direct writers found in source (pattern `data.<Field> =`, `+=`, `-=`, `table.insert/remove/clear(data.<Field>`). Every write matches its documented owner, apart from `SaveMigrations` (expected) and the documented `House` split. `Run`: written by RaidService (create / clear) and InventoryService (`Run.Carried` only).

| Save field | Files that write it (direct `data.X` mutation) |
|---|---|
| DataVersion | server/Util/SaveMigrations.luau |
| Gold | server/Services/Common/DataService.luau |
| Stash | server/Services/Common/InventoryService.luau |
| StashSlots | (none found by pattern) |
| Equipped | server/Services/Common/InventoryService.luau, server/Util/SaveMigrations.luau |
| NewPlayerItemsGiven | server/Services/Common/InventoryService.luau |
| ClaimTimes | server/Services/Common/InventoryService.luau |
| Packed | server/Services/Common/InventoryService.luau |
| OwnedBrooms | server/Services/Common/BroomService.luau |
| House | server/Services/Neighborhood/BuildingService.luau, server/Services/Neighborhood/HouseService.luau, server/Util/SaveMigrations.luau |
| Trophies | server/Services/Common/RaidService.luau, server/Util/SaveMigrations.luau |
| Level | server/Services/Common/ProgressionService.luau, server/Util/SaveMigrations.luau |
| XP | server/Services/Common/ProgressionService.luau, server/Util/SaveMigrations.luau |
| Grimoire | server/Services/Common/ProgressionService.luau, server/Util/SaveMigrations.luau |
| Quests | server/Services/Common/QuestService.luau, server/Util/SaveMigrations.luau |
| Research | server/Services/Neighborhood/ResearchService.luau |
| Unlocks | server/Services/Common/UnlockService.luau, server/Util/SaveMigrations.luau |
| Materials | server/Services/Common/InventoryService.luau, server/Util/SaveMigrations.luau |
| Cosmetics | server/Services/Common/UnlockService.luau, server/Util/SaveMigrations.luau |
| Stats | server/Services/Common/RaidService.luau |

**The 11 services that get the live, mutable save table** via `DataService:GetData(player)` (ownership is enforced by convention only): BroomService, DataService (itself), InventoryService, ProgressionService, QuestService, RaidService, ShopService, UnlockService, BuildingService, HouseService, ResearchService.

Load order (DataService `loadPlayer`): `StartSessionAsync` -> `AddUserId` -> `Reconcile()` -> `SaveMigrations.run` -> `OnLoaded` callbacks (`task.spawn`).

### 1.8 Remotes
47 remotes declared in `Shared/Net.luau` (no `RemoteFunction`s). Every `Request*` remote has exactly one server handler and at least one client sender.

| Remote | Server handler | Client senders | Server senders |
|---|---|---|---|
| RequestCast | Common/SpellService.luau | Common/SpellController.luau | - |
| RequestChannelAim | Common/SpellService.luau | Common/SpellController.luau | - |
| RequestChannelStop | Common/SpellService.luau | Common/SpellController.luau | - |
| RequestEquip | Common/InventoryService.luau | Common/InventoryController.luau | - |
| RequestUnequip | Common/InventoryService.luau | Common/InventoryController.luau | - |
| RequestPack | Common/InventoryService.luau | Common/InventoryController.luau | - |
| RequestUnpack | Common/InventoryService.luau | Common/InventoryController.luau | - |
| RequestJoinMap | Common/QueueService.luau | Util/MapBoardWindow.luau | - |
| RequestClaim | Common/InventoryService.luau | Tavern/TavernController.luau | - |
| RequestUseConsumable | Map/ConsumableService.luau | Map/ConsumableController.luau, Map/RunHudController.luau | - |
| RequestLockpickPress | Map/EntryService.luau | Map/EntryController.luau | - |
| RequestLockpickCancel | Map/EntryService.luau | Map/EntryController.luau | - |
| RequestEquipCosmetic | Common/UnlockService.luau | Util/WardrobeWindow.luau | - |
| RequestCraft | Common/CraftingService.luau | Util/CraftingWindow.luau | - |
| RequestSalvage | Common/CraftingService.luau | Util/CraftingWindow.luau | - |
| RequestEnchant | Common/CraftingService.luau | Neighborhood/HomeStationsController.luau | - |
| RequestDemolish | Neighborhood/BuildingService.luau | Neighborhood/HomeController.luau | - |
| RequestPlaceFurniture | Neighborhood/HouseService.luau | Neighborhood/HomeStationsController.luau | - |
| RequestPracticeLoadout | Neighborhood/PracticeService.luau | Neighborhood/HomeStationsController.luau | - |
| RequestQuestAccept | Common/QuestService.luau | Common/QuestController.luau | - |
| RequestQuestAbandon | Common/QuestService.luau | Common/QuestController.luau | - |
| RequestQuestTurnIn | Common/QuestService.luau | Common/QuestController.luau | - |
| RequestFishReel | Common/FishingService.luau | Common/FishingController.luau | - |
| RequestBuy | Common/ShopService.luau | Util/ShopWindow.luau | - |
| RequestBuyBroom | Common/BroomService.luau | Tavern/TavernController.luau | - |
| RequestBroom | Common/BroomService.luau | Map/BroomController.luau | - |
| RequestTravel | Common/TravelService.luau | Neighborhood/HomeController.luau, Tavern/TavernController.luau | - |
| RequestHouseUpgrade | Neighborhood/HouseService.luau | Neighborhood/HomeController.luau | - |
| RequestBuild | Neighborhood/BuildingService.luau | Neighborhood/HomeController.luau | - |
| RequestUpgradeBuilding | Neighborhood/BuildingService.luau | Neighborhood/HomeController.luau | - |
| RequestCollect | Neighborhood/BuildingService.luau | Neighborhood/HomeController.luau | - |
| RequestStartResearch | Neighborhood/ResearchService.luau | Neighborhood/HomeController.luau | - |
| RequestSquadInvite | Common/SquadService.luau | Tavern/SquadController.luau | - |
| RequestSquadRespond | Common/SquadService.luau | Tavern/SquadController.luau | - |
| RequestSquadLeave | Common/SquadService.luau | Tavern/SquadController.luau | - |
| SpellCast | - | - | server/Spells/Projectile.luau |
| SpellEnded | - | - | server/Spells/Projectile.luau |
| CastRejected | - | - | Common/SpellService.luau |
| SpellFx | - | - | server/Enemies/Attacks.luau, Common/SpellService.luau |
| ApplyImpulse | - | - | server/Enemies/Attacks.luau, Common/SpellService.luau |
| InventorySnapshot | - | - | Common/InventoryService.luau |
| Notify | - | - | Common/BroomService.luau, Common/CraftingService.luau, Common/FishingService.luau, Common/InventoryService.luau, Common/ProgressionService.luau, Common/QuestService.luau, Common/QueueService.luau, Common/RaidService.luau, Common/ShopService.luau, Common/SpellService.luau, Common/SquadService.luau, Common/TravelService.luau, Common/UnlockService.luau, Map/AIService.luau, Map/ConstableService.luau, Map/ConsumableService.luau, Map/EntryService.luau, Map/ExtractionService.luau, Map/LootService.luau, Map/MapSessionService.luau, Map/MerchantService.luau, Map/PoliceService.luau, Map/StateService.luau, Map/TownsfolkService.luau, Map/TreasureMapService.luau, Neighborhood/BuildingService.luau, Neighborhood/HouseService.luau, Neighborhood/PracticeService.luau, Neighborhood/ResearchService.luau |
| RunEnded | - | - | Map/MapSessionService.luau |
| QuestSnapshot | - | - | Common/QuestService.luau |
| HomeSnapshot | - | - | Neighborhood/HouseService.luau |
| SquadInvite | - | - | Common/SquadService.luau |
| LootFound | - | - | Map/AIService.luau, Map/LootService.luau |

### 1.9 Known defects and blockers (baseline)
Severity per the spec's release-blocker rules. "Confirmed" = shown by a test or a run; "Static" = found by reading code, not reproduced at runtime.

| ID | Severity | Status | Defect | Owner WP |
|---|---|---|---|---|
| D1 | High | **Fixed in WP2** | `Loader` warns and continues when `Init` or `Start` fails: a broken core service still lets the place run and accept requests. | WP2 |
| D2 | High | **Fixed in WP4** | XP, Grimoire and quest completion on run end are applied by `RaidService:OnRunEnded` observers started with `task.spawn` after settlement. An erroring observer loses rewards silently; travel does not wait for them. | WP4 |
| D3 | High | **Fixed in WP4** | A save with a newer `DataVersion` than the server knows is stamped down to the current version and then written back: an old server would take ownership of a newer save. | WP4 |
| D4 | Medium | **Fixed in WP2** | 19 undeclared cross-place dependencies (1.6): now declared in `OptionalDependencies` and enforced by the Loader. | WP2 |
| D5 | Medium | **Partly fixed in WP3** | Item views are now read-only copies and multi-part item changes use `Transact`; the 11 services still get the live save via `GetData` (WP4 for gold / settlement). | WP3/WP4 |
| D6 | Medium | Fixed in WP1 | Unpinned type definitions and Rokit installer; local cache never re-verified. | WP1 |
| D7 | Medium | Confirmed | `tools/check.ps1` could not run on the founder's machine (no tools on PATH; `rokit` there is an unrelated PyPI package). Now runnable with `-ToolDir`; official Rokit install still pending. | WP1 (partial) |
| D8 | Medium | **Fixed in WP4** (migrate before Reconcile; no-version = v1) | ProfileStore `Reconcile` runs before migrations and back-fills added fields, so a missing migration step for an added field is invisible in production; only renames/moves are actually exercised. A save without `DataVersion` skips all steps. | WP4 |
| D9 | Low | Confirmed | Unexplained asset warning `rbxassetid://203785492` (1.5). | open |
| D10 | Low | Static | Doc mismatch: `docs/ARCHITECTURE.md` shows `Stats = { Runs, ... }`, the template and code use `Raids`. CLAUDE.md "Build order / Next up" is stale. | WP8 |
| B1 | **Blocker (WP3/WP4, release)** | Confirmed | No published multi-place setup: `Config/Places.ById` is empty, only one place exists, so real teleports and real persistence cannot be tested (see 1.10). | founder |
| B2 | **Blocker (WP7, release)** | Confirmed | Multi-client tests cannot be driven from the MCP tooling (single client only); needs Studio "Clients and Servers" run by a person, or the test universe. | founder |

### 1.10 Isolated multiplayer and test-universe setup (required before WP3/WP4)
Nothing here has been created yet: these steps need the founder's Roblox account. **Never point experimental persistence at the production universe or its DataStores.**
1. **Separate test universe.** Create a new experience (e.g. "Arcane Extraction TEST"), owned by the founder or a group, *not* the production universe. Add three places: Tavern, Map (Hollowmere), Neighborhood. Publish the same Rojo build to each place.
2. **Place IDs.** Put the three test place IDs in `Config/Places.ById` (kind + mapId) on the 0.25 branch only, after founder approval of that config change. Production IDs are never added on a test branch.
3. **DataStores.** In the test universe enable *Studio access to API services* (Game Settings > Security). Its DataStores are separate from production by construction (DataStores are per universe). Keep `Data.UseMockInStudio = true` for normal Studio work; use the test universe's live server (published play) for persistence and teleport tests.
4. **Test data hygiene.** Only test accounts; never copy production saves into the test universe. Test-only hooks (`DebugSetLoadout`, `DebugPromptTrigger`, `StudioStarting*`) stay Studio-gated as today.
5. **Multiplayer in Studio.** Test > Clients and Servers > 2 (or 3) players > Start, on a Rojo-synced place, for squads, police, constables, races between players. Record the client count and observed output in the WP evidence.
6. **Published multi-server tests** (teleport, session locks, settlement after teleport): join the test universe from two Roblox clients/accounts.

---

## WP2. Lifecycle reliability

### 2.1 What changed
- **`Shared/Util/Loader`** (rewritten, same `Init`/`Start` contract for every existing module):
  - Deterministic order: modules sorted by name; optional `StartAfter = { ... }` is a stable topological sort (ties by name). Cycles, unknown `StartAfter` names and duplicate module names are errors.
  - Each `Init` receives a **guarded registry**: read-only; reading a name that isn't loaded in this place fails that Init with `missing dependency "X"` unless the module lists it in `OptionalDependencies`. The 19 cross-place references from WP1 §1.6 are now declared (`CombatService`, `CraftingService`, `FishingService`, `GearService`, `ProgressionService`, `QuestService`, `QueueService`, `SpellService`, `UnlockService`). No module reads the registry outside Init (checked).
  - A yielding `Init` is cancelled and recorded as a failure.
  - `Start`s run in their own threads; a **readiness barrier** waits (bounded, default 30 s) for every `Start` to return. Long-lived loops already live in `task.spawn` inside `Start`, so nothing had to change there.
  - **Server (`critical = true`)**: any Init/Start failure or a Start still running at the timeout makes the boot `Failed`; after an Init failure no `Start` runs at all. **Client (`critical = false`)**: failures are recorded, the rest keeps going (`Degraded`), since controllers are display + intent only.
  - Returns a report `{ state, order, failures }`; runs once per VM.
- **`Shared/Util/Lifecycle`** (new): `Booting -> Ready | Degraded | Failed`, structured failures, `whenReady` / `onFailed`.
- **`server/Util/BootGuard`** (new, installed by `init.server`): publishes `ReplicatedStorage.ServerLifecycle`; on `Failed` logs each failure and kicks everyone in the server and everyone who joins ("This server failed to start ... Your progress is safe.").
- **DataService**: profiles load only after `Lifecycle.whenReady` (a failed server never starts a ProfileStore session, so no save is touched), and each player is loaded exactly once (`loadOnce` guard covers the "joined while booting" + `PlayerAdded` overlap). `OnLoaded` / `OnInventoryLoaded` already replay to late subscribers (unchanged).
- Entry scripts grew by a few lines only (BootGuard + options + one status print).
- **`tools/studio-checksums.ps1`** (bug fix): folder modules (`Config/Items/init.luau`) were listed as `...Items.init` while Studio names them `...Items`, and the list was sorted with culture rules instead of byte order, so the Rojo-less sync proof never matched. Now it does.

No gameplay, balance, save-schema or remote changes.

### 2.2 Tests
`tests/Lifecycle.spec.luau` (17 `Regression | ...` tests, real Loader + Lifecycle under Lune with fake modules, `tests/lib/FakeModules.luau`): name order independent of folders/table order; StartAfter topological order; cycle / unknown name / duplicate rejected; missing dependency fails the boot; declared optional dependency is fine; registry read-only; run-once; failing Init stops every Start; yielding Init fails; failing Start fails the boot and `whenReady` never fires; `onFailed` gets structured failures; Start past the timeout fails; Start that yields briefly is awaited; `whenReady` before and after Ready; client `critical = false` continues as Degraded. The two WP1 `Characterization (KNOWN DEFECT -> WP2)` tests were replaced by these. **66 -> 81 tests, all passing.**

### 2.3 Studio evidence (Rojo-synced: Studio and `src/` checksums both `files=156 total=409438626`; one client; mock data)
| Place | Observed |
|---|---|
| Tavern | `[Server] Ready (19 services)`, `ServerLifecycle = Ready`, profile loaded |
| Neighborhood | `[Server] Ready (23 services)`, profile loaded |
| Map | `[Server] Ready (34 services)`, profile loaded, Ghost, 135 containers |
| Neighborhood with an injected `SquadService:Init` error (Studio copy only, restored afterwards and re-verified by checksum) | `[Loader:Server] SquadService:Init failed ...`, `[BootGuard] boot failure ...`, `[Server] Failed`, player kicked with the failure message, no profile loaded, `ServerLifecycle = Failed` |

### 2.4 Residual
- A `Start` that fails *after* other Starts already connected their remotes: the server is marked Failed and everyone is kicked, so no player can use those handlers; the connections themselves are not torn down (no per-service cleanup API exists in 0.2).
- Client `Degraded` is logged but not shown to the player.

---

## WP3. Item ownership and atomic local transactions

### 3.1 Ownership model (0.2 shape kept, no schema change)
- **Authoritative item locations** (an item is in exactly one): `Stash[i]`, `Packed[i]`, `Equipped.Spells[i]`, `Equipped.Armor / Bag / Wand / Trinket`, `Run.Carried[i]`. **Materials** are quantity counts (`Materials[name]`), not UID items. **Records, not ownership:** `Trophies`, `Grimoire`, run summaries, client snapshots, the journal.
- **Owner:** InventoryService only. Source scan (WP1 1.7 + this WP): no other module writes any of those locations. UIDs are server GUIDs, minted only by `InventoryService:CreateItem` for genuinely new items and preserved through every move (stash, equip, pack, bag, extraction).
- **Atomicity argument:** every InventoryService mutation runs on the server's single Luau thread and contains no yield (`task.wait`, `:Wait()`, `*Async`) between its check and its commit (checked by grep), so two requests for the same player cannot interleave inside one operation; the second sees the first's result.

### 3.2 What changed
- **`server/Util/ItemLedger`** (new, pure, unit-tested): `locations`, `audit`, `planTake`, `check` / `apply` (transactions), `moveAll` (extraction), `once` (idempotency), `readOnly`, `isCount`.
- **`InventoryService:Transact(player, tx)`**: one all-or-nothing operation for "pay gold + take materials / stash items (by template or one UID) + grant items / materials". Validates everything first (loaded, finite whole counts, ownership of the UID, enough of everything, known templates, stash capacity unless `force`), then commits with no yields: gold via `DataService:TrySpendGold` first (the only external owner), then the ledger apply. A rejected request changes nothing. Optional `key` = applies once per session (for future receipt-like grants). Journaled with an operation id.
- **Moved onto Transact:** shop purchases (ShopService), research costs (ResearchService), crafting, enchanting costs and salvage (CraftingService).
- **Bugs fixed (Regression tests):**
  1. `TakeFromStashByTemplate` checked each requirement separately, so two requirements for the same template could pass on the same items and then remove fewer than requested while returning success. Now aggregated (`ItemLedger.planTake`).
  2. Crafting's rollback path refunded taken valuables by minting **new** items (new UIDs, condition and trait lost). Crafting is now one transaction, so there is nothing to roll back.
- **Read-only views:** `GetStash`, `GetCarried`, `GetEquipped`, `GetMaterials`, `FindInBag` return deep frozen copies; none of their callers (CraftingService, GearService, PracticeService, UnlockService, ConsumableService, `Spells/Self`) wrote to them (checked).
- **Load-time audit:** every save is audited after migration (duplicate UIDs across all locations, malformed items, retired templates). Problems are logged as `[InventoryAudit]` and flagged with the player attribute `InventoryAudit = "Problems"`. **Nothing is deleted or moved.** A real quarantine store would be a save-schema change and needs founder approval (backlog).
- **Journal:** every successful public mutation (and every Transact) is recorded per player per session (64 newest entries): operation id, operation, detail (UIDs / templates). `InventoryService:GetJournal(player)`.
- **Extraction overflow kept (0.2 rule):** everything carried home goes into the stash even past its size; nothing is dropped (`ItemLedger.moveAll`, characterization test).

### 3.3 Remaining narrow adapters (documented, unchanged)
- `InventoryService:OnInventoryLoaded(callback(player, data))` hands the live save to **RaidService** (resolves a run left over from a crash) and **UnlockService** (moves loot-unlock items out of the stash on load). Both run on load, before any request.
- `DataService:GetData` still returns the live save to the 11 services in WP1 1.7; WP4 handles the gold / settlement side.
- Single-step mutators other services call directly (`AddToStash`, `TakeFromStash`, `TakeFromBag`, `CreateIntoBag`, `TakeSellableFromBag`, `MoveBagToStash`, `LoseRunItems`, ...) stay public: each is one owner operation (no partial state possible) and is journaled.

### 3.4 Cross-profile protocol (design only; nothing built in 0.25)
For future trading / marketplace / gifting between players (two profiles, possibly on two servers). DataStores have **no atomic multi-key writes**, so none of this may rely on one.
1. **Operation id** (GUID) created by the initiator, used as the idempotency key in every step.
2. **Reserve** on the giving profile: move the item (same UID) from its location into an `Escrow` list in *that* profile, tagged with the operation id, and save. Reserved items cannot be used, sold or moved.
3. **Durable record** of the operation in a separate store keyed by operation id: state `Reserved -> Settled | Cancelled`, parties, item UIDs, price.
4. **Settle** on the receiving profile when it is loaded (any server): if it has not seen the operation id, add the item (same UID) and record the id as applied; then mark `Settled`. The giver's escrow entry is cleared the next time the giver's profile loads.
5. **Recovery:** on every profile load, reconcile escrow entries against the operation store (`Settled` -> drop from escrow; `Cancelled` or expired -> back to the stash). Every step is idempotent, so a crash at any point is retried safely.
6. **Global uniqueness** of a UID is never claimed from scanning one profile (the WP3 audit sees one profile only).

### 3.5 Tests
`tests/Inventory.spec.luau` (16): repeated-template aggregation; bound items never taken; invalid counts (0, -1, 1.5, NaN, inf, huge, string); rejected transactions change nothing (short materials, packed-not-stash, equipped-not-stash, foreign UID, unknown grant, invalid / NaN gold, infinite materials, missing reason, full stash); the same item twice in one request; an accepted transaction moves exactly the plan and keeps UIDs / conditions / bound flags; conservation (audit after); two competing requests for the last item; `force`; idempotency key (once; a failed attempt does not burn the key); audit finds duplicates across stash / equipment / bag; malformed + retired items reported, not touched; extraction overflow (characterization); read-only views are frozen. **81 -> 97 tests.**

### 3.6 Studio evidence (Rojo-synced, checksum `files=157 total=462815358` both sides; one client; mock data; real remotes)
| Action (Tavern) | Observed |
|---|---|
| `RequestCraft("Lockpicks")` with 0 Metal | "Needs 3 Metal (you have 0)", gold and stash unchanged |
| `RequestBuy("Armor_ApprenticeRobe")` | gold 50000 -> 49880, stash +1, "Bought Apprentice Robe ..." |
| Unpack a Silver Chalice, `RequestSalvage(uid)` | item gone from the stash, +3 Metal +3 Essence |
| `RequestSalvage` again with the same UID | nothing changes |
| `RequestSalvage("not-my-item")` | nothing changes |
| `RequestCraft("Lockpicks")` with 3 Metal, then again | 3 Lockpicks, Metal 0; second attempt rejected, still 3 |
| Map: break into the Tailor, search its containers | 4 finds, bag 8/8 with conditions kept (W, P, F), no `[InventoryAudit]` warnings |

---

## WP4. Persistence, economy and run settlement

### 4.1 ProfileStore semantics we rely on (vendored, unmodified)
- **Session lock:** `StartSessionAsync` waits for (or steals after a timeout) another server's lock on the same key. A profile is used by one server at a time; another server that takes the lock ends ours (`OnSessionEnd` -> we kick: "Your data was loaded on another server").
- **Saving:** data is written by periodic auto-save and by `EndSession()` (final save + lock release) when the player leaves. `profile:Save()` (used by `DataService:SaveNow`) only *requests* a save; it is **not** proof of a durable write, and nothing in the code treats it as one.
- **Studio:** `Data.UseMockInStudio` uses ProfileStore's in-memory mock; nothing persists. Real persistence evidence needs the test universe (blocker B1).

### 4.2 What changed
- **SaveGuard (new, pure, tested)**, called by `DataService` before anything touches a loaded save:
  - **Future version** (written by a newer server) -> refused: the session ends with the data unchanged and the player is told to rejoin. 0.2 stamped such saves down to v7 (D3).
  - **Malformed** (wrong top-level types, NaN / negative / infinite gold, bad `DataVersion`) -> refused, unchanged, logged.
  - **No `DataVersion`** -> treated as v1, so every migration step runs (0.2 let Reconcile stamp it v7 and skipped every step).
- **Load order is now migrate, then Reconcile**, so every migration step sees the save as it was (0.2 reconciled first, which hid missing steps: D8).
- **Required settlement** (`RaidService:OnSettle(name, step)`, `server/Util/Settlement`): runs once per run end, **synchronously**, right after the core settlement (bag, gold, stats, trophies) and **before** any `OnRunEnded` observer or travel. ProgressionService (XP, Grimoire) and QuestService (quest completion on extraction) moved from observers to settlement steps. A step that errors or yields is logged; the others still run. Everything changes the same profile in the same frame, so it is saved together.
- **Exactly one terminal result:** `Extract`, `Die` and `ReturnSafely` act only while `data.Run` exists and clear it in the same non-yielding step, so a second terminal request (or a death racing an extraction) gets `nil` and grants nothing. Leaving while Red, and stale-run resolution on the next load, use the same settlement.
- **Gold:** `DataService:AddGold` now returns `(ok, credited)`; when the MaxGold cap clamps a credit, the actual amount is returned and logged. Existing callers only use `ok`. Spending stays all-or-nothing (`TrySpendGold`, and `InventoryService:Transact` from WP3 for pay + grant).
- **Released profiles:** QuestService's delayed "survive 60 s" check now confirms the profile is still this server's live one before completing.

### 4.3 Travel and handoff
Run end -> required settlement -> observers (MapSessionService sends the player back after the result). The profile is written when the player leaves the server (`EndSession`) and the destination server's `StartSessionAsync` waits for that lock, so the destination sees the settled data. TravelService already retries a failed teleport (one retry, then the failure callback). A teleport failure can't grant twice: rewards were applied once, before travel, and the run is already cleared.

### 4.4 Remaining `GetData` callers (live save) and why
BroomService (OwnedBrooms), InventoryService (items), ProgressionService (Level / XP / Grimoire), QuestService (Quests), RaidService (Run, Stats, Trophies), ShopService (read: shop gating), UnlockService (Unlocks / Cosmetics), BuildingService (House.Buildings), HouseService (House.Tier / Furniture), ResearchService (Research). Each writes only its own fields (WP1 1.7 scan, unchanged). Replacing these with typed owner snapshots is a broad refactor with no behavior gain in 0.25; kept and listed.

### 4.5 Schema rollout and rollback runbook
- WP4 did **not** bump `DataVersion` (still 7).
- **Before any future bump:** every live server must run a build that contains SaveGuard (0.25+). A 0.2 server would stamp a newer save down. Use Roblox's "Migrate to latest update" / shut down old servers before releasing the bump.
- **Adding a migration:** bump `Template.DataVersion`, add one step to `Util/SaveMigrations` (fill / rename / move; idempotent; keep UIDs), add a fixture to `tests/fixtures/Saves.luau` and the shape to `tests/SaveData.spec.luau`.
- **Rollback:** reverting code is safe only while no save was written by a newer schema. After a bump, roll *forward* (fix + new step); never restore old snapshots over live progress.

### 4.6 Tests
`tests/Persistence.spec.luau` (10 `Regression | ...`): future version refused unchanged; 8 malformed cases refused unchanged (+ non-table); every historical fixture accepted; missing `DataVersion` = v1 and all steps run; migrations before Reconcile; gold credit under / at / over the cap; settlement steps run in order with the same args; a failing step doesn't stop the others; a yielding step is reported. The two WP1 `KNOWN DEFECT -> WP4` tests were replaced by these; the migration characterizations now load exactly like production (guard, normalize, migrate, Reconcile) and still pass for v1 to v7. **97 -> 105 tests.**

### 4.7 Studio evidence (Rojo-synced, `files=159 total=1234673818` both sides; one client; mock data)
| Action (Map) | Observed |
|---|---|
| Break into a cottage, search its containers | XP 0 -> 14 (break-in + searches) |
| Extract at the North Gate (real prompt handler, 5 s channel) | `InRun = false`, XP 14 -> 105 (extraction + value + first-time items, applied by the "Progression" settlement step), no settlement warnings |

### 4.8 Limitations (not claimed)
- No multi-key or cross-server atomicity: each player's settlement is one profile write. Cross-profile flows need the WP3 3.4 protocol.
- Durable-save, session-loss, shutdown and teleport-failure behavior is reasoned from ProfileStore / TravelService code, not exercised: needs the test universe (B1).
- Future-version / malformed refusal is unit-tested; it was not exercised in Studio (the mock store can't be seeded with such a save before load).

---

## WP5. Movement and remote security

### 5.1 Movement (client prediction kept; the server checks)
- **`MovementGuardService`** (new, Common, all places) samples every living character 4x per second against its last accepted position, using **`server/Util/MovementEnvelope`** (pure, tested):
  - horizontal speed = max(`Humanoid.WalkSpeed` (already includes Haste / Slow / Cat form), broom speed while `Flying`, a server-granted burst) x 1.5 slack + 12 studs allowance (latency, jitter, streaming);
  - rising = jump height, broom climb (0.6 x broom speed) or the burst; **falling is never limited**;
  - outside the envelope = a strike; **3 strikes in a row, or one move more than 3x the allowance, puts the character back** at the last accepted position. **Never a kick.** Logged at most every 10 s per player (user id + distances), counted in the `MoveCorrections` attribute.
- **Authorized moves** (`server/Util/MovementGuard`, server-set Player attributes clients can't write): `Context.moveCharacter` (Blink, Shadow Step, Recall, every spell that moves you) marks a teleport; spell knockback (SpellService) and enemy knockback (Enemies/Attacks) grant a 1.5 s burst at the push speed. Respawning resets the anchor.
- **Interaction distance** was already server-checked (`Util/Prompts` checks the trigger distance against the server's character position; EntryService / ExtractionService use it). With the guard, that position can no longer be moved arbitrarily by the client.
- **Studio test helpers** that move a player from a Server `execute_luau` must set `player:SetAttribute("MoveGuardReset", true)` right after, or the guard puts the player back (documented in CLAUDE.md).

### 5.2 Remote audit (all 47 remotes; every `Request*` handler read)
Every client request is declared in `Shared/Net`, has exactly one server handler, rate-limits (`Util/RateLimit`), and checks types and sizes before acting. Two gaps fixed:
1. **PracticeService** `RequestPracticeLoadout(list)`: only `#list` was bounded, so a dictionary-shaped table with any number of keys passed and was iterated. Now it must be a plain list of at most `MaxSpellSlots` entries.
2. **ConsumableService** `RequestUseConsumable(uid, aim)`: the aim vector wasn't checked for NaN / inf before the rate limit (`CastScroll` rejected it later). Now checked first, per CLAUDE.md rule 5.
Static tests now enforce: remotes are created only in `Shared/Net`; every module that handles `OnServerEvent` uses RateLimit; every `Request*` remote has a server handler (and the test fails if it finds fewer than 30); no `Request*` signature carries a damage / templateId / gold / amount parameter.

### 5.3 Tests
`tests/Security.spec.luau` (11): walking and jumping fine; a lag spike that catches up at walking speed fine; a teleport on foot rejected; broom speed only while flying; falling free, rising on foot limited, broom climb fine; a granted burst allowed; NaN positions fail and NaN / negative limits fall back; plus the 4 static remote rules. **105 -> 116 tests.**

### 5.4 Studio evidence (Map, Rojo-synced `files=162 total=744083788`; one client)
| Case | Observed |
|---|---|
| Walk 40 studs (`Humanoid:MoveTo` on the client) | moved 39 studs, no correction |
| Client-side `PivotTo` 300 studs (unauthorized teleport) | put back within 1.5 s (6 studs from the start), `[MovementGuard] corrected ...: moved 293 studs, allowed 18`, `MoveCorrections = 1` |
| Broom (`RequestBroom(true)`, Twig Broom 40 studs/s) for 4 s | flew 152 studs, no correction |
| Fall from 120 studs (server-placed + `MoveGuardReset`) | fell 120 studs, no correction |
| Blink (real `RequestCast` while Red) | moved 19 studs, no correction |

### 5.5 Residual limitations
- The guard checks distance, not path: a client can still clip through a wall within the envelope (no server physics ownership change in 0.25, by design).
- Fly hacks while *not* on a broom are only bounded by the rise limit per sample plus free falling; hovering at a constant height is not detected.
- Mobile / touch input and simulated network latency were not exercised (MCP drives a single desktop client); tolerances are generous on purpose. Part of WP7 / B2.

---

## WP6. Shared stats and effective-power foundation

### 6.1 Current formulas (0.2, unchanged)
- **Gear stats:** each equipped Armor / Bag / Wand / Trinket contributes its trait's `mods` (the instance's own trait, else the template's). Per stat, `Config/GearStats.Rules` decides: `Mult` multiply (default 1), `Add` sum (default 0), `Flag` any true. Police runs use no gear stats.
- **Readers** (`GearService:Get(player, stat)`, server authoritative): SpellService (manaCost, cooldown, spellDamage), spell handlers `Projectile` / `Beam` / `Context` (projectileRange, chainJumps, fire / frost bonuses, ignoreShield, killMana), PlayerStateService (maxMana, healPower), StatusService (walkSpeed, slowResist), BroomService (broomSpeed), FallDamageService (noFallDamage), ConsumableService (healPower), LootService (rareLuck, pristineChance), MerchantService (sellPrice), StateService (ghostTime), GearService itself (plates, lastStand, ambush, killMana). 27 distinct stats are read.
- **Replicated attributes** (display only): `BreakInTime`, `SearchTime`, `ContainerSense`, `Monocle` (GearService); `MaxMana` / `Mana` (PlayerStateService); `BroomSpeed` (BroomService); `Humanoid.WalkSpeed` = base x gear walkSpeed x statuses (StatusService).
- **Gear score** (`Util/GearScore`): sum of equipped tiers, bound items 0. Used for map brackets (QueueService).
- **Recalculation:** GearService recomputes on equip / unequip and on run start / end (police switch), then fires `OnChanged`.

### 6.2 What changed
- **`Shared/Util/Modifiers`** (new, pure, tested): typed modifiers `{ source, stat, value }` with stable source ids (`gear:<slot index>:<slot>:<trait>`; future `race:` / `path:` / `mastery:` / `prestige:` / `premium:` prefixes reserved, nothing grants them). `combine` sorts by (source, stat) so results never depend on table order, rejects and reports duplicate (source, stat), unknown stats, non-finite numbers and non-boolean flags, and applies optional caps after combining (no caps configured: no new balance numbers).
- **GearService** now combines through `Modifiers.fromGear` + `Modifiers.combine`. The slot index in the source id keeps 0.2's combine order exactly, so **every result is identical bit for bit** (parity test over every single trait and every armor x wand x trinket combination). Rejected modifiers are logged (`[GearService] ignored modifier ...`).
- **`Shared/Util/EffectivePower`** (new, **shadow only**): `snapshot(equipped)` = `{ gearScore, power }`, today exactly the 0.2 gear score. Nothing reads it for gameplay or matchmaking; 0.3 adds its weights through its own spec. Snapshots come from persistent sources only; transient buffs stay in StatusService.
- No new stats, sources or player-facing numbers.

### 6.3 Tests
`tests/Stats.spec.luau` (10): parity with the verbatim 0.2 combine for every trait and every armor x wand x trinket combination (>= 100 checked), no gear = defaults, snapshot = gear score; input order never changes the result; duplicate source rejected; NaN / inf / wrong type / unknown stat / missing source rejected and reported; caps clamp; removing a source removes its effect; a synthetic future source (`prestige:1`) combines with gear with no code change. **116 -> 126 tests.**

### 6.4 Studio evidence
Tavern, Rojo-synced: `[Server] Ready (20 services)`; bought and equipped an Apprentice Robe through `RequestBuy` / `RequestEquip` with no `[GearService]` warnings. The numeric parity is proven by the unit tests (the robe's trait doesn't change a replicated attribute).

---

## WP7. Regression and multiplayer test infrastructure

### 7.1 Test infrastructure (what exists)
- **Lune harness** (`tests/run.luau`, `tests/lib/Runtime.luau`, `tests/lib/Test.luau`): loads the real ModuleScripts from the Rojo sourcemap. Additions in 0.25: `Runtime.loadFresh(path, overrides)` (fresh module copy with injected globals: `require`, `warn`, `task`), `tests/lib/FakeModules.luau` (fake module folders for the real Loader), `tests/fixtures/Saves.luau` (a played save for every DataVersion). Randomness is seeded (`Runtime.Random`); time-dependent logic takes the time as input (pure modules) or uses `Util/Clock` (Studio `DebugTimeOffset`).
- **Spec files (9):** Config, Economy, Logic, SaveData (0.2) + Characterization, Lifecycle, Inventory, Persistence, Security, Stats (0.25). Naming: `Characterization | ...` (0.2 behavior kept), `Regression | ...` (intended behavior / fixed bugs). **127 tests.**
- **Static source rules as tests:** remotes only in `Shared/Net`; every request handler module rate-limits; every `Request*` remote has a handler; no damage / templateId / gold / amount request parameters; Studio-only hooks (`DebugSetLoadout`, `DebugPromptTrigger`) are behind `RunService:IsStudio()` and Studio starting items / gold behind the mock store.
- **Studio** (real engine, real remotes, one client, mock ProfileStore) via the MCP tools; Rojo sync proven by `tools/studio-checksums.ps1` = the Studio-side snippet.

### 7.2 Regression matrix (every bug fixed in 0.25)
| # | Bug (0.2 baseline) | Test (expected) | Fixed in | Evidence |
|---|---|---|---|---|
| R1 | A failing Init/Start only warned; the server kept running | `Lifecycle.spec` "a failing Init stops the boot ...", "a failing Start fails the boot ..." | WP2 `d15b07b` | Studio: injected SquadService Init error -> `Failed`, player kicked, no profile loaded |
| R2 | Undeclared cross-place dependencies (19) | `Lifecycle.spec` "reading a missing dependency fails ...", "declared optional dependency ..." | WP2 | all 3 places boot `Ready` |
| R3 | Repeated templates in `TakeFromStashByTemplate` passed on the same items | `Inventory.spec` "repeated requirements for one template are added up" | WP3 `ec1b6f1` | unit |
| R4 | Crafting rollback re-minted valuables (new UIDs, lost condition) | `Inventory.spec` "an accepted request moves exactly what it planned ...", "rejected requests change nothing" | WP3 | Studio: craft with / without materials |
| R5 | Other services got live item arrays | `Inventory.spec` "other services get frozen deep copies" | WP3 | unit |
| R6 | Future-version saves stamped down to the current version | `Persistence.spec` "a save from a future version is refused" | WP4 `6903e20` | unit (mock store can't be seeded) |
| R7 | Saves without DataVersion skipped every migration; Reconcile ran first and hid missing steps | `Persistence.spec` "... treated as v1 ...", "migrations run before Reconcile ..." | WP4 | unit + all fixtures migrate |
| R8 | XP / Grimoire / quest completion depended on spawned observers | `Persistence.spec` settlement tests | WP4 | Studio: extraction XP 14 -> 105 via the settlement step |
| R9 | Gold cap clamping was silent | `Persistence.spec` "at or near the cap ..." | WP4 | unit |
| R10 | Practice loadout accepted dictionary tables of any size | (handler; covered by the static RateLimit rule) | WP5 `aeae532` | code review |
| R11 | Consumable aim not NaN-checked before the rate limit | (handler) | WP5 | code review |
| R12 | No server check of client movement | `Security.spec` movement envelope tests | WP5 | Studio: 300-stud client teleport corrected; walk / broom / fall / Blink not |
| R13 | `tools/studio-checksums.ps1` never matched (folder modules, sort order) | (tool) | WP2 | both sides `files=162 ...` equal |

### 7.3 Adversarial sequences run (Studio, one client)
| Sequence | Expected | Observed |
|---|---|---|
| Death in the middle of an extraction channel, then trigger the extraction again | one outcome (death), no extraction reward | XP 10 -> 10, run ended as a death; the next Ghost run is the Studio auto-restart |
| Same salvage UID twice; forged UID | second / forged changes nothing | nothing changed (WP3 3.6) |
| Craft with nothing; craft twice with materials for one | rejected / second rejected | as expected (WP3 3.6) |
| Client teleports itself 300 studs | corrected | corrected in 1.5 s (WP5 5.4) |
| Core service Init throws | no gameplay, no profile load | as expected (WP2 2.3) |

### 7.4 Performance baseline (Map, Studio, one client)
35 services, 43 buildings, 135 containers, 33 enemies, 24 townsfolk: server heartbeat **avg 16.7 ms, worst 20.3 ms** over 301 frames (5 s); 2,868 instances in Workspace. `Stats:GetTotalMemoryUsageMb()` = 1,939 MB, but that is the whole Studio process (editor included), not a server figure. No optimization claims are made.

### 7.5 Pending (release blockers, not passed)
- **B2 multiplayer:** squads, police vs Red, constables vs player police, two players looting / extracting at once, disconnect / rejoin. Needs Studio "Clients and Servers" (2-3 players) run by a person: the MCP tools drive one client.
- **B1 published travel / persistence:** real teleports between Tavern / Map / Neighborhood, session locks, settlement across a teleport, save after shutdown. Needs the test universe (WP1 1.10).
- **Touch input and network latency** emulation: not available to the tooling; to be run with the Device Emulator + Network simulator by a person.

---

## WP8. Integration, documentation and release

### 8.1 Docs updated to match the code
`docs/ARCHITECTURE.md` (boot + 0.25 owner rules, MovementGuardService, `Stats.Raids` fixed: D10), `docs/CODING.md` (9b: how to use the 0.25 foundations, add content, add a migration, verify a feature), `CLAUDE.md` (services, utils, test helpers, next steps). This file holds the dependency / ownership tables (1.6 - 1.8), the security contract (8.3), the test matrix (7.2) and the runbooks (4.5, 1.10). Version applicability: `docs/DESIGN.md`, `docs/CONTENT_T1.md` and `docs/UPDATE_0.2.md` describe 0.2 gameplay, which 0.25 did not change; 0.3 specs supersede them only where they say so.

### 8.2 State diagrams
Transaction (`InventoryService:Transact`):
```
request -> [types / counts / reason valid?] -no-> rejected (nothing changed)
        -> [enough materials, items, UID owned, templates known, stash room?] -no-> rejected
        -> [enough gold?] -no-> rejected
        -> commit (no yields): spend gold -> remove items/materials -> grant -> journal -> snapshot
           (key given and already applied -> return the first result)
```
Run settlement (`RaidService`):
```
InRun --Extract / Die / ReturnSafely / leave-while-Red / stale-on-load--> [data.Run present?] -no-> nil (nothing granted)
      -> core: bag -> stash or lost, gold, stats, trophies, data.Run = nil (same frame)
      -> required steps (OnSettle, synchronous): Progression (XP, Grimoire), Quests
      -> observers (OnRunEnded, spawned): UI, sessions, travel back
```
Boot (`Loader`): `Booting -> (all Init ok) -> (all Start returned in time) -> Ready`, any server failure `-> Failed` (BootGuard kicks, no profiles), client failures `-> Degraded`.

### 8.3 Security contract (server)
1. Clients send intent only; every remote is declared in `Shared/Net` and validated in the order types -> NaN / inf / size -> rate limit -> loaded / state -> rules (static tests: 5.2, 7.1).
2. Items, gold, XP, quests and settlement are computed and owned on the server; client UIDs only *identify* an item the server then checks is the player's.
3. Movement is client-simulated but checked; corrections, never kicks; server moves are authorized explicitly.
4. A server that failed to boot never serves gameplay or touches a save; a save from a newer version or a malformed save is never modified.
5. Studio-only hooks and mock grants are gated by `RunService:IsStudio()` / the mock store (static test).
No invariant has a production off-switch.

### 8.4 Decision log
| Decision | By | Where |
|---|---|---|
| Baseline = `46bbe94` (tag `v0.2-baseline`), branch `feature/update-0.25` | founder | WP1 |
| Archive the old roadmap as superseded | founder | WP1 |
| `-ToolDir` instead of installing Rokit / changing PATH | founder | WP1 |
| `main` only fast-forwarded to the accepted 0.2 baseline after review + approval; no unfinished 0.25 work on `main` | founder | WP1 |
| Finish all of 0.25 in one pass (per-WP commits kept for review) | founder | after WP1 |
| Optional dependencies are declared per module, enforced by a guarded registry (no central dependency graph file) | Claude | WP2 |
| Client boot failures degrade instead of failing | Claude (spec: "optional client visual failure must not block") | WP2 |
| Inventory audit reports only; quarantine storage deferred (would need a schema change) | Claude (spec: no schema change without approval) | WP3 |
| No DataVersion bump in 0.25 | Claude | WP4 |
| Movement: correct, never kick; generous tolerances | Claude (spec) | WP5 |
| Effective power stays a shadow (= gear score) | Claude (spec: no 0.3 weights) | WP6 |

### 8.5 Known limitations (accepted risks need founder sign-off)
- **B1 (blocker):** no published test universe: teleports, session locks across servers, durable saves and settlement across a teleport are reasoned from code, not tested.
- **B2 (blocker):** no multiplayer run: squads, police, constables vs player police, concurrent looting / extraction untested with 2+ clients.
- Movement guard checks distance, not path (wall clipping, hovering without a broom are not detected); touch input and latency not emulated.
- Inventory audit flags problems but has no quarantine store.
- Required settlement steps can't be rolled back: a failing step is logged while the core settlement stands (no lost items or gold, but that step's reward is missing).
- `GetData` still hands the live save to 11 owner services (each writes only its own fields).
- Unexplained Studio asset warning D9.
- A Start that fails after others connected their remotes leaves those connections in place (all players are kicked, so nobody can use them).

### 8.6 0.3 backlog (out of scope here; each needs its own approved spec)
Races / classes / paths and their stat sources (plug into `Modifiers`), effective-power weights and power-based matchmaking (plug into `EffectivePower`), 6 spell slots, revised Ghost / crime rules, insurance, prestige, global trading / marketplace / premium fulfillment (use the WP3 3.4 escrow protocol), an inventory quarantine store (schema change), per-service shutdown / cleanup API.

### 8.7 Release checklist (state at the final 0.25 commit)
- [x] All automated checks pass on the final commit (local + CI): see the commit's CI run.
- [x] All three place kinds boot `Ready` in Studio from the final commit (Rojo-synced, checksums equal).
- [x] Every bug fixed in 0.25 has a regression test (7.2).
- [x] No 0.3 features, no balance / map / visual / save-schema changes.
- [ ] Independent Codex review of each WP commit (`337fb99`, `d15b07b`, `ec1b6f1`, `6903e20`, `aeae532`, `716d331`, `463d965`, and the WP8 commit).
- [ ] **B2** multiplayer smoke tests (2-3 clients).
- [ ] **B1** published test-universe travel / persistence tests.
- [ ] Founder acceptance; then tag the release and decide on `main`.

---

## Corrective batch (Codex audit: H01-H03, M01-M03)

### C.1 H01 Durable extraction settlement (save schema v8)
- **Schema change:** `DataVersion` 7 -> **8** adds `Settlements` (owner RaidService): run settlements whose required steps haven't all succeeded, `{ Id, Outcome, MapId, Gold, Reason?, Items, Done = { [step] = true }, At }`. Migration step v7 -> v8 fills `Settlements = {}` (idempotent, nothing else touched); fixture `v8` added; shape `[8]` recorded; `SaveGuard.REQUIRED_SINCE.Settlements = 8`. Runs now get an `Id` (GUID) when they start (inside `Run`, not a template field).
- **Recoverable boundary:** the record is written into the save in the **same frame** as the core settlement (bag, gold, stats, trophies), so both are saved together or not at all. Each required step (`OnSettle`: Progression, Quests) is marked `Done` when it succeeds; the record is removed only when all steps are done. A failing step is logged ("kept for retry") and **retried on the next load on any server** (`RaidService:RetrySettlements`, called first in `resolveOnLoad`); a done step never runs again, so nothing is lost or granted twice.
- **Persistence before travel:** `DataService:SaveAndWait(player, timeout)` returns true only when ProfileStore fires `OnAfterSave` for this active session. MapSessionService waits for it (retrying, the player stays in the map with "Saving your run before travelling...") before `TravelService:ToTavern`; nothing reports a save that didn't happen. If the player leaves while waiting, the session end writes the data. (Studio skips the wait: no real DataStore.)
- **Rule for steps** (CODING 9b): checks first, mutations last, no yields; a step that errors after mutating would be retried (documented; both current steps mutate last).
- **Rollout:** like any bump, every live server must run this build before v8 saves exist (an older 0.25 build would refuse them as "future", which is safe; a 0.2 build would stamp them down, so retire 0.2 servers first).

### C.2 H02 Interaction range uses server-accepted movement
`Util/MovementGuard` now holds each player's last accepted position (written by MovementGuardService) and `verifiedPosition` = the current position if reachable from the accepted one under the envelope, else the accepted one. Used by: every server-checked prompt (`Util/Prompts`: looting, break-in / lockpick / breach / key / window, extraction start, merchants, fishing, quest prompts), the extraction channel radius, lockpick timing presses, fishing reels, quest givers and landmarks, Knock's channel, and **every spell cast** (`SpellService` refuses a cast with reason "Moving" while the current position isn't accepted, which covers Telekinesis looting and all spell origins). Authorized server moves (`teleported`), bursts (`allow`), brooms and falling behave as before.

### C.3 H03 Corrupt profiles are refused and preserved
- **Before ProfileStore loads a key**, DataService reads the stored record itself: ProfileStore replaces a structurally invalid record with a fresh template ("Invalid profile was overwritten"), which would wipe the player. `SaveGuard.checkRaw` mirrors ProfileStore's own test; a corrupt record is **never passed to ProfileStore**, a copy goes to the `<StoreName>_Quarantine` DataStore (`<key>:<time>`), and the player is told to contact support. If the record can't be read (3 tries), the player is not loaded at all (fail closed).
- **Valid record, damaged contents:** `SaveGuard.check` now also refuses a save that lacks a field its own version always had (instead of Reconcile refilling, e.g., an empty stash) and any inventory with duplicate UIDs or items without uid / id. Refused saves are quarantined (copy) and the session ends **unchanged** (not migrated, not reconciled), before any economic operation exists for that player. Retired templates are still accepted.
- Quarantine writes are skipped on the Studio mock store.

### C.4 M01 Overflowing stashes
The capacity rule is now "an operation may not grow a stash past its size": anything that keeps or lowers the item count works on an overflowing stash (salvage, research, enchanting, a 1-for-1 craft); buying or a craft that adds items is refused. CraftingService no longer pre-checks space itself (Transact decides; the "Your stash is full." message is kept).

### C.5 M02 Startup failures
A module that errors while loading (`require`) is a recorded `Require` failure and publishes `Failed` (before, it crashed the Loader and the state stayed `Booting`, so BootGuard never acted). On a server, no further `Start` launches once anything failed; a module never starts after a `StartAfter` predecessor failed or timed out (client too); a `Start` that completes after the timeout can't make the boot Ready.

### C.6 M03 Transaction atomicity
`Transact` now creates new items before anything changes, applies item changes against a snapshot under `pcall` and rolls back on any error, and spends gold **last**; if the debit fails, the item changes are rolled back. A gold debit can't happen without its item changes, and a half-applied transaction can't remain. `ItemLedger.apply` errors instead of silently skipping a grant.

### C.7 Tests and evidence
- `tests/Corrective.spec.luau`: **28 service-level failure-injection tests** running the real InventoryService, RaidService, DataService, Loader and MovementGuard under Lune with fake engine services (`tests/lib/Services.luau`; `Runtime.loadFresh` now propagates fakes / module substitutes to nested requires). Covers: overflow salvage / research / enchant / same-count craft / growing craft / shop; commit-time debit failure, mint failure, mid-commit error (rollback), UID identity; pending settlement after a failing step, survival across save + new server, exactly-once retry, second terminal request / late death; corrupt raw record never reaches ProfileStore + quarantine, missing-field and duplicate-UID refusal with data unchanged, unreadable record fail-closed, valid v7 -> v8; `SaveAndWait` only on confirmation; require failure, dependents of failed / timed-out predecessors, nothing starts after a server Start failure, late completion stays Failed; range from the accepted position after an unexplained jump, ordinary movement, authorized teleport. Plus the v8 fixture in the migration characterizations. **127 -> 156 tests**, all existing tests kept.
- Studio (Rojo-synced, `files=164 total=430094277` both sides; one client, mock data): Map: legit search 3 -> 0 items; a search right after an **unauthorized 463-stud jump: refused** (1 -> 1) and the player put back; extraction settled (XP 10 -> 87), no settlement warnings; Tavern purchase works (gold 50000 -> 49880); all three places `Ready`.

### C.8 Remaining limitations
- Real durability (OnAfterSave against DataStores, quarantine writes, cross-server retry of a pending settlement, travel after a confirmed save) is unit-tested with fakes only until B1 runs.
- A required step that errors **after** mutating would be retried and could apply twice; current steps mutate last.
- The pre-read adds one DataStore read per join.
- Movement checks distance, not path (unchanged).

---

## Corrective batch 2 (Codex targeted review of 181a067: H01, H02, H03, M02)

Each acceptance case was first written as a failing test against `181a067` (`tests/Corrective2.spec.luau`): **14 failed** for the confirmed defects (duplicated XP on retry: 119 vs 57; retries never stopping; travel with pending rewards; a stale save acknowledgment authorizing travel; a missing anchor / pending reset / rejected position authorizing interactions; the real ProfileStore replacing a corrupt record with a template; a timed-out Start resuming; remotes left live after a failed boot). All pass now.

### C2.1 H01 atomic, exactly-once settlement and durable travel
- **Atomic steps:** before each required step runs, the whole save is snapshotted; if the step errors or yields, the save is restored exactly (and the owner re-publishes its replicated state), so a retry starts from the state before it. A yielding step is cancelled so it can't resume and change data later. `Done` is set in the same frame as the step's successful changes. No reliance on a coding convention.
- **Bounded:** at most 5 attempts per step per server session, then the record is marked `Stuck` (kept in the save for support, logged); a new server (rejoin) gets fresh attempts.
- **Travel:** `MapSessionService` travels only when (1) no settlement is pending (it retries them first), and (2) `DataService:SaveAndWait(player, timeout, accept)` confirms a write whose **saved data** shows this run settled (no `Run` with this run id and no pending record for it). An earlier save finishing late is ignored; a lost / inactive session never confirms. Bounded: 5 tries, then the player stays (message shown; leaving is safe because the session end writes the data).

### C2.2 H02 only accepted positions authorize
`verifiedPosition` returns the current position only if it is reachable from the accepted anchor, or from the **server-named destination** of a pending authorized move (`MovementGuard.teleported(player, destination)`; the reset attribute now holds that Vector3), and **nil otherwise**: no anchor, a bare reset flag, or a rejected position authorize nothing (no fallback to the old anchor). Spawns set the anchor from the server's spawn position at `CharacterAdded`. Studio evidence on open ground: walk 29 studs, Blink 19, broom 111 studs, 0 corrections; a 208-stud unauthorized jump was corrected and its search refused (2 -> 2).
**Runtime cases still to validate (B2 / device):** mobile touch movement, high latency (200 ms+), Feather Fall + broom dismount mid-air, knockback chains from several enemies, seated / ragdoll states, the first 0.25 s after a respawn (interactions are refused until the first accepted sample).

### C2.3 H03 the acquired record itself is validated
Minimal ProfileStore patch (`licenses/README.md`): with `params.RefuseOverwrite`, a corrupt record found **inside** the atomic `UpdateAsync` acquisition is refused (transform returns nil, so the write is cancelled and the record stays unchanged; no session lock is taken) instead of being replaced with a template. DataService passes the callback, stops the session loop via `Cancel`, quarantines a copy and kicks with the support message. The earlier pre-read stays as an early check. The test runs the **real** ProfileStore over a fake DataStore and corrupts the record between any earlier read and the acquisition: the record is unchanged, the player isn't loaded.

### C2.4 M02 containment
A `Start` that misses the readiness deadline is cancelled (`task.cancel`): it can't resume and finish initializing late. For side effects it already made, BootGuard isolates the server on failure: it destroys every remote (disconnecting every handler) and kicks everyone; DataService never loads a profile.

### C2.5 Test changes
**156 -> 173 tests** (17 new, `tests/Corrective2.spec.luau`, real RaidService + ProgressionService + QuestService, MapSessionService, DataService, the real ProfileStore, Loader, BootGuard, MovementGuard). Three round-1 expectations were **superseded by this round's requirements** and updated, each marked "round 2" in the test: a timed-out Start finishing late (now: never finishes), range measured from the old anchor after a rejected jump (now: nothing authorized), `teleported(player)` without a destination (now: requires one). No other existing test changed.

### C2.6 Found, not fixed (outside scope, needs founder approval)
**0.2 quest defect:** "Pristine Taste" (`ExtractCondition`, condition `"Pristine"`) compares the condition **name** with the stored condition **code** (`"P"`), so it can never complete. One-line fix in QuestService (compare `ItemRules.conditionOf(item)`), not applied in 0.25 because it changes gameplay outcomes. **Fixed on `feature/update-0.3`** with founder approval (2026-11-30); regression tests in `tests/Corrective2.spec.luau`.

### C2.7 Evidence
Full check set green (StyLua, Selene 0 / 0, luau-lsp 0 errors, 173 / 173). Studio Map (Rojo-synced, `files=164 total=863681970` both sides): legit search, refused search after an unauthorized jump, Blink, walking, broom, extraction (XP 12 -> 95).

---

## Founder instructions: the remaining release tests (B1, B2)

Use **test accounts only**. Nothing below touches the production experience.

### B1. Isolated published test universe (persistence + travel)
1. **Create the experience.** Roblox Creator Dashboard -> Create -> new experience "Arcane Extraction TEST" (owned by you, not a group used for production). Do not reuse the production experience.
2. **Create three places** in it: Tavern (the start place), Map (Hollowmere), Neighborhood. Note the three PlaceIds.
3. **Publish the build to each place.** On `feature/update-0.25`, in Studio with Rojo connected: open the TEST experience's Tavern place -> File -> Publish to Roblox; repeat for Map and Neighborhood (same Rojo source each time).
4. **Map the place ids** (on a local test branch, never production ids): add `[<TavernId>] = { kind = "Tavern" }`, `[<MapId>] = { kind = "Map", mapId = "Map1" }`, `[<NeighborhoodId>] = { kind = "Neighborhood" }` to `src/shared/Config/Places.luau` `ById`, publish all three places again. (Tell Claude the ids and it can make this change.)
5. **Enable API access:** TEST experience -> Settings -> Security -> "Enable Studio Access to API Services" ON (DataStores of this experience are separate from production).
6. **Run these on the live TEST servers** (play from the website / app, not Studio), and record the result of each:
   1. New account joins the Tavern -> leaves -> rejoins: gold and starter items are the same.
   2. Buy something in the Tavern, leave immediately, rejoin: the item and the reduced gold are both there.
   3. Join a map from the Tavern map board -> break in, loot, sell to the fence -> extract. Expected: "Saving your run before travelling..." may flash, then you arrive in the Tavern with the loot in your stash, the gold and XP added.
   4. Same as 3, but close the Roblox app right after the extraction starts (during the 5 s channel): rejoin -> either the run counts as a death if you were Red (0.2 rule), or the extraction is complete; never both, never duplicated loot.
   5. In a map as Red, close the app: rejoin -> death applied once (bag lost), message shown.
   6. Teleport Circle at home -> map -> extract -> back: everything persists.
   7. Join on two devices with the same account at once: the second session takes over, the first is kicked with "loaded on another server"; data is not duplicated.
7. **Send Claude** the Developer Console (F9) server output of each run, plus any `[DataService]`, `[RaidService]`, `[InventoryAudit]`, `[MovementGuard]` lines.

### B2. Multiplayer (Studio, 2-3 players)
1. In Studio (Rojo connected, `feature/update-0.25`): Test tab -> Clients and Servers -> 2 Players (3 for the police case) -> Start.
2. Run and record:
   1. **Squad:** player 1 invites player 2 in the Tavern, both join the map together, both extract.
   2. **PvP:** both break in (Red), one kills the other: the victim loses the bag, the killer can loot nothing illegally; both runs end once.
   3. **Police** (set Workspace attribute `StudioRole = "Police"` for one run): the police player takes down a Red player: bounty paid once; police can't loot.
   4. **Constables vs police:** with a player officer present, a loud break-in alerts the officer (no NPC constables); without one, constables come.
   5. **Concurrent looting:** both players search the same container at the same moment: each item ends up with exactly one player.
   6. **Disconnect / rejoin:** close one client while it is Red in a map; the other keeps playing normally.
   7. **Movement:** fly brooms, Blink, fall from the bell tower, get knocked back by a Bandit Brute, with both players: no `[MovementGuard] corrected` lines and no refused interactions for legitimate play.
3. Optional: Test -> Device emulator (phone) for touch controls; Network simulator (e.g. 200 ms) for one run of 2.1 and 2.7.
4. Send Claude the Output window of the server and both clients.

---
*0.3 features (races, classes, trading, insurance, new crime rules, 6 spell slots) are out of scope for 0.25 and tracked separately.*
