# Arcane Extraction: Coding Guide

How code is written here so it stays easy to change. `CLAUDE.md` has the hard architecture rules; this file explains the everyday habits behind them, with the patterns to copy. Check new code against the checklist at the end.

## 1. Where things go

| You're adding... | Put it in | Not in |
|---|---|---|
| A number, price, list, chance, timing | `src/shared/Config/*.luau` | Logic files |
| Server game logic for one topic | A new Service in `Services/Common` or `Services/<Place>` | An existing service that's "close enough" |
| Client screens / input for one topic | A new Controller in `Controllers/Common` or `Controllers/<Place>` | `init.client.luau` |
| A remote | `src/shared/Net.luau` (with a comment of its arguments) | `Instance.new("RemoteEvent")` anywhere |
| Small server helper used by 2+ services | `src/server/Util/` (RateLimit, Prompts, Clock, Build) | Copy-pasted into each service |
| UI pieces used by 2+ screens | `src/client/Util/` (Ui, ItemUi, Stations, StashWindow, ShopWindow) | Copy-pasted into each controller |
| Map/lobby content lookup | A CollectionService tag in `Shared/Util/MapTags` | Hard-coded instance paths |

A service should fit in one sentence ("owns X"). If it needs "and also", split it.

## 2. One owner per piece of data

Every saved field has exactly one service that writes it (listed in the `DataService` header and `docs/ARCHITECTURE.md` §4). Everyone else **reads** it or **asks the owner** through a function.

- Good: `DataService:TrySpendGold(player, price)`, `InventoryService:TakeFromStashByTemplate(...)`.
- Bad: `data.Gold -= price` inside ShopService.

When another system needs to change how an owner behaves, the owner exposes an explicit hook instead of the other system reaching in. Example: police loadouts use `PlayerStateService:SetLoadoutOverride` and `CombatService:SetPlateOverride`; neither of those services knows police exist.

## 3. Remote handlers: always the same shape

```lua
local canRequest = RateLimit.new(0.3) -- one limiter per remote, at the top of the file

local function onRequestThing(player: Player, arg: unknown)
	-- 1. types and ranges (everything from the client is untrusted)
	if typeof(arg) ~= "string" or #(arg :: string) > 32 then
		return
	end
	-- 2. rate limit
	if not canRequest(player) then
		return
	end
	-- 3. state (loaded? in a run? right place? alive?)
	-- 4. game rules (can afford? owns it? in range?), tell the player why with Notify
	-- 5. do it: check everything that can fail BEFORE taking anything
end
```

- The client sends **intent** (a slot, an offer id, a uid it owns). The server looks up prices, damage, items and positions itself.
- Silent `return` for things a normal client never sends (wrong types, spam). A `Notify` with a reason for things a real player can hit ("Not enough gold").
- Take payment **last**, after every other check, and refund if a later step can still fail.

## 4. Items never get copied

Items are created only by `InventoryService:CreateItem` and always **moved** in one step. If you're writing code that puts an item somewhere, the same code must remove it from where it was. Selling, research costs and shop purchases all follow this.

## 5. Services talk through registries and signals, not globals

- Grab other services in `Init(registry)`. Never `require` another service file directly.
- `Init` must not yield. `Start` connects events.
- To react to something another service does, use its signal-style hook (`OnLoaded`, `OnRunStarted`, `OnRunEnded`, `OnDamaged`, `OnEquippedChanged`) instead of having it call you.
- Optional services (only in some places) are read from the registry and checked for `nil` (e.g. `StateService` only exists in maps).

## 6. Time, randomness and testing hooks

- Real-time timers that span sessions use `Clock.now()` (Studio can fast-forward with `DebugTimeOffset`).
- Studio-only helpers are guarded by `RunService:IsStudio()` or `DataService:IsUsingMock()` and documented in `CLAUDE.md`. They must never affect live servers or real saves.

## 7. Style

- `--!strict` at the top; explicit types on public functions; `unknown` for remote arguments.
- Header comment on every module: what it owns, the rules it enforces, what it replicates.
- Mark placeholder design numbers `[DEFAULT]` in config and in `docs/DESIGN.md`.
- Name things after the game concept (`MakeRed`, `CanLoot`), not the mechanism (`SetFlag2`).
- No dead code, no commented-out code. Git remembers.
- Clean up per-player tables on `PlayerRemoving`. Use weak keys for tables keyed by instances that can be destroyed.

## 8. Automatic checks

Four checks run on every push and pull request (GitHub Actions, `.github/workflows/checks.yml`). Run the same thing locally before committing: `powershell -File tools/check.ps1`. Tool versions are pinned in `rokit.toml` (install once with `rokit self-install`, then `rokit install`).

| Check | Tool | Catches |
|---|---|---|
| Format | StyLua (`stylua.toml`) | Style drift. Fix with `stylua src tests`. |
| Lint | Selene (`selene.toml`) | Unused variables, shadowing, wrong Roblox API use. |
| Types | luau-lsp, strict | Nil access, wrong argument types, typos in config fields. Must stay at 0 errors. |
| Unit tests | Lune (`tests/*.spec.luau`) | Pure logic that breaks silently: config cross-references, economy rules (no buy-sell loop), loot rolls, item rules, gear score, spell slots, projectile math, save shape. |

- **What gets unit tests:** pure functions and config. Put testable logic in a pure module (`Util/LootRoll`, `Util/ItemRules`, `Util/SpellSlots`) and keep the service as a thin caller. Services that touch players, remotes or physics are tested in Studio.
- `tests/lib/Runtime.luau` loads the real modules from Rojo's sourcemap, so specs require them by game path: `Runtime.require("ReplicatedStorage/Shared/Util/ItemRules")`.
- Registry services stay untyped (`local CombatService: any`); type everything else.
- **Quick runs:** `lune run tests/run <word> [<word>...]` runs only the spec files whose name contains a word (e.g. `lune run tests/run Schools047 Recipes`) and says `FILTERED RUN` at the end. Use it while iterating.
- **Speed options (`docs/audits/0.47/TEST_PERFORMANCE.md`):** `--timing` (or `TEST_TIMING=1`) adds the slowest spec files, the slowest tests and module-load statistics after the normal report. `--jobs N` runs every spec file in its own `lune` process, N at a time, and prints the same result lines in the same order (it uses `lune` from PATH, or set `LUNE=<path to lune>`). The default serial run is unchanged, and CI uses it.
- **When the full suite is required** (founder FA-0.47-14, 0.47 onward):
  - Always for substantive changes to save schemas / migrations, shared combat and spell infrastructure, economy transactions and reward settlement, security and remote validation, cross-server persistence, or shared infrastructure that several systems use. When unsure, run it.
  - Always on the final integrated tree before chapter or update acceptance.
  - Low-risk merges (docs, isolated config, catalogue regeneration, lane-local features) use targeted specs, the static checks and the regen check, and reuse earlier full-suite evidence for unchanged code.
  - Never skip, weaken or delete a test to save time.
- **Pin invariants, not progress.** Test what must always hold: per-item rules, `chapter.size == #entries`, "every pending item has an owner row". Don't pin numbers that later content legitimately changes, such as live-item counts or Grimoire chapter versions. For those use a floor (`toBeAtLeast`) or a ceiling (`toBeAtMost`), so a regression still fails and new content doesn't. Exact counts are right only for fixed authored catalogues (16 bosses, 49 lineages, a bible fixture's row count).

## 9. Save data (can't be fixed later)

A messy save format stays with players forever. Every change to `Config/Data.Template`:
1. bumps `Template.DataVersion` by 1,
2. adds one step to `src/server/Util/SaveMigrations` (`Steps[n]` upgrades version n to n+1; an empty step is fine for a plain new field, since ProfileStore's Reconcile fills defaults),
3. records the new shape in `tests/SaveData.spec.luau`.

Never rename or delete a saved field without a migration step that moves the data. The save test fails if the template's shape changes without all three.

## 9b. Foundations added in 0.25 (how to use them)
- **New service needs a module that only exists in some places** (e.g. a Common service using `StateService`): list it in `MyService.OptionalDependencies = { "StateService" }` and nil-check it. Otherwise the boot fails with `missing dependency`. Need another service's `Start` to finish first? `StartAfter = { "Other" }` (rare).
- **Changing items:** never touch `Stash` / `Equipped` / `Packed` / `Run.Carried` / `Materials` outside InventoryService. For "pay + take + grant" use `InventoryService:Transact(player, { reason = "Feature:thing", spendGold, takeMaterials, takeFromStash, takeUid, grantToStash, grantMaterials, key? })`: it checks everything first and changes nothing on failure. Getters (`GetStash`, `GetEquipped`, ...) return frozen copies.
- **Run-end rewards** that must never be lost: `RaidService:OnSettle("Name", function(player, data, summary) ... end)` (synchronous, no yields). UI / analytics: `OnRunEnded` (spawned, after settlement). Steps are durable (a failed step is retried on the next load, once): do all checks first and all mutations last, so a retry never applies twice.
- **Moving a character on the server:** `Context.moveCharacter` (spells) or call `Util/MovementGuard.teleported(player)` after your own `PivotTo`; a server-caused push calls `MovementGuard.allow(player, seconds, speed)`. Test scripts: set `MoveGuardReset` after teleporting a player.
- **A new persistent stat source** (later: race, path, ...): produce `Shared/Util/Modifiers` modifiers with a stable `prefix:id` source and combine them with the gear modifiers; never add a second stat engine.
- **Adding a migration:** bump `Template.DataVersion`, add one idempotent step to `Util/SaveMigrations` (keep UIDs), add a fixture to `tests/fixtures/Saves.luau` and the shape to `tests/SaveData.spec.luau`. A new top-level field also goes into `SaveGuard.REQUIRED_SINCE` with its version. Every live server must already run a SaveGuard build (0.25+) before the bump ships (`docs/UPDATE_0.25.md` 4.5).
- **Adding content** (spell, item, building, enemy, quest): still config only (`Shared/Config/...`); the config tests catch broken references.
- **Verifying a feature:** `powershell -File tools/check.ps1 [-ToolDir ...]`, then a Studio run (Rojo-synced; prove it with `tools/studio-checksums.ps1`) through the real remotes, then record it. Tests are named `Characterization | ...` (keeps 0.2 behavior) or `Regression | ...` (intended behavior / fixed bug); a `KNOWN DEFECT` characterization is replaced, never just deleted, when its bug is fixed.

## 10. Checklist for every change

- [ ] New numbers live in config, marked `[DEFAULT]` if not decided by Radu.
- [ ] New player-facing text (Notify messages, labels, buttons, titles) is a key in `Config/Strings` read with `Text.get` / `Text.format` (`{name}` placeholders), never an inline literal (MON.11, `tests/Strings046.spec`).
- [ ] A new touch action uses `Client/Util/TouchActions` (its own button in the touch bar), never a `ContextActionService` touch button: the Roblox touch-button limit silently drops buttons (0.46 D46-08).
- [ ] A change that implements or alters an approved requirement updates its status in `docs/audits/0.46/status/WPxx.json` (then `tools/audit/apply_status.py`, `lune run tools/audit/register`, `tools/audit/report.py`). VERIFIED_RUNTIME needs a recorded Studio run in `docs/audits/0.46/runtime/`.
- [ ] An invented value is marked `[DEFAULT] (<version> autonomous design)` and added to that update's design log.
- [ ] Each new saved field has exactly one owner, written down in the DataService header and ARCHITECTURE §4.
- [ ] Every new remote is in `Net.luau` and its handler follows §3 (types → rate limit → state → rules → act).
- [ ] No item is copied; every move removes from the source.
- [ ] Nothing copy-pasted that already exists in `Util/`; if you needed it twice, it belongs in `Util/`.
- [ ] Per-player state is cleaned up on leave.
- [ ] `docs/DESIGN.md` / `ARCHITECTURE.md` / `CLAUDE.md` updated in the same commit.
- [ ] Save template changed? DataVersion bumped, migration step added, shape recorded (§9).
- [ ] `tools/check.ps1` passes (format, lint, types, unit tests); pure logic you added has a spec.
- [ ] Playtested in Studio, Output has no errors, and anything untested is said out loud.
