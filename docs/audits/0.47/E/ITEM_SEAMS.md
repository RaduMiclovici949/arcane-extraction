# 0.47 E closure: item seams OB-E-15, OB-D-02 and defense binding OB-E-14

Branch `feature/0.47E-items`. Founder rules FA-0.47-02 / 03 / 05: no generic substitutes; every item is reachable and does something.
Tests: `tests/ItemSeams047E.spec.luau` (19). Flag: **`FieldKit047`** (new, default off, in the Gameplay profile).
Generator: `tools/audit/items047.py`, the delimited "field-kit block" (`FIELD_KIT`, `field_kit()`). After it ran, `Config/ItemSeams047` has **no owner E or D row** (243 rows: C 74, F 169).

## What was built

| Piece | Where | What it does |
|---|---|---|
| Field kit data | `Config/FieldKit047` | hazard classes per natural hazard contract, ward statuses, mark rules, the two site tools |
| Hazard rules | `server/Util/HazardRules` (`inClass`, `wardPct`, `warded`, `irritated`, `cleanse`) | pure math, unit-tested |
| Wards | `NaturalHazardService.affect` | a tick of a warded class deals `damage x (1 - pct/100)` (strongest ward, max 50 %) |
| Cleanse | `NaturalHazardService:CanCleanse / :Cleanse` | removes this service's own Slow (never another source's) and spends the drinker's exposure for that instance |
| Consumable hand-off | `ConsumableService` -> `FieldKitService` | `:Blocked` (flag, alive, category cooldown, something to cleanse), `:Apply` (ward status / cleanse), `:PlaceMark` |
| Route marks | `FieldKitService` + `server/Util/FieldKitRules` + client `RouteMarkController` | private marks, owner-only snapshot (`RouteMarks` remote), drawn as local parts |
| Site tools | `SiteToolService` | three fixtures in the authored site's work room, readings to the reader only, Explorer standing once ever |
| Defense binding | `server/Util/DefenseBinding047` (moved from `DistrictEventField047`) | named-type resolution + `wardCount(need, drawn)` |
| Status | `Config/Statuses` `ColdWard`, `WeatherWard` (buffs); `StatusService:MagnitudeOf` | the ward lives in StatusService, its magnitude is the share stopped |

The rules hold throughout: hazards still only touch players `StateService:CanBeHurt` allows (Red, Watch; never Ghosts), so a ward never makes anyone eligible. No crime, no PvP resistance, no hostile-spell reduction, no save change.

## OB-E-15: the 14 E items (bible effect kept)

| Items | Effect | Class | Numbers (bible) |
|---|---|---|---|
| GDE.Utility.0014 Courtscribe Warmth Elixir | `NaturalWard` | cold (SP.Hazard.cold, tidal, coastal) | 24 % for 24 s, cooldown 30 s |
| 0082, 0089, 0093, 0100, 0111, 0118 Warmth Elixirs | `NaturalWard` | weather | 12 % for 20 s, cooldown 20 s |
| GDE.Utility.0016 Aldermark Clarity Tea | `NaturalCleanse` | dust (spore_dust, pollen) | 1 irritation, cooldown 20 s |
| 0077, 0084, 0099, 0106, 0113, 0120 Clarity Teas | `NaturalCleanse` | environment (all 8 natural debuffs) | 1 irritation, cooldown 20 s |

Classes `[DEFAULT] (0.47 autonomous design)`. "Weather" covers the cold, flood and astral weather damage contracts, but not rockfall. "Environment" covers every natural Slow; they are all minor movement debuffs, never control effects.
Other `[DEFAULT]`s: cast 0.5 s; a ward never stops more than 50 % of a tick (`MaxWardPct`); you count as irritated for 1.5 s after a debuff tick (`CleanseGrace`). A cleanse with nothing to clear is refused, and the tea stays in the bag. That matches the bible's "debit only on successful committed use".

## OB-D-02: the 9 D items

| Items | Mechanism |
|---|---|
| 0017 Canalweft Survey Chalk | `RouteMark`, 30 s, `anchorOnly`: the mark must stand within 16 studs of a built site anchor (adapts the bible's "visited canal anchor") |
| 0078, 0085, 0096, 0107, 0114 Survey Chalks, GDE.Item.HarborSignalChalk | `RouteMark`, lasts until the run ends, cooldown 5 s |
| GDE.Item.CargoInspectionLens (Tool, `siteTool = CargoSeal`) | Bondwake Inspection Hall `GDE.Site.S.D03.5`, work room: 3 cargo seals, one damaged per server session. The lens reads intact / damaged. Finding the forged seal credits Explorer standing once ever. |
| GDE.Item.AnchorAlignmentPlumb (Tool, `siteTool = AnchorPlumb`) | Horizonward Threshold Gantry `GDE.Site.A.D08.5`, work room: 3 marked maintenance anchors, each with an orientation (N / E / S / W) per session. Reading all three credits Explorer standing once ever. |

**Route mark validation** (intent `RequestUseConsumable(uid, aimPoint)`):
1. Types, finite values and rate limit are checked in ConsumableService.
2. Range: within 12 studs (flat) and 14 studs (height) of the server position, plus `MovementGuard.withinRange`.
3. Flag, alive, and the shared 5 s cooldown.
4. The player is in a run.
5. Rules: `anchorOnly`; a cap of 2 per owner (the oldest gives way).

The chalk leaves the bag only when the mark is placed. Marks go to their owner only (`RouteMarks:FireClient`, never FireAllClients). They are cleared on run end and on leaving.

Owner-only: the task and the 0017 contract say "owner". The bible lines for 0078 etc. say "owner/squad", so squad sharing is an **open seam (G, social)**.

**Tools**: never used up. A fixture is a `Util/Prompts` prompt (distance, hold 1 s, cooldown); the service then checks alive / in a run / carries the tool. Fixtures exist only where the site's `<site>.work` anchor is built: no substitute site. Credit: `FactionCredit.forSiteTool` (receipt `fac:tool:<id>`, Explorer +10, regional +2 `[DEFAULT]`; nothing while `Factions047` is off). The lens never predicts loot.

## Sources (every item; no `sourcePending`)

| Items | Source |
|---|---|
| 17 loot items (all but 0014 / 0016 / 0017 and the three special-source items) | their bible pool `GDE.Pool.<district>.Work`, bound by `LootTables.DistrictPools` and rolled at the explored district sockets |
| HarborSignalChalk / CargoInspectionLens / AnchorAlignmentPlumb | bible vendor bindings (Vendors.json) as `Shops.Vendor047.Tavern` `Vendor` offers at 22 / 153 / 1350 g (`EconomyVendors`), until D / G place the site counters `GDE.NPC.*.1` |
| 0014 / 0016 / 0017 (bible `GDE.Recipe.003 / 005 / 006`, Chapter F) | `MaterialSink` offers: the recipe's named inputs as base materials plus gold: 60 g + Glass, Cloth, Essence / 15 g + Wood, Glass / 30 g + Gem, Metal, Cloth. These are `[DEFAULT]`; F's recipes may add a workshop route later. |

Grimoire: Arcana v8 / 313 (+21 consumables), Artifacts v8 / 319 (+2 tools). Existing pins updated in `Items047`, `Seams047C`, `Seams047E` and `Explore047`. Explore047 now counts 391 live pool items (+17).

## OB-E-14: defense phases

`DefenseBinding047.guardTypeFor`: the named `GDE.Enemy.*` itself when `Config/Guards` has it, else the catalog enemy's runtime type. Of the 14 defense phases:
- **12** draw their named `GDE.Enemy.*`. Each is placed by `Enemies047` at its habitat site in the same region, 29 to 168 studs from the phase site, with `DrawRadius` 250.
- **2** draw a catalog type: M.D07 draws M.E3 BanditBrute (about 233 studs) and M.Chain.2 draws M.E1 Bandit (about 159 studs).

Ward posts are `wardCount(need, drawn) = max(0, need - drawn)`: only the hostiles that are not near (Enemies047 off, all killed, or out of range), plus one for each drawn kill that could not count. The test also checks the spawn geometry for every phase.

## Studio test script (parent; Gameplay profile, or `Feature_FieldKit047` + `Feature_NaturalHazards047` = true)

1. **Ward**: Map S.
   - Make the player Red (any crime).
   - Server: `ServerStorage.DebugHazard:Fire("SP.Hazard.tidal_cold", 60)`.
   - Stand in the patch: about 5 per tick.
   - Give `GDE.Utility.0089` (DebugInventoryRefresh / packed) and use it: `RequestUseConsumable(uid)`. Expect a `WeatherWard` in the humanoid `Status` attribute and a tick of 4.4.
2. **Cleanse**: Map H.
   - `DebugHazard:Fire("SP.Hazard.spore_dust", 60)`, then stand in it as Red.
   - Use `GDE.Utility.0016`: Slow removed, no further Slow from that patch.
   - Use a second tea outside a patch: "Nothing natural is irritating you..." and the tea is still in the bag.
3. **Route mark**:
   - Client: `RequestUseConsumable(<HarborSignalChalk uid>, root.Position + Vector3.new(5,0,0))`.
   - Expect `workspace.MyRouteMarks` to hold one part on that client.
   - A second client (Studio 2-player test) has none.
   - Server: `FieldKitService:MarksOf(player)` (via the registry) has 1 mark.
   - Aim 30 studs away: "Aim closer".
4. **Seal**: Map S with Exploration047 on.
   - `workspace["SiteTool CargoSeal"]` holds 3 fixtures.
   - Without the lens: "You need a Cargo Inspection Lens".
   - Buy the lens in the Tavern (`RequestBuy("GDE.Item.CargoInspectionLens")`, EconomyVendors), pack it, then `DebugPromptTrigger:Fire(prompt, player)` on each fixture. One reads DAMAGED, and "You found the forged cargo seal" appears once.
5. **Plumb**: Map A, `GDE.Site.A.D08.5`. Same as step 4: 3 readings, then "Every marked anchor is read".
6. **Defense**: Enemies047 + WorldEvents047 on.
   - Start `GDE.Event.S.D01` (WorldService hook) at phase 2.
   - The named `GDE.Enemy.09` models get `Event047Drawn`.
   - Kill them; no ward posts appear unless one is missing.
