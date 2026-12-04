# 0.47 E03b: caravans and natural hazards

Lane E03b of Chapter E (branch `feature/0.47E-caravans`). Bible sources:
`Chapters/0.47E_Bosses_Enemies_and_World_Events/Data/Caravans_8.json` and
`Data/Natural_Hazard_Contracts_16.json`. Both systems sit behind new flags that
default off, and both are in the Gameplay
profile's `on` list.

| Flag | Runtime | Off = |
|---|---|---|
| `Caravans047` | `CaravanService` (Map), `Config/Caravans047`, `Util/CaravanRules`, `CaravanController` (client, Map) | no caravans, no remote handler |
| `NaturalHazards047` | `NaturalHazardService` (Map), `Config/NaturalHazards047`, `Util/HazardRules` | `StartForEvent` returns 0, nothing is built |

Remotes (in `Shared/Net`): `RequestCaravanBuy(tripId, index)` and `CaravanStock` (server -> client).
Strings: `Caravan.*`, `Ui.Caravan.*`, `NaturalHazard.*`. Nothing is saved, so there is no DataVersion change.

## 1. Caravans: what was built

- **Schedule.** A bible `"HH:MM"` departure is the real moment `Util/WorldClock` shows that hour. `CaravanRules.secondsOfHour` is the exact inverse of `WorldClock.hour`, and a test checks it against `WorldClock`. With the 20-minute day, 08:00 is 120 s into the cycle and 16:00 is 600 s. A trip dwells 60 s at each stop and drives 30 s between stops, so a five-stop trip takes 420 s. That is less than the 480 s gap between departures, so trips never overlap.
- **Wagon.** A placeholder wagon with a canopy, wheels, a driver and a name sign (`Util/Build`). It stands 10 studs beside each district's `"<district>.route"` anchor, with its height taken from a raycast down to the ground. It drives the district road network between stops (section 6). The model carries the `CaravanId` and `TripId` attributes. A route stop whose anchor is missing in this map is skipped; a caravan with no reachable stop never departs.
- **Selling.** The wagon has a server-checked prompt (`Util/Prompts`) that is enabled only while it dwells. The prompt sends `CaravanStock` to that player. `RequestCaravanBuy` validates in this order:
  1. types (string / number);
  2. range (id length ≤ 80, integer index 1..16);
  3. `RateLimit` (0.4 s);
  4. state: alive, in a run, not the Watch, within `Reach` (14 studs) of the wagon or supply through `MovementGuard`;
  5. rules (`CaravanRules.checkBuy`): selling now, offer exists, stock left, player's share left.

  A unit is reserved, then the bag-space check and `DataService:TrySpendGold` (banked gold) run, then `InventoryService:CreateIntoBag` puts the item in the bag as run loot, as the Veiled Exchange does. Every failure path releases the unit and refunds the gold.
- **Ghost-legal.** Buying is not a crime: there is no `MakeRed` and no `CrimeConsent` call (a test scans the source for both).
- **Stock.** Each trip carries `stock_cap` (12) units, shared by its offers. Each player may buy `PerPlayerCap` (4) units per trip. Prices are rolled per trip by the server with a seeded `Random`: vendor price × a roll inside `price_bounds`, rounded, then clamped to `[ceil(base×0.9), floor(base×1.1)]`.
- **Vendor price.** The item's lowest existing shop offer (`Config/Shops`: Tavern, Home, Vendor047). Only Bonding Lacquer has one (44 g). Otherwise the price is derived as `Crafting.goldPerMaterial × 2.2 × tier`, which gives T1 22 g, T2 44 g, T3 66 g and T4 88 g.
- **Failure and fallback.** `OnEscortResult(eventId, false)` calls `CaravanRules.fail`. The wagon is removed, and a **Public supply** crate appears at the district the caravan was dwelling at or heading for. The crate sells the unsold stock at the same prices and caps until the trip's scheduled end. Only the trip's own stock moves; purchases are already in players' bags and are never touched. Everyone in the run is notified.
- **Events-lane interface (seam).**
  - `CaravanService:OnDeparture(cb(caravanId, tripId, escortEventId))` reports each departure.
  - `CaravanService:OnEscortResult(eventId, success)` reports the escort's outcome: failure creates the fallback supply; success changes nothing.
  - `CaravanService:Active()` is for checks.

### Bible caravan → runtime

| Bible id | Route | Sold (runtime templates) | Seam (no template, not sold) |
|---|---|---|---|
| GDE.Caravan.H.1 Market Supply Circuit | H.D01–D05 | FloodlineReedFiber, Material.0038 | Material.0078 |
| GDE.Caravan.H.2 Lamplark | H.D06–D10 | Material.0098 | 0058, 0138 |
| GDE.Caravan.S.1 Quaymark | S.D01–D05 | BondingLacquer (shop 44 g), 0039, 0079 | — |
| GDE.Caravan.S.2 Giltbloom | S.D06–D10 | 0059, 0099 | 0139 |
| GDE.Caravan.M.1 Courtscribe | M.D01–D05 | 0040, 0080 | 0120 |
| GDE.Caravan.M.2 Cloisterink | M.D06–D10 | 0100 | 0060, 0140 |
| GDE.Caravan.A.1 Ringward | A.D01–D05 | ThresholdGlass, 0041, 0081 | — |
| GDE.Caravan.A.2 Crownwalk | A.D06–D10 | 0101 | 0061, 0141 |

The schedule (08:00 / 16:00), `stock_cap` 12, `price_bounds` [0.9, 1.1], the failure rule and the escort event ids are all kept as in the bible.

## 2. Natural hazards: what was built

- **Event-only.** A patch exists only while a live event instance asks for it through `NaturalHazardService:StartForEvent(eventId, siteId?, endsAt)` / `:StopForEvent(eventId)`, or through the Studio hook. No remote exists for hazards, so a player cast can never create or extend one (a test checks this). There is one patch per contract per event instance, and a second start is ignored, so a patch is never extended. Each patch is tagged `NaturalSource`, `HazardId`, `EventId` and `Phase`.
- **Placement.** The service looks for an anchor in this order: the site's quest frame `"<site>"`, then `"<site>.entry"`, then `"<district>.route"`. It then checks eight spots on a 12-stud ring around that anchor. A spot is refused if it is within radius + 24 studs of any `Channel`-tagged part (extraction / Waygate) or any `SpawnLocation`, or if it lies inside a `Building` or `HostileZone` box (`Util/SafeSpawn`). If no spot passes, the hazard is refused with a `warn` and nothing is built. The patch is a neon disc (4-stud radius) with a "Hazard: name" sign.
- **Pulses.** Each pulse runs the warning (`warning_s` = 1 s, faint marker), then the active phase (`duration_s`, solid), then 8 s calm. Pulses repeat until the instance ends.
- **Effects.**
  - **Who is affected.** Only players inside the patch (verified position) who are in a run and `StateService:CanBeHurt` (Red / Watch). This follows the accepted environment rule: **never Ghosts**. Ghosts also use up no exposure.
  - **Damage.** Damage contracts deal `damage_per_tick` every `tick_interval_s` through `CombatService:ApplyDamage`. The damage is environment damage (no source, `isTick`), so caps, shields and invulnerability apply.
  - **Slows.** Debuff contracts apply the existing `Slow` status at magnitude `1 + movement_speed_pct/100`, re-applied each second. A hazard never adds a Slow on top of a Slow from another source (no stacking).
  - **Exposure cap.** Each player takes at most `max_exposure_s` seconds of effect per instance. For example, cold deals at most 5 × 4 = 20 damage.
  - **Notice.** A player gets one "step out" notice per instance.
- **Counter.** Without an item: walk around the marker or wait for it to expire. Patches are small, off the anchor and never at an exit or spawn. `counter_recipe_id` is a Chapter F seam (no recipe exists, and nothing claims an item helps).

### Bible hazard → runtime

The 16 contracts keep the bible id, event, site, kind, damage/tick, tick, max exposure, speed, duration, warning, radius 4 and counter recipe. The display names are [DEFAULT]. "Site placed" means the D03 batch built the site (`Config/Exploration047`), so its anchors exist; for every other site the patch falls back to the district route anchor.

| Id | Kind | Site placed (D03 batch)? |
|---|---|---|
| cold, astral_light_heat | damage | M.D03.1 yes, A.D06.1 yes |
| coastal_cold, mill_flood | damage | H.D05.1 yes, H.D04.1 yes |
| tidal_cold, astral_pressure, rockfall, flood | damage | S.D02.1, A.D07.1, M.D09.1, S.D07.1: route anchor fallback |
| spore_dust, crypt_miasma, fermentation_sickness | debuff | H.D03.1, H.D08.1, H.D01.1 yes |
| astral_disorientation, memory_fog, waterlogged, pollen_exposure, starlight_glare | debuff | A.D04.1, M.D02.1, S.D07.1, A.D03.1, M.D05.1: route anchor fallback |

## 3. [DEFAULT] (0.47 autonomous design)

- Timing: caravans dwell 60 s and drive 30 s per leg; hazards rest 8 s between pulses; a debuff is re-applied every 1 s.
- `PerPlayerCap` 4 units per trip. The Watch can't buy (police don't loot).
- Derived vendor price: 2.2 × `goldPerMaterial` × tier, anchored to the bible's 44 g Bonding Lacquer.
- The wagon stands 10 studs beside the route anchor; buying reach is 14 studs; movement follows the road network (section 6).
- Hazard exit / spawn clearance is radius + 24 studs, on a 12-stud ring with 8 spots.
- Slows follow the same environment rule as damage: no slow on Ghosts.
- One stock pool per trip, shared by its offers. A failed trip sells its leftovers at a single district (the one it was at or heading for).
- Hazard display names.

## 4. Open seams

| Seam | Exact call / change | Owner |
|---|---|---|
| Escort event drives caravans | Events lane: `registry.CaravanService:OnDeparture(fn)` to start `GDE.Event.<R>.Chain.1` for the trip; at its end `registry.CaravanService:OnEscortResult(eventId, success)` | E (events lane) |
| Hazards follow live events | When `GDE.Event.<R>.Dnn` starts: `registry.NaturalHazardService:StartForEvent(eventId, siteId, endsAt)`; at cleanup / end: `:StopForEvent(eventId)` (both are safe when the flag is off) | E (events lane, WorldService / AuthoredFieldEvents) |
| 9 stock ids without a runtime template (table above) | add a template (or keep the seam row in `ItemSeams047`) | F (named materials) |
| Caravan stock becomes a live source: clear `sourcePending` on FloodlineReedFiber, Material.0059/0099/0100, ThresholdGlass, and bump their Grimoire chapter version, when `Caravans047` goes live | `tools/audit/items047.py` → `Catalog047` | C / H (at flag activation) |
| `counter_recipe_id` (16 recipes) | Chapter F crafting recipe whose item is real (never a compulsory item) | F |
| A real wagon model (pathing done: section 6) | 0.5 visual update (OB-E-30b, FA-0.47-08) | 0.5 |
| Hazard sites outside the D03 batch (8 contracts use the route anchor) | sites placed → their anchors win automatically | D (next batch) |
| Studio benchmark + multi-client (two buyers, shared stock) | script below | parent / H |

## 5. Studio test script (parent; real remotes and hooks)

Setup (Edit mode): Workspace attributes `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_AuthoredWorld = true`, `Feature_Exploration047 = true`, `Feature_Caravans047 = true`, `Feature_NaturalHazards047 = true`, `Data.StudioStartingGold` > 300. Press Play.

**Caravans**

1. Server: `game.ServerStorage.DebugCaravan:Fire("GDE.Caravan.H.1")`.
   - Output: `DebugCaravan GDE.Caravan.H.1: departed`.
   - `workspace.Caravans.Caravan` stands about 10 studs beside the `H.D01.route` anchor, and its prompt is enabled.
   - Every client gets a "sets out from Market Street" notice.
2. Server: move the player next to the wagon and set `MoveGuardReset` to that position. Read `tripId = workspace.Caravans.Caravan:GetAttribute("TripId")`.
3. Client: `Net RequestCaravanBuy:FireServer(tripId, 1)`. Expect:
   - banked gold drops by 20–24 (22 × [0.9, 1.1]);
   - Floodline Reed Fiber is in the bag (`InventorySnapshot`);
   - a `Bought ...` notice;
   - `RunState` is still `Ghost`.
4. Buy 3 more units: they succeed. A 5th unit is refused with "bought your share". Then fire `(tripId, 9)`, `("x", 1)` and `(tripId, 0/0)`: nothing happens, or "doesn't sell that" for index 9.
5. Wait about 60 s (or watch the wagon). The wagon drives to H.D02, and buying while it is on the road gives "on the road". It sells again at the next stop.
6. Server: `DebugCaravan:Fire("GDE.Caravan.H.1", "fail")`. Expect:
   - the wagon disappears;
   - `workspace.Caravans.CaravanSupply` appears at the current or next district, with a fallback notice;
   - buying from the crate works, with the same `TripId` and the remaining stock;
   - the player's bag items are unchanged.
7. Scheduled run: leave the server until `WorldTime` reads 08:00 or 16:00. Both H caravans depart on their own.

**Hazards**

8. Server: `game.ServerStorage.DebugHazard:Fire("SP.Hazard.coastal_cold", 90)`. Expect:
   - `started`;
   - `workspace.NaturalHazards.NaturalHazard` near the H.D05.1 site;
   - `Phase` cycles Warning → Active → Calm;
   - its flat distance to every `Channel` part and `SpawnLocation` is ≥ 28.
9. As a **Ghost**, stand in the patch for a full pulse. Health is unchanged and there is no Slow in the humanoid's `Status`.
10. Turn **Red** through a real crime: `RequestCrimeConsent`, then a break-in prompt via `DebugPromptTrigger`. Stand in the patch. Expect 4 damage per second while Active, 16 total at most per instance across pulses, and one "step out" notice.
11. `DebugHazard:Fire("SP.Hazard.spore_dust", 60)` while Red and inside the patch. Expect `Status` to contain `Slow`, WalkSpeed at about ×0.92 while Active, and at most 6 s of effect.
12. `DebugHazard:Fire("SP.Hazard.coastal_cold", 0)`: the patch is removed (`StopForEvent`).
13. Optional refusal check: put a `SpawnLocation` named `MapSpawnTest` at the H.D05.1 anchor and start the hazard again. Output shows `blocked`, or the spot moves at least 28 studs away.

## 6. E closure: wagons on the road network (OB-E-30a)

Tests: `tests/BossBody047E.spec.luau` (caravan block). No flag, save or remote change.

- **Network.** `CaravanRules.network(districts, anchorOf)`: a `Util/RouteNetwork` graph per region, one node per district whose `"<district>.route"` anchor exists in this map (node id = district id, built lazily at the first departure), one edge per catalog neighbour pair: the same district roads `AuthoredWorld` builds (in the Hollowmere overlay the route anchors are the legacy district centres).
- **Legs.** `CaravanRules.legPath`: stop beside district A -> the network's shortest node path A..B -> stop beside B; interior nodes are ground-raycast. `CaravanRules.along(points, alpha)` places the wagon by length along that polyline and faces it along the current segment, so it drives onto the road, along it and off to the next stop in the same 30 s leg.
- **Fallback (documented, counted).** A leg whose districts the network does not connect is the straight segment between the two stops: one `warn` per leg ("no road ... straight segment (OB-E-30a fallback)") and `CaravanService:PathStats()` = `{ legs, road, straight }`. With the catalog data every caravan leg (8 caravans, 32 legs) is a road leg: `straight = 0` (tested).

Studio (parent; setup as in section 5):
1. `DebugCaravan:Fire("GDE.Caravan.H.1")`, wait 60 s: the wagon leaves its stop, turns onto the H.D01-H.D02 road, drives along it, and stops beside H.D02's route anchor.
2. Output has no "straight segment" warning for any caravan of the region (`PathStats()` lives in the running service; an `execute_luau` require is a fresh copy).
