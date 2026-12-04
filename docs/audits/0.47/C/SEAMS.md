# 0.47 Chapter C: SEAMS (the merged C lanes, playable together)

Branch `feature/0.47C-seams`, on the merged items + gear + economy tree. No new feature flag, no save change, no new remote, no new string. Tests: `tests/Seams047C.spec.luau` (10). Inputs: `ITEMS.md`, `GEAR.md`, `ECONOMY.md`, `Config/ItemSeams047`.

## What was built

### 1. Cursed equipment is real, obtainable gear

**Before.** `Config/CursedEquipment` (C02) was keyed by 17 `GDE.Equipment.*` ids that had no templates, so the curse system was inert. Of those ids:
- 14 were `ItemSeams047` rows (owner C02);
- 3 were candidate-only: 0061, 0074 and 0087. They are craft-only in the bible (`GDE.Recipe.*`, Chapter F).

**Templates.** `tools/audit/items047.py gen` now builds a template for every `CursedEquipment` entry, using the C01 gear rules unchanged:
- the slot kind;
- value 30 / 120 / 400 / 1200 by tier;
- `plates = tier` on armor;
- the closest existing same-slot trait of the same or a lower tier, or plain.

The rows are in `Config/Items/Catalog047` with `dropPool = "CursedGear"` and **no** `sourcePending`. The 14 seam rows are gone from `ItemSeams047`. The 14 pool-referenced items also join their bible district pools automatically (`LootTables.DistrictPools` binds every templated entry). Those pools roll only at Chapter D sockets.

**Source: a low-rate, flagged loot extra.** Everything here is `[DEFAULT] (0.47 autonomous design)`.

| Container (existing) | Extra | Why there |
|---|---|---|
| `Sarcophagus` (crypt: Crypt / Treasure / Cursed themes) | `{ pool = "CursedGear", chance = 0.02, minTier = 1, maxTier = 1, flag = "GearProgression" }` | The thematic home of cursed relics. It is a risky crypt break-in. |
| `Cauldron` (witch's hut, already drops `Val_CursedDoll`) | same | Next to the existing cursed valuable source |

- `minTier = maxTier = 1` moves with the region tier (`LootRoll.forRegion`), so a search gives a cursed item of exactly the region's tier:
  - Silverport: 6 tier-2 items;
  - Moonspire: 5 tier-3 items;
  - Astral Dominion: 6 tier-4 items;
  - Hollowmere: none, because there are no tier-1 cursed items.
- Each region itself sits behind its own region flag.
- The rate is 2 % per search, which is about 0.3-0.4 % per item.
- The new `Extra.flag` field ties the drop to `GearProgression`, the C02 flag that owns purification. Nobody finds a curse they can't lawfully lift. While the flag is off, `LootRoll` skips the extra **without an RNG draw**, so every existing seeded roll is identical (tested).
- The 0.47 district socket archetypes (TradeChest ... SealedVault) are untouched.

**Validation.** `ConfigCheck` now refuses a cursed entry in any of these cases:
- its template is missing or is not a wand / armor / trinket;
- the template is `sourcePending`;
- the template's `dropPool` is not rolled by any container or Common extra.

It also refuses a loot extra that names an unknown feature flag.

**Real-item test.** `Seams47C` rolls a real `Cauldron` (flag on, regions 2-4) until it has one drop per penalty kind. For each drop it then:
1. creates the item through the real `InventoryService:CreateItem` and stores it;
2. sees the real `CursedGearService:Guard` refuse the first equip with the disclosure (the second request passes);
3. equips the item and sees the real `GearService:PreviewWith` apply exactly the penalty: -8 max mana, x0.97 walk speed or x1.08 mana cost, compared with the same item cleansed;
4. unequips it and purifies it at the Tavern (gold fee + 3 Essence + 3 Bone, same UID);
5. sees the penalty gone on re-equip.

**Grimoire.** These items now have a source, so they are entries. Armory goes from **v1 / 47 to v2 / 64** (+17). Milestone receipts are versioned, so nothing is revoked or granted twice.

| Bible item | Name | Runtime | Trait (C01 rule) | Penalty | Bible acquisition |
|---|---|---|---|---|---|
| GDE.Equipment.0061 | Mintward Gatherer Brooch | Trinket T2 Uncommon | plain | ManaFlat | GDE.Recipe.078 |
| GDE.Equipment.0074 | Erratamark Courier Ring | Trinket T3 Uncommon | QuickFingersRing | ManaFlat | GDE.Recipe.091 |
| GDE.Equipment.0087 | Lastanchor Surveyor Coat | Armor T4 Uncommon | RunnersGarb | Slow | GDE.Recipe.104 |
| GDE.Equipment.0113 | Lowwater Reserve Vest | Armor T2 Rare | plain | Slow | GDE.Pool.S.D07.Trade |
| GDE.Equipment.0126 | Relayrime Counterspell Tome | Wand T3 Rare | WillowWand | ManaCost | GDE.Pool.M.D10.Trade |
| GDE.Equipment.0139 | Starbloom Rangefinder Wand | Wand T4 Epic | OakWand | ManaCost | GDE.Pool.A.D03.Trade |
| GDE.Equipment.0165 | Breakwatch Tempo Rod | Wand T2 Epic | QuickwoodWand | ManaCost | GDE.Pool.S.D10.Trade |
| GDE.Equipment.0191 | Crownwalk Duelist Band | Trinket T4 Rare | plain | ManaFlat | GDE.Pool.A.D06.Trade |
| GDE.Equipment.0217 | Bondwake Keeper | Trinket T2 Legendary | plain | ManaFlat | GDE.Pool.S.D03.Rare |
| GDE.Equipment.0230 | Cloisterink Second Quill | Trinket T3 Legendary | CatsEyeRing | ManaFlat | GDE.Pool.M.D06.Rare |
| GDE.Equipment.0243 | Farrelic Provenance Vestment | Armor T4 Legendary | plain | Slow | GDE.Pool.A.D09.Rare |
| GDE.Equipment.0269 | Giltbloom Courier Ring | Trinket T2 Rare | plain | ManaFlat | GDE.Pool.S.D06.Trade |
| GDE.Equipment.0282 | Screeshard Surveyor Coat | Armor T3 Rare | plain | Slow | GDE.Pool.M.D09.Trade |
| GDE.Equipment.0295 | Petitiongold Reservoir Staff | Wand T4 Epic | plain | ManaCost | GDE.Pool.A.D02.Trade |
| GDE.Equipment.0321 | Dockforge Counterspell Tome | Wand T2 Epic | plain | ManaCost | GDE.Pool.S.D09.Trade |
| GDE.Equipment.0334 | Quietquill Rangefinder Wand | Wand T3 Uncommon | plain | ManaCost | GDE.Pool.M.D02.Trade |
| GDE.Equipment.0347 | Anchorforge Gatherer Brooch | Trinket T4 Uncommon | plain | ManaFlat | GDE.Pool.A.D05.Trade |

### 2. Vendor bindings (Vendors.json)

| Binding | Item | Result |
|---|---|---|
| GDE.VendorBinding.BondingLacquer | GDE.Item.BondingLacquer (C01 Material T2 → 1 Wood at home) | **Wired.** It is a `Shops.Vendor047.Tavern` offer at the bible price of 44 g, with `kind = "Vendor"` and `binding = <id>`, only while `EconomyVendors` is on. `sourcePending` is cleared and it is a Grimoire entry (Arcana **v3 / 159 → v4 / 160**). Materials never sell, so there is no buy-sell loop; it is a pure gold sink (44 g for what salvage values at 10 g). |
| GDE.VendorBinding.ArrivalRingCommemorativeDisc | exists, but it is a **Valuable** (T4 Uncommon, merchant value 1050) | **Missing.** Shops never sell valuables, and buying at 576 then selling at 1050 would be a loop. It needs a non-merchant souvenir rule or a re-banded value (C / H), plus the D/G site NPC. |
| GDE.VendorBinding.HarborSignalChalk | GDE.Item.HarborSignalChalk (0.47 E closure OB-D-02) | **Wired** in the 0.47 E closure: a `Shops.Vendor047.Tavern` Vendor offer at 22 g (docs/audits/0.47/E/ITEM_SEAMS.md). |
| GDE.VendorBinding.CargoInspectionLens | GDE.Item.CargoInspectionLens (0.47 E closure OB-D-02) | **Wired** in the 0.47 E closure: a `Shops.Vendor047.Tavern` Vendor offer at 153 g (docs/audits/0.47/E/ITEM_SEAMS.md). |
| GDE.VendorBinding.AnchorAlignmentPlumb | GDE.Item.AnchorAlignmentPlumb (0.47 E closure OB-D-02) | **Wired** in the 0.47 E closure: a `Shops.Vendor047.Tavern` Vendor offer at 1350 g (docs/audits/0.47/E/ITEM_SEAMS.md). |
| GDE.VendorBinding.ThermalWitnessStrip | GDE.Item.ThermalWitnessStrip (0.47 F items) | **Wired** in 0.47 F (lane F-items): a `Shops.Vendor047.Tavern` Vendor offer at 252 g; its research use is OB-F-24 (docs/audits/0.47/F/ITEMS.md). |

More on the vendor wiring:
- The `AcquisitionSources` vendor rows stay `pending`: their trigger is the site NPC (`GDE.NPC.*`), which D / G places.
- The Tavern offer is the hub stand-in until then. It is a normal repeatable shop purchase (atomic payment = `InventoryService:Transact`, stock = `ShopRotation`), not a once-per-character acquisition receipt.
- `ConfigCheck` now refuses a vendor offer whose item is missing, a Valuable or `sourcePending`.

### 3. Runestone sources

- **Recipe inputs are obtainable (tested).** The 16 Workshop recipes use Gem 1/2/4/8 + Essence 2/4/8/16. Both come from salvaging valuables that the live base containers roll:
  - Gem: Bedroom, Mine, Treasure and Jackpot themes;
  - Essence: Study, Chapel, Crypt, Witch and Cursed themes, plus the Common `Essence` loot extra.
- **Low-rate loot.** Runestone templates get `dropPool = "Runestone"`. `Safe` and `VaultSafe` roll `{ pool = "Runestone", chance = 0.02, minTier = 1, maxTier = 1, flag = "GearProgression" }`, which gives the region's own tier: the tier a rune fits, because of the same-tier socket rule. Crafting stays the reliable route. `[DEFAULT] (0.47 autonomous design)`.
- Runestones are still not Grimoire entries: the `Runestone` kind has no chapter.

### 4. Mutation rule: left as a seam

The ECONOMY proposal is "a found Mythical / Divine gear instance gets at most one extra secondary". It does not fit cleanly without breaking three invariants:
- **Secondary budget.** `GearRarity` secondaries spend exactly the rarity budget, and the C02 reroll test pins total = budget. A mutation either breaks that invariant, or is wiped or renormalised by the next lawful reroll.
- **Provenance has nowhere to show it.** It would need a new instance field, or a rule that infers "mutated" from `s` exceeding the budget, which a reroll silently erases.
- **Jackpot draws.** Disclosed odds would need one more RNG draw per Mythical / Divine find, which shifts the FD46-02 jackpot draws that tests pin.

It stays a documented seam: owner C (gear + provenance), calibration 0.65.

### 5. Docs and state

- `CLAUDE.md` codebase reference: the 0.47 services, utils and flags.
- `EXECUTION_STATE.md`: C = MERGED, Studio benchmark pending, with the C decisions and a "Chapter C open seams" table.

## Changed tests

- `tests/Items047.spec` "every catalogue item is sourcePending": cursed entries and vendor-sold items are excluded. They have a live source and are checked in `Seams047C`.
- `tests/Loot047.spec` "items are Chapter C candidates": a source item may be non-pending when a 0.47 vendor offer sells it (Vendor family).

## [DEFAULT] (0.47 autonomous design)

- CursedGear: 2 % per search in `Sarcophagus` and `Cauldron`, at the region's exact tier, gated by `GearProgression`.
- Runestone: 2 % per search in `Safe` and `VaultSafe`, at the region's exact tier, gated by `GearProgression`.
- Bonding Lacquer: sold in the Tavern at the bible's 44 g until the S.D01 site NPC exists.
- Cursed gear values and traits follow the C01 gear rules (no new numbers).

## Open seams after this pass

| Seam | Owner |
|---|---|
| Arrival Ring Commemorative Disc vendor (a valuable can't be a shop item; souvenir rule or re-band) | C / H |
| Harbor Signal Chalk, Cargo Inspection Lens, Anchor Alignment Plumb (no runtime mechanic) | D |
| Thermal Witness Strip (research records) | F |
| Vendor site NPCs (`GDE.NPC.*`): move the Tavern stand-in offer to its regional vendor | D / G |
| Craft recipes for the three craft-only cursed items (GDE.Recipe.078 / 091 / 104) | F |
| Distinct candidate traits for cursed gear (fixed trait + trade-off; most are plain) | C02 follow-up / H |
| Mutation rule (above) | C, calibration 0.65 |
| Runestone socket reagents GDE.Material.0046-0061 as recipe inputs | F |

## Studio test script (parent; mock profiles only)

1. **Boot, all three places.** Output has no ConfigCheck problem.
2. **Cursed drop in a tier-2 map.**
   - Edit mode, Workspace attributes: `PlaceKind = "Map"`, `MapId` = the Silverport map id (`Config/Regions` S `mapId`, `"Silverport"`), `Feature_RegionSilverport = true` and `Feature_GearProgression = true`. Press Play.
   - Server `execute_luau`: create about 60 anchored parts near the player with `ContainerType = "Cauldron"`, `RegionTier = 2` and `AuthoredLootAccess = "public"` (test only), then `CollectionService:AddTag(part, "Container")`.
   - Trigger each prompt with `ServerStorage.DebugPromptTrigger:Fire(prompt, player)`.
   - Expect about 1 in 50 to give a `GDE.Equipment.*` cursed item (`LootFound`), e.g. `GDE.Equipment.0165`, always tier 2. With `Feature_GearProgression = false`, expect none.
3. **The curse acts.** Tavern, `Feature_GearProgression = true`. Server: `ServerStorage.DebugGrantItem:Fire(P, "GDE.Equipment.0165")`. Then:
   - The first `RequestEquip(uid, "Wand")` gives the "is cursed: … mana cost" Notify and leaves the wand unequipped. The second request equips it.
   - The stat sheet `manaCost` is x1.08 compared with no wand.
   - `RequestUnequip("Wand")`, then `RequestPurify(uid)`: gold -400, Essence -3, Bone -3, `cleansed`.
   - Re-equip: no penalty and no disclosure.
4. **Vendor.** Tavern, `Feature_EconomyVendors = true`.
   - The shop lists Bonding Lacquer at 44 g while it is in this rotation window.
   - `RequestBuy("GDE.Item.BondingLacquer")`: gold -44 and the item lands in the stash.
   - In the Neighborhood (home), the stash shows +1 Wood and the item is gone.
   - With the flag off, the offer is absent.
5. **Runestone loot.** In a Hollowmere Map with `Feature_GearProgression = true`, Safe searches occasionally give a tier-1 `GDE.Runestone.H.*` (about 2 %).
6. **Grimoire.** Armory shows 64 entries and Arcana shows 160.
7. Remove every Workspace attribute afterwards.
