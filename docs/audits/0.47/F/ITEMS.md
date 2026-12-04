# 0.47 F lane F-items: every F-named item is a real template

Branch `feature/0.47F-items`. Lane brief: every non-furniture item the Chapter F data names
(`Recipes_201` outputs + inputs, `Material_Service_Sinks`, `Gather_Nodes`, `Restoration_Profiles_40`,
`Research_100` inputs, `Quest_Craft_21`) exists as a runtime template with a real use. Proof:
`tests/Items047F.spec.luau` (21 tests). Generator: `tools/audit/items047f.py` (writes
`src/shared/Config/Items/Crafted047F.luau`, `src/shared/Config/CraftedGear047F.luau`,
`tests/fixtures/Items047F.json`). Status IMPLEMENTED; nothing here is RUNTIME_VERIFIED (no Studio run).

## Coverage

- 324 non-furniture ids named by the F data (fixture `named`). 175 already existed (0.46 / C / D / E);
  **149 new templates**: 42 consumables, 7 appraisal lenses (Tool), 14 wands, 9 trinkets, 7 armors, 3 brooms,
  67 named materials (incl. the research specimen `GDE.Item.ThermalWitnessStrip`).
- **8 fishing baits are not built** (`GDE.Utility.0019/0026/0033/0040/0051/0055/0062/0069`): founder FA-0.47-09,
  fishing stays retired. ACCEPTED_BLOCKED in OBLIGATIONS OB-F-26; their 6 `ItemSeams047` rows stay, reason FA-0.47-09.
- `Config/ItemSeams047`: the 27 F rows that are now templates are removed. Left with owner F: 136 furniture rows
  (housing lane) + 6 bait rows.
- OB-F-05: `GDE.Utility.0014/0015/0016/0017` keep their E effects and their MaterialSink stand-in offers untouched.

## Typed effects (existing frameworks, no new flag)

| Family | Ids | Effect | Owner / path |
|---|---|---|---|
| Mending Tonics | 7 (`hp_restore`) | `Heal` amount (over `overSeconds`), `breakOnDamage`, `outOfCombat` | `CraftedKitService` via `ConsumableService` (`RequestUseConsumable`); health through `CombatService:Heal` |
| Focus Draughts | 7 (`mana_restore`) | `Mana` amount (instant or over time) | `CraftedKitService`; `PlayerStateService:GiveMana` (new `GetMana`) |
| Repair Pastes | 7 (`plate_restore`) | `Plate` plates x `plateHp`, `outOfCombat`, `safeOnly` (0031) | `CraftedKitService`; new `CombatService:MendPlates` (math `CraftedKitRules.mendAmount`) |
| Warmth Elixirs | 7 | `NaturalWard` of the exact bible hazard (`hazardClass` = hazard id) | `FieldKitService` (`FieldKit047` flag, as E); 7 new ward statuses (`Config/Statuses`) |
| Clarity Teas | 7 | `NaturalCleanse` of the exact bible hazard | `FieldKitService` -> `NaturalHazardService:Cleanse` |
| Survey Chalks | 7 | `RouteMark` beside a site anchor (`anchorOnly`), bible duration, `squad` audience, per-chalk `markCap` | `FieldKitService:PlaceMark`, `FieldKitRules.place` (item cap) |
| Appraisal lenses | 7 | `appraises` tier + `appraiseScope` classes | `Util/Appraisal.lensFor` / `inScope` (`AppraisalService`, `RequestAppraise`) |
| Crafted gear | 30 traits | the bible mods exactly, fixed (never rerolled), school-scoped spell stats | `Config/Traits` (`crafted = true`), `GearService` / `Modifiers.fromGear(school)` |
| Brooms | 3 | `broom = { speed, turn }` (bible fixed trait) | `BroomService` |
| Materials | 67 | stash items by template (no `materialId`, never sold, goldValue 0) | consumers: OB-F-25 |

Rules the bible states and the code keeps: crafted restores share one cooldown per category (Heal / Mana / Plate)
set only on a committed use; nothing is used up when it would do nothing (full, no armor, cooling down, in combat,
not at the safe arrival); no overfill (owners cap). Over-time restores tick once a second; hostile damage ends a
`breakOnDamage` restore (`CraftedKit.Interrupted`). Every hazard now has its own class (its id), so each crafted
counter covers exactly its bible hazard; class wards (weather / cold / heat / spore) are unchanged. Spell-side gear
readers pass `spell.element` (SpellService, Beam, Projectile, Context) so a school-scoped trait acts only on its
school; `maxMana` and non-spell stats stay global. Hazard Mantles: `NaturalHazardService` multiplies hazard damage
by `GearService:Get(player, "hazardTaken")`.

New gear stats: `hazardTaken` (Mult, cap min 0.70) and `gatherTime` (Mult, cap min 0.70; no reader yet: OB-F-23).
Gear score counts the template tier (unchanged rule). Crafted traits never beat the best inherited trait of the
same stat at or below their tier, except school-scoped spell stats (at most 5 points over, one school only).

## [DEFAULT] (0.47 autonomous design)

- `CraftedKitRules.CombatWindow = 5` s since your last damage counts as "in combat" (bible "cannot start during combat").
- "Safe hub" for Anchorforge Repair Paste (0031) = the run's safe arrival point (`ArrivalService:IsAtSafeArrival`:
  within `Arrival.ArrivalRadius` of a spawn point that `SafeSpawn` rates safe).
- Crafted tonic amounts are the bible numbers, not scaled by `healPower`.
- Cast times: Heal 0.5 s, Mana 0.8 s, Plate 3 s, ward / tea 0.5 s, chalk instant.
- Gold values: consumables / lenses rarity x tier (Common 8, Uncommon 15, Rare 25 per tier); gear 30 / 120 / 400 / 1200
  by tier; materials 0 (never sold).
- Lens classes (`appraiseScope`): 0022 Equipment, 0029 / 0072 Valuable, 0036 Relic, 0047 Boss + Relic, 0058 Tome,
  0065 Coinage; `Appraisal.CoinageWords` decides Coinage. Lenses without a scope (E's 0015) cover every class.
- Caps `hazardTaken` / `gatherTime` min 0.70; school-scoped margin 5 points (test only).
- Legacy Heal / Mana / Plate items (no `cooldown`) keep their old path and neither start nor respect the crafted
  category cooldowns.

## Sources: live now or OPEN (OBLIGATIONS.md)

- Live today (28): 22 materials from district pools, 5 caravan-only materials (OB-F-01: every caravan now sells all
  its stock; `CaravanRules.offers` 0 seams), and the Thermal Witness Strip (its bible vendor binding, 252 g,
  `Shops.Vendor047.Tavern` until the M.D03 supply desk is placed). These are Grimoire Arcana entries (v10, size 357).
- Everything else is `sourcePending` (out of the Grimoire) with an OPEN row naming the id:
  - **OB-F-21** (F-recipes): 82 crafted outputs (49 kit / lens, 33 gear). FA-0.47-10: tier 1-2 recipes public + home,
    tier 3-4 home only (written per id in the row and in the table below).
  - **OB-F-22** (F-professions): 35 gather-node materials.
  - **OB-F-23** (F-professions): the `gatherTime` reader for the Gatherer Brooch `GDE.Equipment.0078`.
  - **OB-F-24** (F-professions / F-research): 4 special-source items + the Thermal Witness Strip's research use.
  - **OB-F-25** (F-recipes / F-professions / F-research): the uses of the 67 named materials.
  - **OB-F-26**: fishing baits, ACCEPTED_BLOCKED (FA-0.47-09).
- Closed: **OB-F-01** IMPLEMENTED, **OB-E-28** IMPLEMENTED (all 16 hazards have a counter item; chalks are templates).
  The E catalogue audit is regenerated (`tests/fixtures/Catalogue047E.json`; the new field-kit findings map to OB-F-21).

## Studio test script (mock profile; not run by this lane)

1. Edit mode: Workspace `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_FieldKit047 = true`; Play.
2. Server `execute_luau`: `ServerStorage.DebugGrantItem:Fire(player, "GDE.Utility.0021", 1)` (and 0027, 0024, 0032,
   0020, 0031 and a draught from the table below), `ServerStorage.DebugInventoryRefresh:Fire(player)`; pack them into the bag.
3. Ward: client fires `RequestUseConsumable(uid)` for 0021; check the `TidalColdWard` status and reduced Tidal Cold
   damage at a tidal_cold hazard; a second elixir at once is refused (`FieldKit.Cooldown`).
4. Tea: stand in a debuff hazard of the tea's id; use it; the debuff ends. Use it with no debuff: refused, kept.
5. Chalk: away from any site anchor -> `FieldKit.MarkNeedsAnchor`, kept; beside a visited site anchor -> a mark that
   ends after its bible seconds; a second mark of the same chalk replaces the first (cap 1).
6. Tonic / draught / paste: lose HP, wait 5 s, use 0032 / a draught / 0020: restored over time; get hit during an
   over-time tonic -> `CraftedKit.Interrupted`; full HP -> `CraftedKit.HealthFull`, kept; paste 0031 away from the
   arrival point -> `CraftedKit.NotSafe`.
7. Caravans (OB-F-01): with the caravan flag on, every caravan offer list shows all its stock materials.
8. Gear: `DebugGrantItem` a crafted wand (e.g. 0063), equip; Arcane spells get the cooldown penalty, Fire spells do not;
   max mana +18; the workshop refuses a reroll (`CraftedGear.NoReroll`).
9. Lens: in the Tavern, `RequestAppraise(uid, true)` on a T3 Equipment item with lens 0022 -> appraised free; on a Tome -> fee.
10. Remove the Workspace attributes afterwards.

## Id table (generated from `Config/Items/Crafted047F`)

| Id | Name | Kind | Effect | Source |
|---|---|---|---|---|
| `GDE.Utility.0020` | Barleywake Repair Paste | Consumable T1 | Plate amount=1 cooldown=20 } outOfCombat | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0021` | Bondwake Warmth Elixir | Consumable T2 | NaturalWard amount=20 duration=30 hazardClass=SP.Hazard.tidal_cold cooldown=30 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0023` | Starbloom Focus Draught | Consumable T4 | Mana amount=30 overSeconds=6 cooldown=25 breakOnDamage | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0024` | Reedwheel Survey Chalk | Consumable T1 | RouteMark amount=1 duration=20 cooldown=5 markCap=1 anchorOnly | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0025` | Mintward Mending Tonic | Consumable T2 | Heal amount=16 overSeconds=2 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0027` | Mirrorway Clarity Tea | Consumable T4 | NaturalCleanse amount=1 hazardClass=SP.Hazard.astral_disorientation cooldown=20 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0028` | Saltwake Warmth Elixir | Consumable T1 | NaturalWard amount=15 duration=20 hazardClass=SP.Hazard.coastal_cold cooldown=25 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0030` | Starwatch Focus Draught | Consumable T3 | Mana amount=24 overSeconds=4 cooldown=25 breakOnDamage | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0031` | Anchorforge Repair Paste | Consumable T4 | Plate amount=2 cooldown=25 outOfCombat safeOnly | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0032` | Lamplark Mending Tonic | Consumable T1 | Heal amount=12 overSeconds=3 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0034` | Cloisterink Clarity Tea | Consumable T3 | NaturalCleanse amount=1 hazardClass=SP.Hazard.memory_fog cooldown=20 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0035` | Crownwalk Survey Chalk | Consumable T4 | RouteMark amount=1 duration=60 cooldown=8 markCap=2 anchorOnly squad | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0037` | Lowwater Focus Draught | Consumable T2 | Mana amount=18 cooldown=22 } | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0038` | Erratamark Repair Paste | Consumable T3 | Plate amount=1 cooldown=20 } outOfCombat | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0039` | Crownfolio Warmth Elixir | Consumable T4 | NaturalWard amount=22 duration=30 hazardClass=SP.Hazard.astral_pressure cooldown=30 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0041` | Basinwatch Clarity Tea | Consumable T2 | NaturalCleanse amount=1 hazardClass=SP.Hazard.waterlogged cooldown=20 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0042` | Northseal Survey Chalk | Consumable T3 | RouteMark amount=1 duration=45 cooldown=8 markCap=1 anchorOnly | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0043` | Horizonward Mending Tonic | Consumable T4 | Heal amount=36 overSeconds=8 cooldown=30 breakOnDamage outOfCombat | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0044` | Brambleward Focus Draught | Consumable T1 | Mana amount=16 overSeconds=4 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0045` | Dockforge Repair Paste | Consumable T2 | Plate amount=1 cooldown=20 } outOfCombat | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0046` | Screeshard Warmth Elixir | Consumable T3 | NaturalWard amount=20 duration=35 hazardClass=SP.Hazard.rockfall cooldown=30 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0048` | Blackstone Clarity Tea | Consumable T1 | NaturalCleanse amount=1 hazardClass=SP.Hazard.crypt_miasma cooldown=20 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0049` | Breakwatch Survey Chalk | Consumable T2 | RouteMark amount=1 duration=35 cooldown=5 markCap=1 anchorOnly squad | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0050` | Relayrime Mending Tonic | Consumable T3 | Heal amount=22 overSeconds=2 cooldown=25 breakOnDamage | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0052` | Market Clarity Tea | Consumable T1 | NaturalCleanse amount=1 hazardClass=SP.Hazard.fermentation_sickness cooldown=20 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0053` | Quaymark Survey Chalk | Consumable T2 | RouteMark amount=1 duration=45 cooldown=5 markCap=1 anchorOnly squad | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0054` | Courtscribe Mending Tonic | Consumable T3 | Heal amount=20 overSeconds=4 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0056` | Aldermark Repair Paste | Consumable T1 | Plate amount=1 cooldown=20 } outOfCombat | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0057` | Canalweft Warmth Elixir | Consumable T2 | NaturalWard amount=20 duration=20 hazardClass=SP.Hazard.flood cooldown=25 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0059` | Petitiongold Focus Draught | Consumable T4 | Mana amount=26 cooldown=25 } | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0060` | Barleywake Survey Chalk | Consumable T1 | RouteMark amount=1 duration=40 cooldown=5 markCap=1 anchorOnly | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0061` | Bondwake Mending Tonic | Consumable T2 | Heal amount=20 overSeconds=5 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0063` | Starbloom Clarity Tea | Consumable T4 | NaturalCleanse amount=1 hazardClass=SP.Hazard.pollen_exposure cooldown=20 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0064` | Reedwheel Warmth Elixir | Consumable T1 | NaturalWard amount=12 duration=30 hazardClass=SP.Hazard.mill_flood cooldown=25 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0066` | Stairfrost Focus Draught | Consumable T3 | Mana amount=22 cooldown=25 } | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0067` | Mirrorway Repair Paste | Consumable T4 | Plate amount=2 cooldown=25 } outOfCombat | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0068` | Saltwake Mending Tonic | Consumable T1 | Heal amount=15 overSeconds=5 cooldown=20 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0070` | Starwatch Clarity Tea | Consumable T3 | NaturalCleanse amount=1 hazardClass=SP.Hazard.starlight_glare cooldown=20 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0071` | Anchorforge Survey Chalk | Consumable T4 | RouteMark amount=1 duration=60 cooldown=8 markCap=1 anchorOnly squad | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0073` | Giltbloom Focus Draught | Consumable T2 | Mana amount=20 overSeconds=5 cooldown=22 breakOnDamage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0074` | Cloisterink Repair Paste | Consumable T3 | Plate amount=1 cooldown=20 } outOfCombat | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0075` | Crownwalk Warmth Elixir | Consumable T4 | NaturalWard amount=25 duration=20 hazardClass=SP.Hazard.astral_light_heat cooldown=30 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0022` | Frostglass Appraisal Lens | Tool T3 | appraise T1-T3 scope Equipment | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0029` | Bridgegleam Appraisal Lens | Tool T2 | appraise T1-T2 scope Valuable | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0036` | Waxwatch Appraisal Lens | Tool T1 | appraise T1-T1 scope Relic | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0047` | Farrelic Appraisal Lens | Tool T4 | appraise T1-T4 scope Boss,Relic | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0058` | Quietquill Appraisal Lens | Tool T3 | appraise T1-T3 scope Tome | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Utility.0065` | Mintward Appraisal Lens | Tool T2 | appraise T1-T2 scope Coinage | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Utility.0072` | Lamplark Appraisal Lens | Tool T1 | appraise T1-T1 scope Valuable | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0063` | Mirrorway Reservoir Staff | Wand T4 | trait Crafted0063: maxMana = 18, cooldown = 1.06 (Arcane spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0065` | Bridgegleam Rangefinder Wand | Wand T2 | trait Crafted0065: projectileRange = 1.15, manaCost = 1.06 (Storm spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0066` | Starwatch Field Medic Focus | Wand T3 | trait Crafted0066: healPower = 1.18, spellDamage = 0.91 (Light spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0067` | Anchorforge Counterspell Tome | Wand T4 | trait Crafted0067: manaCost = 0.89, projectileRange = 0.86 (Arcane spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0068` | Lamplark Reservoir Staff | Wand T1 | trait Crafted0068: maxMana = 10, cooldown = 1.03 (Light spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0069` | Giltbloom Tempo Rod | Wand T2 | trait Crafted0069: cooldown = 0.91, manaCost = 1.09 (Shadow spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0072` | Waxwatch Counterspell Tome | Wand T1 | trait Crafted0072: manaCost = 0.93, projectileRange = 0.91 (Shadow spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0082` | Screeshard Rangefinder Wand | Wand T3 | trait Crafted0082: projectileRange = 1.18, manaCost = 1.09 (Frost spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0083` | Farrelic Field Medic Focus | Wand T4 | trait Crafted0083: healPower = 1.22, spellDamage = 0.88 (Light spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0085` | Breakwatch Reservoir Staff | Wand T2 | trait Crafted0085: maxMana = 14, cooldown = 1.05 (Storm spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0086` | Relayrime Tempo Rod | Wand T3 | trait Crafted0086: cooldown = 0.9, manaCost = 1.1 (Frost spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0088` | Market Reservoir Staff | Wand T1 | trait Crafted0088: maxMana = 9, cooldown = 1.02 (Fire spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0089` | Quaymark Tempo Rod | Wand T2 | trait Crafted0089: cooldown = 0.92, manaCost = 1.08 (Fire spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0092` | Aldermark Counterspell Tome | Wand T1 | trait Crafted0092: manaCost = 0.94, projectileRange = 0.94 (Arcane spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0060` | Reedwheel Wayfinder Charm | Trinket T1 | trait Crafted0060: containerSense = 8, walkSpeed = 0.99 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0064` | Saltwake Ritual Circlet | Trinket T1 | trait Crafted0064: manaCost = 0.95, healPower = 0.96 (Light spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0075` | Crownfolio Duelist Band | Trinket T4 | trait Crafted0075: critChance = 0.03, manaCost = 1.06 (Arcane spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0077` | Basinwatch Wayfinder Charm | Trinket T2 | trait Crafted0077: containerSense = 12, walkSpeed = 0.97 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0078` | Northseal Gatherer Brooch | Trinket T3 | trait Crafted0078: gatherTime = 0.82, spellDamage = 0.92 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0080` | Brambleward Duelist Band | Trinket T1 | trait Crafted0080: critChance = 0.01, manaCost = 1.02 (Fire spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0081` | Dockforge Ritual Circlet | Trinket T2 | trait Crafted0081: manaCost = 0.94, healPower = 0.94 (Earth spells) | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0094` | Quietquill Courier Ring | Trinket T3 | trait Crafted0094: searchTime = 0.87, maxMana = -5 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0095` | Petitiongold Duelist Band | Trinket T4 | trait Crafted0095: critChance = 0.03, manaCost = 1.07 (Light spells) | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0070` | Cloisterink Surveyor Coat | Armor T3 | trait Crafted0070: walkSpeed = 1.06, maxMana = -10, plates 3 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0071` | Crownwalk Reserve Vest | Armor T4 | trait Crafted0071: maxMana = 16, walkSpeed = 0.95 (Light spells), plates 4 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0073` | Lowwater Hazard Mantle | Armor T2 | trait Crafted0073: hazardTaken = 0.83, walkSpeed = 0.97, plates 2 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0076` | Duskroot Reserve Vest | Armor T1 | trait Crafted0076: maxMana = 8, walkSpeed = 0.98 (Earth spells), plates 1 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0090` | Courtscribe Surveyor Coat | Armor T3 | trait Crafted0090: walkSpeed = 1.05, maxMana = -7, plates 3 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0091` | Ringward Reserve Vest | Armor T4 | trait Crafted0091: maxMana = 15, walkSpeed = 0.96 (Arcane spells), plates 4 | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0093` | Canalweft Hazard Mantle | Armor T2 | trait Crafted0093: hazardTaken = 0.85, walkSpeed = 0.98, plates 2 | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Equipment.0062` | Stairfrost Travel Broom | Broom T3 | broom speed 8 turn -12 } | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0079` | Horizonward Travel Broom | Broom T4 | broom speed 12 turn -18 } | OPEN OB-F-21 (F recipe, home only) |
| `GDE.Equipment.0084` | Blackstone Travel Broom | Broom T1 | broom speed 4 turn -5 } | OPEN OB-F-21 (F recipe, public + home) |
| `GDE.Item.CryostaticSalt` | Cryostatic Salt | Material T3 | material (stash by template) | OPEN OB-F-24 (special source) |
| `GDE.Item.LowwaterLumenMoss` | Lowwater Lumen Moss | Material T2 | material (stash by template) | OPEN OB-F-24 (special source) |
| `GDE.Item.MillstoneGrit` | Millstone Grit | Material T1 | material (stash by template) | OPEN OB-F-24 (special source) |
| `GDE.Item.SuspendedGardenNectar` | Suspended Garden Nectar | Material T4 | material (stash by template) | OPEN OB-F-24 (special source) |
| `GDE.Item.ThermalWitnessStrip` | Thermal Witness Strip | Material T3 | material (stash by template) | live: vendor 252 g (use OB-F-24) |
| `GDE.Material.0049` | Starbloom Star Seed | Material T4 | material (stash by template) | live: district pool |
| `GDE.Material.0052` | Stairfrost Ice Slate | Material T3 | material (stash by template) | live: district pool |
| `GDE.Material.0054` | Saltwake Salt Crust | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0058` | Lamplark Lamp Soot | Material T1 | material (stash by template) | live: caravan district pool |
| `GDE.Material.0060` | Cloisterink Scribe Ink | Material T3 | material (stash by template) | live: caravan district pool |
| `GDE.Material.0061` | Crownwalk Crown Glaze | Material T4 | material (stash by template) | live: caravan district pool |
| `GDE.Material.0064` | Erratamark Ward Dust | Material T3 | material (stash by template) | live: district pool |
| `GDE.Material.0072` | Screeshard Cairn Stone | Material T3 | material (stash by template) | live: district pool |
| `GDE.Material.0074` | Blackstone Blackstone Grit | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0075` | Breakwatch Foam Salt | Material T2 | material (stash by template) | live: district pool |
| `GDE.Material.0078` | Market Rye Starter | Material T1 | material (stash by template) | live: caravan district pool |
| `GDE.Material.0084` | Quietquill Ink Soot | Material T3 | material (stash by template) | live: district pool |
| `GDE.Material.0105` | Crownfolio Star Ink | Material T4 | material (stash by template) | live: district pool |
| `GDE.Material.0106` | Duskroot Grave Moss | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0117` | Lastanchor Counterweight Stone | Material T4 | material (stash by template) | live: district pool |
| `GDE.Material.0118` | Market Red Linen | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0119` | Quaymark Weighing Shot | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0120` | Courtscribe Prism Dust | Material T3 | material (stash by template) | live: caravan |
| `GDE.Material.0121` | Ringward Anchor Felt | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0122` | Aldermark Drain Clay | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0123` | Canalweft Canal Reed | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0124` | Quietquill Silver Staple | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0125` | Petitiongold Court Ceramic | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0126` | Barleywake Seed Oil | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0127` | Bondwake Brine Crystal | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0128` | Frostglass Lab Glass | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0129` | Starbloom Dew Prism | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0130` | Reedwheel Millstone Dust | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0131` | Mintward Gold Dust | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0132` | Stairfrost Grit Salt | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0133` | Mirrorway Causeway Silk | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0134` | Saltwake Driftwood Rib | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0135` | Bridgegleam Wick Linen | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0136` | Starwatch Gear Silver | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0137` | Anchorforge Stress Crystal | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0138` | Lamplark Soap Root | Material T1 | material (stash by template) | live: caravan |
| `GDE.Material.0139` | Giltbloom Orchid Sap | Material T2 | material (stash by template) | live: caravan |
| `GDE.Material.0140` | Cloisterink Parchment Fiber | Material T3 | material (stash by template) | live: caravan |
| `GDE.Material.0141` | Crownwalk Gold Thread | Material T4 | material (stash by template) | live: caravan |
| `GDE.Material.0142` | Waxwatch Slate Chip | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0143` | Lowwater Valve Rubber | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0144` | Erratamark Ink Crystal | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0145` | Crownfolio Archive Brass | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0146` | Duskroot Flint Flake | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0147` | Basinwatch Hemp Rope | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0148` | Northseal Pressure Wax | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0149` | Horizonward Reserve Crystal | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0150` | Brambleward Amber Sap | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0151` | Dockforge Steel Filings | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0152` | Screeshard Lichen Ash | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0153` | Farrelic Star Pollen Dust | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0154` | Blackstone Rose Thorn | Material T1 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0155` | Breakwatch Basalt Flake | Material T2 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0156` | Relayrime Frost Copper | Material T3 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0157` | Lastanchor Anchor Silk | Material T4 | material (stash by template) | OPEN OB-F-22 (gather node) |
| `GDE.Material.0158` | Market Beeswax Cake | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0161` | Ringward Orbit Dust | Material T4 | material (stash by template) | live: district pool |
| `GDE.Material.0166` | Barleywake Field Chalk | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0168` | Frostglass Cryosalt | Material T3 | material (stash by template) | live: district pool |
| `GDE.Material.0174` | Saltwake Fish Oil | Material T1 | material (stash by template) | live: district pool |
| `GDE.Material.0175` | Bridgegleam Mist Condensate | Material T2 | material (stash by template) | live: district pool |
| `GDE.Material.0178` | Lamplark Hearth Ash | Material T1 | material (stash by template) | live: district pool |
