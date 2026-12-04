# 0.47 E closure: boss reward depth (FA-0.47-06)

Founder **FA-0.47-06**, obligations **OB-E-16** (32 boss pieces), **OB-E-17** (challenge incentives), **OB-E-18** (32 distinct boss materials). Chapter F's half (boss crafting expansion) stays **OB-F-04**; the final cross-system reconciliation stays **OB-H-02**. Branch `feature/0.47E-bossgear`, flag **`Bosses047`** (no new flag: every new behaviour is boss content). No save change, no new remote (one new action on `RequestGearProject`). Tests: `tests/BossGear047.spec.luau`.

## 1. What was built

| Obligation | Built | Evidence |
|---|---|---|
| **OB-E-16** 32 boss piece traits | `Config/BossGear047` (data: 16 bosses x Focus + Wardcoat, trigger + effects, favours, counterplay, telegraph; Witnessed variants), merged into `Config/Traits` (`boss = <boss id>`, `mods = {}`: no plain stats). Pure rules `Shared/Util/BossGearRules`; runtime `BossGearService` (Common) hooked into `Spells/Context.hit` (`:Outgoing` before a direct hit lands, `:AfterHit` after), `SpellService:OnCastAccepted`, `CombatService` incoming modifier / `OnKilled` / `OnPlateBroken` / death preventer. Effects go through their owners (CombatService damage / shields / heal, StatusService, PlayerStateService mana and cooldowns, `SpellService:Impulse`). | `tests/BossGear047.spec.luau` (32 named trait tests through the real `Context.hit` + real `CombatService`) |
| **OB-E-17** challenge incentive | Every challenger also gets the boss's **Witness Seal** (`BossSeal_<key>`, 16 Epic Material templates, challenge-only) in the **same** activity claim (`ActivityAwardService:Close(..., signature, seals)`). **Witness attunement** (`RequestGearProject("Attune", uid)`, Tavern or home, never in a run): 1 Seal of the same boss + gold (150 / 450 / 1200 / 3000 by tier) turns that boss's Focus or Wardcoat **Witnessed** (+25 % trait effects, still capped; +1 gear score), once per piece, in one `InventoryService:Transact` (same UID). Existing title, signature roll and challenge-only trophy unchanged. | `BossGear047` OB-E-17 tests; `Bosses047.spec` (seal in close arg 10, same claim once on retry) |
| **OB-E-18** 32 distinct boss materials | Each boss's **Core Fragment** and **Inscribed Plate** is its own Material template (bible id, no `materialId`: never Essence / Metal), dropped only by that boss's signature roll. `Config/BossMaterials047` (generated) records each one's bible commission and masterwork recipes; the four C02 masterwork projects now take the bible's own Core Fragment instead of trophy valuables. | `BossGear047` OB-E-18 tests; reconciliation table below |

No save change: instance `trait` is an existing field (ItemLedger now lets a transaction SET it only to the item's own Witnessed variant); seals and materials are ordinary stash items. No new remote, no new flag (`Bosses047`), no Features version bump.

## 2. How a boss trait works (all 32)

- **Fixed primary.** The trait is the piece's template trait; the secondary reroll (CraftingService enchant) refuses boss pieces and never offers a boss trait. `ItemRules.traitOf` / `BossGearRules.traitOf` read it; an instance trait can only be the Witnessed variant.
- **Focus** (wand slot) triggers on your direct spell hits, casts or kills; **Wardcoat** (armor slot) on hits you take, plate breaks or a lethal hit. Trait damage carries `trait` in its DamageInfo and never triggers a trait again (no loops).
- **Lawful by construction.** Secondary damage, debuffs and pushes land only where `CombatService:CanDamage` allows it and, for a Ghost, where `CrimeOf` is nil: a trait never turns a Ghost Red (test: arcs and novas skip townsfolk). Police runs ignore their own gear (as GearService).
- **Caps (`StatCaps.BossTraits`):** +25 % outgoing per hit, incoming never below x0.6 (except Stamped Seal's void hit and Neutral Tension's clamp, both on long cooldowns / counts), reflect <= 20 %, heal <= 15 % of damage, slows no stronger than 0.6, Frailty <= 20 %. Witnessed values stay inside them (Broken Gate is 30 % so its Witnessed 37.5 % still fits).
- **Telegraphs:** public Player attributes `BossCharge` / `BossChargeMax` (Focus gauges: citation, pressure, tone, cooldowns) and `BossWardCharge` / `BossWardChargeMax` (Wardcoat: hit count, eye, relay, cooldown ready), status marks (`Omen`, `Echo`, Slow, Root, Frailty, Haste, Invulnerable), the visible current part, and `BossCooldownCut` (client hotbar).
- **Gear score / Effective Power:** with `Bosses047` on, a non-bound boss piece scores tier + 1, Witnessed + 2 (`Util/GearScore` via `BossGearRules.score`); the Effective Power fingerprint marks Witnessed pieces (`@w`) so the server recomputes.
- **Time / risk.** Seals and materials arrive in the run bag like every signature drop: extract to keep them (the QA46-01 reserved drop covers a full bag).

## 3. Per-boss review (FA-0.47-06 questions)

Each section: **first time** / **repeat** / **gear** (trait, synergies, counterplay) / **builds** / **materials** / **challenge** / **risk vs reward** / **Ascension**. Common answers, not repeated below: *Ascension* resets stash and equipment (Util/Ascension) but keeps Grimoire entries, unlocks and titles, so after each Ascension the boss pieces are again the fastest tier-matched route back to a build, and the Grimoire's Armory / Arcana entries and the challenge title stay. *Repeat* after the collectibles: Focus / Wardcoat for a second build or a squadmate's, a Witness Seal per challenge to attune the other piece, Core Fragments / Inscribed Plates for commissions and F recipes.

### H.B1 Bellkeeper Under the Weir (Hollowmere, T1)
- **First time:** the first boss most players meet; the Weir Bell Focus is a T1 wand with a real rhythm mechanic, and the title + trophy start the collection.
- **Gear:** Focus **Third Ring** (3rd direct hit on one target in 6 s: +8 damage, Slow 0.8 for 0.8 s; Omen marks the 2nd). Wardcoat **High-Water Mark** (below 40 % health: x0.85 damage taken). Counterplay: break line of sight before the 3rd hit / burst from above 40 %.
- **Builds:** sustained single-target casters (Arcane, Frost; Arcanist, Battlemage; Runekin, Highborn); defensive Earth / Light Lifebinders and Spellwardens for the coat.
- **Materials:** Weir Bell Core Fragment `0003`, Inscribed Plate `0004`: bible commissions only, masterwork gap OB-F-04.
- **Challenge:** the Weir Bell Witness Seal attunes either piece (150 gold): Witnessed Third Ring tolls 10 and slows to 0.75.
- **Risk vs reward:** lowest-tier fight, short; rewards are tier-1 pieces worth +1 gear score, a fair early goal that does not outscale T2 loot.

### H.B2 The Blackstone Hound (Hollowmere, T1)
- **First time:** a ranged-kiting Focus in T1, and the Hound's trophy line.
- **Gear:** Focus **Long Leash** (direct hits from 25+ studs: +12 % and Slow 0.85 for 1 s). Wardcoat **Broken Gate** (first hit after 6 s untouched: x0.7). Counterplay: close inside 25 studs / open with a weak hit.
- **Builds:** long-range Storm / Light Stormcallers and Wayfarers (Skykin, Windborn); Shadow Tricksters who open fights from stealth.
- **Materials:** Core `0011`, Plate `0012`: commissions, OB-F-04.
- **Challenge:** Seal (150 gold) -> Witnessed Long Leash +15 %, Broken Gate x0.625.
- **Risk vs reward:** T1 effort for a build-defining range bonus that only works when the player keeps distance (skill, not stat).

### S.B1 The Bell Diver (Silverport, T2)
- **First time:** the first stacking-control Focus; Silverport's entry boss.
- **Gear:** Focus **Snagged Weights** (each direct hit: Slow 10 % per weight, max 3, 2 s). Wardcoat **Diving Line** (a hit of 15 %+ max health: Haste 1.25 for 2 s, every 10 s). Counterplay: slow resistance / cleanse / let 2 s pass; root after the first big hit.
- **Builds:** Frost / Earth controllers (Cryomancer, Geomancer; Snowkin, Northerner); mobile Storm Wayfarers and Tricksters for the coat.
- **Materials:** Core `0019`, Plate `0020`: commissions, OB-F-04.
- **Challenge:** Seal (450 gold) -> weights of 12.5 % each (still floored at 0.6), Haste 1.31.
- **Risk vs reward:** a T2 fight with a kiting kit that pays off in both PvE (chase) and PvP (escape).

### S.B2 The Exchequer Golem (Silverport, T2)
- **First time:** the execute Focus of the game and a counting puzzle Wardcoat.
- **Gear:** Focus **Audit Window** (targets below 35 %: +18 %). Wardcoat **Stamped Seal** (every 5th hit you take is void). Counterplay: heal / shield above 35 %; spend the seal with a weak hit (BossWardCharge shows the count).
- **Builds:** finishers (Shadow / Fire; Nightweaver, Battlemage; Shadeborn, Duskwalker); Arcane Spellwardens tanking many small hits.
- **Materials:** Core `0027`, Plate `0028`: commissions, OB-F-04.
- **Challenge:** Seal (450 gold) -> Audit Window +22.5 % (cap 25 %); the Stamped Seal itself does not scale (a count), its gear score does.
- **Risk vs reward:** T2 time for a niche that is strong in squads (finisher) and readable in PvP.

### M.B1 The Errata Choir (Moonspire, T3)
- **First time:** the rotation-reward Focus (play three different spells) and an anti-area coat.
- **Gear:** Focus **Wrong Citation** (3 different spells in 8 s arm the next direct hit: +20 % and an interrupt; 8 s cooldown). Wardcoat **Credited Shelf** (area, tick and summon damage x0.75). Counterplay: watch BossCharge reach 3 / use direct projectiles.
- **Builds:** hybrid casters with 3+ slots (Arcane, Light; Arcanist, Trickster; Runeborn, Aetherborn); Earth Geomancers in zone fights.
- **Materials:** Core `0035`, Plate `0036`: commissions, OB-F-04.
- **Challenge:** Seal (1200 gold) -> +25 % (cap), Credited Shelf x0.69.
- **Risk vs reward:** T3, needs a 3-spell loadout (Third Circle research), rewards deliberate play.

### M.B2 The Relay Custodian (Moonspire, T3)
- **First time:** a cooldown-economy Focus and an element-ward coat.
- **Gear:** Focus **Return Current** (each direct hit, at most twice a second: other spells' cooldowns -0.4 s; the hotbar is told). Wardcoat **Isolation Lever** (a Storm / Arcane hit: shield of 25 % of it for 3 s, after it lands; every 8 s). Counterplay: interrupt the rotation / switch elements or strip the shield.
- **Builds:** fast-cast Storm / Arcane Arcanists and Spellwardens (Astral, Aetherborn); anti-Storm duelists (Thunderkin, Runekin).
- **Materials:** Core `0043`, Plate `0044`: commissions, OB-F-04.
- **Challenge:** Seal (1200 gold) -> 0.5 s cut, 31 % shield.
- **Risk vs reward:** T3 time for a build engine that gets stronger with better wands (it scales with hit rate, not damage).

### A.B1 The Crown's Proxy (Astral Dominion, T4)
- **First time:** the shield-breaker Focus and the extraction coat; its Core Fragment feeds two masterwork projects now.
- **Gear:** Focus **Restricted Lane** (a direct hit on a shielded target strips all its shields; every 10 s). Wardcoat **Hearing Lane** (while channeling a spell or a Waygate: x0.75). Counterplay: re-shield after the strip / interrupt the channel.
- **Builds:** anti-tank Light / Arcane Battlemages (Highborn, Human); beam Luminaries and anyone extracting under fire.
- **Materials:** Crown Proxy Core Fragment `0051`: **live sink** (GearProjects GDE.EndgameProject.01 Celestial Robe and .05 Void Scepter); bible masterworks 068 / 084 / 100. Inscribed Plate `0052`: commission, OB-F-04.
- **Challenge:** Seal (3000 gold) -> Hearing Lane x0.69 (the strip does not scale; its gear score does).
- **Risk vs reward:** T4 risk, and the only boss whose material directly gates two masterworks: high value, high-risk region.

### A.B2 The Keeper of Last Anchorage (Astral Dominion, T4)
- **First time:** a crowd-control Focus and the anti-burst coat; Core feeds the Collector's Monocle project.
- **Gear:** Focus **Anchor Tone** (every 4th cast arms the next direct hit: pull 35 toward you + Root 0.6 s). Wardcoat **Neutral Tension** (a hit crossing 50 % health: the part below 50 % is halved; every 20 s). Counterplay: BossCharge shows the tone / chip below 50 % first.
- **Builds:** Earth / Shadow Battlemages and Geomancers (Abyssal, Voidborn) setting up combos; frontline Stoneborn.
- **Materials:** Core `0059`: **live sink** (GearProjects GDE.EndgameProject.02 Collector's Monocle); bible masterworks 072 / 088 / 104. Plate `0060`: commission, OB-F-04.
- **Challenge:** Seal (3000 gold) -> Root and pull unchanged in kind, clamp 62.5 %.
- **Risk vs reward:** T4; the pull is strong in PvP but telegraphed and every 4 casts only.

### GDE.Boss.01 Reedwheel, the Riverbound Colossus (Hollowmere, T1)
- **First time:** the new T1 arena boss (ground / turn / strike); a zone Focus no T1 loot has.
- **Gear:** Focus **Channel Current** (a direct hit leaves a visible 6-stud current for 3 s, 4 damage per second to lawful foes; every 4 s). Wardcoat **Raised Platform** (a breaking plate raises a 12 shield for 4 s; every 12 s). Counterplay: step out of the current / strip or ignore shields.
- **Builds:** Storm / Earth Geomancers and Stormcallers (Mosskin, Sylvan) fighting groups; plated Spellwardens.
- **Materials:** Reedwheel Core Fragment `0067`, Inscribed Plate `0068`: commissions, OB-F-04.
- **Challenge:** Seal (150 gold) -> 5 dps current, 15 shield.
- **Risk vs reward:** a three-phase fight for T1 pieces; the current is the strongest T1 area tool but lawful-only and on a cooldown.

### GDE.Boss.02 Mournroot, the Warden of the Forgotten (Hollowmere, T1; pieces "Duskroot")
- **First time:** a sustain Focus that pays off with Slows / Roots, and the Echo coat.
- **Gear:** Focus **Heart Root** (direct hits on Slowed or Rooted targets heal you 12 % of the damage). Wardcoat **Mourner's Echo** (a hit of 10 %+ max health: 40 % of it lands 3 s later; every 6 s; Echo status shown). Counterplay: cleanse slows and roots / keep pressure during the echo.
- **Builds:** Frost / Earth / Shadow controllers (Lifebinder, Cryomancer; Mosskin, Worldroot), pairs with Snagged Weights and Anchor Tone; burst-smoothing Lifebinders.
- **Materials:** Core `0075`, Plate `0076`: commissions, OB-F-04.
- **Challenge:** Seal (150 gold) -> heal 15 % (cap), 50 % deferred.
- **Risk vs reward:** T1; sustain without a heal spell slot, still capped at 15 % of damage.

### GDE.Boss.03 The Galeheart Beneath Silverport (Silverport, T2; pieces "Lowwater")
- **First time:** the cast-pressure Focus (gauge on screen) and an anti-Fire coat that feeds mana.
- **Gear:** Focus **Pressure Valve** (4 casts build pressure, gone after 5 s idle; the next direct hit vents +20 % and a knockback). Wardcoat **Cooling Core** (Fire damage x0.8, 30 % of it returns as mana). Counterplay: BossCharge 4 announces the vent / use another element.
- **Builds:** fast casters (Storm, Fire; Battlemage, Stormcaller; Galeborn, Windborn); Frost / Arcane duelists against Pyromancers (Icefolk, Snowkin).
- **Materials:** Core `0083`, Plate `0084`: commissions, OB-F-04.
- **Challenge:** Seal (450 gold) -> +25 % vent (cap), Fire x0.75, 37.5 % mana.
- **Risk vs reward:** T2 time; a rhythm Focus and a counter-pick coat (matters most where Fire is common).

### GDE.Boss.04 Tempest, Sovereign of the Breakwater (Silverport, T2; pieces "Breakwatch")
- **First time:** the chain-lightning Focus and a burst-window coat.
- **Gear:** Focus **Lightning Lane** (direct Storm hits arc 35 % to the nearest other lawful foe within 12 studs; every 2 s). Wardcoat **Storm Eye** (3 hits within 4 s open a 4 s eye: x0.7; every 15 s). Counterplay: spread beyond 12 studs / one big hit instead of three small.
- **Builds:** Storm Stormcallers and Battlemages (Thunderkin, Stormforged) in packs; frontline Storm builds (TempestElf).
- **Materials:** Core `0091`, Plate `0092`: commissions, OB-F-04.
- **Challenge:** Seal (450 gold) -> 43.75 % arc, eye x0.625.
- **Risk vs reward:** T2; strongest against groups of creatures, limited in PvP by spacing and cooldown.

### GDE.Boss.05 Asterion, the Unwritten Star (Moonspire, T3; pieces "Starwatch")
- **First time:** the element-weaving Focus and the reflect coat.
- **Gear:** Focus **Aligned Stars** (a direct hit of a different element than your last within 5 s: +15 %). Wardcoat **False Star** (a direct hit on you reflects 15 % as Light to the attacker; every 3 s; never onto someone you may not hurt). Counterplay: single-element pressure / area damage.
- **Builds:** multi-element loadouts (Light, Arcane, Frost; Luminary, Arcanist; Astral, Starforged); Light Spellwardens (Celestian, Seraphborn).
- **Materials:** Core `0099`, Plate `0100`: commissions, OB-F-04.
- **Challenge:** Seal (1200 gold) -> +18.75 %, reflect 18.75 % (cap 20 %).
- **Risk vs reward:** T3 puzzle boss (align); rewards a skill pattern rather than raw stats.

### GDE.Boss.06 The Gatekeeper of the Broken Road (Moonspire, T3; pieces "Screeshard")
- **First time:** the squad-support Focus (Frailty helps every ally) and a plate coat.
- **Gear:** Focus **Exposed Keystone** (direct Earth or Nature hits: Frailty 12 % for 3 s, 6 s per target). Wardcoat **Fitted Stones** (direct hits -4 % per intact plate, max 4). Counterplay: cleanse / dispel Frailty; break plates with area damage.
- **Builds:** Earth Geomancers and Battlemages (Stoneborn, Hillfolk) in squads; heavy-plate Spellwardens (AncientEntkin).
- **Materials:** Core `0107`, Plate `0108`: commissions, OB-F-04.
- **Challenge:** Seal (1200 gold) -> Frailty 15 %, 5 % per plate.
- **Risk vs reward:** T3; the Frailty multiplies a whole squad's damage, so it is worth more to groups.

### GDE.Boss.07 Vharax, the Last Wyrm (Astral Dominion, T4; pieces "Far Reliquary Wyrm")
- **First time:** the kill-chain Focus; its Core Fragment is a bible masterwork component; the Wyrm's Skull (FA-0.47-05) stays its challenge jackpot share.
- **Gear:** Focus **Wyrmfire** (a kill bursts 18 Fire within 10 studs of the fallen; every 6 s). Wardcoat **Coil Pulse** (hit while below 50 % health: repel foes within 8 studs; every 12 s). Counterplay: do not stand beside a dying ally / fight at range.
- **Builds:** Fire Pyromancers and Battlemages (Drakari, Phoenixborn, Infernal) clearing packs; melee-range escapes.
- **Materials:** Core `0115`: bible masterworks 076 / 092 / 108 (F builds them, OB-F-04). Plate `0116`: commission, OB-F-04.
- **Challenge:** Seal (3000 gold) -> 22.5 nova, stronger repel.
- **Risk vs reward:** the hardest region; pieces, a masterwork material and the Skull chance make it the top repeat target.

### GDE.Boss.08 The Horizon Sentinel, Keeper of the Void (Astral Dominion, T4; pieces "Horizonward")
- **First time:** the mana-war Focus and the one cheat-death coat (once a run); its Core feeds the Archmage's Staff project.
- **Gear:** Focus **Reserve Drain** (direct hits drain 6 mana from a wizard, you gain half, or give 3 against creatures; every 1 s). Wardcoat **Spare Relay** (once per run, a lethal hit with 30+ mana leaves 1 HP, spends all mana, 1 s Invulnerable; never against an arrest). Counterplay: drain their mana first; it is once a run and shown as BossWardCharge.
- **Builds:** Shadow / Arcane Nightweavers and Arcanists (Voidborn, Eclipse); high-mana Arcanists and Spellwardens (Aetherborn).
- **Materials:** Core `0123`: **live sink** (GearProjects GDE.EndgameProject.04 Archmage's Staff); bible masterworks 080 / 096 / 112. Plate `0124`: commission, OB-F-04.
- **Challenge:** Seal (3000 gold) -> 7.5 drain; the relay does not scale (once a run), its gear score does.
- **Risk vs reward:** T4; the relay is strong extraction insurance that costs all mana and is predictable.

## 4. Materials and their sinks (OB-E-18)

`Config/BossMaterials047` (generated from the bible): 32 entries, `role` Core / Plate, the bible boss-material **commission** (`GDE.Service.Material.<item>`, site + NPC, 20 profession XP, 1 region reputation: Chapter F material service) and **masterworks** (bible `Recipes_201`). Today:
- **Live E-side sink:** the four C02 masterwork projects (`Config/GearProjects`) take 1 bible Core Fragment each (0051 x2, 0059, 0123) instead of the stand-in trophy valuables, which stay collectibles. The projects keep their quest, enhancement, workshop, materials and gold steps.
- **Bible F recipes:** 4 Core Fragments (0051, 0059, 0115, 0123) feed the 12 masterworks 068-112; the other 28 materials have only a commission -> **OB-F-04** (F adds recipes / commissions; E does not build F recipes).
- **Witness Seals** are Material templates too (stash items, challenge-only); their only use is attunement.
- New **OB-F-07**: F's recipes and commissions must consume boss materials and seals as **stash items by template** (`takeFromStash`), not as `Materials` counters (they have no `materialId`).

## 5. [DEFAULT] (0.47 autonomous design)

All 32 trait designs and numbers (triggers, magnitudes, cooldowns, radii), favours lists, `StatCaps.BossTraits`, Witnessed scale 1.25, gear score +1 / +1, attunement gold 150 / 450 / 1200 / 3000, Witness Seals (Epic, 0 gold, tier = boss tier), the masterwork-project component swap (1 Core Fragment each). Provisional until the 0.65 balance pass.

## 6. Not done / limits

- No Studio run (task rule): behaviour is proven by service-level tests with the real `Context.hit` and `CombatService`; StatusService is faked (Frailty math mirrors Config/Statuses).
- Client telegraphs: closed by **OB-E-26** (§8): a cue per trait for both sides, the HUD gauge, nameplate glyphs and the Tavern Attune button.

## 7. Studio test script (parent; Rojo synced, mock profile, Workspace `Feature_Bosses047 = true`)

1. Map Hollowmere (`PlaceKind = "Map"`). From a Server `execute_luau`, equip a `GDE.Boss.0001` Weir Bell Focus on the mock profile. Hit one creature three times with a direct spell: the third hit shows +8 and Slows the target; the second hit shows the Omen mark.
2. Equip `GDE.Boss.0010` (Broken Gate). Wait 6 s, then take a guard hit: its damage is x0.7.
3. Finish GDE.Boss.01 with its challenge. The run bag gets `BossSeal_Reedwheel` together with the signature drop, in one Encounter claim.
4. At home (Neighborhood), open the gear bench and press Attune on the Reedwheel Focus, with the Seal and 150 gold in the stash. The piece now shows "Witnessed Channel Current" and its gear score is +1.

## Reconciliation: every boss reward entry

The table below is the E-time record. The final cross-system reconciliation (OB-H-02) is [`H/BOSS_RECONCILIATION.md`](../H/BOSS_RECONCILIATION.md). It shows every source and every consumer from the runtime config, including the F boss forges that close the "masterwork gap OB-F-04" entries below.

<!-- bossrewards:generated:start -->

_Generated by `tools/audit/bosses047.py`: every boss reward entry, its runtime item and binding._

| Boss | Pool entry (weight /10000) | Item | Name | Kind | Function | Source | Grimoire |
|---|---|---|---|---|---|---|---|
| H.B1 | GDE.Boss.0001 (1750) | `GDE.Boss.0001` | Weir Bell Focus | Wand | Focus trait **Third Ring** (`Boss.WeirBell.Focus`) | signature roll | Armory |
| H.B1 | GDE.Boss.0002 (1600) | `GDE.Boss.0002` | Weir Bell Wardcoat | Armor | Wardcoat trait **High-Water Mark** (`Boss.WeirBell.Wardcoat`) | signature roll | Armory |
| H.B1 | GDE.Boss.0003 (2200) | `GDE.Boss.0003` | Weir Bell Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0003`; masterwork gap OB-F-04 | signature roll | Arcana |
| H.B1 | GDE.Boss.0004 (1800) | `GDE.Boss.0004` | Weir Bell Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0004`; masterwork gap OB-F-04 | signature roll | Arcana |
| H.B1 | GDE.Boss.0005 (400) | `GDE.Boss.0005` | Weir Bell Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| H.B1 | GDE.Boss.0006 (250) | `GDE.Boss.0006` | Weir Bell Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| H.B1 | GDE.Boss.0007 (900) | `GDE.Boss.0007` | Weir Bell Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| H.B1 | GDE.Boss.0008 (5) | `GDE.Boss.0008` | Weir Bell Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| H.B1 | challenge reward (guaranteed) | `BossSeal_WeirBell` | Weir Bell Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| H.B2 | GDE.Boss.0009 (1750) | `GDE.Boss.0009` | Blackstone Hound Focus | Wand | Focus trait **Long Leash** (`Boss.BlackstoneHound.Focus`) | signature roll | Armory |
| H.B2 | GDE.Boss.0010 (1600) | `GDE.Boss.0010` | Blackstone Hound Wardcoat | Armor | Wardcoat trait **Broken Gate** (`Boss.BlackstoneHound.Wardcoat`) | signature roll | Armory |
| H.B2 | GDE.Boss.0011 (2200) | `GDE.Boss.0011` | Blackstone Hound Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0011`; masterwork gap OB-F-04 | signature roll | Arcana |
| H.B2 | GDE.Boss.0012 (1800) | `GDE.Boss.0012` | Blackstone Hound Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0012`; masterwork gap OB-F-04 | signature roll | Arcana |
| H.B2 | GDE.Boss.0013 (400) | `GDE.Boss.0013` | Blackstone Hound Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| H.B2 | GDE.Boss.0014 (250) | `GDE.Boss.0014` | Blackstone Hound Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| H.B2 | GDE.Boss.0015 (900) | `GDE.Boss.0015` | Blackstone Hound Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| H.B2 | GDE.Boss.0016 (5) | `GDE.Boss.0016` | Blackstone Hound Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| H.B2 | challenge reward (guaranteed) | `BossSeal_BlackstoneHound` | Blackstone Hound Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| S.B1 | GDE.Boss.0017 (1750) | `GDE.Boss.0017` | Diver Bell Focus | Wand | Focus trait **Snagged Weights** (`Boss.BellDiver.Focus`) | signature roll | Armory |
| S.B1 | GDE.Boss.0018 (1600) | `GDE.Boss.0018` | Diver Bell Wardcoat | Armor | Wardcoat trait **Diving Line** (`Boss.BellDiver.Wardcoat`) | signature roll | Armory |
| S.B1 | GDE.Boss.0019 (2200) | `GDE.Boss.0019` | Diver Bell Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0019`; masterwork gap OB-F-04 | signature roll | Arcana |
| S.B1 | GDE.Boss.0020 (1800) | `GDE.Boss.0020` | Diver Bell Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0020`; masterwork gap OB-F-04 | signature roll | Arcana |
| S.B1 | GDE.Boss.0021 (400) | `GDE.Boss.0021` | Diver Bell Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| S.B1 | GDE.Boss.0022 (250) | `GDE.Boss.0022` | Diver Bell Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| S.B1 | GDE.Boss.0023 (900) | `GDE.Boss.0023` | Diver Bell Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| S.B1 | GDE.Boss.0024 (5) | `GDE.Boss.0024` | Diver Bell Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| S.B1 | challenge reward (guaranteed) | `BossSeal_BellDiver` | Diver Bell Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| S.B2 | GDE.Boss.0025 (1750) | `GDE.Boss.0025` | Exchequer Die Focus | Wand | Focus trait **Audit Window** (`Boss.Exchequer.Focus`) | signature roll | Armory |
| S.B2 | GDE.Boss.0026 (1600) | `GDE.Boss.0026` | Exchequer Die Wardcoat | Armor | Wardcoat trait **Stamped Seal** (`Boss.Exchequer.Wardcoat`) | signature roll | Armory |
| S.B2 | GDE.Boss.0027 (2200) | `GDE.Boss.0027` | Exchequer Die Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0027`; masterwork gap OB-F-04 | signature roll | Arcana |
| S.B2 | GDE.Boss.0028 (1800) | `GDE.Boss.0028` | Exchequer Die Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0028`; masterwork gap OB-F-04 | signature roll | Arcana |
| S.B2 | GDE.Boss.0029 (400) | `GDE.Boss.0029` | Exchequer Die Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| S.B2 | GDE.Boss.0030 (250) | `GDE.Boss.0030` | Exchequer Die Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| S.B2 | GDE.Boss.0031 (900) | `GDE.Boss.0031` | Exchequer Die Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| S.B2 | GDE.Boss.0032 (5) | `GDE.Boss.0032` | Exchequer Die Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| S.B2 | challenge reward (guaranteed) | `BossSeal_Exchequer` | Exchequer Die Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| M.B1 | GDE.Boss.0033 (1750) | `GDE.Boss.0033` | Errata Choir Focus | Wand | Focus trait **Wrong Citation** (`Boss.ErrataChoir.Focus`) | signature roll | Armory |
| M.B1 | GDE.Boss.0034 (1600) | `GDE.Boss.0034` | Errata Choir Wardcoat | Armor | Wardcoat trait **Credited Shelf** (`Boss.ErrataChoir.Wardcoat`) | signature roll | Armory |
| M.B1 | GDE.Boss.0035 (2200) | `GDE.Boss.0035` | Errata Choir Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0035`; masterwork gap OB-F-04 | signature roll | Arcana |
| M.B1 | GDE.Boss.0036 (1800) | `GDE.Boss.0036` | Errata Choir Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0036`; masterwork gap OB-F-04 | signature roll | Arcana |
| M.B1 | GDE.Boss.0037 (400) | `GDE.Boss.0037` | Errata Choir Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| M.B1 | GDE.Boss.0038 (250) | `GDE.Boss.0038` | Errata Choir Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| M.B1 | GDE.Boss.0039 (900) | `GDE.Boss.0039` | Errata Choir Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| M.B1 | GDE.Boss.0040 (5) | `GDE.Boss.0040` | Errata Choir Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| M.B1 | challenge reward (guaranteed) | `BossSeal_ErrataChoir` | Errata Choir Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| M.B2 | GDE.Boss.0041 (1750) | `GDE.Boss.0041` | Relay Custodian Focus | Wand | Focus trait **Return Current** (`Boss.RelayCustodian.Focus`) | signature roll | Armory |
| M.B2 | GDE.Boss.0042 (1600) | `GDE.Boss.0042` | Relay Custodian Wardcoat | Armor | Wardcoat trait **Isolation Lever** (`Boss.RelayCustodian.Wardcoat`) | signature roll | Armory |
| M.B2 | GDE.Boss.0043 (2200) | `GDE.Boss.0043` | Relay Custodian Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0043`; masterwork gap OB-F-04 | signature roll | Arcana |
| M.B2 | GDE.Boss.0044 (1800) | `GDE.Boss.0044` | Relay Custodian Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0044`; masterwork gap OB-F-04 | signature roll | Arcana |
| M.B2 | GDE.Boss.0045 (400) | `GDE.Boss.0045` | Relay Custodian Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| M.B2 | GDE.Boss.0046 (250) | `GDE.Boss.0046` | Relay Custodian Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| M.B2 | GDE.Boss.0047 (900) | `GDE.Boss.0047` | Relay Custodian Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| M.B2 | GDE.Boss.0048 (5) | `GDE.Boss.0048` | Relay Custodian Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| M.B2 | challenge reward (guaranteed) | `BossSeal_RelayCustodian` | Relay Custodian Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| A.B1 | GDE.Boss.0049 (1750) | `GDE.Boss.0049` | Crown Proxy Focus | Wand | Focus trait **Restricted Lane** (`Boss.CrownProxy.Focus`) | signature roll | Armory |
| A.B1 | GDE.Boss.0050 (1600) | `GDE.Boss.0050` | Crown Proxy Wardcoat | Armor | Wardcoat trait **Hearing Lane** (`Boss.CrownProxy.Wardcoat`) | signature roll | Armory |
| A.B1 | GDE.Boss.0051 (2200) | `GDE.Boss.0051` | Crown Proxy Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0051`; masterworks GDE.Recipe.068, GDE.Recipe.084, GDE.Recipe.100 | signature roll | Arcana |
| A.B1 | GDE.Boss.0052 (1800) | `GDE.Boss.0052` | Crown Proxy Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0052`; masterwork gap OB-F-04 | signature roll | Arcana |
| A.B1 | GDE.Boss.0053 (400) | `GDE.Boss.0053` | Crown Proxy Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| A.B1 | GDE.Boss.0054 (250) | `GDE.Boss.0054` | Crown Proxy Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| A.B1 | GDE.Boss.0055 (900) | `GDE.Boss.0055` | Crown Proxy Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| A.B1 | GDE.Boss.0056 (5) | `GDE.Boss.0056` | Crown Proxy Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| A.B1 | challenge reward (guaranteed) | `BossSeal_CrownProxy` | Crown Proxy Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| A.B2 | GDE.Boss.0057 (1750) | `GDE.Boss.0057` | Last Anchorage Focus | Wand | Focus trait **Anchor Tone** (`Boss.LastAnchorage.Focus`) | signature roll | Armory |
| A.B2 | GDE.Boss.0058 (1600) | `GDE.Boss.0058` | Last Anchorage Wardcoat | Armor | Wardcoat trait **Neutral Tension** (`Boss.LastAnchorage.Wardcoat`) | signature roll | Armory |
| A.B2 | GDE.Boss.0059 (2200) | `GDE.Boss.0059` | Last Anchorage Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0059`; masterworks GDE.Recipe.072, GDE.Recipe.088, GDE.Recipe.104 | signature roll | Arcana |
| A.B2 | GDE.Boss.0060 (1800) | `GDE.Boss.0060` | Last Anchorage Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0060`; masterwork gap OB-F-04 | signature roll | Arcana |
| A.B2 | GDE.Boss.0061 (400) | `GDE.Boss.0061` | Last Anchorage Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| A.B2 | GDE.Boss.0062 (250) | `GDE.Boss.0062` | Last Anchorage Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| A.B2 | GDE.Boss.0063 (900) | `GDE.Boss.0063` | Last Anchorage Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| A.B2 | GDE.Boss.0064 (5) | `GDE.Boss.0064` | Last Anchorage Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| A.B2 | challenge reward (guaranteed) | `BossSeal_LastAnchorage` | Last Anchorage Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.01 | GDE.Boss.0065 (1750) | `GDE.Boss.0065` | Reedwheel Focus | Wand | Focus trait **Channel Current** (`Boss.Reedwheel.Focus`) | signature roll | Armory |
| GDE.Boss.01 | GDE.Boss.0066 (1600) | `GDE.Boss.0066` | Reedwheel Wardcoat | Armor | Wardcoat trait **Raised Platform** (`Boss.Reedwheel.Wardcoat`) | signature roll | Armory |
| GDE.Boss.01 | GDE.Boss.0067 (2200) | `GDE.Boss.0067` | Reedwheel Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0067`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.01 | GDE.Boss.0068 (1800) | `GDE.Boss.0068` | Reedwheel Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0068`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.01 | GDE.Boss.0069 (400) | `GDE.Boss.0069` | Reedwheel Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.01 | GDE.Boss.0070 (250) | `GDE.Boss.0070` | Reedwheel Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.01 | GDE.Boss.0071 (900) | `GDE.Boss.0071` | Reedwheel Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.01 | GDE.Boss.0072 (5) | `GDE.Boss.0072` | Reedwheel Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.01 | challenge reward (guaranteed) | `BossSeal_Reedwheel` | Reedwheel Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.02 | GDE.Boss.0073 (1750) | `GDE.Boss.0073` | Duskroot Focus | Wand | Focus trait **Heart Root** (`Boss.Mournroot.Focus`) | signature roll | Armory |
| GDE.Boss.02 | GDE.Boss.0074 (1600) | `GDE.Boss.0074` | Duskroot Wardcoat | Armor | Wardcoat trait **Mourner's Echo** (`Boss.Mournroot.Wardcoat`) | signature roll | Armory |
| GDE.Boss.02 | GDE.Boss.0075 (2200) | `GDE.Boss.0075` | Duskroot Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0075`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.02 | GDE.Boss.0076 (1800) | `GDE.Boss.0076` | Duskroot Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0076`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.02 | GDE.Boss.0077 (400) | `GDE.Boss.0077` | Duskroot Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.02 | GDE.Boss.0078 (250) | `GDE.Boss.0078` | Duskroot Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.02 | GDE.Boss.0079 (900) | `GDE.Boss.0079` | Duskroot Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.02 | GDE.Boss.0080 (5) | `GDE.Boss.0080` | Duskroot Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.02 | challenge reward (guaranteed) | `BossSeal_Mournroot` | Duskroot Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.03 | GDE.Boss.0081 (1750) | `GDE.Boss.0081` | Lowwater Focus | Wand | Focus trait **Pressure Valve** (`Boss.Galeheart.Focus`) | signature roll | Armory |
| GDE.Boss.03 | GDE.Boss.0082 (1600) | `GDE.Boss.0082` | Lowwater Wardcoat | Armor | Wardcoat trait **Cooling Core** (`Boss.Galeheart.Wardcoat`) | signature roll | Armory |
| GDE.Boss.03 | GDE.Boss.0083 (2200) | `GDE.Boss.0083` | Lowwater Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0083`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.03 | GDE.Boss.0084 (1800) | `GDE.Boss.0084` | Lowwater Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0084`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.03 | GDE.Boss.0085 (400) | `GDE.Boss.0085` | Lowwater Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.03 | GDE.Boss.0086 (250) | `GDE.Boss.0086` | Lowwater Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.03 | GDE.Boss.0087 (900) | `GDE.Boss.0087` | Lowwater Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.03 | GDE.Boss.0088 (5) | `GDE.Boss.0088` | Lowwater Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.03 | challenge reward (guaranteed) | `BossSeal_Galeheart` | Lowwater Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.04 | GDE.Boss.0089 (1750) | `GDE.Boss.0089` | Breakwatch Focus | Wand | Focus trait **Lightning Lane** (`Boss.Tempest.Focus`) | signature roll | Armory |
| GDE.Boss.04 | GDE.Boss.0090 (1600) | `GDE.Boss.0090` | Breakwatch Wardcoat | Armor | Wardcoat trait **Storm Eye** (`Boss.Tempest.Wardcoat`) | signature roll | Armory |
| GDE.Boss.04 | GDE.Boss.0091 (2200) | `GDE.Boss.0091` | Breakwatch Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0091`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.04 | GDE.Boss.0092 (1800) | `GDE.Boss.0092` | Breakwatch Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0092`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.04 | GDE.Boss.0093 (400) | `GDE.Boss.0093` | Breakwatch Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.04 | GDE.Boss.0094 (250) | `GDE.Boss.0094` | Breakwatch Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.04 | GDE.Boss.0095 (900) | `GDE.Boss.0095` | Breakwatch Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.04 | GDE.Boss.0096 (5) | `GDE.Boss.0096` | Breakwatch Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.04 | challenge reward (guaranteed) | `BossSeal_Tempest` | Breakwatch Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.05 | GDE.Boss.0097 (1750) | `GDE.Boss.0097` | Starwatch Focus | Wand | Focus trait **Aligned Stars** (`Boss.Asterion.Focus`) | signature roll | Armory |
| GDE.Boss.05 | GDE.Boss.0098 (1600) | `GDE.Boss.0098` | Starwatch Wardcoat | Armor | Wardcoat trait **False Star** (`Boss.Asterion.Wardcoat`) | signature roll | Armory |
| GDE.Boss.05 | GDE.Boss.0099 (2200) | `GDE.Boss.0099` | Starwatch Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0099`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.05 | GDE.Boss.0100 (1800) | `GDE.Boss.0100` | Starwatch Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0100`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.05 | GDE.Boss.0101 (400) | `GDE.Boss.0101` | Starwatch Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.05 | GDE.Boss.0102 (250) | `GDE.Boss.0102` | Starwatch Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.05 | GDE.Boss.0103 (900) | `GDE.Boss.0103` | Starwatch Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.05 | GDE.Boss.0104 (5) | `GDE.Boss.0104` | Starwatch Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.05 | challenge reward (guaranteed) | `BossSeal_Asterion` | Starwatch Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.06 | GDE.Boss.0105 (1750) | `GDE.Boss.0105` | Screeshard Focus | Wand | Focus trait **Exposed Keystone** (`Boss.Gatekeeper.Focus`) | signature roll | Armory |
| GDE.Boss.06 | GDE.Boss.0106 (1600) | `GDE.Boss.0106` | Screeshard Wardcoat | Armor | Wardcoat trait **Fitted Stones** (`Boss.Gatekeeper.Wardcoat`) | signature roll | Armory |
| GDE.Boss.06 | GDE.Boss.0107 (2200) | `GDE.Boss.0107` | Screeshard Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0107`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.06 | GDE.Boss.0108 (1800) | `GDE.Boss.0108` | Screeshard Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0108`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.06 | GDE.Boss.0109 (400) | `GDE.Boss.0109` | Screeshard Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.06 | GDE.Boss.0110 (250) | `GDE.Boss.0110` | Screeshard Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.06 | GDE.Boss.0111 (900) | `GDE.Boss.0111` | Screeshard Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.06 | GDE.Boss.0112 (5) | `GDE.Boss.0112` | Screeshard Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.06 | challenge reward (guaranteed) | `BossSeal_Gatekeeper` | Screeshard Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.07 | GDE.Boss.0113 (1750) | `GDE.Boss.0113` | Far Reliquary Wyrm Focus | Wand | Focus trait **Wyrmfire** (`Boss.Vharax.Focus`) | signature roll | Armory |
| GDE.Boss.07 | GDE.Boss.0114 (1600) | `GDE.Boss.0114` | Far Reliquary Wyrm Wardcoat | Armor | Wardcoat trait **Coil Pulse** (`Boss.Vharax.Wardcoat`) | signature roll | Armory |
| GDE.Boss.07 | GDE.Boss.0115 (2200) | `GDE.Boss.0115` | Far Reliquary Wyrm Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0115`; masterworks GDE.Recipe.076, GDE.Recipe.092, GDE.Recipe.108 | signature roll | Arcana |
| GDE.Boss.07 | GDE.Boss.0116 (1800) | `GDE.Boss.0116` | Far Reliquary Wyrm Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0116`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.07 | GDE.Boss.0117 (400) | `GDE.Boss.0117` | Far Reliquary Wyrm Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.07 | GDE.Boss.0118 (250) | `GDE.Boss.0118` | Far Reliquary Wyrm Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.07 | GDE.Boss.0119 (900) | `GDE.Boss.0119` | Far Reliquary Wyrm Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.07 | GDE.Boss.0120 (5) | `GDE.Boss.0120` | Far Reliquary Wyrm Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.07 | challenge reward (guaranteed) | `BossSeal_Vharax` | Far Reliquary Wyrm Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |
| GDE.Boss.08 | GDE.Boss.0121 (1750) | `GDE.Boss.0121` | Horizonward Focus | Wand | Focus trait **Reserve Drain** (`Boss.HorizonSentinel.Focus`) | signature roll | Armory |
| GDE.Boss.08 | GDE.Boss.0122 (1600) | `GDE.Boss.0122` | Horizonward Wardcoat | Armor | Wardcoat trait **Spare Relay** (`Boss.HorizonSentinel.Wardcoat`) | signature roll | Armory |
| GDE.Boss.08 | GDE.Boss.0123 (2200) | `GDE.Boss.0123` | Horizonward Core Fragment | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0123`; masterworks GDE.Recipe.080, GDE.Recipe.096, GDE.Recipe.112 | signature roll | Arcana |
| GDE.Boss.08 | GDE.Boss.0124 (1800) | `GDE.Boss.0124` | Horizonward Inscribed Plate | Material | boss material: commission `GDE.Service.Material.GDE.Boss.0124`; masterwork gap OB-F-04 | signature roll | Arcana |
| GDE.Boss.08 | GDE.Boss.0125 (400) | `GDE.Boss.0125` | Horizonward Arena Diorama | Valuable | collectible diorama (display; furniture F/G) | signature roll | Artifacts |
| GDE.Boss.08 | GDE.Boss.0126 (250) | `GDE.Boss.0126` | Horizonward Witness Trophy | Valuable | collectible trophy (display) | signature roll, challenge only | Artifacts |
| GDE.Boss.08 | GDE.Boss.0127 (900) | `GDE.Boss.0127` | Horizonward Recovered Emblem | Valuable | collectible emblem (display) | signature roll | Artifacts |
| GDE.Boss.08 | GDE.Boss.0128 (5) | `GDE.Boss.0128` | Horizonward Perfect Echo | Valuable | collectible (Perfect Echo, Mythical; display, certificate) | share of the boss jackpot outcome (FA-0.47-05; pool weight empty) | Artifacts |
| GDE.Boss.08 | challenge reward (guaranteed) | `BossSeal_HorizonSentinel` | Horizonward Witness Seal | Material | Witness attunement of this boss's Focus / Wardcoat | boss challenge, same activity claim | Arcana |

<!-- bossrewards:generated:end -->

## 8. Telegraphs for both sides (OB-E-26, FA-0.47-06 PvP counterplay)

Branch `feature/0.47E-telegraph`. No save change, no new flag (every cue comes from a `Bosses047` trait). Remote **`BossTraitCue`** (server to client; no handler on the server, nothing sent by the client). Tests: `tests/Telegraph047E.spec.luau` (shared world harness `tests/lib/BossWorld.luau`, extracted from `BossGear047.spec`).

- **Facts:** `BossGearService` sends one fact per proc, to the source and every client within 150 studs: `{ trait, phase = fire|prime, source, at, from?, to?, target?, radius?, duration?, count? }`. These are the positions and sizes the server used. A fact goes out only when the effect lands (it obeys the lawful checks). The prime phase covers the Omen mark at the 2nd bell hit, the pending Echo, and any gauge that becomes primed. Steady reductions send at most one fact per 0.5 s.
- **Gauges:** `BossCharge` / `BossWardCharge` (+ `Max`, `Trait`) for 12 traits. New in this change: Third Ring (hit count) and Broken Gate (ready). A Heartbeat refresh every 0.25 s re-publishes gauges that decay or come off cooldown, which also fixes stale "ready" values.
- **Client** `BossTelegraphController` (Common): 11 draw handlers in the `Util/ShapeFx` / `SpellPatterns` marker style. It also draws two gauge pills just above the hotbar (no input, so they are safe on touch screens; text from `Ui.BossTelegraph.*`) and a glyph over any other player whose gauge is primed. `Shared/Util/BossTelegraph.read` type-checks and clamps every fact before it is drawn.
- **Attune:** the Tavern Workbench (`CraftingWindow` `attune = true`) lists un-Witnessed boss pieces with their seal, gold cost and readiness, plus an Attune button (`RequestGearProject("Attune", uid)`), as the home gear bench does.

| Trait (Focus) | Cue | Draw | | Trait (Wardcoat) | Cue | Draw |
|---|---|---|---|---|---|---|
| Third Ring | ThirdRingToll | ring + mark; prime Omen mark | | High-Water Mark | HighWaterMark | shimmer |
| Long Leash | LongLeashLane | ground lane | | Broken Gate | BrokenGateBlock | flash + shimmer; prime ring |
| Snagged Weights | SnaggedWeights | weights x count | | Diving Line | DivingLineHaste | pulse + shimmer |
| Audit Window | AuditWindow | burst + mark | | Stamped Seal | StampedSealVoid | flash + mark; prime at 4/5 |
| Wrong Citation | WrongCitation | burst + mark; prime ring | | Credited Shelf | CreditedShelf | shimmer |
| Return Current | ReturnCurrent | pulse at caster | | Isolation Lever | IsolationLeverShield | ring + shimmer |
| Restricted Lane | RestrictedLaneStrip | burst + mark; prime ring | | Hearing Lane | HearingLane | shimmer |
| Anchor Tone | AnchorTonePull | beam + mark; prime ring | | Neutral Tension | NeutralTension | flash + mark; prime ring |
| Channel Current | ChannelCurrentZone | disc + ring (6 studs, 3 s) | | Raised Platform | RaisedPlatform | disc + shimmer |
| Heart Root | HeartRootDrain | beam to caster | | Mourner's Echo | MournersEcho | prime mark + ring (3 s), burst on landing |
| Pressure Valve | PressureVent | burst + pulse; prime ring | | Cooling Core | CoolingCore | shimmer + pulse |
| Lightning Lane | LightningLaneArc | jagged arc to the struck foe | | Storm Eye | StormEye | ring + shimmer (eye duration); prime ring |
| Aligned Stars | AlignedStars | flash + mark | | False Star | FalseStarReflect | beam to attacker + flash |
| Exposed Keystone | ExposedKeystone | ring + mark (3 s) | | Fitted Stones | FittedStones | shimmer |
| Wyrmfire | WyrmfireNova | burst + ring (10 studs); prime ring | | Coil Pulse | CoilPulse | pulse (8 studs); prime ring |
| Reserve Drain | ReserveDrain | beam + pulse | | Spare Relay | SpareRelay | shimmer + mark (1 s); prime ring |

[DEFAULT] (0.47 autonomous design): range 150, steady interval 0.5 s, refresh 0.25 s, prime display 1 s, the colours, glyphs and sizes in `Config/BossTelegraph047`.

**Settings (OB-E-27, branch `feature/0.47E-hudprefs`).** The cues follow the saved settings like the other HUD layers. Changes apply live through `SettingsController:Watch` / `All`, with no rejoin. Rules: `Shared/Util/BossTelegraph.gaugesShown` / `draws`. Tests: `tests/HudPrefs047E.spec.luau`.
- **Gauge pills:** they follow the HUD toggle `Hud_Hotbar` ("Spell hotbar"), because they sit on the hotbar.
- **Cue draws:** the only effects setting is `ReducedMotion`. [DEFAULT] (0.47 autonomous design): with it on, your own cues draw nothing, because your pill already shows them. An opponent's cue shrinks to its static glyph mark (the style's `mark` / `weights`, or one `mark` if it has neither), so the counterplay information stays readable without flashing or moving effects.
- **Opponent glyphs:** they follow the nameplates, and no setting hides those, so the glyphs always show. They are the opponent's counterplay information.
- **Studio:** with step 2 above running, turn off Settings > HUD > Spell hotbar: A's pills hide, and turning it back on shows them again. Turn on Reduced motion on B: B now sees only the ◎ mark, and A's own cues no longer draw for A when A uses the same setting.

**Studio script (parent; Workspace `Feature_Bosses047 = true`, two clients in Map Hollowmere):**
1. From a Server `execute_luau`, equip client A with `GDE.Boss.0001` (Third Ring). Above A's hotbar, the pill reads "Third Ring 0/3".
2. A hits a creature twice. The pill reads "2/3: primed!" and is outlined, and client B sees the Omen mark (◎ + name) over the creature. The 3rd hit draws a gold ring and B sees it.
3. Equip A with `GDE.Boss.0089` (Lightning Lane) and hit a creature next to another with a Storm spell. B sees the jagged arc between them.
4. Equip B with `GDE.Boss.0122` (Spare Relay). A sees Ω over B's nameplate. Kill B with 30+ mana: both clients see the shimmer, and B's pill reads "Spare Relay: spent this run".
5. In the Tavern, open the Workbench with a boss Focus and its Witness Seal in the stash. Its row shows the seal and gold cost, and Attune makes the piece Witnessed.
