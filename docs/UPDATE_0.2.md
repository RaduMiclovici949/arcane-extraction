# Update 0.2: handout for Claude Code

Written by Radu with Claude (chat) on 2026-11-29. Radu approved everything in this file ("I want all of this").
This is the spec for Update 0.2. Numbers are starting values ([DEFAULT]); tune them in playtests.

## 0. How to work on this
- Branch: `feature/update-0.2` from the current branch once it is committed and pushed.
- Work through the **work packages (WP) in order**. One commit (or a few) per WP. Playtest each WP in Studio before moving on, read Output, fix errors.
- Follow `CLAUDE.md` and `docs/CODING.md` (ownership, Request* remotes validated in order, config is data, `--!strict`, RateLimit on every handler).
- **Config files will get big.** Split them instead of growing one file: e.g. `Config/Items/Valuables_T1.luau` ... `_T4.luau`, `Config/Items/Gear.luau`, `Config/Spells/Fire.luau` ... and an index module that merges them and runs the asserts.
- When a WP is done, move its final numbers into the right doc (`CONTENT_T1.md` for content, `DESIGN.md` for rules) and tick it in the checklist at the end of this file.
- Not in 0.2 (separate updates): familiars/eggs, Robux shop, wanted stars, surrender/prison/bribes, noise, day/night, events, tutorial. Don't build them now, but don't block them either.

---

## WP1. Spell engine + all 62 spells

### 1.1 Effect types
Extend `Config/Spells` so a spell is a **kind** plus parameters. Kinds needed:

| Kind | Used by | Notes |
|---|---|---|
| `Projectile` | Fireball, Frost Bolt, Spark, Shadow Bolt... | exists; add `pierce`, `homing`, `arc` (lobbed), `pellets` (shotgun) |
| `Beam` / `Channel` | Ember Spray, Radiant Beam, Mana Siphon | held cast, mana per second, server ticks damage |
| `Area` | Frost Nova, Meteor, Quake, Storm Call | instant or delayed (`delay`, marker shown) |
| `Zone` | Blizzard, Static Field, Mist Veil | lasts N seconds, ticks effects |
| `Wall` | Flame Wall, Ice Wall, Thorn Barrier | server-spawned parts, own CollisionGroup, `blocksSpells`, `blocksMovement`, `damageOnTouch` |
| `Shield` | Arcane Ward, Glacial Ward, Stone Skin | absorbs before plates (CombatService owns this) |
| `Dash` / `Teleport` | Lightning Dash, Blink, Shadow Step, Phase Door, Rewind | server validates distance + line of sight (Phase Door: one wall), never trusts client position |
| `Self` | Night Eyes, Vanish, Frozen Tomb, Overcharge, Feather Fall, Cat Form, Glamour | buff/state on the caster |
| `Status` | Hex, Silence, Curse of Frailty, Entangle (root), Ignite (burn), Mark | status effects with duration; one StatusService owns them |
| `Summon` | Illusion (decoy), Owl Familiar, Mimic Trap | server-owned temporary NPC/part |
| `SingleUse` | Phoenix Rebirth, Recall Sigil | consumes the equipped tome when it triggers |
| `Police` | Bind, Siren Light | only in the police-issued loadout |

Rules:
- New **StatusService** (Common) owns all status effects (slow, root, burn, frog, silence, mark, frailty, invisibility). CombatService asks it for modifiers. Replace the current ad-hoc slow handling.
- **Element tags** on spells (`Fire`, `Frost`, `Storm`, `Arcane`, `Shadow`, `Earth`, `Light`). Combos: Frost target hit by Permafrost Lance / Chain Lightning → bonus per the spell table. Gust extinguishes Burning.
- Breach (Fire Bomb) and Knock hook into BreakInService (see WP3.6).
- Every spell gets a placeholder VFX color + size from config so the polish pass can swap effects later without touching logic.

### 1.2 The spells
All 62 spells with mana, cooldown, effect, tier and source are in **`docs/CONTENT_T1.md` §1** (1–50) and the "Extra spells" table (51–62). Build all of them. Keep the 4 existing spells' ids and numbers.

### 1.3 Spell slots
2 base. **Third Circle** research (Townhouse, 4,000g + 2 Ancient Tomes + 2 Star Charts, 2h) → 3rd slot. **Fourth Circle** research (Manor, 12,000g + 2 Archmage's Grimoires, 6h) → 4th slot. Hotbar, input (1–4, scroll) and mobile buttons must handle up to 4.

### 1.4 Shops and research for spells
- **Buy** spells: Tavern + home shop at the prices in CONTENT_T1 §1.
- **Research** spells: one research recipe each at the Arcane Library, gated by house tier = spell tier. Cost pattern [DEFAULT]: T1 400–900g + 2–4 T1 research valuables, 10–30 min · T2 1,000–2,000g + T2 materials, 30–60 min · T3 3,000–6,000g + T3 materials, 2–4h · T4 10,000–20,000g + T4 materials, 6–12h. Use the "(research)" valuables from WP3 as materials.
- **Loot** spells: add their tomes to loot tables of their tier (rare/epic rarity), and to the lectern/sarcophagus/safe tables.

---

## WP2. Gear depth: wand slot, trinket slot, armor traits

New equip kinds `Wand` and `Trinket` (one slot each). Like all gear: lost on death, count toward gear score (tier), unbound when bought/found/crafted. Sources: **B** = buy, **C** = craft (WP4), **L** = loot.

### 2.1 Wands
| Wand | T | Source | Effect |
|---|---|---|---|
| Oak Wand | 1 | B | +15% projectile range |
| Willow Wand | 1 | C | −10% mana cost |
| Apprentice's Focus | 1 | B | +10 max mana |
| Ember Staff | 2 | C/L | Fire spells also burn 6 dmg/s for 3s |
| Frostbite Wand | 2 | C/L | Slows from Frost spells are 20% stronger |
| Quickwood Wand | 2 | C | −10% cooldowns |
| Healer's Branch | 2 | C | Heals +25% |
| Stormcaller Rod | 3 | C/L | Storm chains hit +1 target |
| Shadowthorn Wand | 3 | L | +30% damage on your first spell within 3s of turning Red or leaving invisibility |
| Bonewand | 3 | L | Killing a player or guard restores 15 mana |
| Archmage's Staff | 4 | L | +15% spell damage |
| Void Scepter | 4 | L | Your spells ignore the first shield they hit |

### 2.2 Trinkets
| Trinket | T | Source | Effect |
|---|---|---|---|
| Thief's Ring | 1 | B | Break-ins take 15% less time |
| Cat's Eye Ring | 1 | C | Containers within 15 studs glow |
| Rabbit's Foot Amulet | 1 | L | +3% chance of Pristine condition |
| Feather Charm | 1 | B | No fall damage |
| Quick Fingers Ring | 2 | C | Containers search 15% faster |
| Mana Pearl | 2 | C/L | +15 max mana |
| Ward Stone | 2 | C | Regenerate 1 armor plate every 30s out of combat |
| Merchant's Coin | 2 | L | +5% sell price |
| Runner's Anklet | 2 | C | +8% walk speed |
| Ghost Lantern | 3 | L | +60s ghost time |
| Lucky Clover | 3 | L | +25% chance for Epic/Legendary rarity rolls |
| Storm Bottle Charm | 3 | C | Broom speed +10% |
| Phoenix Charm | 4 | L | Once per run, a lethal hit leaves you at 1 HP |
| Collector's Monocle | 4 | L | See the rarity color of items inside containers before searching |

### 2.3 Armor with traits
Plates stay the main stat (25 HP each). Traits make same-tier armor different. Keep the 4 existing armors (no trait).
| Armor | T | Plates | Trait | Source |
|---|---|---|---|---|
| Apprentice Robe | 1 | 1 | – | B (exists) |
| Shadow Cloak | 1 | 1 | Break-ins 20% faster | B |
| Runner's Garb | 1 | 1 | +8% walk speed | B |
| Padded Vest | 1 | 2 | −10% walk speed | C |
| Battlemage Coat | 2 | 2 | – | B (exists) |
| Firewoven Robe | 2 | 2 | Burn damage −50% | C/L |
| Frostweave Robe | 2 | 2 | Slows on you −50% | C/L |
| Thief's Leathers | 2 | 2 | Containers search 15% faster | C |
| Archmage Mantle | 3 | 3 | – | B (exists) |
| Stormguard Robe | 3 | 3 | Storm damage −30% | C/L |
| Nightshade Cloak | 3 | 3 | Ghost time +45s | L |
| Warden's Plate | 3 | 4 | −15% walk speed | C |
| Void Aegis | 4 | 4 | – | B (exists) |
| Celestial Robe | 4 | 4 | +20 max mana | L |
| Phoenix Raiment | 4 | 4 | Heal 15 HP each time a plate breaks | L |
| Shadowmaster Garb | 4 | 4 | Break-ins 30% faster, containers 20% faster | L |

Bags stay as they are (Pouch +4, Satchel +8, Rucksack +12). Add **Bottomless Bag** T3 (+16, B 3,000g) and **Dimensional Satchel** T4 (+20, L).

---

## WP3. Loot expansion

### 3.1 Rarity (every item)
Common (grey) · Uncommon (green) · Rare (blue) · Epic (purple) · Legendary (gold). Stored on the item template.
Container roll: pick a rarity first, then an item of that rarity from the container's **themes** and **tier**.
Default rarity weights per roll [DEFAULT]: Common 60 · Uncommon 25 · Rare 11 · Epic 3.5 · Legendary 0.5. Containers can shift them (a Safe starts at Rare). Night/Lucky Clover modify later.

### 3.2 Condition (valuables only)
Each found valuable rolls a condition stored on the instance (`c` field): Damaged ×0.7 (15%) · Worn ×0.9 (35%) · Fine ×1.0 (45%) · **Pristine ×1.5** (5%). Sell price = goldValue × condition (rounded). Shown in the item name and color badge.

### 3.3 Collection sets
Selling a whole set in one sale gives +50% on those items. Sets [DEFAULT]:
- **Mayor's Silverware:** Silver Spoons, Salt Cellar, Silver Candelabra (T2)
- **Lady's Vanity:** Perfume Bottle, Silver Hairpin, Pearl Earrings, Jewelry Box
- **Scholar's Desk:** Quill Set, Reading Spectacles, Wizard's Notebook, Spell Ink Pot (T2)
- **Gambler's Kit:** Playing Cards, Dice Set, Bone Dice
- **Gravekeeper's Hoard:** Tarnished Locket, Grave Lantern, Bone Flute (T2)

### 3.4 Themes
Every valuable has one theme; containers list the themes they draw from:
Kitchen · Bedroom · Living · Farm · Inn · Study · Chapel · Crypt · Market · Cargo · Witch · Mine · Treasure · Bandit.
(Container → themes, e.g. Cupboard: Kitchen · Wardrobe: Bedroom · House Chest: Living + Bedroom · Bookshelf/Study Desk/Lectern: Study · Offering Box/Reliquary: Chapel · Sarcophagus: Crypt + Treasure · Lockbox/Safe: Treasure · Barn crate: Farm · Inn rooms: Inn + Bedroom · Shop counters: Market · Warehouse crate: Cargo · Witch's shelf: Witch · Ore cart: Mine · Bandit chest: Bandit + Treasure.)

### 3.5 Valuables (~165). Keep existing ids and values. **R** = research material, **2s** = 2 slots, **H** = carried in hands (no casting/flying), **Cu** = cursed.
Rarity letters: C, U, R, E, L.

**Tier 1 (58)**
| Theme | Items (value, rarity, flags) |
|---|---|
| Kitchen | Wooden Bowl 5 C · Clay Jug 6 C · Pewter Mug 8 C · Glass Vial 9 C · Iron Skillet 10 C · Copper Kettle 12 C · Spice Tin 14 C · Honey Jar 16 U · Salt Cellar 20 U |
| Bedroom | Wool Cloak 14 C · Embroidered Shawl 18 U · Lace Gloves 20 U · Silk Scarf 24 U · Silver Hairpin 26 U · Perfume Bottle 28 U · Wax Seal Ring 30 U · Pocket Watch 35 R · Jewelry Box 45 R · Pearl Earrings 50 R |
| Living | Brass Candlestick 15 C · Silver Spoons 20 U · Old Map 25 U · Porcelain Vase 32 R · Carved Chess Set 38 R · Music Box 40 R · Brass Telescope 55 R · Painted Portrait 60 R 2s · Mantel Clock 70 E 2s |
| Farm | Horseshoe 6 C · Egg Basket 8 C · Herb Bundle 10 C R · Wool Bale 12 C 2s · Lucky Rabbit's Foot 30 U |
| Inn | Ale Tankard 9 C · Playing Cards 10 C · Dice Set 12 C · Traveler's Purse 30 U |
| Study | Wax Candles 7 C · Quill Set 15 C · Reading Spectacles 18 U · Jar of Fireflies 22 U R · Wizard's Notebook 28 U · Rune Stone 34 R R |
| Chapel | Prayer Beads 16 U · Holy Water Flask 22 U · Silver Bell 45 R |
| Crypt | Bone Dice 14 C · Tarnished Locket 36 R · Grave Lantern 42 R |
| Market | Blacksmith's Hammer 16 U · Apothecary Jar 18 U R · Silver Thimble 22 U · Bolt of Silk 40 R 2s |
| Bandit | Stolen Purse 25 U · Bandit's Dagger 30 U |
| Jackpot | Golden Egg 90 E · Golden Pocket Watch 120 L · Mayor's Signet Ring 150 L · Fairy in a Jar 180 L (glows) |

**Tier 2 (42)**
| Theme | Items |
|---|---|
| Study | Spell Ink Pot 45 C R · Enchanted Quill 55 C R · Alchemist's Scales 65 U · Crystal Ball 130 R · Wizard's Hourglass 140 R · Bronze Astrolabe 180 E 2s |
| Chapel | Silver Chalice 60 C R · Ritual Dagger 85 U · Saint's Icon 95 U · Golden Censer 150 R |
| Living | Ivory Comb 70 U · Gilded Mirror 75 U · Silver Candelabra 80 U · Crystal Decanter 90 U · Woven Tapestry 160 R 2s |
| Treasure | Coin Purse 100 U · Moonstone Pendant 110 U · Gold Bracelet 140 R · Emerald Brooch 170 R · Ruby Ring 220 E |
| Crypt | Bone Flute 50 C · Ancestral Sword 190 E 2s · Death Mask 210 E |
| Cargo | Fine Wine Bottle 45 C · Spice Crate 55 C 2s · Exotic Tea Chest 75 U 2s · Captain's Compass 95 U · Ship in a Bottle 120 R |
| Witch | Dried Mandrake 40 C R · Witch's Ladle 60 U · Toad in a Jar 70 U · Hex Bag 85 U · Bubbling Potion 100 U |
| Mine | Raw Silver Ore 50 C · Miner's Lucky Lamp 90 U · Amethyst Geode 120 R |
| Bandit | Bandit Chief's Medal 110 R |
| Event | Star Shard 120 R (meteor only, later) |
| Jackpot | Enchanted Music Box 350 L · Golden Goblet of Kings 420 L · Fairy Queen's Tiara 480 L |
| Cursed | Cursed Doll 350 Cu |

**Tier 3 (33)**
| Theme | Items |
|---|---|
| Study | Ancient Tome 200 C R · Star Chart 240 C R · Forbidden Codex 700 E R · Clockwork Owl 440 R |
| Witch | Griffin Feather 220 C R · Unicorn Hair 260 C R · Phoenix Ash 300 U R · Basilisk Fang 330 U · Bottled Storm 610 E |
| Treasure | Sapphire Scepter 350 U · Alchemical Gold Ingot 400 U · Elven Tiara 450 R · Royal Seal 500 R · Diamond Necklace 520 R · Gem-Encrusted Chalice 580 E · Ancient Coin Hoard 750 E 2s |
| Crypt | Dragonbone Wand 280 U · Crystal Skull 420 R · Gilded Reliquary 600 E 2s |
| Cargo | Mermaid Pearl 360 U · Jade Dragon Statue 650 E 2s |
| Living | Enchanted Mirror 400 R · Golden Harp 550 R 2s · Elixir of Youth 380 U |
| Mine | Frost Giant's Tooth 340 U · Silver Armor Set 480 R 2s |
| Jackpot | Moonsilver Crown 1,100 L · Dragon Scale Shield 1,250 L 2s · Philosopher's Stone 1,400 L |
| Cursed | Screaming Skull 900 Cu |

**Tier 4 (31)**
| Theme | Items |
|---|---|
| Study | Arcane Orb 750 C · Archmage's Grimoire 1,100 U R · Celestial Map 1,100 U · Living Crystal 1,450 R R |
| Treasure | Star Metal Ingot 800 C · Titan's Ring 950 C · Moon Chalice 1,000 C · Throne Gem 1,800 E · Crown Jewels Casket 1,600 R 2s |
| Witch | Void Crystal 1,300 U R · Angel Feather 1,150 U R · Eternal Flame Lantern 850 C |
| Crypt | Hollow King's Crown 1,500 R · Ancient Dragon Skull 2,200 E H |
| Living | Celestial Prism 900 C · Time-Lost Clock 1,400 R · Golden Astrolabe 1,250 U 2s |
| Cargo | Kraken Pearl 1,350 R · Sphinx Riddle Box 1,050 U |
| Mine | Storm Giant's Horn 1,200 U · Archmage's Staff (display) 1,300 U 2s |
| Jackpot | Dragon Egg 3,000 E H · Golden Griffin Statue 2,400 E H · Heart of the Mountain 3,500 L · Starfall Diamond 4,000 L · Crown of the First Archmage 5,000 L |
| Cursed | Cursed Idol 2,000 Cu · Lich's Phylactery 2,500 Cu |

### 3.6 New loot types
| Type | What it is |
|---|---|
| **Tools** | Lockpick T1 (40g shop): quiet entry, short timing bar (miss = retry, 3 misses = lockpick breaks) · Breach Charge T1 (50g): instant, loud entry · Mana Draught T1 (50g): +50 mana · Swiftness Draught T2 (+30% speed 8s) |
| **Keys** | Map-specific, single use, silent entry to one building: Strongroom Key (Mayor's desk 25%), Manor Vault Key (Manor study 20%), Bandit Strongbox Key (Bandit Chief), Warehouse Key (Harbor office 30%), Mine Gate Key (Foreman's cabin 30%) |
| **Spell Scrolls** | Single-use cast of any Loot-source spell ("Scroll of Meteor"). Epic rarity, Study/Crypt/Treasure themes. Lets players try spells they don't own |
| **Treasure Maps** | Uncommon find. While carried, marks a hidden stash (Treasure chest, 2 rolls at Rare+) somewhere random on the current map for 10 min. Only the holder sees it |
| **Cosmetic drops** | Rare: hats, robe dyes, broom trails (stored as unlocks, never lost). Very low weight in all tables |
| **Furniture blueprints** | Uncommon: unlock a decoration for the house (WP5). Stored as unlocks |
| **Lore pages** | Common: 20 pages of Hollowmere's story, collection book in the Tavern; completing it gives a title |
| **Crafting materials** | From salvage (WP4); never found directly except Essence (rare) |

### 3.7 Entry methods (needed for tools, keys, Knock, Fire Bomb)
In BreakInService: **hold** (current), **lockpick** (consumes a lockpick, timing bar, quiet, −30% time), **breach** (Breach Charge or Fire Bomb: instant, loud), **Knock** spell (silent, −2s), **key** (instant, silent, consumes the key), **windows** on cottages/farmhouses/inn rooms (hold 4s, quiet). "Loud" and "quiet" are flags only for now (noise system comes later); loud entries alert nearby guards and constables already.

---

## WP4. Crafting

### 4.1 Materials
Cloth · Metal · Glass · Wood · Gem · Bone · Essence (magic). Materials stack (one inventory entry with a count), live in the stash only, can't be sold.

### 4.2 Salvage
Salvage bench in the **Tavern** (everyone) and in the **Wand Workshop** (house, +25% materials). Salvaging a valuable destroys it and gives materials by theme [DEFAULT]: Kitchen → Metal/Glass · Bedroom → Cloth/Gem · Living → Wood/Glass/Metal · Farm → Wood/Cloth · Study → Essence/Wood · Chapel → Metal/Essence · Crypt → Bone/Essence · Market/Cargo → Cloth/Wood · Witch → Essence · Mine → Metal/Gem · Treasure → Gem/Metal. Amount ≈ 1 material per 10 gold of value (min 1), rarity Epic+ adds 1 Essence. Salvage is never worth more than selling: materials have no gold value.

### 4.3 Recipes [DEFAULT]
| Recipe | Where | Cost |
|---|---|---|
| Lockpick ×3 | Tavern bench | 3 Metal |
| Breach Charge | Tavern bench | 2 Metal + 1 Essence |
| Minor Heal Scroll ×2 | Cauldron Hut / Tavern | 2 Herb Bundle + 1 Glass |
| Mend Plate Scroll | Cauldron Hut | 2 Metal + 1 Cloth |
| Mana Draught ×2 | Cauldron Hut | 1 Glass + 2 Essence |
| Willow Wand | Wand Workshop | 8 Wood + 2 Essence + 100g |
| Ember Staff / Frostbite Wand / Quickwood Wand / Healer's Branch | Wand Workshop | 12 Wood + 6 Essence + 2 Gem + 500g |
| Stormcaller Rod | Wand Workshop | 20 Wood + 12 Essence + 6 Gem + 2,000g |
| Cat's Eye Ring | Wand Workshop | 4 Metal + 2 Gem |
| Quick Fingers / Mana Pearl / Ward Stone / Runner's Anklet | Wand Workshop | 8 Metal + 4 Gem + 4 Essence + 600g |
| Storm Bottle Charm | Wand Workshop | 6 Glass + 10 Essence + 4 Gem + 1,800g |
| Padded Vest | Wand Workshop | 10 Cloth + 4 Metal |
| Firewoven / Frostweave Robe, Thief's Leathers | Wand Workshop | 16 Cloth + 6 Essence + 2 Gem + 700g |
| Stormguard Robe / Warden's Plate | Wand Workshop | 24 Cloth/Metal + 12 Essence + 6 Gem + 2,500g |

---

## WP5. Neighborhood buildings (2 → 14)

**Building slots per house tier change to 3 / 4 / 5 / 6** (Cottage / Townhouse / Manor / Wizard's Tower). Demolish refunds 50%.

| Building | House tier | Cost (levels) | Effect |
|---|---|---|---|
| Alchemy Lab | 1 | exists | Passive gold 60/130/250 per hour, 8h cap |
| Arcane Library | 1 | exists | Research |
| Herb Garden | 1 | 800 / 2,500 | L1: 1 Minor Heal per 2h (holds 4). L2: also 1 Greater Heal per 4h (holds 2) |
| Storage Cellar | 1 | 1,000 / 3,000 / 8,000 | +10 / +20 / +35 stash slots |
| Practice Yard | 1 | 500 | Training dummies with damage-per-second readout; cast any spell you own (no mana cost there) |
| Wand Workshop | 1 | 2,500 / 7,000 | Salvage (+25% materials) and crafting (WP4). L2 unlocks T3 recipes |
| Fishing Pond | 1 | 600 | Fishing (5.1) |
| Cauldron Hut | 2 | 3,500 | Potion and scroll recipes (WP4) |
| Enchanting Table | 2 | 5,000 | Reroll an armor's or trinket's trait to another trait of the same tier: 10 Essence + 2 Gem + 500g × tier |
| Broom Shed | 2 | 2,000 | Equip broom skins and trails; displays your brooms |
| Teleport Circle | 3 | 12,000 | Join a map directly from your house |
| Observatory | 3 | 15,000 | Daily prophecy: names one building type per map that has +1 roll today |
| Treasury | 4 | 30,000 | Alchemy Lab cap 8h → 16h |
| Familiar Den | 1 | 1,200 | **Placeholder for the familiars update.** Build it later; reserve the id |

Also in the house (no slot): **trophy wall** (5 most valuable items ever extracted, automatic), **lore book shelf**, **furniture** placement from blueprints (simple: fixed spots in the house with choices).

### 5.1 Fishing (pond + Hollowmere river)
Cast, wait 4–12s, a bite marker appears, click within 1s. Fish are Valuables with theme `Fish` (they sell and salvage). Pond (safe, no PvP): Minnow 4 C · Perch 8 C · Trout 14 U · Golden Carp 40 R · Moonfish 90 E. Hollowmere river (in a map, so Red rules apply): adds Pike 22 U · River Eel 30 U · Glowing Sturgeon 150 E · Ancient Koi 300 L. Fish index (collection) with a title for completing it. No rod item needed for 0.2.

---

## WP6. Wizard level (1–100)

- **XP to next level** = 150 + 50 × level (level 1→2 = 200 XP; ~3,600 XP to level 10; ~262,000 XP to level 100).
- **XP sources** [DEFAULT]: extraction 50 + 1 per 10 gold of extracted value · break-in 10 · container searched 2 · guard killed 15 · player killed 25 · arrest (police) 40 · quest completed 75–200 · first time you ever extract an item (Grimoire entry) 5 · fish caught 3.
- **Rewards:** every level: 50g × level (capped at 2,000g). Every 5 levels: a reward from this list [DEFAULT]: 5 title "Apprentice" · 10 robe dye · 15 broom trail · 20 Satchel · 25 title "Adept" · 30 hat · 40 Mana Pearl · 50 title "Magister" + broom skin · 60 Quick Fingers Ring · 75 title "Archmage" + aura · 100 title "Grand Archmage" + unique robe.
- Level is shown on the nameplate and in the Tavern. Level does **not** gate maps (gear score does).
- Save field: `Level`, `XP` (owned by a new **ProgressionService**, which later also owns prestige).

---

## WP7. Enemies, townsfolk and quest givers

### 7.1 Enemy types (Config/Guards)
Existing: Warden, Vault Keeper, Restless Bones. Add:
| Enemy | HP | Damage | Speed | Behaviour | Where |
|---|---|---|---|---|---|
| Bandit | 90 | 12 melee | 15 | Guards the camp. Entering the camp area turns you Red, then bandits attack | Bandit camp |
| Bandit Archer | 70 | 10 ranged (projectile) | 14 | Keeps distance | Bandit camp |
| Bandit Brute | 160 | 22 melee | 12 | Knockback | Bandit camp |
| Bandit Chief | 300 | 18 melee + throws bombs (25 AoE) | 14 | Drops Bandit Strongbox Key | Bandit camp |
| Guard Hound | 60 | 8 melee | 26 | Fast; barks (alerts nearby guards) | Lord's Manor |
| Manor Guard | 180 | 20 melee | 14 | Like Vault Keeper | Lord's Manor |
| Patrol Captain | 220 | 16 ranged | 15 | Patrols streets at the manor; calls 2 Constables when he sees a Red player | Manor grounds |
| Swamp Witch | 180 | 14 ranged + Hex (frog 1.5s, 15s cd) | 13 | Teleports short distance when hit | Witch's hut |
| Mine Golem | 400 | 30 melee | 10 | Immune to slows; slow wind-up | Old mine |
| Giant Rat | 30 | 5 | 18 | Packs of 4 | Sewers |
| Arcane Constable (NPC police) | 120 + 2 plates | Entangle + 15-dmg bolt | 16 | Responds to loud break-ins when no player police are in the server; tier scales: Sergeant T2 / Inspector T3 / Marshal T4 | Constable Post |
| Mimic | 150 | 18 bite | 14 | Disguised as a container (2% of containers in T1); drops a Rare+ roll when killed | Anywhere |
| Golden Goblin | 80 | – | 24 | Rare spawn (10% per 10 min), runs away along roads, drops 3 Rare+ rolls; despawns after 60s | Anywhere |

All damage goes through CombatService; all of them ignore Ghosts (except the bandit camp entry rule) and police (except Mimics, which bite anyone who opens them).

### 7.2 Townsfolk
15–20 villagers walk set routes in Hollowmere (pathfinding between waypoints in the layout). Non-hostile. They flee from spells. Hitting one doesn't hurt it (cartoon bonk), but a villager who **sees a break-in or a fight** runs to the Constable Post and alerts constables (constables come out even if they weren't already). Later they'll drive witness reports and Apprentice jobs.

### 7.3 Quest givers and quests
Quest givers: **Pip the Fence** (Hollowmere square + Tavern), **Old Marta** (witch's hut), **Captain Brann** (Constable Post, police quests), **Mayor Aldous** (Mayor's House, safe quests for low levels). Max 3 active quests; rotating pool; quest items are special bound items that only count for the quest.
| Quest | Giver | Task | Reward |
|---|---|---|---|
| The Mayor's Ledger | Pip | Steal the Ledger from the Mayor's desk and extract | 150g + 75 XP |
| Chief's Strongbox | Pip | Open the Bandit Strongbox and extract with 2 items from it | 300g + 150 XP |
| Ring the Bell | Pip | Break into the Chapel and survive 60s | 100g + 75 XP |
| Pristine Taste | Pip | Extract with any Pristine valuable | 200g + 100 XP |
| Mandrake Harvest | Marta | Bring 3 Dried Mandrakes (stash) | Mana Draught ×2 + 100 XP |
| Toad Trouble | Marta | Kill the Swamp Witch's 5 summoned toads (spawn with her) | Hex Bag + 100 XP |
| Lost Letters | Mayor | Find 3 Lore Pages in one run | 120g + 75 XP |
| Village Watch | Mayor | Extract without turning Red (as Ghost tourist) after visiting 3 landmarks | 80g + 50 XP |
| Fishing for Dinner | Mayor | Catch 5 fish in the river | 100g + 60 XP |
| Book 'em | Brann (police) | Arrest 2 Red players | 250g + 150 XP |
| Hot Pursuit | Brann (police) | Answer 3 alarms | 150g + 100 XP |
| Rat Patrol | Brann | Clear 8 Giant Rats in the sewers | 100g + 75 XP |

Quest board in the Tavern shows the same pool.

---

## WP8. Bigger Hollowmere (Map 1 v2)

- Size **~900 × 900 studs** (Twig Broom ~22s across). **20 players** [DEFAULT], max 5 police. Keep all existing locations; move them as needed.
- Add **verticality**: walkable rooftops on the Market and Inn, a **bell tower** on the Chapel (scouting), cliffs at the Manor.
- Add an **underground layer**: **sewers** connecting the Chapel crypt, Market Street, the Docks and the mine entrance, with a hidden **Sewer Outfall** channel (always open, but you have to find it). Giant Rats down there.

| District | Buildings | Containers (approx) | Guards / NPCs | Reset |
|---|---|---|---|---|
| Existing (cottages, farm, inn, mayor, library, chapel + crypt, strongroom, mill) | as built | 58 | as built | as built |
| **Market Street** | Bakery, Tailor, Jeweler (lockboxes + 1 display case, T1 mini-jackpot), Apothecary (scrolls, Apothecary Jars), Blacksmith (Metal-heavy, tools) | 18 | – | 5–7.5 min |
| **Docks & Warehouses** | 3 warehouses (crate mazes, Cargo theme), Harbor Office (Warehouse Key), fish market | 16 | – | 5 min |
| **Lord's Manor** (hill, walled) | Manor house: study (Manor Vault Key 20%), bedrooms, gallery (2s paintings); Manor Vault: 2 Safes + 1 Jewel Case (Rare+ start) | 14 | 2 Guard Hounds, 2 Manor Guards, Patrol Captain | 10 min |
| **Witch's Hut** (swamp, south) | Hut + shelves (Witch theme), cauldron with a 10% Cursed Doll chance | 5 | Swamp Witch | 7.5 min |
| **Bandit Camp** (woods, west) | Tents, campfire, Bandit chests (Bandit + Treasure), Chief's Strongbox (key) | 8 | 4 Bandits, 2 Archers, 1 Brute, 1 Chief | 10 min |
| **Old Mine** (cliffs, north) | Foreman's cabin (Mine Gate Key), tunnels with ore carts (Mine theme), deep chamber | 10 | 1 Mine Golem | 10 min |
| **Sewers** | Tunnels, smuggler's nook | 6 | Giant Rat packs | 5 min |

Total ≈ **135 containers**, **5 channels**: North Gate (always), Mill Dock (always), Old Oak Shrine (temporary), **Harbor Boat** (docks, always), **Sewer Outfall** (hidden, always).
Scrying colors: bronze (houses, farm, inn, market shops), silver (library, chapel, warehouses, witch, mine), gold (strongroom, crypt, manor vault, bandit strongbox, jeweler case).
Keep the layout data-driven in `Config/Layouts/Hollowmere` like now; asset pack shells from `ServerStorage.MapAssets` when present.

---

## WP9. Loot reveal moment
- **Search:** a circular progress ring on the container; the character plays a search pose (placeholder animation is fine).
- **Reveal:** each found item pops up as a card with its rarity color, condition badge and value; sound per rarity (Roblox audio library placeholders).
- **Epic:** small burst + louder sound. **Legendary:** screen flash, gold particles, and a **server-wide message** "Radu found a Legendary Fairy in a Jar!" (social flex + makes them a target).
- Bag UI shows rarity colors and condition; total carried value at the top.

---

## Checklist
- [ ] WP1 Spell engine (all kinds, StatusService, elements) + 62 spells + 3rd/4th slot research + spell shops/research/loot
  - Built and playtested solo in Studio 2026-11-29 (every spell cast against a guard; Knock, Telekinesis on a container, Phase Door, Dispel, Sanctuary, Overcharge, police loadout, Library/home shop lists). **Still needs a 2-player test:** Bind arrest, Shadow Step, Telekinesis yank, Mirror Shield reflect, knockback/pull on players, Mana Siphon steal, Static Field cast penalty, damage interrupting Recall; and Phoenix Rebirth / Recall Sigil with a real equipped tome (tomes only drop from loot).
- [x] WP2 Wand + trinket slots, 12 wands, 14 trinkets, 16 armors with traits, 2 new bags (built + checks pass; Radu playtests at the end)
- [x] WP3 Rarity, condition, sets, themes, ~165 valuables, tools, keys, spell scrolls, treasure maps, cosmetic drops, blueprints, lore pages, entry methods (built + checks pass; cosmetics are equipped via RequestEquipCosmetic, the wardrobe UI comes with WP5's Broom Shed / WP6 rewards)
- [x] WP4 Materials, salvage (Tavern + workshop), recipes (built + checks pass; home stations come with WP5's buildings)
- [x] WP5 Building slots 3/4/5/6, 12 new buildings, trophy wall, lore shelf, furniture spots, fishing (built + checks pass)
- [x] WP6 Wizard level 1–100 + ProgressionService (built + checks pass)
- [x] WP7 10 new enemy types, NPC constables, townsfolk, 4 quest givers + 12 quests + Tavern quest board (built + checks pass; Marta/Brann/Mayor spots, camp zone, landmarks, waypoints come with the WP8 layout)
- [x] WP8 Hollowmere v2 (~900×900, 5 new districts, sewers, 5 channels, ~135 containers)
- [x] WP9 Loot reveal (search ring, item cards, rarity sounds, legendary broadcast) (built + checks pass; search pose is a camera crouch placeholder, sounds are built-in placeholders)
- [ ] Docs updated (CONTENT_T1, DESIGN, ARCHITECTURE save fields: Level, XP, Materials, Unlocks, Quests)
