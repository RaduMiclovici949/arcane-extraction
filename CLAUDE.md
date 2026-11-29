# Arcane Extraction: project guide for Claude

## The game
Magic-themed extraction shooter on Roblox. Players gear up in the Wizard's Tavern, fly into open map servers on brooms as invulnerable ghosts to scout, break into buildings (which turns them red = killable), loot, sell to in-map merchants, and extract through channels. Dying while red loses carried items and gear. Gold buys gear and houses; houses have buildings for passive gold and research. Magic Police players hunt red players. Full rules: `docs/DESIGN.md`.

Target audience skews young and mobile-heavy: controls must work on touch, loss must be softened (free starter kit you can always reclaim in the Tavern), and loot should be flashy and visible.

Monetization includes **controlled pay-to-win**: Robux can buy gear and convenience, but never anything stronger than the best gear earnable for free, paid gear is lost on death, and it all counts toward gear score. Follow the 5 rules and the "never sell" list in `docs/DESIGN.md` section 9. Paid random items (familiar eggs, spins) are allowed only with odds shown before purchase, pity counters, and PolicyService regional checks (DESIGN §16).

## Read first
- `docs/DESIGN.md`: how the game works (rules, states, economy). Code must match it.
- `docs/ARCHITECTURE.md`: every service, what data it owns, save data shape, teleport/anti-dupe flow, build order.
- `docs/CONTENT_T1.md`: approved content: the 50 spells, all loot values and containers, the T1 player journey and Neighborhood, and the Hollowmere Village (Map 1) layout. Build content from here.
- `docs/CODING.md`: the everyday habits that keep this from turning into spaghetti (where things go, remote handler shape, ownership hooks) and the checklist every change must pass.
- **Keeping in sync:** Radu also plans the game with Claude in a separate chat that can't see these sessions. These docs are the shared memory. When a design or architecture decision is made, update the relevant doc in the same commit. Items marked [DEFAULT] are placeholders, not final decisions.

## Workflow
- Code lives in `src/` and is synced to Studio with Rojo (`rojo serve`, Connect in the Studio plugin). **Edit files in `src/`, never scripts inside Studio**. Studio edits get overwritten by Rojo.
- The Roblox Studio MCP server is connected. Use it to playtest, read Output, and inspect instances, not to write scripts into the place.
- Work in small commits. Use a feature branch for anything bigger than a fix; `main` must always run.
- After changing code: start a playtest via MCP, read Output, fix any errors before reporting done.

## Architecture rules (do not break these)
1. **One owner per piece of data.** Mana, cooldowns and the active loadout belong to PlayerStateService. Health changes only go through CombatService. Items (stash, equipped, carried) belong to InventoryService. Other modules call the owner's functions; they never store copies.
2. **Services/Controllers are ModuleScripts loaded by `Shared/Util/Loader`.** `Init(registry)` grabs references and must not yield. `Start()` connects events and loops. Entry scripts (`init.server.luau`, `init.client.luau`) never grow.
3. **Client sends intent, server sends facts.** Every client→server remote is a `Request*` carrying only what the player wants (slot, aim point). The server decides spell, origin, hits, damage and loot. The client never names an item ID, a damage number or a position the server trusts.
4. **Every remote is declared in `Shared/Net.luau`.** No `Instance.new("RemoteEvent")` anywhere else.
5. **Validate every remote argument** in this order: types → NaN/inf/range → rate limit → alive/state → game rules. Copy the pattern in `SpellService.onRequestCast`.
6. **Config is data.** Stats, loot tables and prices live in `Shared/Config/`. Adding content should not require touching logic.
7. **`--!strict` at the top of every file.** Use explicit types for public functions. Exception: vendored third-party code in `src/server/Packages/` is kept unmodified (licenses in `licenses/`).
8. New feature = new Service (server) and/or Controller (client) module. Don't grow existing ones into god-objects.

## Current state
- **Place split:** `Services/Common` + `Services/<Tavern|Map|Neighborhood>` (server) and `Controllers/Common` + `Controllers/<kind>` (client). `Shared/Util/PlaceInfo` decides the kind: Workspace attribute `PlaceKind` (Studio testing) → `Config/Places.ById[PlaceId]` → `StudioDefault` (Tavern). Module names must be unique across all folders (Loader errors on duplicates).
- **Common services:** DataService, InventoryService, RaidService, TravelService, PlayerStateService, CombatService, StatusService, SpellService, BroomService, ShopService, SquadService.
- **Spell engine (Update 0.2 WP1):** a spell is a `kind` + parameters in `Config/Spells/<Element>.luau` (all 62). SpellService validates and dispatches to `src/server/Spells/<Handler>.luau` (not services; they get a `Context`). New spell of an existing kind = config only. Statuses are data in `Config/Statuses` and owned by StatusService; never set WalkSpeed/flags for a status yourself. Tomes and spell shop offers are generated from the spell list. Spell slots: 2 base, Third/Fourth Circle research → 3/4 (`Util/SpellSlots`), police get 4.
- **Map services:** StateService, BreakInService, LootService, MerchantService, ExtractionService, DeathService, ConsumableService, AIService, PoliceService, MapSessionService, MapBuilderService.
- **States in a map:** Ghost / Red / Police. Use `StateService:CanFight` (cast/deal damage), `CanLoot` (search containers; selling is allowed as a Ghost and turns you Red), `CanAttack(a, b)`, `IsRed` (what guards chase). Studio: Workspace `StudioRole = "Police"` makes Studio map runs police runs. **Tavern:** QueueService, TavernBuilderService. **Neighborhood:** HouseService, BuildingService, ResearchService, NeighborhoodBuilderService. ShopService is in Common (Tavern list or Home list by place).
- **Server utils** (`src/server/Util`): `Prompts` (server-checked ProximityPrompts), `RateLimit` (per-player cooldown for every remote handler; use it in new code), `Clock` (`Clock.now()` for anything real-time; Studio `DebugTimeOffset` Workspace attribute fast-forwards it), `Build` (anchored parts, `attached` welded visual parts, signs for placeholder art).
- **Common controllers:** InputController, SpellController (projectiles + casting/holding), SpellFxController (bursts, markers, chains, beams, channel bar), StatusEffectsController (knockback, Feather Fall, Night Eyes, marks), OwlController, HudController (health, plates, shield, mana, 2-4 slot hotbar), InventoryController, NotifyController, RunResultController. **Map:** RunHudController, ConsumableController, BroomController. **Tavern:** TavernController, SquadController. **Neighborhood:** HomeController.
- **Client utils** (`src/client/Util`): `Ui` (look, plus `progressBar`/`updateTimedBar`, `goldPanel`, `formatDuration`), `ItemUi` (item rows), `Stations` (walk-up station prompts + windows), `StashWindow`, `ShopWindow`. Lobby controllers only register their stations and build their own windows; reuse these instead of copying UI code.
- **Lobbies are walkable:** stations are parts tagged `Station` with a `Station` attribute (see `Shared/Util/MapTags`). The Tavern/Neighborhood builder services generate placeholder places when no stations exist.
- **Studio rendering:** when the Studio window isn't rendering (minimized / locked screen), ProximityPrompts never show, so prompt-driven tests can't run; test through the remotes instead and say so.
- **Studio test helpers (mock saves only, never real data):** `Data.StudioStartingGold` and `Data.StudioStartingPacked` give a new Studio profile gold and pre-packed items. Don't test services by requiring fresh copies that use `Net`: a fresh `Net` creates a second Remotes folder. Test through the real remotes instead.
- **Rojo gotcha:** deleting a folder Rojo is watching can crash `rojo serve`; restart it and reconnect in Studio.
- **When Rojo isn't connected** (e.g. Radu is away and can't click Connect): keep editing `src/` as the source of truth, mirror every edit into Studio with the MCP `multi_edit` tool, then prove they match: run `tools/studio-checksums.ps1` locally and the contents of `tools/studio-checksums.luau` via `execute_luau`; the two `files=N total=X` lines must be identical. Studio can't fetch from Rojo's HTTP API or load local files from MCP scripts (permission prompt / missing capability), so don't try.
- **Studio-only test hooks:** `DebugMoveVector` Player attribute steers the broom in tests (the Roblox control module can't be driven by scripts).
- **Core loop works end to end in Studio:** Tavern (equip, pack, join map) → Map as Ghost → break in (Red) → loot → sell → extract or die. In Studio, teleports are simulated: the Tavern explains how to test a map, and the Map restarts your run 3s after it ends.
- **Testing a map in Studio:** set Workspace attributes `PlaceKind = "Map"` (and optionally `MapId = "Map1"`) in Edit mode, press Play, then remove them afterwards. Drive prompts from a client with `prompt:InputHoldBegin()` / `InputHoldEnd()` when Studio renders; when it doesn't, fire `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` from a Server `execute_luau` (Studio-only hook in `Util/Prompts`, runs the real handler + distance check).
- **Map content** is found by CollectionService tags (`Shared/Util/MapTags`). With no tagged buildings, MapBuilderService builds the map's layout (`Config/Layouts/Hollowmere` for Map1). **Map art:** drop models into `ServerStorage.MapAssets` named like a building's `asset` (Cottage, Farmhouse, Barn, MayorsHouse, Library, Chapel, Strongroom, OldMill); pivot = floor center, door faces +Z, open doorway. They replace the greybox automatically.
- **Item rules** shared by server and client live in `Shared/Util/ItemRules` (bag slots incl. 2-slot items, merchant sell price incl. tomes at 30%). Don't recompute these elsewhere.
- **Inventory:** `Config/Items.luau` templates; instances are `{ uid, id, tier }` with server GUIDs. Items live in exactly one place (Stash or Equipped; Equipped holds the item itself, `false` = empty). Empty slots give nothing (`Config/Player.Unarmed`). Free gear comes from `Config/Player.FreeClaims` (starter kit any time, Frost Bolt every 30 min) via `RequestClaim` in the Tavern; claimed items are bound (never sellable, 0 gear score) and lost on death. New players get `NewPlayerClaims` automatically once. Clients equip via `RequestEquip(uid, kind, index)` / `RequestUnequip(kind, index)`; server sends `InventorySnapshot`.
- **Loadout:** InventoryService decides what's equipped → PlayerStateService:SetLoadout → `Loadout` player attribute (encoded by `Shared/Util/Loadout`) → read by SpellController, InputController, HudController.
- **Controls:** left click casts the selected slot (hold for beams), 1-4 / scroll / Q select; mobile gets Cast (hold) + Swap buttons. Hotbar with cooldowns.
- DataService: ProfileStore, session lock, Gold API, `OnLoaded`. Studio playtests use the in-memory mock (`Data.UseMockInStudio`), so nothing persists between Studio sessions by design.
- Testing tip: `execute_luau` gets its own require cache, so requiring a service there gives a fresh, unstarted copy. Check live state through Player attributes or by firing the real remotes from a client.

## Build order
See `docs/ARCHITECTURE.md` section 7. Next up: 2-player test of squads + police bounties, the code review / anti-spaghetti pass, then a real Map 1.
