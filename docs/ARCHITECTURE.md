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

Rule: **each piece of data has exactly one owner.** Others call the owner's functions.

### Common (every place)
| Service | Owns |
|---|---|
| **DataService** | Loading/saving the profile (ProfileStore, session lock). Gold. |
| **InventoryService** | Stash, carried bag, equipped gear, owned brooms, starter kit. Item creation (unique IDs). |
| **PlayerStateService** | Mana, cooldowns, active loadout in this session. |
| **CombatService** | All damage, healing, status effects. Checks "can A hurt B?" through StateService. |
| **SpellService** | Cast requests, projectiles. |
| **SquadService** | Squad membership (follows players across teleports via TeleportData + MemoryStore). |
| **TravelService** | All teleports. Saves data and hands off the session lock before teleporting. |
| **BroomService** | Summon/dismiss broom, flight speed from broom tier. |
| **PurchaseService** | All Robux purchases: `ProcessReceipt` (idempotent, purchase IDs stored in the profile so nothing is granted twice), game passes, subscription status. Grants items only through InventoryService/DataService. Enforces caps from `Config/Products.luau`. |
| **ContractService** | Daily contracts, login streak, rerolls. |
| **ProgressionService** | Prestige: requirements check, reset, permanent perks, effective gear score bonus. |

### Tavern
| Service | Owns |
|---|---|
| **ShopService** | Buying from the Tavern price list. (Same module reused by Neighborhood with the home price list.) |
| **LoadoutService** | Equipping/unequipping between stash and slots. |
| **QueueService** | Map selection: computes gear score, checks map bracket, picks role (Wizard/Police), finds or creates a map server, calls TravelService. |

### Map
| Service | Owns |
|---|---|
| **MapSessionService** | Who is in this server, max players, population tracking, **closing the server** when it stays under the threshold. |
| **StateService** | Ghost/Red per player, ghost timer, squad-wide Red. Answers `CanAttack(a, b)` and `CanBeHurt(p)`. |
| **BreakInService** | Building doors/locks, break-in progress, turning players Red. |
| **LootService** | Containers, loot table rolls (from config), pickup into the bag via InventoryService. |
| **MerchantService** | Selling valuables → carried coins. Turns seller Red. |
| **ExtractionService** | Channels, channel timer, interrupt on damage, hands off to TravelService. |
| **PoliceService** | Police role rules, bounties, police caps. |
| **AIService** | Guard mobs. Damages players only through CombatService. |
| **DeathService** | On death or leaving while Red: wipe carried + equipped (except starter kit and broom), respawn in Tavern. |

### Neighborhood
| Service | Owns |
|---|---|
| **HouseService** | Plot assignment, buying/upgrading house tier. |
| **BuildingService** | Placed buildings, passive gold accrual (incl. offline, capped). |
| **ResearchService** | Research queues, unlocking spells. |
| **ShopService** | Reused with the home price list, gated by house tier. |

## 3. Shared config (data, not code)

```
Shared/Config/
  Places.luau      PlaceId → kind, map ids
  Maps.luau        per map: gear score range, max players, close threshold, loot table ids
  Items.luau       every item template: kind, tier, gold value, stats
  Spells.luau      spell stats (referenced by Spell items)
  Brooms.luau      broom tiers: speed, price
  LootTables.luau  container types → weighted item rolls per tier
  Shops.luau       Tavern prices (all tiers, marked up) + home prices per house tier
  Houses.luau      house tiers: price, unlocks
  Buildings.luau   building types: cost, gold/hour, research unlocks
  Research.luau    research recipes → spell unlocks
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
  DataVersion = 1,
  Gold = 0,                         -- banked gold (DataService)
  Stash = { ItemInstance },         -- InventoryService
  StashSlots = 30,
  Equipped = {                      -- InventoryService. Holds the items themselves, false = empty
    Spells = { ItemInstance | false, ... },   -- empty slot falls back to the starter kit
    Armor = ItemInstance | false, Bag = ItemInstance | false,
  },
  NewPlayerItemsGiven = false,
  Brooms = { owned = { "Broom_T1" }, active = "Broom_T1" },
  Run = nil | {                     -- set while inside a map (see section 6)
    MapId = string, ServerId = string, IsRed = boolean,
    Carried = { ItemInstance }, CarriedGold = number,
  },
  House = nil | { Tier = 1, Buildings = { {Id, Type, Level, LastCollected} } },
  Research = { Done = { string }, Active = nil | { Id, EndsAt } },
  UnlockedSpells = { string },
  Prestige = 0,
  Purchases = { [receiptId] = true },  -- PurchaseService, for idempotent ProcessReceipt
  Contracts = { Day = number, Active = { ... }, Streak = number },
  Grimoire = { [templateId] = true },
  Stats = { Runs = 0, Extractions = 0, Deaths = 0, Arrests = 0 },
}

ItemInstance = { uid = string (GUID), id = string (template id), tier = number }
```

## 5. Networking rules

Same rules as `CLAUDE.md`: all remotes in `Shared/Net.luau`, client sends intent only (`RequestBreakIn(buildingId)`, `RequestLoot(containerId, slot)`, `RequestSell(uid)`, `RequestExtract(channelId)`), server validates distance, state, ownership and cooldowns for every request.

Every request that touches items must check: **does this player own this uid, and is it where the client says it is?**

## 6. Teleports and anti-dupe (the critical part)

The `Run` field makes every transition safe:

1. **Joining a map:** Tavern writes `Run = { Carried = equipped gear snapshot, IsRed = false }`, saves, releases the session lock, teleports.
2. **In the map:** loot and coins go into `Run.Carried` / `Run.CarriedGold`. Autosaved.
3. **Extract:** ExtractionService moves `Run.Carried` → Stash, `CarriedGold` → Gold, sets `Run = nil`, saves, then teleports to the Tavern.
4. **Death (or leaving while Red):** DeathService wipes `Run` (and non-starter equipped gear), saves.
5. **Join any place with `Run ~= nil`** (crash, disconnect, server closed):
   - `IsRed = false` → return carried items to stash (nothing was at risk).
   - `IsRed = true` → treat as death.

Items only ever exist in one place (Stash, Equipped or Run.Carried) and every move is done by InventoryService in one step. Never copy, always move.

## 7. Build order

1. ~~DataService~~ (done, will gain the fields above)
2. ~~Bootstrap split~~ (done)
3. ~~InventoryService + Items config + starter kit~~ (done; Run.Carried comes with ExtractionService)
4. **StateService** (Ghost/Red) + CombatService checks
5. **BreakInService + LootService** + one test map
6. **ExtractionService + DeathService + TravelService** (full loop works here)
7. **MerchantService** + selling
8. **QueueService** + gear score + Tavern shop
9. **BroomService**
10. **SquadService**
11. **PoliceService**, **AIService**
12. **Neighborhood**: House, Buildings, Research
13. **Tutorial heist** (private mini-map)
14. **ContractService**, **PurchaseService**, battle pass
15. **ProgressionService** (prestige), leaderboards

After launch (see DESIGN §12): WantedService (Update 1, Map), spectate (client + MapSessionService), BankHeistService (Map), ClipService (Update 2), CovenService (Common, MemoryStore + DataStore), TradeService (later; must move items only through InventoryService in one atomic step and log every trade).
