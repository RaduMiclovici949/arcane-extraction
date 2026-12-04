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
| HarborSignalChalk / CargoInspectionLens / AnchorAlignmentPlumb | bible vendor bindings (Vendors.json) at 22 / 153 / 1350 g, sold at their authored site counters since OB-E-20 (section below); the Tavern stand-in is removed |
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
   - Buy the lens at the Bondwake Seal Office counter (OB-E-20 script below), then `DebugPromptTrigger:Fire(prompt, player)` on each fixture. One reads DAMAGED, and "You found the forged cargo seal" appears once.
5. **Plumb**: Map A, `GDE.Site.A.D08.5`. Same as step 4: 3 readings, then "Every marked anchor is read".
6. **Defense**: Enemies047 + WorldEvents047 on.
   - Start `GDE.Event.S.D01` (WorldService hook) at phase 2.
   - The named `GDE.Enemy.09` models get `Event047Drawn`.
   - Kill them; no ward posts appear unless one is missing.

## OB-E-19 / OB-E-20: squad route marks and authored site counters

Branch `feature/0.47E-squadsite`. Tests: `tests/SquadSite047E.spec.luau` (10). Flag: `FieldKit047` (no new flag). No save change.

**OB-E-19.** The bible's "owner/squad" chalks are 0078, 0085, 0096, 0107 and 0114 (Items_1500 `use`). They now carry consumable `squad = true`. `tools/audit/items047.py` sets it from the bible text, in the field-kit block. The other two chalks stay owner-only: HarborSignalChalk is "private" and 0017 is an "owner" mark.
- `FieldKitRules.visibleFor(ledger, viewer, squadmates, now)` lists the viewer's own marks, plus the squad marks of the squadmates passed in. `recipients(owner, squad, squadmates)` gives the owner, plus the squadmates when the chalk is a squad chalk. `signature(marks)` lets the service resend only a list that changed.
- `FieldKitService` reads the squad from `SquadService:GetSquadmatesHere(player)` (same `Run.SquadId` and in a run on this server). It keeps no copy of the squad.
- A placed mark goes to each recipient with `RouteMarks:FireClient`, one call per player. There is no `FireAllClients`.
- Membership changes: `OnRunStarted`, `OnRunEnded`, `PlayerRemoving` and the 1 s loop each recompute every viewer's list. A joiner gets the squad's marks; a leaver's list is cleared. When the owner's run ends, their marks leave the whole squad's lists.
- `RouteMarkController` labels a squadmate's mark "<name>'s mark".

**OB-E-20.** `Config/SiteCounters047` holds the bible bindings from Vendors.json / Special_Acquisition_80. The authored vendor site is `<district>.2`. The `.5` sites are where the tools are *used* (SiteToolService).

| Item | Price | Counter site (room `service_gallery`) | Keeper (D roster) |
|---|---|---|---|
| Harbor Signal Chalk | 22 | GDE.Site.H.D05.2 Saltwake Net Shop | GDE.NPC.H.D05.1 Bess Marlin |
| Cargo Inspection Lens | 153 | GDE.Site.S.D03.2 Bondwake Seal Office | GDE.NPC.S.D03.1 |
| Anchor Alignment Plumb | 1350 | GDE.Site.A.D08.2 Horizonward Test Bench | GDE.NPC.A.D08.1 |

- `SiteCounterService` (Map) builds a counter stand only when the site's `<site>.work` anchor exists. It fails closed: no site, no counter, and no substitute.
- The keeper NPC (`NpcId`) also gets a prompt. You can buy from the keeper while they are on duty (`Activity ~= "rest"`), the same as D's quest givers.
- Remote `RequestSiteCounterBuy(counterId, index)`. Checks run in this order:
  1. Types and range: `SiteCounterRules.parse`.
  2. Rate limit: 0.4 s.
  3. State: flag, built, alive, in a run, not the Watch, within 10 studs of the stand or the keeper.
  4. Rules: the offer, bag space, gold (`SiteCounterRules.refusal`).
- The sale then settles atomically: `TrySpendGold` → `CreateIntoBag`, with a refund if the item can't be made. The purchase uses banked gold, and the item is run loot. Buying is legal: Ghosts and Red players may buy.
- Stock never runs out (the existing ShopService policy; the bible leaves restock open).
- The three offers are removed from `Shops.Vendor047.Tavern`. `items047.py sourced()` counts the counter stock (site-counter block), so the items keep their source and their Grimoire entries.
- `[DEFAULT] (0.47 autonomous design)`: the room (`service_gallery`), Reach 10, the Watch refusal (as at caravans) and unlimited stock. The `AcquisitionSources` rows stay `pending`: nothing reads that registry at runtime.

**Studio test script** (parent; Gameplay profile or `Feature_FieldKit047` + `Feature_Exploration047` = true):
1. **Squad marks** (2 clients, same squad):
   - Tavern: invite + accept, join Map H together.
   - Client A: `RequestUseConsumable(<GDE.Utility.0078 uid>, root.Position + Vector3.new(5,0,0))`. Both A and B get a part in `workspace.MyRouteMarks`; B's is labelled "<A>'s mark".
   - A places a HarborSignalChalk mark: only A gets it.
   - A third non-squad client sees nothing.
   - B extracts: B's `MyRouteMarks` is emptied.
   - Server: `FieldKitService:VisibleTo(B)` lists A's squad mark while both are in the run.
2. **Counter** (Map S):
   - `workspace.SiteCounters["GDE.VendorBinding.CargoInspectionLens"]` stands in the Bondwake Seal Office.
   - Move the player there (`MoveGuardReset`), then `DebugPromptTrigger:Fire(<its prompt>, p)`: SiteCounterStock opens.
   - Client: `RequestSiteCounterBuy:FireServer("GDE.VendorBinding.CargoInspectionLens", 1)`: -153 banked gold, lens in the bag. Ghost state is unchanged (no Red).
   - From 30 studs away: "Get closer to the counter".
   - With 0 gold: "Not enough banked gold", and no item is given.
3. **No stand-in**: in the Tavern, the shop window (EconomyVendors on) lists none of the three items. Repeat step 2 in Map H (chalk, 22 g) and Map A (plumb, 1350 g).
