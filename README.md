# Arcane Extraction (working title)

A wizarding RPG with extraction mechanics for Roblox ("Magic comes at a price"). Current work: Update 0.45 integration and stabilization; start with `CLAUDE.md` "Start here" and `docs/DESIGN.md` §0. The setup notes below date from the first vertical slice and still apply.

## Setup

1. Install [Rojo](https://rojo.space) (VS Code extension + Studio plugin), or `aftman`/`rokit` → `rojo`.
2. Open this folder in VS Code and run `rojo serve`.
3. Open a Baseplate in Roblox Studio, click **Connect** in the Rojo plugin.
4. Press Play. Left click casts the selected spell slot, `1`-`4` / scroll / `Q` select. On mobile, Cast and Swap buttons appear.

To test damage, drop a dummy (Avatar tab → Rig Builder) into the workspace, or run a local server with 2 players (Test tab → Clients and Servers).

No Rojo? Recreate the same tree by hand: `src/shared` → a Folder `Shared` in ReplicatedStorage, `src/server` → a Script `Server` in ServerScriptService with a `Services` folder of ModuleScripts, `src/client` → a LocalScript `Client` in StarterPlayerScripts with a `Controllers` folder. Each `.luau` file becomes a ModuleScript with the same name. Rojo is strongly recommended, though: it gives you Git, VS Code and real diffs.

## Layout

See `docs/ARCHITECTURE.md` for the full map of services. Short version:

```
src/
  shared/                 ReplicatedStorage.Shared (both sides can read)
    Config/               all game data: Spells, Items, Player, Places, Data
    Net.luau              the ONLY list of RemoteEvents
    Util/                 Loader, PlaceInfo, Loadout, Projectile
  server/                 ServerScriptService.Server
    init.server.luau      boots Services/Common + Services/<place kind>
    Packages/             vendored libraries (ProfileStore)
    Services/Common/      Data, Inventory, PlayerState, Combat, Spell
  client/                 StarterPlayerScripts.Client
    init.client.luau      boots Controllers/Common + Controllers/<place kind>
    Controllers/Common/   Input, Spell, Hud
```

## The rules that keep this from turning into spaghetti

1. **One owner per piece of data.** Mana lives in PlayerStateService. Health changes only go through CombatService. Inventory will live in InventoryService. Nobody else stores or mutates that data; they call the owner's functions.
2. **Services talk through their public functions, never through each other's internals.** Get references in `Init(registry)`, use them in `Start` or later.
3. **Init doesn't yield; Start connects things.** The loader runs every Init before any Start, so load order never matters.
4. **The client sends intent, the server sends facts.** Every `Request*` remote carries "what I want" (slot, aim point). The server decides what actually happens and broadcasts the result. The client can't name a spell ID, a damage number or a spawn position.
5. **Validate every remote argument**: type check, NaN/inf check, rate limit, then game rules. Copy the `onRequestCast` pattern for every new remote.
6. **Config is data, not code.** New spell = new entry in `Spells.luau`. If adding content means editing logic, the design is wrong.
7. **Entry scripts never grow.** New feature = new Service and/or Controller module, dropped into its folder.
8. **`--!strict` on every file.** Type errors are caught in the editor, not in a live server.

## Security notes (what exploiters can't do here)

- Cast faster than cooldown or with no mana → rejected server-side
- Spawn projectiles from across the map → origin is computed by the server from the character
- Pick spells they don't own → client sends a slot number; server looks up the loadout
- Fake hits or damage → hit detection runs entirely on the server
- Crash the server with NaN vectors or spam → finite checks + hard rate limit

Known gaps to address later: no lag compensation (fast targets on high ping may feel slightly off), and the client loadout is hardcoded until InventoryService replicates it.

## Next systems (in order)

1. **DataService**: ProfileStore with session locking for stash and currency
2. **InventoryService**: raid inventory vs. stash, loadout replication to the client
3. **LootService**: containers and loot tables in Config
4. **RaidService**: spawn → timer → extract or die → results screen
5. **Vendor**, **AI mobs**, then polish
