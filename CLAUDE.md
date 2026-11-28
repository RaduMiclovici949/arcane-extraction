# Arcane Extraction: project guide for Claude

## The game
Magic-themed extraction shooter on Roblox. Players enter a raid with a spell loadout, fight AI mobs and other players, loot containers, and must reach an extraction portal before the timer ends. Dying loses what you carried in; extracting banks it in your stash.

Target audience skews young and mobile-heavy: controls must work on touch, loss must be softened (free basic loadout, a safe pouch slot), and loot should be flashy and visible.

Monetization is cosmetics-first: spell effects, robes, wand skins, battle pass, stash space, private servers. **Never sell raid power.** No paid gear that affects combat, no paid random loot boxes.

## Workflow
- Code lives in `src/` and is synced to Studio with Rojo (`rojo serve`, Connect in the Studio plugin). **Edit files in `src/`, never scripts inside Studio**. Studio edits get overwritten by Rojo.
- The Roblox Studio MCP server is connected. Use it to playtest, read Output, and inspect instances, not to write scripts into the place.
- Work in small commits. Use a feature branch for anything bigger than a fix; `main` must always run.
- After changing code: start a playtest via MCP, read Output, fix any errors before reporting done.

## Architecture rules (do not break these)
1. **One owner per piece of data.** Mana, cooldowns and loadout belong to PlayerStateService. Health changes only go through CombatService. Inventory will belong to InventoryService. Other modules call the owner's functions; they never store copies.
2. **Services/Controllers are ModuleScripts loaded by `Shared/Util/Loader`.** `Init(registry)` grabs references and must not yield. `Start()` connects events and loops. Entry scripts (`init.server.luau`, `init.client.luau`) never grow.
3. **Client sends intent, server sends facts.** Every client→server remote is a `Request*` carrying only what the player wants (slot, aim point). The server decides spell, origin, hits, damage and loot. The client never names an item ID, a damage number or a position the server trusts.
4. **Every remote is declared in `Shared/Net.luau`.** No `Instance.new("RemoteEvent")` anywhere else.
5. **Validate every remote argument** in this order: types → NaN/inf/range → rate limit → alive/state → game rules. Copy the pattern in `SpellService.onRequestCast`.
6. **Config is data.** Stats, loot tables and prices live in `Shared/Config/`. Adding content should not require touching logic.
7. **`--!strict` at the top of every file.** Use explicit types for public functions. Exception: vendored third-party code in `src/server/Packages/` is kept unmodified (licenses in `licenses/`).
8. New feature = new Service (server) and/or Controller (client) module. Don't grow existing ones into god-objects.

## Current state
- Done: architecture, PlayerStateService, CombatService, SpellService (server-side projectiles), SpellController (prediction + VFX), InputController (PC + mobile), HudController (mana bar), DataService (ProfileStore, session lock, Gold API, `OnLoaded`).
- Saved fields and their owning services are listed in `Config/Data.luau` and the DataService header. Only the owner writes a field.
- Studio playtests use ProfileStore's in-memory mock (`Data.UseMockInStudio`), so nothing persists between Studio sessions by design.
- Testing tip: `execute_luau` gets its own require cache, so requiring a service there gives a fresh, unstarted copy. Check live state through Player attributes, or `Init`/`Start` the copy yourself.
- Known gap: client reads loadout from `Config/Player.DefaultLoadout` until InventoryService replicates it.

## Build order
1. ~~DataService~~ (done)
2. InventoryService: raid inventory vs. stash, loadout replication
3. LootService: containers + loot tables in Config
4. RaidService: spawn → timer → extract or die → results
5. Vendor, AI mobs, then polish
