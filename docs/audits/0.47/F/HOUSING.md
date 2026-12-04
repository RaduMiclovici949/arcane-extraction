# 0.47 Chapter F, lane F-housing (wave 1)

Branch `feature/0.47F-housing` (base `ebb0915`). Status levels follow FA-0.47-03: everything here is **IMPLEMENTED** (code + Lune tests), nothing is RUNTIME_VERIFIED. The Studio script at the end is for the parent's runtime pass. Tests: `tests/Housing047F.spec.luau`. **No save change**: rights derive from existing fields (`Unlocks`, `Quests.Done`, `Stash`, `House`).

## 1. Curated furniture (OB-F-03 furniture part)

The generator `tools/audit/housing047.py` (bible `Items_1500` furniture, `Recipes_201` outputs, `Architectural_Finishes_16`, and `Config/Items/Bosses047` displays) writes `Config/Furniture047` with 268 rows:

| Category | Source | Rows | How a player gets it |
|---|---|---|---|
| furniture | loot | 128 | Bag item (`kind = "Unlock"`) in its district pool (`Config/LootTables` binds it automatically because the template exists). At home it becomes the permanent unlock `Furniture_<id>` (UnlockService). These rows are live, and the Grimoire Artifacts chapter goes to v11 (size 625). |
| furniture | quest | 40 | District finale reward. The finished quest (`Quests.Done`) is the right to place the piece, so there is no bag item and nothing to duplicate. The 40 `F: reward item ... pending` seams are removed from `Quests047`, and `tools/audit/quests047.py` skips them. |
| furniture | craft | 44 | Template, placement and greybox are in place; the item stays `sourcePending`. The recipe comes in wave 2: **OB-F-27** lists the exact ids. |
| furniture | special | 8 | Six commissions: the bible commission is earned by its trigger quest (`AcquisitionSources` family `Commission`), and `FurnitureRules.questOf` treats that quest as the right. The two cache pieces wait for their sockets: **OB-F-28**. |
| finish | chronicle | 16 | Architectural finishes: `GDE.Finish.<R>.1-2` come with `GDE.Quest.Region.<R>.1` and `.3-4` with `.2`. They are placed through DecorService like any other piece. |
| display | display | 32 | The 16 Arena Dioramas and the 16 Witness Trophies (OB-F-08, see §3). |

- **Ids.** Bible and item ids are kept unchanged, because they reach saves (`House.Decor`, `Unlocks`).
- **Removed seams.** All 136 furniture rows are gone from `ItemSeams047`, and `tools/audit/items047.py` skips the ids in `Furniture047`.
- **Placement.**
  - `Config/Furniture.Placeable` = the 0.46 `ById` set (unchanged, pinned by Housing046) + `Catalog047`.
  - Size = bible cells × `CellStuds` (2) × the height of the piece's kind. Zones: garden → Garden, lighting → both zones, everything else → Interior.
  - Placement uses Util/Placement and DecorService: snapping, 4 copies of one piece, the per-tier piece limit, and undo.
- **Greybox (FA-0.47-08).**
  - `Util/FurnitureRules.greybox` gives each kind its own lean multi-part shape: floor, wall, lighting, display, work, reading, seating, garden, diorama or trophy.
  - Each piece has its own colour and accent pair, and no two pieces share the same (kind, cells, colours).
  - A sign shows the piece's bible name.
  - **Asset drop-in hook:** put a model named after the piece id in `ServerStorage.FurnitureAssets`. It replaces the greybox, pivoted at the footprint base.
- **Client.**
  - The Decor desk lists the 0.46 pieces plus the curated pieces you own, each with its source (`Util/FurnitureView`).
  - The Furnishing showroom previews the whole catalogue and grants nothing.

## 2. Property rooms (bible `Property_Rooms_7`, 6 rooms)

`Config/PropertyRooms047` and `Util/PropertyRooms` define each room as a function of the 0.46 house and facility model. There is no new entitlement, product or save field. A room is open when `House.Tier` ≥ `minHouseTier` and its building exists (`HouseBonuses.level`).

| Room | Building | Min tier | Runtime meaning | Home-only (FA-0.47-10) |
|---|---|---|---|---|
| Library | ArcaneLibrary | 1 | Research; placed reading pieces count as shelves (up to 8) | Research queues |
| Laboratory | ArcaneLibrary | 3 | `laboratoryAllows(data, tier)`: tier 3–4 research needs the open room and facility tier ≥ the research tier | Tier 3–4 research experiments |
| Greenhouse | HerbGarden | 1 | `greenhouseSlots` = min(4, facility tier); `cultivationSlots` = 1 public plot + greenhouse | Slots beyond the 1 public plot |
| Trophy Gallery | (house) | 1 | Item-backed displays, capacity 12 (`Furniture.Gallery`) | Displays |
| Workshop | WandWorkshop | 1 | The existing home Workshop (CraftingService) | Tier 3–4, boss material, commission and masterwork recipes |
| Observatory | Observatory | 3 | The existing Observatory station | — |

- **Snapshot.** HouseService sends `rooms = PropertyRooms.describe(data)` in the HomeSnapshot. The Decor desk shows the rooms and the gallery's UIDs.
- **Consumers.** Wave 2 research (OB-F-30) uses `laboratoryAllows`. Wave 3 gardening (OB-F-29) uses `cultivationSlots`.

## 3. Trophy Gallery displays (OB-F-08)

- **Placing a display.**
  - A diorama or trophy is a display piece. Its allowance is the number of copies of that item in your stash (capped at 4). An unlock never stands in for the item.
  - On every draw, `FurnitureRules.assignDisplays` maps each placed display to one distinct owned UID, sorted and stable. The drawn model carries `ItemUid`.
  - The HomeSnapshot carries `decor.gallery = { count, capacity, shows = {{index, uid}} }`.
- **When the item leaves the stash** (traded, sold or packed), `pruneDisplays` takes the display down and notifies `Decor.DisplaysTakenDown`.
- **The item itself.** It is never moved, copied or consumed, so its custody, trade and Grimoire rules are unchanged.
- **Limits.** `Placement.check` refuses a display beyond the owned count, or beyond 12 displays per house.

## 4. Home appraisal desk (OB-F-06)

- **Station.** The Neighborhood square has an `Appraiser` station (APPRAISAL DESK).
- **Server.** `AppraisalService.Places` already includes the Neighborhood, so the fee, the lens use and FA-0.47-07 (only the 8 `Unidentified047` relics are revealed) all apply unchanged.
- **Client.** The Tavern window code moved unchanged into `Util/AppraiserWindow`. Both `Controllers/Tavern/AppraiserController` and the new `Controllers/Neighborhood/HomeAppraiserController` call it.

## 5. Neighborhood site briefs (OB-F-02)

`Config/HomeSites047` defines 40 briefs, and `Server/Util/HomeSites` builds them in each hub on a site row south of the square, laid out at 24 × 24 with 6-stud gaps [DEFAULT]. NeighborhoodBuilderService builds them in both the authored and the placeholder layout. Following the bible reuse policy ("reuse existing service fixture if equivalent"), every booth is an **existing** station type with its existing window:

| # | Kind | Binding |
|---|---|---|
| 1 | Arrival lodge | `TravelTavern` |
| 2 | Property registry | `PropertyRow` (directory, visits) |
| 3 | Community workshop | `PublicWorkshop` + `PublicCauldron` (`SP.Public.<R>.Workshop/Cauldron`) |
| 4 | Reading room | `Library` on the `SP.Public.<R>.Research` anchor (public research hook: OB-F-30) |
| 5 | Public garden | **OPEN, OB-F-29** (gardening is wave 3; not built) |
| 6 | Furnishing showroom | `Showroom` (catalogue preview, no grant) |
| 7 | Guest gallery | `PropertyRow` (showcase + visits) |
| 8 | Courier kiosk | `Stash` (stash + recovery inbox, FB.14) |
| 9 | Maintenance court | **OPEN, OB-F-29** (restoration is wave 3; not built) |
| 10 | Quiet pavilion | Seats + a `QuietZone`: DuelService refuses duel and team-duel starts inside it (`Duel.QuietPavilion`) |

`tools/audit/sites047_reconcile.py` reads HomeSites047. `E/SITES.md` now shows 32 BUILT, 8 OPEN and no NO BINDING row.

## 6. Public stations (founder FA-0.47-10)

- **Config.** `Config/PublicStations047` defines 12 stations, `SP.Public.<R>.Workshop/Cauldron/Research`:
  - each sits in its hub at site HOME.3 (Workshop, Cauldron) or HOME.4 (Research);
  - the tier is the hub tier;
  - the level gate is the hub's relocation level (`Config/Housing`);
  - reach is 14 studs from a booth carrying `PublicStation` [DEFAULT].
- **Rules.** `Util/PublicStations` is pure; its refusals are Strings keys.
  - **Access classes** `public` / `home` (`AccessClasses`). Untagged content is `home`. Wave-2 lanes tag a recipe or research row with `access = "public"`, `publicStation = <id>`, and optionally `mandatory = true`.
  - A public station serves only `public` content that is tier ≤ 2 or mandatory, offered at that station and kind, with no boss-material or Witness Seal input. Everything else is refused as `PublicStations.HomeOnly` or `NotOffered`.
  - **Player checks:** in that hub (`NotHere`), at the level gate (`Level`), within reach (`TooFar`). The player never needs a house, plot or building.
- **CraftingService.**
  - The home path is unchanged (`homeBlocked`). Only when the home facility cannot make a recipe does `recipeBlocked` try its public station.
  - A timed job there takes the single `Crafting.Jobs.PublicStation` slot: one per player. SaveGuard already accepts any facility key.
  - Tavern instant crafting, home facilities by level, gold and tier, the Community Hall regional facilities and relocation are untouched.
- **Client.** `Controllers/Neighborhood/HousingController` builds the public windows with `CraftingWindow` (new options `filter`, `jobKeys`, `empty`).
- **Content.** No recipe is tagged yet (Config/Crafting recipe lists are wave 2), so the windows say "no public recipes yet": **OB-F-31**.
- **Research.** No research queue exists at a public station. ResearchService is not touched (OB-F-30).

## Feature flags

None added.
- **Furniture.** Binding furniture into the district pools is the designed closure of the C01 seams, the same mechanism that made the other pool items live.
- **Neighborhood.** Housing, site and station changes are neighborhood behaviour, not live-expedition systems.

## [DEFAULT] (0.47 autonomous design)

- **Furniture.**
  - `CellStuds = 2`, the kind heights, and the zone per kind.
  - The 1.5-stud trim finish.
  - Colour and accent pairs.
  - The kind and cells of the 8 special pieces; finish cells; the chronicle split 1–2 / 3–4.
  - Furniture items have no sale value.
- **Rooms.** Buildings, minimum tiers, capacity meanings, and the greenhouse slot scaling.
- **Trophy Gallery** capacity 12, taken from the bible room capacity.
- **Public stations.** Facility level 1 everywhere, reach 14, and the hub level gate.
- **Site row.** Layout and booth placement.

## FA-0.47-09 (fishing retired)

Nothing in housing depends on fishing: no furniture source, room or site uses it. The 6 fishing baits in OB-F-03 stay ACCEPTED_BLOCKED (FA-0.47-09).

## Open rows raised

| Row | What | Owner |
|---|---|---|
| OB-F-27 | 44 recipe furniture | F-recipes |
| OB-F-28 | 2 cache furniture sockets | F |
| OB-F-29 | Public garden and maintenance court briefs + greenhouse consumer | F-professions |
| OB-F-30 | Public research and Laboratory gate | F-research |
| OB-F-31 | Public recipe tagging | F-recipes |

## For the parent

- **Catalogue audit: done on this branch.**
  - The catalogue audit was re-run: `tools/audit/e047_catalogue.py` regenerated `tests/fixtures/Catalogue047E.json` and `E/CATALOGUE_AUDIT.md`.
  - The audit now reads the new bindings:
    - `display` fact for the boss displays;
    - `Config/HomeSites047` for the HOME briefs;
    - the unbuilt briefs map to OB-F-29.
  - Findings dropped from 169 to 105.
  - The pool item counts of district events grew, because the furniture joined the pools.
  - The audit rule now calls the 32 dioramas and trophies, and the 32 built briefs, INTEGRATED. That label is the tool's rule ("record + bindings + flag"), not a runtime claim.
- **Still to regenerate after merging:** `C/ITEMS.csv` / `ITEMS.md`. They still list the furniture as seams.

## Studio test script (not run; Studio was not used in this lane)

1. **Furniture.** Neighborhood place: set Workspace `PlaceKind = "Neighborhood"` and `StudioStartingLevel = 60`, then Play.
   - Buy a house (tier ≥ 1).
   - Server `execute_luau`: put a curated loot piece in the stash, e.g. `GDE.Furniture.0093`, through `InventoryService`'s Studio grant hook, or pack it via `Data.StudioStartingPacked`.
   - Visit home. Expect: the piece becomes the unlock and appears in the Decor desk with "district loot (GDE.Pool.H.D02.Work)".
   - Place it. Expect: a multi-part greybox with its name sign.
2. **Quest right.** Mark `GDE.Quest.Region.H.1` done in the mock profile (`Quests.Done`). Expect: `GDE.Finish.H.1` and `.2` are listed as owned and can be placed.
3. **Display.** Grant one Arena Diorama (`GDE.Boss.0005`).
   - Place it: the model's `ItemUid` equals the stash item's uid, and the Decor desk shows "Trophy Gallery: 1/12".
   - Sell or pack the item and return home: the display is taken down, with a notification.
4. **Appraisal.** Turn on the `RareProvenance` flag. At the APPRAISAL DESK, appraise an `Unidentified047` relic. Expect: the same report and fee as the Tavern.
5. **Sites.** Walk the site row (z ≈ 100).
   - Eight buildings per hub, each with its bible name. Each booth opens its window: travel, property directory, public workshop and cauldron, library, showroom, stash.
   - In the quiet pavilion, `RequestDuel` returns "No duels in the quiet pavilion."
6. **Public station.** With no house:
   - open the public workshop: the "no public recipes yet" text shows (until wave 2);
   - from a Server `execute_luau`, the content rules of a tagged test recipe show through `RequestCraft` once wave 2 tags one.
