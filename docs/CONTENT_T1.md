# Arcane Extraction: Tier 1 content + spell list

Approved by Radu on 2026-11-28. Numbers are starting values for config; tune in playtests.
Systems this needs that don't exist yet are listed in section 6.

## 0. Decisions
- **Spell tomes are sellable** to merchants at **30% of their goldValue** (only unbound ones, like everything else).
- **Spell slots:** 2 base. 3rd slot = Tier-2 research ("Third Circle"), 4th slot = Tier-3 research ("Fourth Circle"). Robux can unlock the 3rd/4th slot early (allowed by DESIGN §9 rule 1: free players reach the same max).
- **Tutorial heist** is a mini Hollowmere (2 cottages + the mill, private, guaranteed loot).
- **NPC constables exist in every tier**, gear scales with the map tier (Constable T1, Sergeant T2, Inspector T3, Arcane Marshal T4). They respond to loud crimes when no player police are around.
- **Pacing target T1:** careful run 100–150g, good run ~250g, jackpot 500g+. First Cottage after ~10–12 runs (~2h).
- **Names kept:** Hollowmere Village, Pip the Fence, The Crooked Inn.

## 1. Spells (50)

Sources: **Buy** = Tavern + cheaper home shop. **Research** = Arcane Library, then home shop. **Loot** = only found in maps (that tier's map, rarely one tier lower).
Tier decides drop location / research house tier. Spells are gear: lost on death. **Single-use** spells burn when cast.
Prices: T1 150 Tavern / 100 home · T2 450/300 · T3 1,400/950 · T4 4,000/2,800. Tome goldValue for selling: T1 40 · T2 120 · T3 400 · T4 1,200 (merchant pays 30%).
Columns: mana / cooldown (s), "/s" = per second.

### Fire
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 1 | Fireball | 1 | Buy | 20 / 0.8 | Projectile, 25 dmg. (exists) |
| 2 | Ember Spray | 1 | Buy | 15/s channel | Cone 8 studs, 30 dmg/s while held |
| 3 | Flame Wall | 2 | Research | 35 / 12 | 12-stud wall, 4s, 20 dmg/s to anyone crossing |
| 4 | Fire Bomb | 2 | Loot | 30 / 6 | Lobbed, 35 dmg in 8-stud radius. **Breach**: opens a door instantly (loud) |
| 5 | Ignite | 3 | Research | 25 / 5 | Burn 12 dmg/s for 5s; burning targets get 50% less healing |
| 6 | Meteor | 4 | Loot | 70 / 25 | Marker 1.5s, then 90 dmg in 10-stud radius + knockback. Heard map-wide |
| 7 | Phoenix Rebirth | 4 | Loot | single use | When you would die, revive at 25 HP |

### Frost
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 8 | Frost Bolt | 1 | Buy | 15 / 1.2 | 15 dmg + 50% slow 2s. (exists) |
| 9 | Ice Shards | 1 | Buy | 18 / 1.5 | Shotgun, 5 × 6 dmg, short range |
| 10 | Frost Nova | 2 | Research | 30 / 10 | 6-stud radius around you: 10 dmg + root 1.5s |
| 11 | Glacial Ward | 2 | Research | 25 / 14 | Shield absorbs 40 dmg, 4s |
| 12 | Ice Wall | 2 | Loot | 30 / 15 | Solid wall 4s, blocks movement and spells |
| 13 | Frozen Tomb | 3 | Research | 40 / 30 | Self: invulnerable but can't act, 3s |
| 14 | Blizzard | 3 | Research | 50 / 20 | 12-stud zone 5s: 10 dmg/s, 40% slow, blocks vision |
| 15 | Permafrost Lance | 4 | Loot | 45 / 8 | Piercing 60 dmg; frozen targets shatter for +50% |

### Storm
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 16 | Spark | 1 | Buy | 6 / 0.3 | Very fast bolt, 7 dmg |
| 17 | Gust | 1 | Buy | 15 / 6 | Knockback cone; knocks players off brooms; puts out burning |
| 18 | Lightning Dash | 2 | Research | 20 / 8 | Dash 15 studs, 15 dmg to anyone passed |
| 19 | Static Field | 2 | Loot | 30 / 12 | 8-stud zone 3s: 10 dmg per cast inside; interrupts channels (extraction, scrolls) |
| 20 | Thunderbolt | 3 | Research | 35 / 2 | 45 dmg. (exists) |
| 21 | Chain Lightning | 3 | Research | 40 / 6 | 30 dmg, jumps to 2 more (20, 10); double vs frozen |
| 22 | Overcharge | 3 | Loot | 0 / 40 | Next 3 spells free, then no mana regen for 5s |
| 23 | Storm Call | 4 | Loot | 80 / 30 | 3 strikes on an area over 3s, 50 dmg each |

### Arcane
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 24 | Arcane Ward | 1 | Buy | 20 / 12 | Shield absorbs 30 dmg, 3s |
| 25 | Knock | 1 | Buy | 15 / 20 | Entry: opens a lock silently, 2s faster than a break-in |
| 26 | Arcane Missile | 2 | Research | 10 / 0.5 | Homing, 12 dmg. (exists) |
| 27 | Blink | 2 | Research | 20 / 8 | Teleport 20 studs to a visible spot |
| 28 | Dispel | 2 | Research | 15 / 8 | Removes walls/wards/buffs within 8 studs + your own slows/roots/burns |
| 29 | Mana Siphon | 2 | Loot | 0 / 10 | 2s beam: steal 30 mana, 10 dmg |
| 30 | Telekinesis | 3 | Research | 25 / 12 | Pull a loot item from 30 studs, or yank a player 10 studs (breaks channel) |
| 31 | Arcane Barrage | 3 | Loot | 40 / 10 | 6 homing missiles × 10 dmg |
| 32 | Rewind | 4 | Loot | 50 / 40 | Return to your position and health from 3s ago |
| 33 | Recall Sigil | 4 | Loot | single use | 10s channel, extract from anywhere; damage interrupts |

### Shadow
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 34 | Night Eyes | 1 | Buy | 10 / 30 | 8s: see in the dark, containers glow through walls |
| 35 | Shadow Bolt | 1 | Research | 18 / 1 | 20 dmg; marks target on your map 5s |
| 36 | Mist Veil | 2 | Research | 30 / 18 | Smoke 10-stud radius 5s, blocks line of sight (players and guards) |
| 37 | Curse of Frailty | 2 | Loot | 20 / 10 | Target takes +20% dmg for 5s |
| 38 | Soul Leech | 3 | Research | 30 / 8 | 25 dmg, heal 50% of it |
| 39 | Vanish | 3 | Loot | 40 / 30 | Invisible 4s (faint shimmer); breaks on cast/hit; not while carrying heavy/cursed |
| 40 | Hex | 3 | Loot | 50 / 25 | Target becomes a frog 2s: no casting, slow |
| 41 | Shadow Step | 4 | Loot | 35 / 15 | Teleport behind a player within 25 studs |

### Earth / Nature
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 42 | Earth Spike | 1 | Buy | 22 / 2 | Spike at target point after 0.5s: 28 dmg + knock-up |
| 43 | Stone Skin | 2 | Buy | 25 / 20 | +1 temporary armor plate for 10s |
| 44 | Entangle | 2 | Research | 25 / 10 | Root projectile 1.5s, 5 dmg |
| 45 | Regrowth | 2 | Research | 30 / 15 | Heal 40 over 4s, self or squadmate |
| 46 | Thorn Barrier | 3 | Research | 35 / 16 | Wall 5s, 15 dmg on touch |
| 47 | Quake | 3 | Loot | 55 / 20 | 12-stud radius: 30 dmg, knocks off brooms, breaks channels. Loud |
| 48 | Wild Growth | 4 | Research | 60 / 30 | Squad within 10 studs heals 60 over 5s |

### Light
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 49 | Radiant Beam | 3 | Research | 15/s channel | 40-stud beam, 22 dmg/s; double vs guards |
| 50 | Sanctuary | 4 | Loot | 70 / 45 | Dome 8-stud radius 4s, blocks all projectiles both ways |

### Extra spells (51–62, approved 2026-11-28)
| # | Spell | T | Source | Mana / CD | Effect |
|---|---|---|---|---|---|
| 51 | Illusion | 2 | Research | 25 / 15 | Decoy clone of you runs forward for 4s |
| 52 | Glamour | 3 | Loot | 40 / 40 | Look like an Apprentice for 15s; breaks on cast |
| 53 | Feather Fall | 1 | Buy | 10 / 15 | Fall slowly for 5s |
| 54 | Mirror Shield | 3 | Research | 30 / 14 | Reflect the next projectile back (1.5s window) |
| 55 | Silence | 3 | Loot | 35 / 18 | Target can't cast for 2s |
| 56 | Gravity Well | 4 | Loot | 60 / 25 | Pulls everyone within 10 studs to a point for 2s |
| 57 | Cat Form | 2 | Loot | 30 / 30 | Small, fast, quiet cat for 10s; can't loot |
| 58 | Owl Familiar | 2 | Research | 25 / 30 | Control a scouting owl for 8s |
| 59 | Mimic Trap | 3 | Loot | 30 / 20 | Fake chest that roots + damages whoever opens it |
| 60 | Phase Door | 4 | Research | 40 / 25 | Walk through one wall |
| 61 | Bind | Police | Issued | 0 / 3 | Arrest a downed or surrendered Red player (3s hold) |
| 62 | Siren Light | Police | Issued | 15 / 20 | Reveal Red players within 30 studs for 3s |

Totals: 11 Buy, 21 Research, 18 Loot. Police-issued only: **Bind** (hold a downed red player 3s → arrest).

## 1b. Gear: wands, trinkets, armor traits (Update 0.2 WP2)
All 12 wands, 14 trinkets, 16 armors and 2 new bags from `docs/UPDATE_0.2.md` §2 are built. Source of truth for numbers: `Config/Items/Gear.luau` (items, plates, bag sizes) and `Config/Traits.luau` (each trait's effect). Shop prices **[DEFAULT]**: T1 trait armor 160 Tavern / 110 home, T1 wands 200 / 140, T1 trinkets 180 / 120, Bottomless Bag 3,000 / 2,100. Crafted (C) items come with WP4, looted (L) items with WP3's loot tables.

## 1c. Loot expansion (Update 0.2 WP3)
Built as specified in `docs/UPDATE_0.2.md` §3. Sources of truth:
- **Valuables:** `Config/Items/Valuables.luau` (159 items, generated from §3.5; old ids kept). Each has a `rarity` and a `theme`.
- **Containers:** `Config/LootTables.luau`: each lists `themes`, item `tiers` (weights), `empty` chance, a `rarity` start (Lockbox Uncommon+, Safe/Vault Rare+) and `extras`. Every container also rolls lore 3%, blueprint 1%, cosmetic 0.4%, treasure map 1%, Essence 1% **[DEFAULT]**. "Jackpot" valuables can drop from any container of their tier.
- **Rarity, condition, set bonus:** `Config/Rarity.luau` (weights 60/25/11/3.5/0.5; Damaged x0.7 15% · Worn x0.9 35% · Fine 45% · Pristine x1.5 5%; set bonus +50%). Sets: `Config/Sets.luau`.
- **Tools / keys / draughts / treasure map / Essence:** `Config/Items/Extras.luau`. Lockpick 40g, Breach Charge 50g, Mana Draught 50g in the Tavern (home ~30% cheaper).
- **Generated:** spell scrolls for every Loot spell (Epic), 20 lore pages (`Config/Lore.luau`, placeholder story), droppable cosmetics (`Config/Cosmetics.luau`), furniture blueprints (`Config/Furniture.luau`).
- **Entry methods:** hold break-in, lockpick (timing bar, 3 misses break it), breach charge (loud: nearby guards come), key (silent), Knock, windows on cottages/farmhouses/inn (hold 4s). Mayor's Desk drops the Strongroom Key (25%).
- Hand-carried valuables (H) block casting and brooms; cursed valuables make the carrier glow through walls.
- The old T1 container EV table (below) is from before 0.2; values now come from the theme/rarity rolls.

## 1d. Crafting (Update 0.2 WP4)
Built per `docs/UPDATE_0.2.md` §4. Source of truth: `Config/Crafting.luau` (materials, salvage-by-theme table incl. **[DEFAULT]** rows for Inn/Bandit/Jackpot/Event/Cursed/Fish, all recipes). Salvage: about 1 material per 10 gold of value (min 1), +1 Essence for Epic/Legendary, +25% at the Wand Workshop. Tavern workbench: salvage + lockpicks, breach charges, Minor Heal scrolls. Wand Workshop / Cauldron Hut recipes need those buildings (WP5); tier-3 recipes need Wand Workshop level 2.

## 1e. Neighborhood buildings (Update 0.2 WP5)
Built per `docs/UPDATE_0.2.md` §5. Building slots per house tier are now **3 / 4 / 5 / 6**. One building of each type; demolishing refunds 50% of everything paid. Source of truth: `Config/Buildings.luau` (14 types incl. the reserved Familiar Den), `Config/Fishing.luau` + `Config/Items/Fish.luau` (pond: Minnow, Perch, Trout, Golden Carp, Moonfish; river adds Pike, River Eel, Glowing Sturgeon, Ancient Koi; cast, bite after 4-12s, reel within 1s), `Config/Furniture.luau` (8 placeholder pieces, 4 spots). House stations in the Neighborhood square: Workshop, Cauldron, Enchanting, Broom Shed, Wardrobe, Teleport Circle, Observatory, Practice Yard (3 dummies + DPS readout), Furniture, and a shared pond. Trophy wall (5 most valuable extracted items) and lore shelf show on your plot. The Observatory prophecy gives +1 loot roll to one building type per map per UTC day (`Util/Prophecy`).

## 1f. Hollowmere v2 (Update 0.2 WP8)
Map 1 grows to ~900 x 900 studs, 20 players (`Config/Layouts/Hollowmere`, `Config/MapBuildings`). The old village stays the core. New districts: **Market Street** north of the chapel (Bakery, Tailor, Jeweler, Apothecary, Blacksmith; ladders to the roofs), **Docks & Warehouses** over the bridge on the east bank (3 warehouses, Harbor Office, Fish Market, Dockside Fence), **Lord's Manor** in the northwest (walled, cliffs behind; Manor + Manor Vault; 2 hounds, 2 manor guards, Patrol Captain), **Witch's Hut** in the southern swamp (Swamp Witch + 5 toads), **Bandit Camp** in the western woods (walking in turns you Red; 4 tents incl. the Chief's; 4 bandits, 2 archers, a brute, the chief), **Old Mine** under the northern cliffs (Foreman's Cabin, mine with the golem), **Sewers**: one tunnel under Market Street from the main road (grate) past the chapel to the docks, under the river, with Giant Rats and the hidden **Sewer Outfall** channel. Bell tower beside the chapel. 135 containers, 5 channels (North Gate, Mill Dock, Old Oak Shrine, Harbor Boat, Sewer Outfall). Quest givers: Pip (square), Mayor Aldous (Mayor's House), Old Marta (witch's hut), Captain Brann (Constable Post). Landmarks for Village Watch: well, notice board, watchtower, old oak, waterwheel, bell tower, harbor crane. **Not done yet [DEFAULT]:** the sewers don't reach the crypt or the mine; scrying colors per district; the manor sits on flat ground (cliffs only behind it).

## 2. Loot

### Valuables (goldValue = merchant price). "2 slots" takes two bag slots. *Research* = also a research material.
- **T1 household:** Pewter Mug 8 · Glass Vial 9 · Herb Bundle 10 *research* · Copper Kettle 12 · Brass Candlestick 15 · Embroidered Shawl 18 · Silver Spoons 20 · Jar of Fireflies 22 *research* · Old Map 25 · Wax Seal Ring 30 · Pocket Watch 35 · Painted Portrait 60 *2 slots*
- **T2:** Spell Ink Pot 45 *research* · Enchanted Quill 55 *research* · Silver Chalice 60 *research* · Gilded Mirror 75 · Ritual Dagger 85 · Crystal Decanter 90 · Coin Purse 100 · Moonstone Pendant 110 · Star Shard 120 *(meteor events only)* · Wizard's Hourglass 140 · Bronze Astrolabe 180 *2 slots*
- **T3:** Ancient Tome 200 *research* · Griffin Feather 220 *research* · Star Chart 240 *research* · Dragonbone Wand 280 · Sapphire Scepter 350 · Alchemical Gold Ingot 400 · Elven Tiara 450 · Gilded Reliquary 600 *2 slots*
- **T4:** Arcane Orb 750 · Celestial Prism 900 · Archmage's Grimoire 1,100 *research* · Void Crystal 1,300 *research* · Hollow King's Crown 1,500 · Dragon Egg 3,000 *carried in hands: no casting/flying*
- **Cursed** (glow + shown on everyone's map while carried): Cursed Doll T2 350 · Screaming Skull T3 900 · Cursed Idol T4 2,000

### Tools / consumables
Existing: Minor Heal, Greater Heal, Mend Plate. New: **Lockpick** T1 40g (quiet entry, timing minigame, consumed) · **Breach Charge** T1 50g (instant, loud) · **Mana Draught** T1 50g (+50 mana) · **Swiftness Draught** T2 (+30% speed 8s) · **Strongroom Key** (map item, Mayor's house only).

### T1 containers (expected value per search, computed)
| Container | Rolls | EV | Contents (weights to be set in LootTables) |
|---|---|---|---|
| Cupboard | 1 | ~6g | Mug, vial, kettle, herbs |
| Wardrobe | 1 | ~15g | Shawl, ring, watch, spoons; small chance armor/bag |
| House Chest | 2 | ~30g | Candlestick, spoons, map, watch, ring; scrolls; rare Chalice |
| Bookshelf | 1 | ~33g | Ink, quill, fireflies, map; rare Tome |
| Study Desk | 2 | ~120g | Ink, quill, watch, hourglass, tome, star chart |
| Lectern | 1 | ~60g | 70% spell tome (T1–T2 buy/loot spells), else Ancient Tome |
| Offering Box | 1 | ~35g | Candlestick, coin purse, chalice |
| Chapel Reliquary | 2 | ~180g | Chalice, dagger, pendant, decanter; rare Gilded Reliquary |
| Lockbox | 2 | ~145g | Coin purse, ring, mirror, pendant; rare gold ingot |
| Safe (6s search) | 2 | ~270g | Best T1–T2, small chance T3 |
| Sarcophagus | 2 | ~255g | Dagger, astrolabe, wand, feather; 6% Cursed Doll; T1–T2 loot spells |
| Supply Crate | 1 | ~2g | Scrolls, lockpicks, draughts |
| Grain Sack | 1 | ~7g | Junk, herbs, rare coin purse |

Containers take 1–2s to search (Safe 6s). Run values with 8 slots: 3 houses ~130g · Library ~350g · Strongroom ~500g+ · Crypt ~450g + cursed chance.

## 3. T1 player journey and Neighborhood

**Session 1:** tutorial heist (mini Hollowmere: scout → lockpick a cottage → guaranteed Pocket Watch + Portrait → sell → extract → celebration + "First house 0/2,000g" bar) → Tavern starter kit → Hollowmere runs.

**Before the house:** Satchel (best first buy, +4 slots), a second T1 spell, lockpicks and heals. Shop shows "Suggested purchase" hints.

**Cottage (2,000g):** plot on a street, walkable house, **trophy wall** (your 5 most valuable extracted items, automatic, no slot). **2 building slots**; demolishing refunds 50%.

| Building | Cost | Effect |
|---|---|---|
| Alchemy Lab | 1,500 (L2 4,000; L3 10,000 needs Townhouse) | 60 / 130 / 250 gold per hour, holds 8h |
| Arcane Library | 3,000 | Research |
| Herb Garden | 800 | 1 Minor Heal scroll per 2h, holds 4 |
| Storage Cellar | 1,000 | +10 stash slots |
| Practice Yard | 500 | Training dummies with DPS readout; try owned spells |

**T1 research (Arcane Library at a Cottage):**
| Research | Cost | Time | Unlocks |
|---|---|---|---|
| Shadow Bolt | 400g + 3 Herb Bundles | 10 min | Spell |
| Arcane Missile | 500g + 2 Silver Chalices | 10 min | Spell (exists) |
| Entangle | 700g + 2 Spell Ink Pots | 20 min | Spell |
| Blink | 900g + 2 Enchanted Quills + 1 Jar of Fireflies | 30 min | Spell |
| Regrowth | 700g + 4 Herb Bundles | 20 min | Spell |
| Deep Pockets | 1,200g + 1 Ancient Tome | 1h | +1 base carry slot (permanent) |
| Quick Hands | 1,000g + 3 Pocket Watches | 45 min | Container search 20% faster |

T2 research list adds **Third Circle** (3rd spell slot).

**Home shop (Cottage):** all T1 gear ~33% cheaper than the Tavern, lockpicks, draughts, researched spells.
**Daily T1 routine:** collect Alchemy gold (8h cap) → claim Frost Bolt → 3 contracts → runs → queue research.
**Townhouse upgrade:** 8,000g + 3 completed researches (~day 3–5).

## 4. T1 map: Hollowmere Village

16 players, max 4 police, gear score 0–4. Playable ~520×520 studs, forest/cliff border, river on the east, watchtower hill in the north. Crossing: ~13s on a Twig Broom, ~33s on foot.

| Location | Content | Containers | Guards | Reset |
|---|---|---|---|---|
| North Gate | Channel, always open | – | – | – |
| Watchtower Hill | No loot; ghost scouting spot over half the village | – | – | – |
| Cottages ×6 (west lane) | Cupboard + House Chest each; window entry possible | 12 | – | 5 min |
| Farmhouses ×3 + Barns ×3 (southwest) | Farmhouse: Cupboard, Wardrobe, House Chest. Barn: 2 Supply Crates | 9 + 6 | – | 5 min |
| The Crooked Inn (center) | 4 upstairs rooms, each its own small break-in (Wardrobe + Chest) | 8 | – | 5 min |
| Village Square | **Pip the Fence** (merchant), notice board, well | – | – | – |
| Mayor's House (square) | Wardrobe, 2 House Chests, Study Desk; **Strongroom Key in the desk (25%)** | 4 | – | 5 min |
| Hollowmere Library (east) | 4 Bookshelves, 2 Study Desks, 1 Lectern | 7 | 1 Warden | 7.5 min |
| Chapel (northeast) | 2 Offering Boxes, 1 Reliquary. Break-in **rings the bell** (heard map-wide) | 3 | – | 7.5 min |
| The Crypt (secret, under the chapel; altar candle lever) | 2 Sarcophagi | 2 | 2 Restless Bones (70 HP, 10 dmg) | 10 min |
| Moneylender's Strongroom (south) | 3 Lockboxes, 1 Safe; breach / lockpick / key | 4 | 2 Vault Keepers | 10 min |
| Old Mill (riverbank) | 2 Grain Sacks; **hidden basement** (loose plank) with a Smuggler's Lockbox | 3 | – | 5 min |
| Mill Dock | Channel, always open | – | – | – |
| Old Oak Shrine (southwest forest) | Temporary channel: open 2 min about every 6 min, announced | – | – | – |
| Constable Post (west of square) | Police spawn; NPC Constables respond to loud crimes when no player police | – | NPC | – |

Total 58 containers (the rows above add up to 58). Exits far apart; the Strongroom is far from all of them.
**Built (greybox):** `src/shared/Config/Layouts/Hollowmere.luau`, all locations above except Constable Post logic, notice board use, scrying, day/night and events.

**Rules on this map:**
- **Scrying glow:** bronze (houses), silver (library, chapel), gold (strongroom, crypt).
- **Entry:** lockpick (quiet), Breach Charge / Fire Bomb (loud), Knock (silent, fast), key. Cottages and farmhouses also have windows (quiet, 4s).
- **Noise:** loud entries, Ember Spray, explosions and the chapel bell ping nearby minimaps and alert constables.
- **Day/night:** 8 min day, 4 min night. Night: darker, guards see 30% less, +10% chance of a better item.
- **Events:** Meteor shower ~every 20 min (3 Star Shards at random marked spots). Peddler's wagon wanders between 3 stops and pays +30%, always in the open.
- **Intended routes:** Safe farmer (west cottages → farm → North Gate, ~130g) · Scholar (library → Mill Dock, ~350g) · Heister (Mayor's key → strongroom → Old Oak, 500g+) · Grave robber (chapel bell → crypt → North Gate, ~450g + cursed chance).

## 5. Systems this content needs
**Done:** spell tome selling (30%), container search time (per container type), 2-slot items, secret rooms/levers (crypt candle, mill plank), temporary channels (Old Oak Shrine), all T1/T2 valuables and T1 containers.
**Not built yet:** spell effect types (shield, wall, zone, dash/teleport, root, channel, single-use, breach, knock, mark, invisibility, polymorph), spell slots 3–4 via research, entry methods (lockpick minigame, breach, knock, key, windows), hand-carried items, cursed visibility, scrying glow, noise system, day/night, map events (meteor, peddler), NPC constables, trophy wall, Herb Garden / Storage Cellar / Practice Yard, permanent research upgrades (Deep Pockets, Quick Hands), house building demolish, tutorial heist, Townhouse research requirement, the T1 research list (Shadow Bolt, Entangle, Blink, Regrowth need their spells first).
