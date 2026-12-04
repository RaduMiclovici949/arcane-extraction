# 0.47 C01: item identity and the playable catalogue

Chapter C, area ITEMS (branch `feature/0.47C-items`). **Update (C seams, `SEAMS.md`):** the 17 cursed gear items now have templates and a live loot source, and Bonding Lacquer is sold by a vendor offer. These 18 are no longer `sourcePending` (disposition `RUNTIME_SOURCED`) and are Grimoire entries. Bible inputs, adapted rather than imported as-is: `Items_1500.json` and `Item_Name_Aliases_44.json` (Chapter C), `New_Loot_Pools_120.json` (Chapter B weights). Live references: `docs/audits/0.47/B/POOLS.csv` (611 pool items), `B/ACQUISITION.csv` / `Config/AcquisitionSources` (80 source items) and the `bibleItems` of `Config/KitTemplates` (40 ids).

## What was built

| Piece | File | What it does |
|---|---|---|
| Identity union audit | `tools/audit/items047.py` (`audit`) + `tools/audit/items047.luau` | The Lune script dumps every live `Config/Items` template. Python builds the exact id union of the 0.46 runtime baseline (384 rows), the live runtime, the 1500 candidates and the 44 aliases, and checks that the brief's facts reproduce. It writes `ITEMS.csv` and the generated block below. It exits 1 if a fact fails, a legacy id is missing or changed, or a reference does not resolve. |
| Catalogue generator | `tools/audit/items047.py` (`gen`) | Adapts every referenced candidate to the inherited item model, or records it as a seam. It writes the three config modules below. |
| 431 runtime templates | `Config/Items/Catalog047.luau` (merged by `Config/Items`) | The bible ids, unchanged: 93 wands, 93 trinkets, 58 armors, 62 valuables, 105 materials and 20 consumables. Every one is `sourcePending`. |
| Pool entries | `Config/DistrictPoolItems.luau` | Every candidate entry of the 120 pools, with its candidate weight out of 100000. The 40 Rare-pool anomaly entries are marked `condition = "anomaly"`. |
| Pool binding | `Config/LootTables` (`DistrictPools[*].items`, `itemChance`) + `Util/LootRoll` (`Extra.items`) | Each pool binds the entries that have a template and no condition. A search at a socket naming the pool makes one extra weighted pick, with chance 0.12. The themed valuable roll is unchanged. |
| Seams | `Config/ItemSeams047.luau` | 280 referenced candidates the runtime can't support honestly yet. Each row has an owner chapter and a reason. |
| Validator | `Util/ConfigCheck` | Every bound pool item must exist, have a weight above 0 and be its pool's region tier. `itemChance` must be in [0, 1]. |
| Grimoire | `Config/Grimoire` | A `sourcePending` item is not an entry, so no chapter denominator changes and no unobtainable entry is added. |
| Tests | `tests/Items047.spec.luau` (14) | Listed below. Two existing tests now reflect C01 (see "Changed tests"). |

No save change, no remote, no feature flag, no string. Nothing changes live expedition behavior:
- Every new item is `sourcePending`.
- District pools roll only at sockets that carry a `DistrictLootPool` attribute, and no live socket has one yet (Chapter D adds them).
- The 80 sources are pending except `EV1:H`. That source's item, `GDE.Item.TheFirstPhoenixFeather` (Divine flex), is a C03 / E seam, so it grants nothing yet.

## How a candidate becomes a runtime item

Every number here is `[DEFAULT] (0.47 autonomous design)`.

| Candidate category | Runtime kind | Rules |
|---|---|---|
| equipment: Wand / Trinket / Armor (244) | `Wand` / `Trinket` / `Armor` | - Tier, rarity and display name come from the candidate.<br>- Value is the inherited gear curve: 30 / 120 / 400 / 1200.<br>- Armor has `plates = tier` (one 25 HP plate per tier, as in the bible).<br>- The trait is the closest **existing** `Config/Traits` trait of the same slot whose mods do what the candidate's beneficial stat does. A same-tier trait is preferred. A lower-tier trait is allowed; a higher-tier one never is, so a T1 item never gets T4 power. The two inert traits (Ghost Lantern, Nightshade) are never used.<br>- 86 items bind a trait. 158 are plain (no trait), because no runtime trait does what the candidate does: crit, outgoing damage on trinkets, environmental resistance, the utility stats (appraisal, repair, excavation, ...), or a stat whose trait sits only at a higher tier.<br>- The candidate's own fixed trait and trade-off are listed in `ITEMS.csv`, and are a C02 seam.<br>- Gear score is the tier, through `Util/GearScore`. Bound gear scores 0. Enhancement and Enchanting work as for any gear: a reroll stays within slot + tier. |
| valuable (50) + flex Rare / Epic / Legendary (12) | `Valuable` | - **No theme**, so no existing container's themed roll changes.<br>- `slots = 2` where the candidate takes 2 bag slots.<br>- Value is the candidate value clamped into the inherited tier x rarity band of `Items/Valuables`. For example, `GDE.Item.HonestWeightSet` goes from 34 to 30 (T1 Uncommon band 16-30).<br>- They sell only to merchants (F02); condition is rolled at pickup as for any valuable. |
| material (105 of 131) | `Material` | - `materialId` is the inherited base material the name describes: Cloth, Metal, Glass, Wood, Gem or Bone. The five Epic research reagents become Essence.<br>- At home the item becomes 1 of that material (`InventoryService` collect, like `Material_Essence`). `goldValue = 0`, as materials can't be sold.<br>- 26 names fit no base material (grit, salt, moss, soot, nectar, starter, oil, ...). They are seams for F. |
| utility: Focus Draught / Repair Paste / Mending Tonic (20) | `Consumable` | - **Mana** 12 / 25 / 40 by rarity (`GDE.Utility.0012` keeps its bible 12). Cast time 0.8 s, as for `Draught_Mana`.<br>- **Plate** 1 plate. Cast time 3 s, as for `Scroll_MendPlate`.<br>- **Heal** over time 24 / 35 / 50 (`GDE.Utility.0018` keeps its bible 24 HP over 6 s). Cast time 0.5 s.<br>- Value is 8 / 15 / 25 x tier (at-risk display only: consumables don't sell). |

Seams (owner, then the referenced items):
- **C** 88:
  - 48 Mythical / Divine flex. The 8 FD46-02 jackpot collectibles stay the only Mythical / Divine valuables (tests Foundation03 / Completeness046). Rare flex, the Rare-pool anomaly cache and provenance are C03 / E.
  - 19 brooms. Brooms are BroomService unlocks, not bag items.
  - 14 cursed gear. Runtime curses exist on valuables only.
  - 7 appraisal lenses (C03 appraisal).
- **D** 9: survey / signal chalk (route marks), the cargo inspection lens and the anchor alignment plumb.
- **E** 14: warmth elixirs (weather damage) and clarity teas (environmental debuffs).
- **F** 169:
  - 136 placeable furniture. This includes the 44 renamed ids: their `active_name` is in `ITEMS.csv` for F to use.
  - 26 materials with no base material.
  - 6 fishing baits (fishing is retired).
  - The thermal witness strip.

The 543 candidate-only ids are not named by any live system: 128 boss rewards (E), 83 quest permits (D), 100 flex, 84 furniture, 56 utility, 40 gather materials, 36 craft-only gear and 16 valuables. They stay candidates until the chapter that owns their source binds them. Generating templates for them now would add dead items with no source and no reference, and quality matters more than count here.

## Bible id to runtime

Every row of `ITEMS.csv` gives:
- the identity (EXACT_MATCH / BASELINE_ONLY / CANDIDATE_ONLY / RUNTIME_ADDED_0.47);
- the disposition (PRESERVED / RETIRED_SOURCE_ONLY / RUNTIME_C01 / RUNTIME_GENERATED / SEAM_x / CANDIDATE_ONLY);
- the runtime kind, tier, rarity and value;
- the runtime detail (trait, base material, consumable effect);
- the referencing pools, source and kits;
- the owner and the reason.

Kits: of the 40 `bibleItems` ids, 28 are runtime items. Four of them were already runtime (`<R>.I2`); 24 are new C01 templates. The other 12 are seams. The kits' equipped slots keep obtainable inherited gear, so "Buy missing" still works.

## Changed tests

- `tests/Loot047.spec` "items are Chapter C candidates until C creates them" asserted that no source item exists yet. Its own name scoped it to "until C creates them". It now asserts that each source item is a C01 template (still `sourcePending`) or a recorded seam.
- `tests/Grimoire046.spec` "every other item kind is an entry": `sourcePending` items are excluded, the same way as fish and quest props.

## Tests (`tests/Items047.spec.luau`)

- **Identity:**
  - No duplicate ids. Catalogue ids are `GDE.*` and never a legacy id or a seam.
  - The 384 legacy ids keep kind, tier and rarity, and none is `sourcePending`.
  - The 9 retired fish stay source-only: theme Fish, no drop pool, not in any pool, source, kit, catalogue row or Grimoire chapter, and `RetireFishing` stays on.
- **References:**
  - The pools hold exactly the POOLS.csv ids.
  - Every pool, source and kit id is a template or a seam.
  - Each pool binds exactly the entries that have a template and no condition, at the region tier.
  - Every seam has an owner (C-F) and a reason.
- **Model:**
  - `ConfigCheck` passes on the live config, and a broken pool item fails it.
  - Gear has the slot kind, plates = tier, the tier value and a same-slot trait of the same or a lower tier.
  - Every gear item alone gives no cap problem, stays within `StatCaps`, and scores its tier (0 when bound).
  - Valuables have no theme, are not Mythical / Divine, sit inside the inherited band and are merchant-only.
  - Materials map to a base material. Consumable amounts are bounded by the inherited draught and scroll.
- **Dormant:**
  - Catalogue items are not Grimoire entries, have no drop pool, and no base container can roll one.
  - A seeded Market Street trade chest with its pool gives a bound item about 12 % of the time, materials more often than wands. Without the pool it gives none.
  - The 40 anomaly entries are never bound.

## Open seams

| Seam | Owner |
|---|---|
| Distinct candidate traits for the 244 gear items (fixed trait + trade-off in `ITEMS.csv`): new `GearStats` rules / `Traits`. Also brooms as items, cursed gear, sockets. | C02 (gear) |
| Mythical / Divine flex (incl. the bound `EV1:H` source's Phoenix Feather), the Rare-pool anomaly cache, appraisal lenses, rare-flex display and provenance | C03 / E |
| Physical sockets with `DistrictLootPool`: when a pool goes live, clear `sourcePending` on its items and bump the Grimoire chapter version + size | D |
| Source triggers (24 Cache, 11 Secret, 26 Gather, 9 Commission): clear `sourcePending` on the granted item | D |
| Vendor (6), Event (3) and Boss (1) sources: same | C04 / E |
| Furniture (136, including the 44 aliases' `active_name`), 26 named materials, fishing bait, research strips | F |
| Route chalk, cargo lens, anchor plumb | D |
| Warmth elixirs, clarity teas | E |
| Craft-only gear recipes (`GDE.Recipe.*`) | F |
| Final acquisition reachability: every RUNTIME_C01 item has a live source | H |

## Studio test script (parent session)

Hollowmere: Workspace attributes `PlaceKind = "Map"`, `MapId = "Map1"`. Press Play.

1. **Boot.** Output shows no ConfigCheck problem and no `Duplicate item id` error. From a Server `execute_luau`, print `require(game.ReplicatedStorage.Shared.Config.Items)["GDE.Equipment.0048"].trait` (expect `OakWand`) and `require(game.ReplicatedStorage.Shared.Config.Grimoire).ChapterOf["GDE.Equipment.0048"]` (expect nil).
2. **District pool drops a catalogue item through the real LootService.** From a Server `execute_luau`, create an anchored `Part` next to the player and set its attributes before tagging: `ContainerType = "TradeChest"`, `DistrictLootPool = "GDE.Pool.H.D01.Trade"`, `AuthoredLootAccess = "public"` (test only), `RefillSeconds = 240`, `RegionTier = 1`, `DistrictId = "H.D01"`. Then `CollectionService:AddTag(part, "Container")`. Repeat with about 20 fresh parts. Trigger each prompt with `ServerStorage.DebugPromptTrigger:Fire(prompt, player)`. About 1 in 8 searches should give a `GDE.*` item (`LootFound`), for example `GDE.Material.0038` (Market Brass Shaving) or `GDE.Equipment.0328`. Destroy the parts afterwards.
3. **Gear works like gear.** Take a found `GDE.Equipment.*` home (extract). Then:
   - equip it through `RequestEquip(uid, kind, 1)`;
   - check that the gear score shown rises by its tier;
   - check that `GDE.Equipment.0048` gives +15 % projectile range (`OakWand`);
   - at the Enchanting Table, a reroll offers only the slot + tier traits.
4. **A material becomes a base material.** Bring `GDE.Material.0038` home: the stash shows +1 Metal and the item is gone.
5. **A consumable works.** With `GDE.Utility.0012` in the bag, use it: +12 mana.
6. **The Grimoire is unchanged.** The Grimoire chapter totals are the same as on `main`, and a found catalogue item adds no entry.
7. Remove the Workspace attributes afterwards.

## [DEFAULT] (0.47 autonomous design)

- The adaptation rules in the table above: the trait binding, the plain gear, the value clamp, the base material words, the consumable amounts and values.
- `ITEM_CHANCE` 0.12 for one district-item pick per pooled search.
- Deferred and conditional weights are dropped from the pick rather than converted to "empty" (the themed roll keeps its own empty chance).
- `sourcePending` keeps the dormant items out of the Grimoire.

<!-- items047:generated:start -->

_Generated by `tools/audit/items047.py audit` from the 0.46 runtime baseline (`docs/audits/0.46/entities/items.json`), a Lune dump of the live `Config/Items`, the 1500 curated candidates (`Items_1500.json`) and the 44 name aliases. One row per id in [`ITEMS.csv`](ITEMS.csv)._

## Identity facts (all reproduced; the tool exits 1 otherwise)

| Fact | Count |
|---|---|
| baseline runtime rows | 384 |
| retired fish in baseline | 9 |
| exact matches | 246 |
| baseline-only (preserved) | 138 |
| candidate-only | 1254 |
| identity union (not a target) | 1638 |
| curated candidates | 1500 |
| aliases (same id, renamed) | 44 |
| aliases outside the 1500 | 0 |

The 1638 union is an identity count, not a content target: the curated target stays 1500, generated items are never counted as curated, and no baseline id is dropped or re-templated.

## Live runtime after C01

- Live `Config/Items` templates: **920** (200 generated: tomes, spell scrolls, lore, cosmetics, blueprints).
- Every one of the 384 baseline ids is still a template with the same kind and tier (the 9 retired fish keep theme `Fish` and stay source-only).
- Added since 0.46: 88 non-candidate ids, of which 72 are generated (0.47A spell tomes / scrolls); they are not curated.
- **C01 templates: 430** curated candidates now have a runtime template (Armor 58, Consumable 20, Material 104, Trinket 93, Valuable 62, Wand 93), all `sourcePending`.
- **Sourced catalogue items: 18** have a live source (0.47 C seams, `SEAMS.md`: cursed gear from the `CursedGear` loot pool, vendor-sold items) and are Grimoire entries (Armor 4, Material 1, Trinket 7, Wand 6).
- Seams (referenced, not supported yet): 266. Candidate-only (not referenced by a live system): 540.

| Disposition | Rows |
|---|---|
| CANDIDATE_ONLY | 540 |
| PRESERVED | 375 |
| RETIRED_SOURCE_ONLY | 9 |
| RUNTIME | 16 |
| RUNTIME_C01 | 430 |
| RUNTIME_GENERATED | 72 |
| RUNTIME_SOURCED | 18 |
| SEAM_C | 74 |
| SEAM_D | 9 |
| SEAM_E | 14 |
| SEAM_F | 169 |

## Referenced candidates the runtime cannot support yet (seams)

| Owner | Category | Reason | Items |
|---|---|---|---|
| C | equipment | brooms are BroomService unlocks, not bag items; a broom item slot is C02 (gear) | 19 |
| C | flex | Mythical / Divine collectibles stay the 8 FD46-02 jackpot items; rare flex, anomaly caches and provenance are C03 (economy) / E | 48 |
| C | utility | appraisal of unidentified collectibles belongs to C03 (economy) | 7 |
| D | utility | cargo seal inspection needs a D quest / site interaction | 1 |
| D | utility | maintenance anchor orientation needs a D site interaction | 1 |
| D | utility | owner-only route marks need an exploration marker system (no runtime equivalent) | 6 |
| D | utility | private route markers need an exploration marker system | 1 |
| E | utility | environmental debuffs (dust, spores) are not runtime statuses yet | 7 |
| E | utility | weather / natural cold damage is not a runtime damage type yet | 7 |
| F | furniture | placeable furniture is F (housing: Config/Furniture + DecorService) | 136 |
| F | material | no inherited base material fits; a named-material recipe is F (crafting) | 26 |
| F | utility | fishing is retired (RetireFishing); bait returns with an approved fishing scope | 6 |
| F | utility | research specimen temperature records belong to F research | 1 |

## Candidate-only (no live reference yet)

| Category | Items | Why it stays candidate-only |
|---|---|---|
| boss | 128 | boss rewards: E binds them to its boss encounters |
| equipment | 33 | craft-only gear: F adds the recipes (GDE.Recipe.*) |
| flex | 100 | collectibles with no pool / source yet (C03 rare flex, E anomaly caches) |
| furniture | 84 | placeable furniture: F (housing) |
| key | 83 | quest-bound permits: D binds them to its quests |
| material | 40 | gather-node materials: D / F bind their gather nodes and recipes |
| utility | 56 | no pool / source / kit names it; same families as the seams above |
| valuable | 16 | no pool / source names it yet (D sites) |

## Re-generating

```
python -I tools/audit/items047.py gen --bible <bible root>
rojo sourcemap default.project.json -o sourcemap.json
lune run tools/audit/items047 <scratch>/items.json
python -I tools/audit/items047.py audit --bible <bible root> --runtime <scratch>/items.json
```

<!-- items047:generated:end -->
