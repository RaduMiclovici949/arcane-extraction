# Arcane Extraction: Game Design

How the game works. **Read §0 first.** Most of §1–§16 is the 0.2 design (Nov 2026). The founder-approved 0.3 design and the 0.4.2 amendments replaced parts of it, and §0 says which parts. When a rule changes, update this file in the same commit. Branch and checkpoint status is **not** kept here (see `CLAUDE.md` "Start here").

Status labels:
- **[APPROVED]**: founder-approved rule.
- **[PROVISIONAL]**: an approved default or candidate value, adjustable by config and subject to calibration. Older text says **[DEFAULT]**, which means the same: build as written, expect change.
- **[BUILT]**: implemented in `src/`. Most 0.3 systems sit behind default-off flags (`Config/Features`); their verification level is in `docs/UPDATE_0.3.md`.
- **[FUTURE]**: approved direction for a later update. Don't build it now.
- **[SUPERSEDED]**: older text kept for history. Don't build it.

## 0. Governing sources and corrections

**Accepted baseline (2026-12-03):** Update 0.46 is founder-accepted (`v0.46`). Current game behavior, numbers and persistence are described in [`docs/BASELINE_0.46/`](BASELINE_0.46/README.md). Values marked `[DEFAULT] (0.46 autonomous design)` are founder-approved **provisional defaults**: a later founder decision or reconciled design bible replaces them. Future bibles (0.47+) are reconciled against that baseline before any implementation.

### Sources, in order of authority
| Key | Source | Where |
|---|---|---|
| FD | Latest explicit founder decisions (chat), recorded in a repo doc | Repo docs; ask if unrecorded |
| F | 0.4.2 amendments **F01–F07** (they override older design on their own topics) | `content/0.4.2/FINAL_VERIFICATION.md` amendment table, on branch `integration/update-0.4`; archive `Arcane_Extraction_0.4.2_Claude_Code_Handoff.zip` |
| A | 0.3 approved defaults **A01–A24** | `Arcane_Extraction_0.3_FINAL_HANDOFF_v1.1.zip` → `Arcane_Extraction_0.3/APPROVED_DEFAULTS_A01_A24.md` |
| D | 0.3 final decisions (Round 14, R01–R18, J01–J12) | same v1.1 zip → `FINAL_DECISIONS.md` |
| M | 0.3 Master Design Bible | same v1.1 zip → `design/MASTER_DESIGN.md` (§ numbers below are its sections) |
| GC | 0.3 gameplay contracts (candidate detail) | same v1.1 zip → `specifications/GAMEPLAY_CONTRACTS.md` |
| CE | Official version roadmap | same v1.1 zip → `CURRENT_EXECUTION_AND_COORDINATION.md` "Official roadmap" |
| U3 | What 0.3 actually built and verified | `docs/UPDATE_0.3.md` (flags, status tables at its end) |
| B46 | What 0.46 actually does (accepted baseline; provisional defaults marked) | `docs/BASELINE_0.46/`, `docs/UPDATE_0.46.md` |

The v1.1 zip (SHA-256 `95defb8ed90282f42d9ddbad29a83942d41588a5e71a251cb5c55ab3fc96ca6d`, verified 2026-12-02) is the authoritative 0.3 source; it is in the founder's `Downloads` folder and listed in `docs/coordination/ARCHIVES.md`. The older **v1.0** zip (`edc97d93…`, also embedded in the 0.4.2 handoff) lacks `APPROVED_DEFAULTS_A01_A24.md` and is **obsolete**; don't cite it. Content for all four regions is the 0.4.2 catalog (`content/0.4.2/catalog/`, on `main` since 0.4). `docs/CONTENT_T1.md` covers T1 (Hollowmere) only. The 0.47 archives are **[FUTURE]**: use them only to check 0.45 scope boundaries and compatibility.

### Corrections that override §1–§16
| Topic | Governing rule | Status | Source |
|---|---|---|---|
| Identity | A **wizarding RPG with extraction mechanics**, not merely an extraction shooter. Third-person; PC and mobile equally important. Tagline "Magic comes at a price". | APPROVED | M §1 |
| Scope: T1 vs full game | **Four regions, one per equipment tier:** Hollowmere (T1), Silverport (T2), Moonspire (T3), The Astral Dominion (T4), each with a neighborhood. All four are designed; 0.3 built Hollowmere only, and 0.4 adds content for all four with placeholder art. The 0.2 "3 maps" and the Map2/Map3 names (Duskward Town, Gilded Spires) are **SUPERSEDED**; their mapping to regions is still pending (`Config/IdCrosswalk`). | APPROVED; T2–T4 runtime behind `Region*` flags | M §3, CE roadmap, U3 "Feature flags" |
| Versions | 0.4 = content and QoL (placeholders); 0.5 = final visuals, animation and audio; 0.6 = beta and optimization (incl. real multiplayer); 1.0 = public release. §12's launch/update plan is **SUPERSEDED**. | APPROVED | CE "Official roadmap", M §2 |
| Map entry | Gear score **and** wizard level: T2 L10, T3 L35, T4 L60. First five meaningful expeditions get beginner protection. | APPROVED (built: `Admission` flag, off) | M §3, A13 |
| Server size | 20 players, at most 4 Watch officers; solo and squad queues; squads of max 3 (built squads allow 4: **[BUILT]** 0.2 value). | APPROVED (A12) | A12, M §3 |
| Expedition servers | Persistent, unlimited duration; same-server reentry cooldown 120 s; a combat disconnect leaves the character vulnerable for 60 s. | APPROVED / PROVISIONAL values | M §3, A14 |
| Spell acquisition (0.47) | **Dual acquisition (founder FA-0.47-01, 2026-12-04):** research stays the guaranteed, deterministic route; every ordinary Research spell's tome is also expedition loot (pool `ResearchTome`, distributed by 0.47 Chapter B). A tome found on an expedition is at-risk loot until extracted. A spell is learned for good by **studying (consuming) a secured tome** (unbound, ordinary, in the stash, in a safe hub, outside a run), or by research, public school study or the one-time School Starter choice. The 0.46 automatic learning on hub equip / extraction is superseded. Learning never bypasses equipment, casting or admission rules; replacement tomes (25/75/200/600) are unchanged; loot-exclusive and Watch-issued spells keep their restrictions; duplicates keep sell/trade value; drop rates must not make research obsolete. | APPROVED (founder) | FD: `docs/audits/0.47/FOUNDER_DECISIONS.md` |
| Extraction | Waygates, **8-second** channel at all gates, cancelled by damage, leaving the zone, or casting. Supersedes §4's 5 s. | APPROVED, BUILT | F07, M §3, U3 |
| Ghost protection | A Ghost can't be harmed and stays protected **until it commits a crime** (burglary, theft, attacking players, restricted entry). Legal work (gathering, couriers, legal PvE, peaceful quests, public events) does not turn you Red. Red lasts until extraction, arrest or death. | APPROVED | M §4, GC §B action matrix |
| Squad crime | Crime status is **individual**; knowingly assisting a crime makes the helper Red. §3's "whole squad becomes Red" is **SUPERSEDED**. | APPROVED | D Round 14, M §4/§11 |
| Police | **Arcane Watch**: wizard level 20 + qualification; issued equipment; no building loot; corrupt officers lose authority (A16). Arrest needs a downed or surrendered Red. | APPROVED (built: `CrimePolicy`/`Downed` flags, off) | A15, A16, M §4, GC §B |
| Arrest and prison | Arrest = back to the Tavern, keep entry gear, lose expedition loot (incl. Soulbound Pouch). **No prison, escape or bail.** §15 "Arcane Prison" is **SUPERSEDED**. | APPROVED | M §4, CE roadmap note |
| Death | 30 s downed state (revive, surrender, finish). Death drops all uninsured gear and loot; insured gear returns via Restoration Sigils. | APPROVED | M §4, A11 |
| Combat | 100 HP, 100 MP, 8 MP/s regen, no passive HP regen; 25 HP armor plates (enhancement adds a separate +1 HP per plate per rank). **Equipment advantage is dominant** (T4 vs T1 target 3–5x effective strength; 1v1 target 8–15 s). No global cooldown. Numbers beyond these are calibration candidates. | APPROVED; numbers PROVISIONAL | M §5, D Round 14, A04 |
| Spell slots | 2 to start, **4 ordinary max, 6 total with paid slots**; every slot counts toward gear score. Supersedes §9's "only up to the free max". | APPROVED, BUILT | D Round 14, M §5 |
| Equipment | 4 tiers (Apprentice, Adept, Master, Archmage), independent of **7 rarities** (Common to Divine); enhancement +1..+5. Higher-tier items can be owned early, but expedition loadouts must be tier-compatible. | APPROVED | M §5, A03 |
| Inventory | **8 base carry slots** (§6 says 4, and 4 is still **[BUILT]**: approved but not yet applied); 4 quick consumable slots; Personal Vault 50 (max 300); Soulbound Pouch; Eternal Vault. | APPROVED | M §7, GC §C |
| Brooms | Survive ordinary death; gold-funded unlocks reset on Ascension; paid unlocks survive. | APPROVED | A01, A02 |
| Economy | Gold + Aether Shards; start with 500 g. Restoration Sigils replace §9's "Insurance scroll". Grand Exchange: global, L5 unlock, 1% listing fee + 5% tax (built behind `Market`, off). | APPROVED; values PROVISIONAL | M §6, A11 |
| Housing | Free rented Tavern room first. 4 neighborhood tiers (Willowbrook, Silvergrove, Mooncrest, Aetherhaven) set the facility tier; 5 property tiers (Cottage, Townhouse, Manor, Tower, Astral Estate) are space and visuals. Multiple passive businesses. §8's 4-tier house list and prices are 0.2 **[BUILT]** values; migration built (`Util/HousingMigration`). | APPROVED | M §8, A20, A21 |
| Progression | Levels 1–100, **no stat gain from ordinary levels**, and levels **do** gate maps (supersedes "never gates maps"). Path mastery 50, spell mastery 6 ranks. | APPROVED | M §9 |
| Ascension | Replaces §11 Prestige: optional at level 100, max 10 ranks, +1 percentage point max HP/MP and +2% XP per rank; preserves/resets per M §9. | APPROVED; enabling it needs founder approval (`Ascension` flag) | A18, M §9, F01 |
| Contracts and login | Daily (3 choices) and Weekly (5) boards, plus persistent Grand and Career contracts; max 5 active across all categories. **Rerolls apply to the Daily and Weekly boards only** (one free per cycle, changes only unaccepted offers; later rerolls 50 × tier gold, candidate). Grand and Career contracts are never rerolled; the 30-day Grand rotation is PROVISIONAL. The 7-day login cycle pauses instead of resetting. | APPROVED; BUILT (`ContractService` accepts only `Daily` / `Weekly` rerolls) | F05, FD 2026-12-02, M §9 |
| Monetization | Purchasable power is allowed, but **all persistent power counts toward gear score**, paid HP/MP is capped at +20% (A06), paid gear is lost normally, there are no unsolicited post-death prompts, and there are **no private servers**. Mythical/Divine lineages via premium rolls or guaranteed purchase (A08/A09). Archmage Club VIP (A23); Arcane Chronicle 30 days, 30 levels (A22). Real Robux only after receipt and safety tests (A24). §9 rule 1 ("no exclusive power") and the private-servers row are **SUPERSEDED**. | APPROVED; prices PROVISIONAL | M §12, A06–A09, A22–A24 |
| Removed | **Fishing removed** (`RetireFishing` on; history kept). Prison removed. | APPROVED, BUILT | M §2, CE |
| Familiars | Later: direct purchase only, one active, permanent, **no familiar progression**. §16's eggs, levels, evolution and shiny hatches are **SUPERSEDED**. | FUTURE | M §2, M §11 |
| Social | Optional squad fill, squad-only spectate, interruptible revive; proximity voice where eligible, plus a **dedicated squad channel and Watch Radio** (built in 0.45 behind `SquadComms` / `VoiceChannels`, off; real voice eligibility is a 0.6 gate). Buyers see recent sales and their own trade history (0.45, `Market` flag). Dueling Grounds 1v1/2v2/3v3, no item loss. | APPROVED | D Round 14, M §11 |
| World | 20-minute day/night, five weathers, scheduled events; the Hollow King is event EV14 (Moonspire variant: Snowline Echo). | APPROVED | M §10, F02, F03, F06 |

### Unresolved conflicts (do not guess; ask the founder)
1. ~~Selling as a Ghost~~ **Resolved (founder F02, 2026-12-02):** a completed sale to an expedition-map merchant turns a Ghost Red (no change on an empty or failed sale). Ordinary valuables sell only to expedition merchants (no Tavern / neighborhood liquidation, no market listing or player trade); materials keep their crafting/salvage uses; Mythical and Divine collectibles may be listed. Built: `MerchantService` (Map only), `ItemRules.tradeBlockReason`, enforced in `TradeLedger.list`.
2. ~~Ghost time limit~~ **Resolved (founder F01, 2026-12-02):** "No neutral timer" (GC §B line 22). The 3-minute forced Red was removed in 0.45; a Ghost stays a Ghost until an approved crime or a completed merchant sale. The Ghost Lantern / Nightshade "ghost time" traits were retuned in 0.47 C02 (Ghost Lantern: containers within 25 studs glow; Nightshade: -15 % noise), neither touches Ghost or Red time (`docs/audits/0.47/C/GEAR.md`).
3. **Bounty formula.** §5 pays 50% of the victim's carried value. The built 0.3 arrest bounty is wanted level × 50 g with repeat-pair suppression (`Util/LawRules`). GC §B lists candidate controls but no formula.
4. **Paid random spins and the free daily spin** (§16). Not in the 0.3 monetization catalogue. Paid random lineage rolls are approved (A08) with odds and deterministic alternatives.
5. **Apprentice role, bribes, police ranks** (§15). Bribes are a GC candidate "do not enable until founder accepts"; the Apprentice role and police ranks are absent from M. Treat them as unapproved.


---

## 1. Core loop
> **§0 overrides:** four tiered regions; Ghost until a crime; 8 s extraction; death drops uninsured gear (Restoration Sigils); arrest keeps gear. Brooms survive death (A01).


```
Tavern (safe) ──pick map (gated by power level)──▶ Map (open server, drop in / drop out)
   ▲                                                  │
   │                                     Ghost: scout, fly, can't fight
   │                                                  │ break into a building / sell
   │                                                  ▼
   │                                     Red: can fight and be killed, loot, sell
   │                                                  │
   ├────────── extract through a Channel ◀────────────┤
   │           (keep everything carried)              │ die
   │                                                  ▼
   └────────────────── respawn in Tavern ◀── lose all carried items + equipped gear
                                               (broom never lost; starter kit reclaimable free)

Gold ──▶ buy spells / armor / bags / brooms (Tavern or Home shop)
     ──▶ buy and upgrade a House (tier 1→4) ──▶ Buildings: passive gold + Research (new spells)
```

## 2. Places
> **§0 overrides:** four regions (not "3 at launch"), each with a neighborhood; a free Tavern room is the first home.


| Place | What happens | PvP |
|---|---|---|
| **Wizard's Tavern** (hub) | A **walkable lobby** (not a menu): you walk up to stations. Stash chest (equip, pack), Quartermaster (free gear), Map board (pick map; role later), Shop at the bar (all tiers, expensive). Form squad later. | No |
| **Maps** (four tiered regions; §0) | Looting, PvP, selling, extraction | Yes (red only) |
| **Neighborhood** | Your house, buildings, research, home shop | No |

## 3. Player states (in a map)
> **§0 overrides:** individual crime (no squad-wide Red); Watch replaces Police. Selling and the Ghost timer were resolved in 0.45 (founder F01 / F02, conflicts 1–2).


| State | Can be hurt | Can attack | Can loot | Can sell | Notes |
|---|---|---|---|---|---|
| **Ghost** | No | No | No | No | Visible to others, other players pass through. For scouting. |
| **Red** | Yes | Yes | Yes | Yes | Permanent until you extract or die. |

- You become **Red** when you break into a building, or sell to a merchant.
- ~~**Squad rule:** if one squad member becomes Red, the whole squad becomes Red (team decision).~~ **[SUPERSEDED]**: crime is individual (§0).
- **Squads (as built) [DEFAULT]:** formed in the Tavern with the Squad button (invite, accept/decline, leave), up to 4. The first member leads and picks the map; every member must be ready and inside the map's gear score bracket; the squad teleports together into one server. Squads dissolve when you leave the Tavern and are re-formed after each run (keeping them across trips needs MemoryStore, later). Squad sell bonus not built yet.
- ~~**Ghost time limit:** after 3 minutes as a ghost you are forced Red.~~ **SUPERSEDED (F01, 0.45):** no Ghost time limit.
- **Leaving the game while Red = death.** Carried items and equipped gear are lost.
- **Dying as a Ghost** (e.g. falling off the map) costs nothing: you respawn and the run continues. **[DEFAULT]**
- **Event and boss loot (0.45, founder F04):** an item earned from a world event or a field encounter / boss goes into the bag of the run that earned it: lost on death, banked on extraction. A full bag keeps it waiting until there is room; if the run ends first it is lost. Gold from events and bosses is carried gold (same risk). Quest progress from them is permanent. Permanent bosses respawn 30 minutes after a kill, per boss (F03, provisional).
- Ghosts can't cast spells, loot, or be hit; spell projectiles fly through them (so ghosts can't be used as shields).

## 4. Maps
> **§0 overrides:** 20 players / 4 officers; persistent servers; level + gear score entry; 8 s extraction (F07); 120 s reentry; 60 s disconnect vulnerability.


- **Open servers, not raids.** Players join and leave at any time, solo or as a squad.
- A map server **closes** when active players stay below a threshold for a set time. Players inside are teleported out as if they extracted. **[DEFAULT: under 4 players for 5 minutes, and only after the server has had 4+ players at least once, so a quiet launch day doesn't keep booting lone players]**
- **Max players per server** is set per map in config, based on map size. **[DEFAULT: Map 1 = 16, Map 2 = 20, Map 3 = 24]**
- **Power level lock:** each map has a gear score range. You can only join a map that matches your gear score, so new players never meet max-gear players.
- **Extraction:** leave through one of several **Channels** (Waygates). Channeling takes **8 s** (F07, **[BUILT]**) and is interrupted by damage, leaving the zone or casting.
- **AI enemies** guard some buildings. **[DEFAULT: Library 1 Warden (120 HP, 14 dmg), Vault 2 Vault Keepers (180 HP, 20 dmg), Houses none.]** Guards ignore Ghosts, chase Red players they can see, hit in melee (armor plates absorb it), give up past a leash distance and walk back. Spells kill them; they respawn when their building resets.

### Buildings and containers
- Buildings (houses, libraries, vaults) must be **broken into** (takes a few seconds, makes noise or VFX). This turns you Red.
- Inside are **containers** that roll loot from a loot table.
- Higher-value buildings: better loot tiers, more guards.
- A broken-into building stays open, then **relocks and refills** after a reset time. **[DEFAULT: House 3s break-in / 5 min reset, Library 5s / 7.5 min, Vault 8s / 10 min]**
- Searching a container takes everything that fits in your bag; whatever doesn't fit stays inside.

## 5. Roles
> **§0 overrides:** Magic Police is now the **Arcane Watch** (L20 + qualification, A15); arrest needs a downed or surrendered Red. The bounty formula is unresolved (conflict 3).


### Wizard (default)
Loots, sells, extracts. Everything above.

### Magic Police
Chosen in the Tavern before joining a map. Inspired by cops in cops-and-robbers games.
- Can only attack **Red** players. Can't loot buildings or sell.
- Gets a **bounty** in gold for taking down Red players, scaled by the value they were carrying. **[DEFAULT]**
- Uses a **police-issued loadout**, so there's nothing to lose on death. Short respawn cooldown. **[DEFAULT]**
- Police slots are capped per server (e.g. 25% of players). **[DEFAULT]**
- **As built [DEFAULT]:** "Police" button per map on the map board. Police join **solo** (answers "can they be squads?" with no, for now), any map (fixed loadout, no gear score check). Issued loadout: Fireball + Frost Bolt, 2 plates; their own gear and packed items stay safe at home. Police vs Red and Red vs Police can fight; police can't hurt ghosts or other police, can't break in, loot or sell; AI guards ignore police. Dying as police costs nothing (respawn in the map). Bounty for the last police hit within 10s on a Red player who dies: **50% of the carried coins + unbound valuables** (what a merchant would pay), banked immediately; counts as an Arrest. No flat bounty and gear/bound items don't count, so a police player and a friend can never farm gold (the victim always loses more than the officer gains). Over the cap on arrival = sent back, nothing lost.

## 6. Items
> **§0 overrides:** 8 base carry slots (approved; 4 still built); 4 ordinary + 2 paid spell slots; 4 tiers × 7 rarities; enhancement.


Every item instance has a **unique ID** (for dupe detection), a **template**, and a **tier (1–4)**.

| Kind | Notes |
|---|---|
| **Valuable** (loot) | Found in containers. Has a gold value. Only useful for selling. |
| **Spell** | Equipped in spell slots: 2 base, a 3rd with Third Circle research (Townhouse) and a 4th with Fourth Circle (Manor). Police always get 4 (issued). 62 spells of 12 kinds (CONTENT_T1 §1, UPDATE_0.2 WP1). Single-use spells (Phoenix Rebirth, Recall Sigil) burn the tome when they trigger. |
| **Armor** | **Plates (Radu's decision):** one 25 HP plate per tier (tier 1 = 1 plate / 25 HP, tier 2 = 2 / 50, tier 3 = 3 / 75, tier 4 = 4 / 100). Plates absorb damage before health. They refill at the start of each run; during a run only Mend Plate scrolls restore them. |
| **Bag** | **Extra** carry slots on top of the base slots everyone has. |
| **Wand** | One slot. A trait that shapes your spells (range, mana cost, cooldowns, damage, burn, frost, chains...). 12 wands (UPDATE_0.2 §2.1). |
| **Trinket** | One slot. A utility trait (faster break-ins/searches, max mana, ghost time, luck, Last Stand...). 14 trinkets (§2.2). |

Armor, wands and trinkets carry a **trait** (`Config/Traits`); traits of the same stat stack by the rules in `Config/GearStats` (multipliers multiply, bonuses add). An item can carry its own trait (rerolled at the Enchanting Table), which replaces the template's. Like all gear: lost on death, counts toward gear score, unbound when bought/found/crafted. **Fall damage** exists in maps (falls over 24 studs, 2 dmg/stud **[DEFAULT]**); the Feather Charm and Feather Fall prevent it.
| **Consumable** | **Consumable spells (Radu's decision):** single-use scrolls carried in the bag. Mend Plate (restores 1 plate), Minor Heal (35 HP), Greater Heal (75 HP). Using one takes a short cast (1.5–2.5s); taking damage interrupts it and the scroll isn't used up. Quick-use keys F (heal) / G (mend), on-screen buttons on mobile. **[DEFAULT values]** |
| **Broom** | **Permanent purchase**, never lost. Summoned anywhere in maps (V key / mobile button). Faster per tier: Twig (free, speed 40), Oak (1,500g, 55), Silverbirch (6,000g, 70), Comet (20,000g, 90) **[DEFAULT]**. You always fly your fastest broom. Steering follows the camera (works on touch); Space climbs, Ctrl drops; altitude cap 160. **[DEFAULT rules]:** you can't cast while flying, and taking any damage knocks you off. |

- **Carry slots (Radu's decision):** everyone has **4 base slots** **[DEFAULT number]**; a bag adds more (Small Pouch +4, Satchel +8, Enchanted Rucksack +12 **[DEFAULT]**). You can't pick up loot when your slots are full.
- **No natural health regen** **[DEFAULT]**: health only comes back through heal scrolls, so they matter.
- **Starter kit (Radu's decision):** Fireball Tome (spell slot 1), Apprentice Robe (1 plate), Small Pouch (+4 slots). It is real gear and **is lost on death**, but you can **claim a new one free in the Tavern, any time**. The claim only fills **empty** slots (and reuses a matching kit item already in your stash), so kits can't be stockpiled.
- **Frost Bolt:** a separate free claim in the Tavern, **once every 30 minutes**. Goes into an empty spell slot, otherwise into the stash.
- New players get both claims automatically on their first join.
- **An empty slot gives nothing:** no spell, no plates, no extra slots (the 4 base slots stay). Brooms (tier-1 free) are the only thing never lost.
- Lost on death: everything carried + all equipped gear, starter kit included. Brooms are never lost.
- **Bound items:** everything from a free claim is **bound**: usable and losable like normal gear, but **never sellable** and worth **0 gear score**. That's what stops free, repeatable gear from becoming an infinite money glitch or pushing new players out of the beginner map.
- **Gear is locked during a run.** Equip in the Tavern; you can't swap gear between "at risk" and "safe" mid-run.
- Extracting can push the stash over its slot limit so extracted loot is never lost; over the limit you just can't add more until you make room.

## 7. Economy
> **§0 overrides:** start with 500 g; Aether Shards; Restoration Sigils; Grand Exchange. Selling turning you Red is unresolved (conflict 1).


### Selling
- Valuables can **only be sold to merchants inside maps**, never in the Tavern. Merchants buy **Valuables** (full goldValue) and **unbound spell tomes at 30%** of their goldValue (CONTENT_T1 §0), never bound items. Big valuables take **2 bag slots** (Painted Portrait, Bronze Astrolabe, Gilded Reliquary).
- Selling makes you (and your squad) **Red**. One button sells every sellable item in your bag. **[DEFAULT]**
- Gold from selling is **carried as coins** and only banked when you extract. Die and you lose it. **[DEFAULT, confirm]**
- Unsold loot you extract with goes to your **stash**; you bring it into a later run to sell.
- **Packing:** in the Tavern you move stash items into your bag ("Bag for next run", limited by bag slots). They become your carried items when the run starts, so they're at risk like any loot.

### Buying
- **Tavern shop:** sells gear of **all tiers** at high prices: spells, armor, bags and consumable scrolls (prices in `Config/Shops.luau` **[DEFAULT]**). Never sells valuables, so nothing can be bought here and sold to a merchant. Bought gear goes to the stash, isn't bound, counts toward gear score and is lost on death like any gear.
- **Home shop:** sells gear of your **house tier and below**, cheaper than the Tavern.

### Power level
- **Gear score** = sum of the tiers of equipped items, calculated by the server when you queue. It can't be faked by the client. Bound (free-claim) items count 0.
- Each map accepts a gear score range.

## 8. Housing
> **§0 overrides:** neighborhood tiers set the facility tier; property tiers are cosmetic and spatial; Tavern room first (A20).


- Buy a **House** (tier 1) in the Neighborhood with gold. Upgrade to tier 2, 3, 4.
- **House tier** unlocks the matching home shop tier.
- **Buildings** are unlocked and placed at your house:
  - **Production buildings** generate **passive gold** over time (also while offline, capped). **[DEFAULT: cap = 8 hours of production]**
  - **Research buildings** (e.g. Arcane Library) run research that unlocks **new spells** to buy or craft.
- Houses are cosmetic-friendly: furniture and decorations are a main repeatable cosmetic purchase.

### How it's built now **[DEFAULT, all numbers in config]**
- **One shared Neighborhood server** (answers the open question in §14 for now): everyone gets a lot on the street with their house; stations on a central square: House Office, Builder, Arcane Library, Home Shop, Stash, and a portal back to the Tavern. The Tavern has a portal here.
- **House tiers:** Cottage 2,000g (2 building slots), Townhouse 8,000g (3), Manor 25,000g (4), Wizard's Tower 80,000g (5). Upgrades pay the next tier's price.
- **Alchemy Lab** (production): 1,500g, 60 gold/hour; upgrades 4,000g → 130/h, 10,000g → 250/h. Gold piles up for at most 8 hours (also offline) and is **collected by hand** straight into banked gold. Upgrading collects first.
- **Arcane Library** (research): 3,000g, max one per house.
- **Research** costs gold **and valuables from the stash**, runs one at a time in real time (also offline). Every Research-source spell has a recipe (`Config/Research`): Arcane Missile (500g + 2 Silver Chalices, 10 min, house tier 1), Thunderbolt (2,000g + 3 Ancient Tomes, 30 min, house tier 2), the Cottage list in CONTENT_T1 §3, the rest **[DEFAULT]** by UPDATE_0.2 §1.4's pattern (house tier = spell tier). Finished research unlocks that spell's tome in the home shop. Third / Fourth Circle unlock spell slots instead.
- **Home shop:** about 30% cheaper than the Tavern; offers need your house tier (and research for unlocked spells).

### 0.46 WP11 housing and neighborhood **[DEFAULT] (0.46 autonomous design), numbers in config**
- **Fixed house, themes (M8.6):** the house shape is fixed per tier (a walk-in house on your lot); interior and exterior **themes** change only its look (`Config/HouseThemes`: free defaults, gold, level-earned, MOCK Robux).
- **Furniture placement (M8.7, FD42.56):** owned furniture is placed freely in two designated areas, **Interior** (inside the house) and **Garden** (the lot around it). The client shows a snapped ghost (1-stud grid, 90° turns, green/red with the reason); the server re-checks zone, overlap with the house / fixed spots / other pieces, at most 4 copies of one piece and 8/14/20/28 pieces by house tier (`Util/Placement`). Move, store and **Undo** (last 10 actions this session). A house downgrade or re-plot stores pieces that no longer fit.
- **Furniture sources (FDL.R7.41):** gold, MOCK Robux (`Decor` products, never real), crafted blueprints, blueprint loot, achievements (Bossbane: Wizard Statue; Cartographer: Star Map).
- **Crafting (M8.22):** basic (tier 1, and all Tavern) recipes are instant; advanced tier 2/3/4 recipes are timed jobs of 1/5/15 min, paid at start, finishing offline, **one job per facility**, claimed into the stash.
- **Research (M8.27):** one research runs at a time; up to 3 research **queues** (1 free, +1 at level 25, +1 MOCK `ResearchQueue` entitlement). Queued research is paid when queued and starts when the previous one ends (also offline).
- **Jobs overview (FD42.58):** the Community Hall's Crafting & Research desk lists every crafting and research job with timers and claim states.
- **Businesses (M8.28, FB.24, FB.25):** Herb Garden, Moonlight Bakery, Potion Distillery, Enchanted Loom, Crystal Refinery, Scroll Press unlock at levels 5/10/20/35/50/60; 3 tiers (cost x1/x2/x4, rate x1/x1.5/x2). Total business income is capped by the neighborhood tier at 30/75/150/300 gold/hour, shown before every purchase; the till holds 8 hours and is collected with the Builder's collect-all. The **Alchemy Lab is retired**: v26 turns an owned lab into the Potion Distillery at the same tier for free.
- **Estates (M8.14, WS.18, CAT.nb.2/4, QOL.62, FD42.40.b):** owners may opt in to the **showcase**; showcased estates are listed in the searchable **property directory** (Tavern menu + Neighborhood Property Row) with fixed facts only (no player-typed text). Visitors may **recommend** a showcased estate they walked to, once a day. Visits are **Public / Friends / Private**; a permission preview shows what you may do before visiting (visitors never store, take or move anything) and owners see what each mode allows and who is on their lot, and can send visitors back to the square. Teleport-visits stay behind the `Property` flag.
- **Community Hall (CAT.nb.1, CAT.nb.3, CAT.nb.5):** a noticeboard of fixed-template notices; each neighborhood's **community activity** (hand in materials for a little gold, 5 a day, a shared server goal); the construction **preview** (cost, slots, effect, refund, ghost on the lot) before building; one **regional facility** per neighborhood (Drying Rack H, Gasket Bench S, Cold Binding Station M, Anchor Brass Bench A) with its own recipes.
- **Item inspection (QOL.13):** the stash shows which recipes make and use an item, and the have/need of every tracked recipe (up to 5 tracked).

### 0.46 rules decided outside housing **[DEFAULT] (0.46 autonomous design) unless a source is named**
Full list with sources: the autonomous-design log in `docs/UPDATE_0.46.md`.
- **Crime consent (GC B.1/B.2):** the first crime of each kind in a run asks for confirmation (do it again to commit); hostile camps have marked boundaries. Wild creatures may be hunted legally by a Ghost.
- **Story branches (FD42.20):** every story recover quest after the Prologue offers a legal and an ordinary-crime branch that converge on one proof (one reward); Prologue quests are legal-only; deliveries to public institutions are civic hand-ins.
- **Provenance (M7.12):** Mythical / Divine items carry a permanent certificate (number, finder, date, region) and the last 5 holders.
- **Treasure hunts:** a treasure map leads through 3 clue sites (60–200 studs apart, 15 min) to the stash; the map is used up when the stash is found.
- **Vault:** +10 slots per expansion, 250 g + 100 g per earlier expansion, up to 300 slots. Rewards that do not fit go to the recovery inbox, never lost.
- **Enemies:** Idle → Chase → Telegraph → Attack → Leash with a visible intent badge and ground telegraph before every heavy attack; ranks Minion / Soldier / Veteran / Elite add tactics.
- **Mobile:** every action has its own touch button (two rows top right); nothing covers Cast.

## 9. Monetization: controlled pay-to-win
> **§0 overrides:** purchasable power is allowed but capped and always scored. Rule 1 and the private-servers row are SUPERSEDED (M §12, D Round 14). Insurance is Restoration Sigils (A11). No live products before A24.


Radu's decision: paying can give an advantage, but **never a game-breaking one**. These rules keep it fair enough that free players stay (they are the paying players' opponents and the server population).

### The 5 rules for anything sold with Robux
1. **No exclusive power.** Paid gear is never stronger than the best gear earnable with gold. Robux buys *time*, not a higher ceiling.
2. **Paid gear is lost on death** like any other gear (except cosmetics and brooms). This makes gear a repeat purchase and keeps the risk real.
3. **Everything paid counts toward gear score.** A player who buys tier-3 gear gets matched into the tier-3 map, not used to stomp tier-1 players.
4. **Caps on the strongest effects** (e.g. 1 insurance per run, daily limit on gold packs). **[DEFAULT values]**
5. **Police can't buy anything that affects combat.**

### What's for sale
| Product | Type | Power? | Notes |
|---|---|---|---|
| **Gear crates by tier** ("Tier 2 Battle Kit") | Developer product | Yes, capped by rule 1 | Fixed contents, no randomness. Lost on death → re-bought. Main P2W revenue. |
| **Gold pouches** | Developer product | Indirect | Daily purchase limit. **[DEFAULT]** |
| **Insurance scroll** | Developer product | Yes | Keep 1 chosen equipped item if you die. Max 1 per run. Also earnable rarely from contracts. |
| **Extra bag slots** | Game pass | Small | e.g. +4 slots. More loot per run, not more combat power. |
| **Extra loadout spell slot** | Game pass | Medium | **Only up to the max a free player can unlock** via research; paying unlocks it early. |
| **Research speed-up** | Developer product | Indirect | Allowed but Roblox players dislike skip-timers, so price it as a treat, not the main path. |
| **Arcane Patron** subscription | Subscription (49–199 Robux/month) | Small | Daily free contract reroll, +1 stash page, monthly exclusive cosmetic, name color. Benefits must never require extra tasks after paying. |
| **Battle pass** per season | Pass | No | Cosmetics on the paid track; small gold/material rewards on both tracks. |
| **Cosmetics** | Both | No | Spell effects, robes, broom skins, house decor (repeatable buys), gifting to friends. |
| **Premium anchor set** (1,000+ Robux) | Game pass | No | e.g. Legendary broom + robe set. Makes mid-tier offers look cheap. |
| **Private servers** | Built-in | No | For squads and content creators. |

### Never sell
- Gear stronger than the best earnable tier
- Invulnerability, instant extraction, wallhacks/radar, auto-aim
- Self-revive during PvP
- (Paid random items are allowed: eggs and spins, with odds shown and pity counters, see §16.)

## 10. Retention plan
> **§0 overrides:** contracts per F05 (daily, weekly, Grand, Career; max 5 active); the login cycle pauses instead of resetting (M §9). The rest is PROVISIONAL.


The Roblox discovery algorithm rewards 28-day retention (day 1, days 2–7, days 8–28), co-play (friends) and spend. Sessions of 19+ minutes are the healthiest range, which this loop fits. Roblox Creator Rewards also pay 5 Robux per active spender per day when the game is among the first three they play for 10+ minutes, so being a daily habit is directly worth money.

### Day 1: fun within 5 minutes
- **Tutorial heist:** first run is a private mini-map with no other players, one guaranteed rare item, one guard, a channel close by. Extraction → big celebration.
- Straight after: sell, buy the first upgrade, see the house you're saving for (progress bar).

### Days 2–7: reasons to come back tomorrow
- **Daily contracts** (3 per day, e.g. "Extract with 2 library items", "Arrest a red player").
- **House gold caps at 8 hours** → reason to log in twice a day.
- **Login streak** with cosmetic rewards (day-7 broom trail).

### Days 8–28 and beyond
- **Seasons** every 2–3 months: new map or district, cursed artifact set, battle pass, leaderboard reset.
- **Mini-events** every 2–4 weeks (Blood Moon: double loot + more guards; Police Crackdown week).
- **Weekly leaderboards:** biggest extraction, most arrests, richest house.
- **Research tree + Grimoire** (collection book of every item extracted).
- **Prestige** (section 11).
- **Covens** (guilds), later.

### Friends
- **Squad bonus:** +10% sell price when the whole squad extracts together.
- **Invite reward:** cosmetic when an invited friend completes their first extraction.
- **House visits** to show trophies.

## 11. Prestige
> **SUPERSEDED by Ascension** (A18, M §9): see §0.


Once you've maxed out, you can reset for permanent status and small permanent perks.

- **Requirement:** tier-4 house + a gold amount. **[DEFAULT: 1,000,000 gold]**
- **Resets:** gold, stash, equipped gear, house tier and buildings, research progress.
- **Keeps:** cosmetics, brooms, Grimoire, titles, prestige level, purchased game passes.
- **Rewards per prestige level:**
  - Prestige badge and aura (visible in maps and Tavern)
  - **+5% sell price per level, max +25%** (5 levels) **[DEFAULT]**
  - Prestige-only cosmetics and a prestige house theme
  - At high levels: access to a **Prestige Vault** event building in maps
- **Fairness:** prestige level adds to effective gear score, so veterans with fresh gear don't get matched into the newbie map. **[DEFAULT: +1 bracket per 2 prestige levels]**

## 12. Roadmap
> **SUPERSEDED** by the official version roadmap (CE): see §0 "Versions". Kept for history.


### Launch (MVP)
Core loop (Tavern → map → ghost/red → loot → sell → extract/die), 3 maps, police role, AI guards, brooms, houses + buildings + research, controlled P2W shop, tutorial heist, daily contracts, login streak, squad sell bonus, invite reward, battle pass S1, prestige, weekly leaderboards.
Plus the four priority mechanics:
- **Scrying:** ghosts see a building's loot tier through its windows (tinted glow).
- **Entry methods:** lockpick (quiet, slow) vs blast spell (fast, loud, reveals you 10s) vs keys found elsewhere.
- **Cursed artifacts:** huge value, but you glow and show on everyone's map while carrying.
- **Research needs valuables**, not just gold (e.g. "3 Ancient Tomes").

### Update 1 (2–4 weeks after launch)
- **Wanted level:** the longer you stay red and the more value you carry, the higher your bounty and the wider police get alerted. Shown above your head as 1–5 stars.
- **Spectate on death:** watch your squad until they extract or die, then return to the Tavern.
- **Bank heist event:** once per server session, announced to the whole server with a countdown; vault with top-tier loot, extra guards, police get a bonus for defending it.

### Update 2
- **Auto-clips:** record the last ~15s of your extraction or best fight (as replay data, not video) and let players replay it in the Tavern; one tap to start a screen recording for sharing.
- **Covens (guilds):** create/join a coven, shared coven hall in the Neighborhood.
- **Coven wars:** weekly coven-vs-coven score based on total extracted value and arrests; seasonal coven banners for the top covens.

### Later (needs heavy anti-dupe and anti-scam design first)
- **Trading** between players: both sides confirm a locked trade window, server moves items atomically through InventoryService, trade log stored for every trade, trade cooldown for new accounts.

## 13. Ideas backlog (not scheduled)

- Ghost trail (red players see where ghosts flew), ward runes that alert police
- Alarm bells on big buildings; vault heists with long channel times
- Weight of greed (full bag slows broom slightly)
- Rotating monthly meme item
- Bounty board for rich red players (may merge into wanted level)
- Spell combos (frost + fire = shatter), knocking players off brooms
- Police arrests (bind instead of kill), police ranks
- Channel types: permanent (far), random temporary, paid-in-gold
- Fluctuating merchant prices, black market merchant in random spots
- Gold sinks: repairs, research costs, house upkeep
- Spell crafting with ingredients from different maps
- Tavern notice board of the day's biggest extractions/arrests

## 14. Open questions

- Police: what do they get besides bounties? Can they be squads?
- Can players damage each other's brooms or knock them off?
- Does research cost gold, valuables, or time?
- Do players see each other's houses (shared neighborhood server) or only their own?
- Exact prices and caps for paid products (section 9).

## 15. Approved features (2026-11-28, Radu)
> **§0 overrides (later founder decisions, 29–30 Nov):** no Arcane Prison; wanted levels per GC §B (0 Citizen … 5 Most Wanted). Bribes, the Apprentice role and police ranks are unapproved (conflict 5). Spell mastery is 6 ranks (M §9).


Inspired by the Rob Run cops-and-robbers loop. Numbers are [DEFAULT] starting values.

### Surrender and Arcane Prison
- A Red player who is downed or cornered can **surrender** (hands up). Police then **Bind** them = arrest.
- **Arrest:** lose carried items (bag + carried coins), **keep equipped gear**. Dying still loses everything, so surrendering is a real choice.
- Arrested players go to **Arcane Prison** (a cell area in the Tavern) for **30s per wanted star**. **No minigame:** they wait it out or pay **bail** in gold (100g per star). No other penalty.

### Wanted stars (1–5)
- Gained: break-in +1, killing a guard/constable +1, killing police +2, loud entry +1, carrying cursed loot +1 while held.
- Each star raises the bounty. 3+ stars: NPC constables actively hunt you. 5 stars = **Most Wanted**: shown on everyone's map.
- Stars reset when you extract, die or are arrested.

### Notoriety (criminal reputation)
- Earned from extractions, escaping with stars, and freeing a squadmate from an arrest (interrupting a Bind).
- Ranks: Pickpocket → Burglar → Shadow Thief → Master Thief. Unlock titles, cosmetics, and the **Black Market** fence (pays more than Pip).

### Bribes
- A Red player can offer a police officer gold. If accepted, the Red player leaves the encounter with everything; police can't arrest them for 60s.
- Anti-abuse: **50% of the bribe goes to the officer, 50% is destroyed**; a daily bribe cap per player. Bribe gold comes from banked gold.

### Police progression
- Ranks: Constable → Sergeant → Inspector → Arcane Marshal, from arrests. Each rank upgrades the issued gear (plates, spells, broom) and uniform.
- Pay per incident: answering a dispatch call (alarm/break-in ping) gives a bonus, **arrest pays much more than a kill**, returned loot pays a share.
- Tools: Bind, Siren Light, scrying tower, barrier wards, owl familiar that tracks cursed-loot carriers.

### Apprentice role (safe "citizen" role)
- Can't fight and can't be hurt. Does odd jobs in maps for small safe gold: light lamps at night, deliver potions to NPCs, put out fires, repair broken doors.
- **Witness reports:** an Apprentice who sees a crime can report it (alerts police, small reward).
- For very young or cautious players, and it makes servers feel alive.

### Spell mastery and Grimoire
- Each spell levels with hits: bronze → silver → gold → arcane. Mastery unlocks a **visual variant** of the spell (cosmetic only).
- **Grimoire:** collection of all spells; completing a school gives a title + cosmetic.

### Surprises
- **Mimic chests:** rare container that fights back; drops good loot when beaten.
- **Golden Goblin:** rare NPC that runs across the map with a sack of loot.

New spells 51–62 are in `docs/CONTENT_T1.md` §1.

## 16. Young-audience features (approved 2026-11-28, Radu: "add all")
> **§0 overrides:** familiars are FUTURE and simpler (M §11). Fishing is removed. Duel Arena = Dueling Grounds. Hollow King = EV14. Paid and free spins are unresolved (conflict 4).


Numbers are [DEFAULT] starting values.

### Familiars (pets)
- **Roster by rarity:** Common (black cat, toad, owl, raven, mouse) · Rare (fox, slime, ghost pup) · Epic (baby griffin, crystal turtle) · Legendary (baby dragon, phoenix chick) · Mythical (star-whale). More added with events.
- **Sources:** familiar eggs found in map containers (valuables: sell or hatch; cursed eggs glow like cursed loot and hatch rarer), Tavern pet shop eggs (gold), event eggs (limited), **Robux eggs (random, odds shown)** and direct-buy Robux familiars.
- **Permanent:** never lost on death.
- **Shiny variants:** 1 in 100 hatches, sparkly version of the same familiar.
- **Equip:** 1 familiar slot free, 2nd slot via research or Robux, 3rd slot Robux. They follow you everywhere (translucent while you're a Ghost).
- **Perks: utility AND combat (Radu's decision).** One perk per familiar, scales with level. Examples: Cat highlights containers within 20 studs · Owl pings the nearest channel · Toad +5% sell price · Fox 10% faster searching · Raven marks the last player who hit you · Baby dragon fire breath (small damage) · Crystal turtle absorbs one hit every 30s · Phoenix chick slow heal out of combat.
- **Combat caps (keeps DESIGN §9 rule 1 true):** a familiar's damage is capped at ~10% of a same-tier spell's DPS, shields/heals are capped equally, and combat familiars **add to gear score** so they can't be used to stomp lower maps.
- **Leveling:** feed familiars **junk loot** (mugs, vials, kettles, herbs) instead of selling it. Levels 1–25; **evolves** at level 10 and 25 (e.g. kitten → cat → shadow panther).
- **Familiar Index:** every familiar + shiny found; completion rewards.
- **Familiar Den** (house building): produces treats over time.

### Show-off
- **Titles** above names (Master Thief, Arcane Marshal, Dragon Tamer, Prestige III, event titles).
- **Broom cosmetics:** skins, trails, and **mounts** with the same speed as your broom tier (magic carpet, griffin, cloud).
- **Wardrobe:** robes, hats, staffs on the back.
- **House decorating:** furniture, wallpaper, lights; friends visit and **rate houses** (stars); weekly "Best House" board.
- **Emotes:** dances, wizard poses, loot taunts.
- **Trophy wall** + **familiar shelf** at the house.

### Side activities (all approved)
- **Duel Arena** (Tavern): 1v1 / 2v2, no loss, duel leaderboard. No gold wagers.
- **Broom racing:** ring course around the Neighborhood; weekly fastest times; trail reward for the top 100.
- **Fishing:** Neighborhood pond (safe) and Hollowmere river; fish are valuables; rare glowing fish; fish index.
- **Potion brewing:** interactive cauldron at the Alchemy Lab; drop ingredients (herbs etc. from loot) to brew heal/mana scrolls; recipes to discover.

### Events
- **Winter Solstice** (target: first winter after launch; this December only if the game is ready): snow on Hollowmere, gift-box containers, Frost Spirit boss, snowball spells (knockback, no damage), reindeer familiar.
- **Halloween:** haunted Hollowmere, pumpkin loot, bigger crypt.
- **Weekly world boss: the Hollow King** rises at night every Saturday. A **truce zone** around the boss (no PvP near it); every participant gets guaranteed loot.

### Growth and friends
- **Codes** (released at like goals / on socials) for gold, treats, eggs.
- **Roblox group join reward:** a free familiar.
- **+10% gold** with a Roblox friend in your squad.
- **Daily free spin** (gold, treats, eggs) + **paid spins for Robux (odds shown)**.

### Paid random items (eggs, spins) rules
- Radu's decision: allowed. **Roblox policy requires showing the odds** before purchase for any paid random item; the egg/spin UI must always list them.
- **Pity counters** so nobody spends forever: e.g. guaranteed Epic within 50 paid eggs, Legendary within 200 [DEFAULT].
- Respect Roblox's regional restrictions on paid random items (PolicyService) and hide them where required.

### Safety
- No gold wagers in duels. Trading (later) needs a value check so younger players don't get scammed. Arrests stay cartoonish (magic-light handcuffs).

## Wizard level (Update 0.2 WP6)
> **§0 overrides:** levels gate maps (T2 L10, T3 L35, T4 L60) and give no stat increases (M §9). XP values are PROVISIONAL.

Level 1-100. XP to next level = 150 + 50 x level (1->2 = 200; ~3,600 XP to level 10; ~262,000 to 100). XP **[DEFAULT]**: extraction 50 + 1 per 10 gold extracted, break-in 10, container searched 2, guard killed 15, player killed 25, arrest 40, first time ever extracting an item (Grimoire) 5, fish 3, quests 75-200. Every level pays 50g x level (max 2,000g); levels 5/10/15/20/25/30/40/50/60/75/100 add titles, cosmetics or items (`Config/Progression`). Level shows on nameplates and the HUD and never gates maps.

## Loot reveal (Update 0.2 WP9)
Searching shows a ring on the container (colored by its best rarity). Each found item pops up as a card (rarity color, condition, value) with a sound per rarity; Epic adds a burst; Legendary adds a screen flash, gold sparks, and a server-wide message naming the finder (it makes them a target). Sounds and effects: `Config/Rarity` Reveal.
