# 0.49 Loot audit (F3 / F4)

Founder findings: **F3** the container prompt showed the count before the search ("Witch's Shelf · 1 item(s)"); **F4** no container ever held more than 2 items.
Judged in the Studio `Gameplay` profile. Numbers come from `tools/audit/loot049.luau`, which uses the real `Util/LootRoll`, `Config/LootTables`, item values and conditions, with 20,000 seeded rolls per container type across the 137 Hollowmere layout containers (135 in 43 buildings plus 2 fixture caches) at region tier 1. Prophecy, Lucky Clover, Mimics and relic overlays are not included.

```
rojo sourcemap default.project.json -o sourcemap.json
lune run tools/audit/loot049 20000            # Gameplay profile (after)
lune run tools/audit/loot049 20000 --release  # capacity flag off = Release = the "before" numbers, exactly
```

## Root cause of "max 2 items" (F4)

1. **One roll for most containers.** 21 of the 31 placed types made a single valuable roll. These include the most common ones: Cupboard (11), Wardrobe (12), Warehouse Crate (12), Ore Cart (6) and Witch's Shelf. With extras that are rarely hit, 92–95 % of their searches gave 0 or 1 item. Only Chief's Strongbox and Vault Safe (3 placed in total) rolled 3.
2. **Dead rolls.** A roll first picks a rarity, then walks *down* to find an item. If the container's themes have no valuable of that rarity or lower at its tier, the roll gives nothing. The themes Market, Chapel T1 and Bandit/Treasure have no tier-1 Common. As a result, 60 % of the rolls in Market Counters, Offering Boxes, Blacksmith Racks and Bandit Chests came up empty even though their `empty` chance is only 10–20 %. A Market Counter gave nothing 62 % of the time, and a Bandit Chest (2 rolls) 39 %.
3. **Little difference by risk.** The Witch's Hut (an elite Swamp Witch and 5 toads) paid 322 g against 50 g for a cottage, and its shelves were the same single-roll furniture.

## Changes (Gameplay profile only, `LootTables.Capacity049`, flag `Loot048`; Release unchanged)

- **Capacity classes for placed containers:** small furniture rolls 1–2 times (per-roll empty ≤ 20 %), chests, wardrobes, desks and reliquaries 2–3 (≤ 10 %), and safes, vaults and strongboxes 3–5 (never empty). The roll count is uniform within the class range.
- **Site risk by building type:** a Guarded site (guards or enemies: Library, Crypt, Manor, Witch's Hut, Old Mine, bandit camp, Sewers) multiplies rarity weights by C 0.5 / U 1.25 / R 1.75 / E 2 / L 2. A Secured site (Strongroom, Manor Vault, Jeweler) uses C 0.25 / U 1 / R 2 / E 2.5 / L 2.5. Neither kind of site ever rolls empty. An Ordinary site uses C 1.3 / U 0.85 / R 0.7 / E 0.7 / L 0.7, so it gives more finds but humbler ones. Mythical and Divine keep their `Config/Jackpots` source rates (FD46-02).
- **No dead rolls:** a placed roll with nothing at or below its rarity walks up, never past Legendary.
- **Scope:** only `LootService` passes `placed`. Enemy drops, endgame ladders, deep-expedition, modifier and event caches, and district sockets of unclassed types roll the 0.46 tables. Tests prove that unplaced rolls and flag-off rolls are identical to 0.46 down to the RNG.

## Per container type (before → after)

| Type (site) | Placed | Rolls | 0 or 1 item | 3+ items | Mean items | Mean gold | Rarity C/U/R/E/L+ (after) |
|---|---|---|---|---|---|---|---|
| ApothecaryShelf | 3 | 1 → 1-2 | 57% → 37% | 9% → 23% | 1.45 → 1.87 | 33 → 48 | 72%/21%/5%/2%/0% |
| BanditChest @ Guarded | 7 | 2 → 2-3 | 84% → 0% | 1% → 53% | 0.78 → 2.56 | 63 → 210 | 1%/68%/22%/8%/1% |
| BlacksmithRack | 3 | 1 → 1-2 | 82% → 43% | 2% → 17% | 0.81 → 1.68 | 10 → 25 | 20%/73%/6%/2%/0% |
| Bookshelf @ Guarded | 6 | 1 → 1-2 | 89% → 44% | 0% → 6% | 0.94 → 1.64 | 23 → 57 | 37%/34%/21%/7%/1% |
| Cauldron @ Guarded | 2 | 1 → 2-3 | 84% → 0% | 1% → 58% | 1.16 → 2.67 | 87 → 200 | 33%/62%/1%/4%/1% |
| ChapelReliquary | 1 | 2 → 2-3 | 18% → 10% | 5% → 39% | 1.86 → 2.31 | 109 → 133 | 71%/20%/7%/2%/0% |
| ChiefStrongbox @ Guarded | 1 | 3 → 3-5 | 0% → 0% | 100% → 100% | 3.29 → 4.29 | 430 → 571 | 1%/5%/63%/25%/5% |
| Cupboard | 11 | 1 → 1-2 | 95% → 64% | 0% → 2% | 0.81 → 1.26 | 12 → 16 | 70%/27%/1%/2%/0% |
| ForemansDesk | 1 | 1 → 1-2 | 66% → 33% | 2% → 18% | 1.36 → 1.86 | 42 → 55 | 59%/16%/23%/2%/0% |
| GrainSack | 3 | 1 → 1-2 | 95% → 64% | 0% → 2% | 0.77 → 1.27 | 13 → 19 | 70%/26%/1%/2%/0% |
| HarborDesk | 2 | 1 → 1-2 | 65% → 33% | 2% → 18% | 1.37 → 1.86 | 42 → 56 | 58%/17%/23%/2%/0% |
| HouseChest | 15 | 2 → 2-3 | 20% → 8% | 21% → 52% | 2.02 → 2.57 | 38 → 45 | 73%/18%/7%/2%/0% |
| HouseChest @ Guarded | 2 | 2 → 2-3 | 20% → 0% | 21% → 65% | 2.02 → 2.82 | 38 → 75 | 40%/32%/20%/7%/1% |
| JewelCase @ Secured | 2 | 2 → 2-3 | 0% → 0% | 6% → 53% | 2.06 → 2.56 | 164 → 211 | 1%/1%/64%/28%/6% |
| Lectern @ Guarded | 1 | 1 → 1-2 | 56% → 28% | 5% → 25% | 1.50 → 2.01 | 71 → 119 | 29%/45%/17%/8%/1% |
| Lockbox @ Secured | 6 | 2 → 2-3 | 26% → 0% | 4% → 53% | 1.76 → 2.56 | 124 → 214 | 1%/41%/41%/13%/3% |
| ManorGallery @ Guarded | 3 | 1 → 1-2 | 94% → 46% | 0% → 3% | 1.06 → 1.57 | 66 → 108 | 2%/50%/35%/11%/3% |
| ManorStudy @ Guarded | 2 | 2 → 2-3 | 0% → 0% | 27% → 64% | 2.29 → 2.79 | 87 → 141 | 32%/32%/27%/7%/1% |
| MarketCounter | 5 | 1 → 1-2 | 98% → 60% | 0% → 2% | 0.40 → 1.34 | 11 → 27 | 2%/88%/7%/2%/0% |
| MayorsDesk | 1 | 2 → 2-3 | 14% → 8% | 24% → 52% | 2.11 → 2.55 | 79 → 88 | 64%/18%/16%/2%/0% |
| OfferingBox | 2 | 1 → 1-2 | 98% → 64% | 0% → 2% | 0.38 → 1.27 | 10 → 26 | 2%/87%/8%/2%/0% |
| OreCart @ Guarded | 6 | 1 → 1-2 | 95% → 47% | 0% → 3% | 0.85 → 1.56 | 54 → 127 | 34%/35%/30%/0%/1% |
| Safe @ Secured | 3 | 2 → 3-5 | 0% → 0% | 21% → 100% | 2.23 → 4.23 | 298 → 609 | 1%/4%/62%/27%/6% |
| Sarcophagus @ Guarded | 2 | 2 → 2-3 | 15% → 0% | 19% → 61% | 2.05 → 2.75 | 140 → 277 | 32%/37%/20%/9%/1% |
| SewerNook @ Guarded | 4 | 1 → 1-2 | 95% → 47% | 0% → 3% | 0.86 → 1.56 | 46 → 101 | 34%/36%/22%/8%/1% |
| SmugglersLockbox | 2 | 2 → 2-3 | 0% → 0% | 7% → 53% | 2.08 → 2.57 | 177 → 212 | 1%/64%/26%/7%/2% |
| SmugglersLockbox @ Guarded | 2 | 2 → 2-3 | 0% → 0% | 7% → 54% | 2.08 → 2.58 | 177 → 241 | 1%/51%/35%/11%/3% |
| StudyDesk @ Guarded | 2 | 2 → 2-3 | 18% → 0% | 7% → 54% | 1.89 → 2.59 | 74 → 132 | 35%/35%/22%/7%/1% |
| SupplyCrate | 7 | 1 → 1-2 | 61% → 32% | 10% → 30% | 1.31 → 2.01 | 10 → 19 | 81%/17%/1%/1%/0% |
| VaultSafe @ Guarded | 2 | 3 → 3-5 | 0% → 0% | 99% → 100% | 3.27 → 4.26 | 643 → 854 | 1%/5%/63%/26%/5% |
| Wardrobe | 10 | 1 → 2-3 | 95% → 10% | 0% → 39% | 0.92 → 2.31 | 19 → 43 | 70%/20%/8%/2%/0% |
| Wardrobe @ Guarded | 2 | 1 → 2-3 | 95% → 0% | 0% → 52% | 0.92 → 2.56 | 19 → 75 | 34%/35%/21%/8%/1% |
| WarehouseCrate | 12 | 1 → 1-2 | 95% → 61% | 0% → 2% | 0.91 → 1.34 | 55 → 77 | 70%/20%/8%/2%/0% |
| WitchShelf | 1 | 1 → 1-2 | 92% → 55% | 0% → 4% | 0.99 → 1.44 | 50 → 68 | 71%/26%/1%/2%/0% |
| WitchShelf @ Guarded | 3 | 1 → 1-2 | 92% → 45% | 0% → 5% | 0.99 → 1.60 | 50 → 99 | 35%/55%/1%/8%/1% |

## Per building (expected gold of one full search = sum of container means)

| Building | Risk (guards) | Containers | Expected items | Expected gold |
|---|---|---|---|---|
| Old Mine | Guarded (1x MineGolem) | 8 | 11.7 → 17.9 | 1612 → 2469 |
| Manor Vault | Secured | 3 | 6.5 → 11.0 | 759 → 1429 |
| Moneylender's Strongroom | Secured (2x VaultKeeper) | 4 | 7.5 → 11.9 | 671 → 1252 |
| Lord's Manor | Guarded (2x ManorGuard) | 11 | 15.5 → 24.3 | 531 → 1018 |
| Sewers | Guarded | 6 | 7.6 → 11.4 | 540 → 886 |
| Jeweler | Secured | 4 | 7.4 → 10.3 | 537 → 854 |
| Chief's Tent | Guarded | 2 | 4.1 → 6.9 | 493 → 781 |
| Witch's Hut | Guarded (1x SwampWitch) | 5 | 5.3 → 10.1 | 322 → 698 |
| Hollowmere Library | Guarded (1x Warden) | 7 | 9.0 → 13.7 | 309 → 610 |
| The Crypt | Guarded (2x RestlessBones) | 2 | 4.1 → 5.5 | 280 → 553 |
| Bandit Tent (x3) | Guarded | 2 | 1.6 → 5.1 | 127 → 420 |
| Warehouse (x3) | - | 4 | 3.7 → 5.4 | 222 → 307 |
| Mayor's House | - | 4 | 7.1 → 10.0 | 174 → 221 |
| Mill Basement | - | 1 | 2.1 → 2.6 | 177 → 212 |
| Chapel | - | 3 | 2.6 → 4.8 | 130 → 185 |
| Apothecary | - | 4 | 4.8 → 7.0 | 109 → 172 |
| Tailor | - | 3 | 2.2 → 6.0 | 48 → 114 |
| Harbor Office | - | 2 | 2.7 → 3.7 | 84 → 112 |
| Farmhouse (x3) | - | 3 | 3.7 → 6.1 | 68 → 104 |
| Blacksmith | - | 4 | 3.7 → 7.1 | 40 → 95 |
| Inn Room (x4) | - | 2 | 2.9 → 4.9 | 57 → 88 |
| Foreman's Cabin | - | 2 | 2.2 → 3.1 | 54 → 71 |
| Bakery | - | 3 | 2.0 → 3.9 | 35 → 62 |
| Cottage (x6) | - | 2 | 2.8 → 3.8 | 50 → 61 |
| Fish Market | - | 2 | 0.8 → 2.7 | 21 → 54 |
| Barn (x3) | - | 2 | 2.6 → 4.0 | 20 → 38 |
| Old Mill | - | 2 | 1.5 → 2.5 | 27 → 38 |

Whole map, one full clear: **8,791 → 15,209 g** (+73 %). About 84 % of the increase is at Guarded or Secured sites. Unguarded houses gain finds more than gold: Cottage +22 %, Farmhouse +53 %, Inn Room +54 %. Guarded or secured sites now pay 7–40× a cottage, up from 2.5–32×. The Witch's Hut pays 11×, up from 6×.

**Economy guard.** `Util/EconomyModel` models only *legal* quiet-server earnings (the contract board) against the starter-kit re-buy. Burglary loot is the criminal route, so it is not an input to the model, and its bounds and the Economy specs are unchanged. No item value, Jackpot rate or price changed.

## F3: what leaked before the search

| Channel | Before | After |
|---|---|---|
| Prompt ObjectText | `{name} · {n} item(s)` / `· empty` from spawn | the container's name only, until the first search after a roll; then `· empty` or `· something left` (bag full), never a number |
| `Remaining` attribute (replicated) | the count from spawn | nil until searched; then the count (TreasureMapService still sees 0 when a stash is emptied) |
| Search-ring fill colour | best rarity inside (`TopRarity`), for everyone | neutral; the rarity colour only for a Collector's Monocle wearer (its gear trait) |
| `TopRarity` attribute | replicated | kept: it drives the Monocle glow. An exploit client can still read it (see risks) |

## Reveal pacing (LootRevealController, Loot048 path)

- The server takes everything that fits the moment the hold completes ("Loot All"). The cards are display only, so the player can move or leave at once. There is nothing to "take early", and an interrupted hold takes nothing.
- The reveal is one card per find, with the best last; past `MaxCards` 6 the cheapest finds fold into "+N more". A 3–5 item haul shows every card.
- The Common and Uncommon stagger of 0.12–0.15 s ran a bigger haul together. The controller now waits at least **0.22 s** between cards ([DEFAULT]). A 5-find safe reveals in about 1–1.5 s, and Common cards live 1.6 s, so the row reads one card at a time without delaying play.
