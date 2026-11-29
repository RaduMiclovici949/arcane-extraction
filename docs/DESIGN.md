# Arcane Extraction: Game Design

Source of truth for how the game works. Code must match this file. If a rule changes, update this file in the same commit.

Items marked **[DEFAULT]** were not decided by Radu yet. They are placeholders: build them as written, but expect them to change.

---

## 1. Core loop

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

| Place | What happens | PvP |
|---|---|---|
| **Wizard's Tavern** (hub) | A **walkable lobby** (not a menu): you walk up to stations. Stash chest (equip, pack), Quartermaster (free gear), Map board (pick map; role later), Shop at the bar (all tiers, expensive). Form squad later. | No |
| **Maps** (3 at launch) | Looting, PvP, selling, extraction | Yes (red only) |
| **Neighborhood** | Your house, buildings, research, home shop | No |

## 3. Player states (in a map)

| State | Can be hurt | Can attack | Can loot | Can sell | Notes |
|---|---|---|---|---|---|
| **Ghost** | No | No | No | No | Visible to others, other players pass through. For scouting. |
| **Red** | Yes | Yes | Yes | Yes | Permanent until you extract or die. |

- You become **Red** when you break into a building, or sell to a merchant.
- **Squad rule:** if one squad member becomes Red, the whole squad becomes Red (team decision).
- **Squads (as built) [DEFAULT]:** formed in the Tavern with the Squad button (invite, accept/decline, leave), up to 4. The first member leads and picks the map; every member must be ready and inside the map's gear score bracket; the squad teleports together into one server. Squads dissolve when you leave the Tavern and are re-formed after each run (keeping them across trips needs MemoryStore, later). Squad sell bonus not built yet.
- **Ghost time limit:** after 3 minutes as a ghost you are forced Red. **[DEFAULT]** Prevents permanent ghost spotters. The ghost clock is saved in the run, so leaving and rejoining continues it instead of resetting it.
- **Leaving the game while Red = death.** Carried items and equipped gear are lost.
- **Dying as a Ghost** (e.g. falling off the map) costs nothing: you respawn and the run and ghost timer continue. **[DEFAULT]**
- Ghosts can't cast spells, loot, or be hit; spell projectiles fly through them (so ghosts can't be used as shields).

## 4. Maps

- **Open servers, not raids.** Players join and leave at any time, solo or as a squad.
- A map server **closes** when active players stay below a threshold for a set time. Players inside are teleported out as if they extracted. **[DEFAULT: under 4 players for 5 minutes, and only after the server has had 4+ players at least once, so a quiet launch day doesn't keep booting lone players]**
- **Max players per server** is set per map in config, based on map size. **[DEFAULT: Map 1 = 16, Map 2 = 20, Map 3 = 24]**
- **Power level lock:** each map has a gear score range. You can only join a map that matches your gear score, so new players never meet max-gear players.
- **Extraction:** leave through one of several **Channels** (magic portals). Channeling takes a few seconds and can be interrupted by damage. **[DEFAULT: 5s]**
- **AI enemies** guard some buildings. **[DEFAULT: Library 1 Warden (120 HP, 14 dmg), Vault 2 Vault Keepers (180 HP, 20 dmg), Houses none.]** Guards ignore Ghosts, chase Red players they can see, hit in melee (armor plates absorb it), give up past a leash distance and walk back. Spells kill them; they respawn when their building resets.

### Buildings and containers
- Buildings (houses, libraries, vaults) must be **broken into** (takes a few seconds, makes noise or VFX). This turns you Red.
- Inside are **containers** that roll loot from a loot table.
- Higher-value buildings: better loot tiers, more guards.
- A broken-into building stays open, then **relocks and refills** after a reset time. **[DEFAULT: House 3s break-in / 5 min reset, Library 5s / 7.5 min, Vault 8s / 10 min]**
- Searching a container takes everything that fits in your bag; whatever doesn't fit stays inside.

## 5. Roles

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

## 9. Monetization: controlled pay-to-win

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
Level 1-100. XP to next level = 150 + 50 x level (1->2 = 200; ~3,600 XP to level 10; ~262,000 to 100). XP **[DEFAULT]**: extraction 50 + 1 per 10 gold extracted, break-in 10, container searched 2, guard killed 15, player killed 25, arrest 40, first time ever extracting an item (Grimoire) 5, fish 3, quests 75-200. Every level pays 50g x level (max 2,000g); levels 5/10/15/20/25/30/40/50/60/75/100 add titles, cosmetics or items (`Config/Progression`). Level shows on nameplates and the HUD and never gates maps.

## Loot reveal (Update 0.2 WP9)
Searching shows a ring on the container (colored by its best rarity). Each found item pops up as a card (rarity color, condition, value) with a sound per rarity; Epic adds a burst; Legendary adds a screen flash, gold sparks, and a server-wide message naming the finder (it makes them a target). Sounds and effects: `Config/Rarity` Reveal.
