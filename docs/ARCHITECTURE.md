# Arcane Extraction: Architecture

How the code is organized. Read this before adding any system. Game rules live in `DESIGN.md`.

## 1. One codebase, three kinds of places

All places (Tavern, Maps, Neighborhood) are in **one Roblox universe** and share **one Rojo project**. Each place loads only the services it needs.

```
src/server/
  init.server.luau          boots Common + the folder for this place
  Services/
    Common/                 loaded in every place
    Tavern/
    Map/
    Neighborhood/
```

`Shared/Config/Places.luau` maps `game.PlaceId` → place kind (`"Tavern" | "Map" | "Neighborhood"`) and, for maps, which map config to use. The bootstrap reads it and loads `Common` + that folder. In Studio with an unknown PlaceId, default to the place set in config so you can test any place.

Same split on the client: `Controllers/Common`, `Controllers/Tavern`, `Controllers/Map`, `Controllers/Neighborhood`.

## 2. Services and who owns what

**Boot (0.25 WP2).** `Shared/Util/Loader` loads `Services/Common` + the place folder, sorted by name: every `Init(registry)` (non-yielding; the registry is read-only and errors on a module that isn't loaded here unless it is in the module's `OptionalDependencies`), then every `Start()` (optional `StartAfter`, cycles rejected), then waits for all `Start`s to return. Any server failure = `Util/Lifecycle` "Failed": `server/Util/BootGuard` kicks everyone and DataService never loads a profile. Clients keep going ("Degraded"). See `docs/UPDATE_0.25.md` WP2.

**Owner rules added in 0.25.** Items: InventoryService only; other services get frozen copies and change items through it; multi-part changes (pay + take + grant) use `InventoryService:Transact` (`server/Util/ItemLedger`). Run end: `RaidService:OnSettle` steps run synchronously before observers / travel (XP, Grimoire, quests). Saves: `server/Util/SaveGuard` refuses future-version / malformed saves unchanged. Movement: `MovementGuardService` checks client movement; server moves use `Util/MovementGuard`. Stats: `Shared/Util/Modifiers` (GearService).

Rule: **each piece of data has exactly one owner.** Others call the owner's functions.

### Common (every place)
| Service | Owns |
|---|---|
| **DataService** | Loading/saving the profile (ProfileStore, session lock). Gold. |
| **InventoryService** | Stash, crafting `Materials`, equipped gear, packed bag (`Packed`), carried bag (`Run.Carried`), free claims (starter kit, Frost Bolt; cooldowns in `ClaimTimes`). Item creation (unique IDs), bound items. Equip/unequip also lives here (no separate LoadoutService). |
| **RaidService** | The `Run` record (except `Run.Carried`) and `Stats`: start/cancel a run, Red flag persistence, carried coins, extract / die / safe-return outcomes, stale-run resolution on load, leaving-while-Red = death. |
| **PlayerStateService** | Mana (incl. steal/give, Overcharge free casts + regen pause), cooldowns, active loadout and usable slot count (`Loadout`, `SpellSlots` attributes) in this session. |
| **CombatService** | All damage and healing, **shields** (absorb first; `ShieldHP`), **armor plates** (`PlateHP`/`MaxPlateHP`), death-prevention hooks (Phoenix Rebirth). Asks StatusService for damage/heal modifiers and invulnerability. Checks "can A hurt B?" through StateService. Removes Roblox's default health regen. |
| **StatusService** | Every status effect on every humanoid (slow, root, burn, frog, silence, mark, frailty, invisible, glamour, regen...; data in `Config/Statuses`), the walk speed / jump / size they change, and interrupts (`OnInterrupted`). Replicates the Humanoid `Status` / `MarkedBy` attributes. |
| **SpellService** | Cast requests and channels (held beams, timed Recall/Bind/Knock). Validates, then dispatches to one handler per spell kind in `src/server/Spells/` (Projectile, Beam, Area, Zone, Wall, Shield, Movement, Self, Summon, Utility, SingleUse, Police; plain modules, not services). Handlers get a `Context` with the services they may ask; spell-made walls/zones/summons are tracked in `Spells/Objects` (Dispel, Sanctuary, Static Field). |
| **SquadService** | Squad membership in the Tavern (in memory, per server); in maps, squadmates are found through each member's saved `Run.SquadId`. (Keeping squads across trips home needs MemoryStore, later.) |
| **TravelService** | All teleports. Saves data and hands off the session lock before teleporting. |
| **QuestService** | Quests (`Config/Quests`, save v7): accept/abandon/turn-in near a giver (QuestGiver parts) or the Tavern board, progress from other services' signals, rewards. |
| **FishingService** | Fishing at FishingSpot parts (home pond: needs a Fishing Pond, fish to the stash; map river: Red only, fish to the bag). Server-timed bite and reel. Fish index via UnlockService (Angler title). |
| **QueueService** | Joining a map (moved to Common): from the Tavern map board or a home Teleport Circle. Gear score brackets, squads, police. |
| **CraftingService** | Crafting, salvage and the Enchanting Table reroll; rules (`Config/Crafting`, `Util/Salvage`): Tavern workbench, home Wand Workshop / Cauldron Hut. Stores nothing; materials and items via InventoryService, gold via DataService. |
| **UnlockService** | `Unlocks` (lore pages, cosmetics, blueprints, titles; never lost) and `Cosmetics` (worn per slot). Turns Unlock items that made it home into unlocks; Lorekeeper title for all lore pages. Placeholder hat/dye look. `RequestEquipCosmetic`. |
| **GearService** | Gear trait stats (no saved data): combines the equipped Armor/Bag/Wand/Trinket traits (`Config/Traits`, rules in `Config/GearStats`) into stats other owners ask for (`Get(player, stat)`): max mana, mana cost, cooldowns, spell damage, range, walk speed, hold times, ghost time, sell price, broom speed, resistances. Runs the event-driven trait effects: ambush, mana on kill, Last Stand, plate regen, heal on plate break. Police runs ignore own gear. |
| **MovementGuardService** | (no saved data, 0.25 WP5) Samples every character 4x/s against walk / broom / server-granted speed (`Util/MovementEnvelope`; falling free); 3 strikes or one far move -> put back at the last accepted position, never a kick. Server moves call `Util/MovementGuard.teleported`, pushes call `allow`. |
| **BroomService** | Owned brooms (`OwnedBrooms`, never lost), buying brooms in the Tavern, summon/dismiss in maps (`Flying`/`BroomSpeed` attributes; flight physics run on the client in `Controllers/Map/BroomController`). Knock-off on damage. |
| **PurchaseService** | All Robux purchases: `ProcessReceipt` (idempotent, purchase IDs stored in the profile so nothing is granted twice), game passes, subscription status. Grants items only through InventoryService/DataService. Enforces caps from `Config/Products.luau`. |
| **ContractService** | F05 contract board (owner of `Contracts`): Daily / Weekly offers and rerolls (Daily and Weekly only), Grand and Career contracts, max 5 active. |
| **CommsService** (0.45) | Squad channel + Watch Radio membership (server-derived), TextChatService channels, preset quick messages, Roblox audio-API voice wires; stores nothing (`SquadComms` / `VoiceChannels` flags). |
| **ProgressionService** | Wizard level 1-100 (`Level`, `XP`, `Grimoire`; Config/Progression, Util/Levels): XP from extraction, break-ins, searches, kills, arrests, fish, first-time extractions; level rewards (gold, cosmetics, items). Later: prestige. |

### Tavern
| Service | Owns |
|---|---|
| **ShopService** | Buying from the Tavern price list (`Config/Shops`, `RequestBuy(offerId)`): checks stash space, spends gold, creates the item into the stash. (Reused by Neighborhood with the home price list later.) |
| **TavernBuilderService** | Builds a placeholder walkable tavern hall when no `TavernStation`-tagged parts exist. The client opens each station's window from a local ProximityPrompt. |
| **QueueService** | Map selection: checks the server-computed gear score against the map bracket, starts the run, calls TravelService (Roblox fills open public servers). Later: role pick (Wizard/Police), squads. |

### Map
| Service | Owns |
|---|---|
| **MapSessionService** | Sends players home when their run ends (Studio: shows the summary and restarts the run), population tracking, **closing the server** when it stays under the threshold. |
| **MapBuilderService** | Builds the map from its layout (`Config/Maps` `layout` → `Config/Layouts/<name>`, e.g. Hollowmere) when the place has no tagged map content: terrain (ground, roads, river, hill), forest border, buildings with containers/doors/levers/guard posts, channels (incl. temporary ones), merchants, spawns, landmarks. Uses a model from `ServerStorage.MapAssets[asset]` as a building's shell when present (pivot = floor center, door side = +Z, open doorway), else greybox walls. |
| **ConsumableService** | Using consumable scrolls from the bag (`RequestUseConsumable(uid)`): server-timed cast, interrupted by damage, scroll removed only when the effect applies. |
| **StateService** | Ghost/Red per player (no Ghost timer since 0.45 F01), squad-wide Red. Answers `CanAttack(a, b)` and `CanBeHurt(p)`. |
| **BreakInService** | Building doors/locks, break-in progress, turning players Red. |
| **LootService** | Containers, loot table rolls (from config), pickup into the bag via InventoryService. |
| **MerchantService** | Selling valuables → carried coins. Turns seller Red. |
| **ExtractionService** | Channels, channel timer, interrupt on damage, hands off to TravelService. |
| **PoliceService** | Police issued loadout (through `PlayerStateService:SetLoadoutOverride` / `CombatService:SetPlateOverride`), police cap, bounties (kill credit from `CombatService:GetLastAttacker`). Fight rules live in StateService (`CanFight` / `CanLoot` / `CanAttack`). |
| **ConstableService** (Map) | Alarms (loud break-ins, Patrol Captains, villager witnesses): player police get told and can answer them; with no player police, NPC constables (by map tier) come out of the Constable Post. |
| **TownsfolkService** (Map) | Villagers walking between Waypoint parts; can't be hurt; witnesses run to report crimes. |
| **AIService** | Guard mobs (`Config/Guards`, counts per building in `Config/MapBuildings`). Server-owned physics, chase/attack/leash, respawn on building reset. Damages players only through CombatService. |
| **DeathService** | On death or leaving while Red: wipe carried + all equipped gear (brooms are never items in Equipped, so they survive), respawn in Tavern. |

### Neighborhood
| Service | Owns |
|---|---|
| **HouseService** | `House.Tier`, plot assignment (per session), plot visuals, and the `HomeSnapshot` (asks BuildingService/ResearchService to `Describe()` their parts). |
| **BuildingService** | `House.Buildings`: build, upgrade, collect passive gold (incl. offline, capped). |
| **ResearchService** | `Research`: start (gold + stash valuables, all-or-nothing), finish in real time, unlocks home shop offers. 0.46: `Research.Queue` (up to 3 queues, `Util/JobRules`). |
| **DecorService** (0.46) | `House.Theme`, `House.Decor`: themes, free furniture placement (`Util/Placement`, server-validated), session undo, gold decor buys. |
| **BusinessService** (0.46) | `Businesses`: passive businesses, tiers, income cap per neighborhood (`Util/BusinessRules`); collected with the Builder's collect-all. |
| **EstateService** (0.46) | `Estate`: showcase opt-in (`Util/ShowcaseStore`, MemoryStore; in-memory in Studio), recommendations, visit previews + visitor eject, Community Hall noticeboard + activity (`Util/EstateRules`). |
| (CraftingService) | Common; 0.46 also owns `Crafting` (timed jobs per facility, tracked recipes) and runs the Community Hall regional facilities. |
| **NeighborhoodBuilderService** | Placeholder street with lots (`HomePlot` tag) and stations, only when no `Station`-tagged parts exist. |
| (ShopService) | Lives in Common; serves the Home list here, gated by house tier and research. |

## 3. Shared config (data, not code)

```
Shared/Config/
  Places.luau      PlaceId → kind, map ids
  Maps.luau        per map: gear score range, max players; shared map rules (ghost limit, channel time, close threshold)
  MapBuildings.luau  lootable building types in maps: break-in time, reset time, guards, prompt text
  Layouts/*.luau   one map layout each (Hollowmere = Map 1): every building, container, channel, landmark as data
  Items/           every item template: Gear, Consumables, Valuables files + spell tomes generated from Spells (init merges + checks)
  Spells/          all spells, one file per element (Fire, Frost, Storm, Arcane, Shadow, Earth, Light, Extra); init merges + checks each kind's required fields
  Statuses.luau    status effects (what each one blocks / changes)
  Brooms.luau      broom tiers: speed, price
  LootTables.luau  container types → weighted item rolls per tier
  Shops.luau       Tavern prices (all tiers, marked up) + home prices per house tier; spell tome offers generated from Spells
  Houses.luau      house tiers: price, unlocks
  Buildings.luau   building types: cost, gold/hour, research unlocks
  Research.luau    research recipes → spell unlocks (home shop) or spell slots (Third / Fourth Circle)
  Player.luau      mana, regen, ghost time limit, rate limits
  Roles.luau       Wizard / Police rules and police loadout
  Products.luau    every Robux product: id, contents, caps, which rule from DESIGN §9 it falls under
  Contracts.luau   contract pool and rewards
  Prestige.luau    requirements and per-level perks
  Data.luau        save template
```

## 4. Save data shape

```lua
{
  DataVersion = 8,                  -- (0.25 example; current: Config/Data, v21: 0.46 adds Spellbook.Learned, owner SpellbookService) bump + Util/SaveMigrations step on every change (CODING.md §9)
  Gold = 0,                         -- banked gold (DataService)
  Stash = { ItemInstance },         -- InventoryService
  StashSlots = 30,
  Equipped = {                      -- InventoryService. Holds the items themselves, false = empty
    Spells = { ItemInstance | false, ... },   -- empty slot = no spell (Config/Player.Unarmed)
    Armor = ItemInstance | false, Bag = ItemInstance | false,
    Wand = ItemInstance | false, Trinket = ItemInstance | false,   -- v2
  },
  NewPlayerItemsGiven = false,      -- first-join free claims done
  ClaimTimes = { [claimId] = os.time() },  -- InventoryService. Free-claim cooldowns
  Packed = { ItemInstance },        -- InventoryService. Packed in the Tavern, becomes Run.Carried at run start
  OwnedBrooms = { "Broom_T2", ... },  -- BroomService. Bought brooms; the free Broom_T1 isn't stored
  Run = nil | {                     -- RaidService (Carried: InventoryService). Set while inside a map (section 6)
    MapId = string, IsRed = boolean, StartedAt = number,
    SquadId = string?, Role = "Police"?,
    Carried = { ItemInstance }, CarriedGold = number,
  },
  House = { Tier = 0, Buildings = { { Type, Level, LastCollected } }, Furniture = { Seat, Wall, Light, Floor } },  -- Tier 0 = no house. Tier: HouseService, Buildings: BuildingService
  Research = { Done = { string }, Active = nil | { Id, EndsAt }, Queue = { { Id, Seconds } } },  -- ResearchService (Done gates home shop offers; Queue v26)
  -- v26 (0.46 WP11): House.Theme = { Interior, Exterior } + House.Decor = { { Id, Zone, X, Z, R } } (DecorService)
  Crafting = { Jobs = { [facility] = { Recipe, EndsAt } }, Tracked = { recipeId } },  -- CraftingService (v26)
  Businesses = { Owned = { [businessId] = tier }, LastCollected = number },  -- BusinessService (v26)
  Estate = { Showcase, Recommends, Recommended = { [ownerUserId] = day }, Community = { Day, Count } },  -- EstateService (v26)
  -- 0.46 other versions (Config/Data is the source of truth; one Util/SaveMigrations step each):
  --   v22 Conduct (CrimeConsentService: confirmed crime kinds)
  --   v23 Extras.Records, Settings.Prefs (SettingsService), Recovery.Inbox (InventoryService:Deliver /
  --       ClaimRecovery), Social.Recent, Identity.Paths / Archive / Tickets, Law.WatchXP
  --   v24 economy, social privacy and mock monetization fields   v25 progression (Ascension ranks, factions)
  --   v27 Cosmetics slots WandSkin / CastEffect / ImpactEffect / ExtractEffect (UnlockService)
  -- Mythical / Divine item instances carry `pv` (Shared/Util/Provenance): certificate, never removed.
  Prestige = 0,
  Purchases = { [receiptId] = true },  -- PurchaseService, for idempotent ProcessReceipt
  Contracts = { Day = number, Active = { ... }, Streak = number },
  Grimoire = { [templateId] = true },  -- ProgressionService (v6): every item ever extracted
  Materials = { Cloth, Metal, Glass, Wood, Gem, Bone, Essence },  -- InventoryService (v4): counts, stash only
  Unlocks = { [unlockId] = true },  -- UnlockService (v3): "Lore_<n>", "Cosmetic_<id>", "Furniture_<id>"
  Cosmetics = { Hat, Dye, Trail, BroomSkin, Aura, Title },  -- UnlockService (v3): worn cosmetic ids, "" = none
  Stats = { Raids = 0, Extractions = 0, Deaths = 0, Arrests = 0 },
  Level = 1, XP = 0,               -- ProgressionService (v6)
  Quests = { Active = { { Id, Progress } }, Done = { [questId] = time } },  -- QuestService (v7)
  Settlements = { { Id, Outcome, MapId, Gold, Items, Done, At } },  -- RaidService (v8): run settlements still being finished
  Receipts = { [key] = { Kind, At } },  -- ReceiptService (v9, 0.3 WP1): rewards already granted (exactly once)
  Trophies = { { id, c, value } },  -- RaidService (v5): 5 most valuable extracted items (trophy wall)
}

ItemInstance = { uid = string (GUID), id = string (template id), tier = number, bound = true?, trait = string?, c = string? }
-- c: valuable condition code (D/W/F/P, Config/Rarity), rolled when found.
-- trait: own gear trait (Enchanting Table reroll) replacing the template's.
-- bound: free starting items. Can be used and lost, never sold.
```

## 5. Networking rules

Same rules as `CLAUDE.md`: all remotes in `Shared/Net.luau`, client sends intent only, server validates distance, state, ownership and cooldowns for every request.

In-world interactions (doors, containers, merchants, channels) use **ProximityPrompts** instead of custom remotes: they work on touch, mouse and gamepad. `src/server/Util/Prompts.luau` re-checks every trigger on the server: distance, a hold time measured on the server, and a per-player cooldown.

Map content is found by **CollectionService tags** (`Shared/Util/MapTags`): `Building` (Model + `BuildingType` attribute + `Door` part), `Container` (`ContainerType` attribute), `Merchant`, `Channel`. A hand-built map just needs the tags.

Every request that touches items must check: **does this player own this uid, and is it where the client says it is?**

## 6. Teleports and anti-dupe (the critical part)

The `Run` field makes every transition safe:

1. **Joining a map:** Tavern writes `Run = { Carried = packed items, IsRed = false }` and teleports. Equipped gear stays in `Equipped` (locked during the run) and is what's at risk on death. ProfileStore hands the session lock to the map server (it asks, the Tavern saves and releases).
2. **In the map:** loot and coins go into `Run.Carried` / `Run.CarriedGold`. Autosaved.
3. **Extract:** ExtractionService moves `Run.Carried` → Stash, `CarriedGold` → Gold, sets `Run = nil`, saves, then teleports to the Tavern.
4. **Death (or leaving while Red):** RaidService wipes `Run` and all equipped gear, saves.
5. **Join any place with `Run ~= nil`** (crash, disconnect, server closed):
   - `IsRed = false` → return carried items to stash (nothing was at risk).
   - `IsRed = true` → treat as death.

Items only ever exist in one place (Stash, Equipped or Run.Carried) and every move is done by InventoryService in one step. Never copy, always move.

## 7. Build order

1. ~~DataService~~ (done, will gain the fields above)
2. ~~Bootstrap split~~ (done)
3. ~~InventoryService + Items config + starter kit~~ (done; Run.Carried comes with ExtractionService)
4. ~~**StateService** (Ghost/Red) + CombatService checks~~ (done)
5. ~~**BreakInService + LootService** + one test map~~ (done; Hollowmere greybox built by MapBuilderService from `Config/Layouts/Hollowmere`)
6. ~~**ExtractionService + DeathService + TravelService**~~ (done; RaidService + MapSessionService added)
7. ~~**MerchantService** + selling~~ (done; bound items never sell)
8. ~~**QueueService** + gear score + Tavern shop~~ (done; Tavern is a walkable lobby with stations)
9. ~~**BroomService**~~ (done)
10. ~~**SquadService**~~ (done; needs a 2-player test)
11. ~~**PoliceService**~~ (done; bounty needs a 2-player test), ~~**AIService**~~ (done)
12. ~~**Neighborhood**: House, Buildings, Research~~ (done)
13. **Tutorial heist** (private mini-map)
14. **ContractService**, **PurchaseService**, battle pass
15. **ProgressionService** (prestige), leaderboards

After launch (see DESIGN §12): WantedService (Update 1, Map), spectate (client + MapSessionService), BankHeistService (Map), ClipService (Update 2), CovenService (Common, MemoryStore + DataStore), TradeService (later; must move items only through InventoryService in one atomic step and log every trade).
