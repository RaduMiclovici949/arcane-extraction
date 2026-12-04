# 0.47 execution state (read first after a context reset)

Branch `integration/update-0.47`, worktree `Documents/ChatGPT/arcane extraction/worktrees/integration-0.47`. Rojo serves from this worktree.
Checks: `powershell -File tools/check.ps1 -ToolDir "<root>/shared-toolchain"` with `$env:TEMP` = shared-toolchain. Baseline 808/808; now 1102/1102 (after the D seams pass).
Bible extract (re-extract if gone): scratchpad `bible047/`; chapter briefs `Chapters/0.47X_*/START_HERE.md`.
Founder decisions for 0.47: [`FOUNDER_DECISIONS.md`](FOUNDER_DECISIONS.md) (FA-0.47-01 dual spell acquisition).

## Recovery / resume pointer (update before every expensive step)
- 2026-12-04, after the overnight crash: recovery checkpoint `2969dbd` pushed. Lane worktrees removed. Rojo serves this worktree.
- Founder directives in force: FA-0.47-02 (no fallbacks), FA-0.47-03 (full-catalogue closure per transition), FA-0.47-05 (special loot obtainable and usable; supersedes FA-0.47-04).
- Item seams: 266 total = C 74 (OB-C-01) + F 169 (OB-F-03) + E 14 (OB-E-15) + D 9 (OB-D-02).
- 2026-12-04 (later): E closure merged and pushed `48f4f34`, Lune 1397/1397. Merged so far: special loot, item seams, squad marks / site counters, custody (save **v29**, FA-0.47-07 narrow appraisal), boss gear (FA-0.47-06), relic puzzle caches + generator consistency (`tools/audit/regen047.py` clean), trait telegraphs and HUD prefs. Done: OB-E-01..27 (IMPLEMENTED). Features.Version 31.
- Catalogue audit (FA-0.47-03) merged: 1098 records (`E/CATALOGUE_AUDIT.md`, `Catalogue047E` spec re-checks the fixture; `regen047.py` regenerates it): 61 OPEN, 156 IMPLEMENTED, 881 INTEGRATED, 0 findings without an OB row. New rows: OB-E-28..31, OB-F-08 (the audit's diorama / trophy display row, renumbered from its OB-E-27 clash). Fixed: the 8 inherited bosses grant their bible challenge titles.
- Closure merged `6402593` (Lune 1436/1436): OB-E-29 (32 inherited enemies with own E01 bindings), OB-E-30a (distinct greybox boss bodies + `BossAssets` drop-in; OB-E-30b art → 0.5 per FA-0.47-08), OB-E-31 (authored boss exits, fail closed), wagons on RouteNetwork. Catalogue audit: enemies and bosses 0 findings. Remaining E-listed rows owned elsewhere: OB-E-28 and OB-F-08 (F), OB-E-30b (0.5).
- E-BENCH-1 done (`runtime/E-BENCH-1_chapter_e.md`, Lune 1437/1437). It found and fixed one defect: permanent bosses mended through rank RetreatHeal. Nine rows are now RUNTIME_VERIFIED: OB-E-10/16/17/21/22/24/29/30a/31.
- F wave 1 merged and pushed at `909c52f` (Lune 1482/1482).
  - Items: 149 templates. Housing: furniture, rooms, public stations.
  - Founder decisions FA-0.47-09 (fishing retired) and FA-0.47-10 (public stations never replace home ownership).
  - Wave 2 (recipes, research) is running in worktrees `recipes-0.47F` / `research-0.47F`.
  - Obligation row numbering: OB-F-32..39 recipes, OB-F-40+ research, OB-F-50+ professions.
- F wave 2 merged and pushed at `1f2803c`: recipes (169 bible + 28 boss forges) and research (68 defs). The School Archive now teaches tiers 1-2 only (FA-0.47-10, OB-F-42).
  - Founder: test after wave 3, before Chapter G. The full Lune run of `1f2803c` is deferred to the professions lane's final run.
  - The test runner gained a filter (`lune run tests/run <word>`); progress pins became floors and ceilings (CODING.md §8).
  - Wave 3 (professions) merged and pushed at `cf9b736`, full run Lune 1567/1567: 7 tracks (fishing retired per FA-0.47-09), 143 gather nodes + 26 work sources, 203 material sinks, 40 restorations, 6 gardens. Save **v30** (`Professions`); flags `Professions047` / `Gathering047`; Features.Version 32.
- F-BENCH-1 (`runtime/F-BENCH-1_chapter_f.md`) pushed at `ba2537b`. Studio benched: public craft / research / garden, the home-only refusals, the Bone sink, the Meteor tome, the Trophy Gallery, the Maintenance court, the home appraiser, and gather + sink.
  - It found and fixed two defects: displays now come down when their item leaves the stash, and the profession services use `Util/Clock`.
- The F catalogue audit (FA-0.47-03) is running in worktree `audit-0.47F` (`f047_catalogue.py`, `Catalogue047F`). New rows start at OB-F-60.
  - Then: merge it, run the full Lune suite, push, update the OB statuses, and start Chapter G.
- F closure (2026-12-04): catalogue audit merged; founder FA-0.47-11 (public crafting / research / garden / restoration removed, house ownership unlocks them; Community Hall benches kept; home Workshop restores) merged `2bffe7f`; FA-0.47-12 (Cauldron Hut at Cottage) `a9bda43`; F-BENCH-2 Studio re-check `a1cbe49` (F catalogue RUNTIME_VERIFIED 3 -> 11); OB-F-60 strip counter `9d8207f`.
- G (2026-12-04): merged and pushed: collections `7ae8a3f` + region titles `7cadf64`, endgame `ed550c4`, mastery `1ff0a17` (save **v31** `Extras.MasteryChoice`), identity `0d7553e`, mastery remediation FA-0.47-13 `ed0c6d8` (Lune 1716/1716, Features.Version 36). Generators in regen047: collections047, mastery047, identity047.
- G-seams merged `fbeae7c` (Lune 1732/1732). Still running (base `ed0c6d8`): lane G-dual (`dual-0.47G`, save **v32** `Identity.Secondary`, founder dual rules 2026-12-04: primary 100 %, secondary 50 %, free at Ascension V + premium early access MOCK only, both scored, server-authoritative; OB-G-64/65/66) and lane G-seams (`seams-0.47G`: OB-G-51 Grimoire shards, OB-G-42..45 veteran facts, OB-G-27 badges, OB-G-25 plaques, de-dup). Briefs in the session scratchpad (`brief_G_dual.md`, `brief_G_seams.md`).
- Next: merge both; G Studio pass (G-BENCH-1: mastery steps 7-10, identity §7, collections, endgame scripts); G catalogue audit (FA-0.47-03); then Chapter H.
- Test economy (founder FA-0.47-14, 2026-12-04): targeted specs + static checks + regen for low-risk merges; full suite only for save / combat-spell / economy-settlement / security / cross-server / shared-infra changes and on the final tree before chapter acceptance; reuse full-run evidence for unchanged code; never weaken tests. Lune perf investigation in lane `perf-0.47`.
- Resource rule (founder 2026-12-04): up to 4 agents; parallel Lune runs allowed, each to its own `$TC/lune_<lane>.log`; check a log is non-empty before trusting it.
- G CLOSED IN CODE (2026-12-04 late): dual `e02e7f2` (save **v32**, Lune 1753/1753), perf harness `d498cd8` (`--jobs N`, `--timing`; serial 575 s -> 209 s), commissions `7b695bd` (OB-F-50/51, FA-0.47-15 repeatable chip salvage, Lune 1820/1820), G catalogue audit `7bc3bf1` (1333 rows, 0 unmapped). Features.Version 38.
- H merged: onboarding `94f5287` (OB-H-10..21, Lune 1771/1771), social `c3f0917` (Social047, OB-H-30..36, Lune 1803/1803 --jobs 4).
- H running (base noted per lane): H-obligations `obligations-0.47H` (base e02e7f2; save **v33**, OB-G-24/26/46/50/52/63/65, OB-H-01/02, DEFAULTS_AUDIT), H-acceptance `acceptance-0.47H` (base d498cd8; 484 SP tests crosswalk, OB-H-100..149), H-integrity `integrity-0.47H` (base d498cd8; migrations v20->latest, remote abuse, gates, OB-H-150..199). Briefs in the session scratchpad (`brief_H_*.md`).
- Next: Studio G-BENCH-1 part 3 + H benches while lanes run; merge each lane (full suite --jobs 4 for save/security merges); then H catalogue audit; final serial full suite; founder report.
- Merge-time full suites now use `lune run tests/run --jobs 4` (same tests, one process per spec); the final acceptance tree also gets a serial run.

## Chapter status
| Ch | Status | Notes |
|---|---|---|
| A | LOCAL BENCHMARK DONE; independent review pending (founder/reviewer) | engine for 66 new spells (A-BENCH-1); School Starter + public study, save v28 (A-BENCH-2); FA-0.47-01 learning/custody (A-BENCH-3); remaining seven spells (A-BENCH-4); utility magic + fixtures (A-BENCH-5); evidence JSON `evidence/evidence_047.json` |
| B | LOCAL BENCHMARK DONE; independent review pending | B-1 Research tome sources (B-BENCH-1); routes + modifiers, deep expeditions, 40 trails, kit templates, socket reconciliation + 120 district pools + acquisition registry (B-BENCH-2, fixes pinned by `BenchFixes047B`); docs `B/ROUTES.md`, `B/DEEP.md`, `B/LOOT.md`, `B/SOCKETS.md`. New flags (default off): ExtractionRoutes, ExpeditionModifiers, DeepExpeditions, TreasureTrails |
| C | LOCAL BENCHMARK DONE (C-BENCH-1); independent review pending | C01 items (`C/ITEMS.md`: 431 catalogue templates, pool binding, 280 seams), C02 gear (`C/GEAR.md`: runestones, fixed traits + bounded reroll, cursed equipment, masterwork projects; flag GearProgression), C03-C05 economy (`C/ECONOMY.md`: appraiser, rare flex, announcement privacy, boss pool interfaces, vendor stock, quiet-server model, commercial gating; flags RareProvenance, EconomyVendors), seams (`C/SEAMS.md`: cursed gear + vendor item + runestone sources). Tests `Items047`, `Gear047`, `Economy047`, `Seams047C` |
| D | LOCAL BENCHMARK DONE (D-BENCH-1); independent review pending | D01 NPCs (`D/NPCS.md`, flag NpcRoster047: 79 roster NPCs, anchors, rapport, rumors, essential Tavern staff), D02 quests (`D/QUESTS.md`, Quests047: 180 quests, branch law, DistrictQuestService), D03 exploration (`D/EXPLORE.md`, Exploration047: 102 sites, 409 sockets, 44 secrets, rites, lineage), D04 factions (`D/FACTIONS.md`, Factions047: Scholars, Explorers, regional standing), seams pass (`D/SEAMS.md`). Tests `Npcs047`, `Quests047`, `Explore047`, `Factions047`, `Seams047D` |
| E | LOCAL BENCHMARK DONE (E-BENCH-1, closure + catalogue audit 1098 records); independent review pending | E01 enemies (`E/ENEMIES.md`, flag Enemies047: 32 behavior-family enemies, rare variants, Bestiary journal), E02 bosses (`E/BOSSES.md`, Bosses047: 8 new permanent bosses, challenges, signature pools, summons, wandering), E03 events (`E/EVENTS.md`, WorldEvents047: 40 district events + 12 chains), E03b caravans + hazards (`E/CARAVANS_HAZARDS.md`, Caravans047, NaturalHazards047), seams pass (`E/SEAMS.md`: event lifecycle wiring, wildlife, boss Bestiary + inherited challenges, quest boss branches, item sources). Tests `Enemies047`, `Bosses047`, `Events047`, `Caravans047`, `Seams047E` |
| F | IMPLEMENTED + F-BENCH-1/2; FA-0.47-11/12 applied; acceptance pending (founder) | items, housing, recipes (169 + 28 forges), research, professions (save v30), catalogue audit 1330 records |
| G | IN PROGRESS | collections, endgame, mastery (v31, FA-0.47-13), identity merged; dual (v32) + seams running |
| H | not started | |

## Chapter A decisions (autonomous design, [DEFAULT] 0.47)
- Runtime tuning of the 62 inherited spells is kept (A03); new spells use catalogue numbers adapted to the engine.
- Marks are statuses with a source: Shadow `Mark` (existing), Fire `Coalbrand`, Light `Radiance`. Generic consumption by element is on the status (`consumedBy`); spell-specific consumption via `consumeMark`.
- Shaped telegraphs: `Shared/Util/SpellPatterns` (Circle/Ring/Sector/Line, rotating spokes, alternating lanes), same geometry on server hits and client markers.
- Timed beams with their own tick interval land the final partial tick; healing threads fall back to the caster; one cast's ground patches share one cap.
- School Starter (`Config/SchoolStudy`): chosen once at the Tavern School Archive; the free kit's spell follows the school (Frost swaps the two legacy starters); never choosing = 0.46 kit. No extra tome, slot or repeatable grant.
- Public school study: Research spells without a house; needs school knowledge, lesson level 1/10/35/60, extraction proof of the tier (T2+); 1.25x gold, 1.5x time of home research, same materials; one at a time; first tome by receipt `Study:<id>`.
- FA-0.47-01: learning = studying (consuming) a secured stash tome, or research / public study / starter. Automatic learning on equip/extraction removed (prior knowledge kept). Studied spells open their home-shop offer.
- GDE-G02 noncombat utility: six tier 1 Buy spells (`mode = "Fixture"`, Fire/Arcane/Shadow/Earth/Light/Storm) work only on tagged `MagicFixture` parts (`Config/Fixtures`, `Shared/Util/FixtureRules`, `FixtureService`). They are outside the SP01 combat parity (126 ordinary + 6 utility + 2 issued = 134). A Ghost may cast them even with `CrimePolicy` off (they never create a crime, touch a player or change an inventory). Rune lore = permanent unlock `Rune_<id>` (once). Conductors charge 120 s, recharge 240-360 s after settling, start charged. Hollowmere placements: 4 swamp-path lanterns, mill weight puzzle (hidden public Smuggler's Lockbox), 2 survey stones, mill footbridge (3 mends), 6 runes, Witch's Hut conductor + barrier alcove (public Witch's Shelf).

## Chapter B decisions (autonomous design, [DEFAULT] 0.47)
- Research tomes: scholarly containers give the region's tier, secure/high-risk containers the next tier (LootRoll `minTier` band); ≤6 % per search.
- Deep route risk = the owner's life: its hazard reaches an opted-in Ghost (`provoked`), and any death of the owner loses the uncashed credit (the run itself follows the accepted death rules).
- Authored trail stashes lie in public ground (legal for Ghosts); the 0.46 random hunt keeps its rule.
- Anomaly hazard pads follow the accepted environment rule (hurt Red/Watch, never Ghosts).
- Fixture (utility) spells may be cast by Ghosts; they never commit crimes (private fixtures need existing loot eligibility).

## Chapter C decisions (autonomous design, [DEFAULT] 0.47)
- Catalogue: only candidates a live system names get templates (pools, sources, kits, cursed entries); ids are the bible ids; gear binds the closest existing trait of the same slot and the same or a lower tier, else plain; valuables have no theme and stay in the inherited value band; materials become a base material at home.
- `sourcePending` = no live source: not a Grimoire entry. The chapter that makes a source live clears it and bumps the Grimoire chapter version (C seams: Armory v2/64, Arcana v4/160).
- District pool items: one extra weighted pick at 12 % per pooled search; pools roll only at D sockets.
- Gear: primary trait fixed, secondaries rerolled within the rarity budget in one transaction; one runestone socket per item, same tier only, +1 gear score; mana-cost / cooldown floors 0.70; Ghost Lantern = 25-stud container sense, Nightshade = -15 % noise (never Ghost time).
- Cursed gear: disclosed on the first equip request (second accepts), always removable, purified lawfully (gold + 3 Essence + 3 Bone, Tavern or Cauldron Hut, same UID). Source: 2 % CursedGear extra in sarcophagi and cauldrons at the region's exact tier, GearProgression flag (no RNG draw while off).
- Runestones: Workshop recipes from Gem + Essence; 2 % Runestone extra in safes and vault safes at the region's tier, same flag.
- Economy: appraisal is a pure gold sink (10 + 5 % of value, max 250); rare flex shows only in hubs; announcement privacy pref (Name / Anonymous / Off); vendor sidegrades cost more than crafting; shops never sell valuables; Bonding Lacquer sold in the Tavern at the bible 44 g until its site NPC exists.
- Mutation rule not built (breaks the secondary budget / provenance / jackpot-draw invariants); boss pools are interfaces for E.

## Chapter E decisions (autonomous design, [DEFAULT] 0.47)
- Enemies: attack shapes per enemy and family numbers (guardian front 0.6x, skirmisher retreat 14, ambusher reveal 12, pack of 3 / alone 0.75x, Exposed 1.5x, per-attack cap 2x); elite chance 8 % (Warded 0.25x / open 4 s, Resonant pulse, Ancient slower but harder, Roving turns 60°); observe radius 45; rare variants roll `HouseChest`.
- Bosses: stand-in Guards bodies; hazard damage = bible base_damage; protected until each phase's mechanic is solved, exposed 20 s; weak point 6 % HP; respawn 1800 s; arena radius 60, wipe 40 s; the Mythical "Perfect Echo" stays out of the roll (jackpot only); summon clue = a district secret else a regional one; wandering stops 240 s.
- Events: verb per phase from the objective's first keyword (event kind forced on its work phase); solo counts per verb, +1 per 2 more players, max 2x; aftermath success 600 s / failure 300 s (bible); empty server fails after 90 s; reward = one district-pool roll per eligible contributor (success only); a chain opens once both predecessors resolved, a phase whose predecessor failed needs +1 target.
- Caravans / hazards: dwell 60 s, legs 30 s, 4 units per player per trip, derived vendor price 2.2 x goldPerMaterial x tier; hazards rest 8 s between pulses, never hurt or slow Ghosts, exit / spawn clearance radius + 24.
- Seams: a departure starts its escort chain only if the chain is ready, until the wagon's last stop (else no escort event); wandering rolls on the eligible chain's start; wildlife homes beside the habitat site door, rare 5 %, observation range 40; the warning phase of an inherited boss counts for the challenge when the player stood in the arena for every lane unhit; inherited bosses grant their bible challenge title (catalogue audit; was: no title).

## Chapter E open seams
Every open E seam is a row in [`OBLIGATIONS.md`](OBLIGATIONS.md): OB-E-01 / 03 / 07 / 09 (authored sites for hazards, enemy habitats, event phases, boss arenas; integration pass), OB-E-13 (18 wildlife habitat sites), OB-E-14 (defense phases draw their named enemy), OB-F-01 (9 caravan materials). Lane notes list the remaining non-blocking follow-ups (art, calibration 0.65, multi-client checks for H).

## Chapter D decisions (autonomous design, [DEFAULT] 0.47)
- NPCs: the 79 new bible NPCs keep their bible ids; anchors derive from real catalog anchors of the district until a part carries the id (explored sites now do); essential Tavern staff stand at their station 24 h; rapport tiers from saved facts only.
- Quests: 220 catalog quests preserved exactly; 180 new quests on the same save records; branch law (legal permit vs criminal sealed archive, same proof and receipt, a legal branch always remains); one `quest047:<id>` receipt per quest; finales squad-creditable.
- Giver = the bible roster NPC while on duty in the map (NpcRoster047); the district public intake desk only when the NPC is absent / resting or the roster is off. The journal waypoint returns to the giver.
- Exploration: greybox sites in fixed placements (no generator, no micro-dungeons); secrets once per account (`discovery:<id>` + durable claim); `ExploreRules.discovered` is the one discovery predicate (finale gates, rumors).
- Quest props stand in the explored site's anchor frame (first clear spot around the site; archive beside the props where needed); else the D02 ring around the district route anchor.
- Factions: Merchants alias, Scholars + Explorers + 4 regional standings, cosmetic titles only, nothing gated; quest rewards credit regional (+2 / +5, chronicle +5) and Scholar / Explorer (+10) standing inside the quest receipt claim.

## Chapter D open seams
| Seam | Owner |
|---|---|
| ~~Finales S.D06.4 / M.D06.4 (and chronicles Region.S.2 / Region.M.2): gate secrets not explored~~ Closed by 0.47 E OB-D-01: all 40 districts explored, the 8 gated finales are offered once their secret is found (`Seams047D`) | done |
| ~~138 site briefs + 558 planned sockets, 56 secrets, 23 rites outside the 17 batch districts~~ Closed by E SITES + OB-D-01 (`OBLIGATIONS.md`); 40 neighborhood briefs remain OB-F-02 | F-G |
| 27 finale branches name enemies with no runtime type; 32 wildlife NPCs | E (closed in the E seams pass: OB-E-04, OB-E-05) |
| Finale furniture rewards (40), title rewards (16), `GDE.Flex.*` secret artifacts | F / G / C |
| Faction discounts / sidegrade offers; site work verbs as NPC interactions; per-quarter commission desks | D vendors / E |
| Route waypoint pads not collision-checked; rooftop traversal; dusk / midnight clue windows | H / E |
| Studio benchmark of the merged chapter (`D/SEAMS.md` script + each lane's script), multi-client squad credit | parent / H |

## Chapter C open seams
| Seam | Owner |
|---|---|
| Studio benchmark of C (scripts in `C/ITEMS.md`, `C/GEAR.md`, `C/ECONOMY.md`, `C/SEAMS.md`) | parent / H |
| District pool sockets go live: clear `sourcePending` on their items, bump Grimoire versions | D |
| Acquisition triggers (24 Cache, 11 Secret, 26 Gather, 9 Commission); vendor site NPCs (move the Tavern stand-in offer) | D / G |
| Vendor items still missing: Harbor Signal Chalk, Cargo Inspection Lens, Anchor Alignment Plumb (D), Thermal Witness Strip (F), Arrival Ring disc (a valuable: souvenir rule, C / H) | D / F / C |
| Brooms as items (19), Mythical / Divine flex (48), appraisal lenses (7), Rare-pool anomaly cache | C follow-up / E |
| Distinct candidate traits for catalogue gear (most are plain), the 104 specialist revisions, projects 03 / 06-12 | C follow-up / H |
| Boss item pools + `BossJackpot` wiring; boss-material project steps | E |
| Furniture (136), named materials (26), recipes (`GDE.Recipe.*`, incl. craft-only cursed gear), runestone reagents, restoration mastery | F |
| Mutation rule | C, calibration 0.65 |
| Numeric calibration (fees, prices, rates, quiet-server target) | 0.65 |

## Chapter B open seams
| Seam | Owner |
|---|---|
| 611 district-pool items, 80 acquisition-source items, deep/trail unique reward pools, kit `GDE.Item` items | C (pool / source / kit items: a template or a recorded seam, `C/ITEMS.md`) |
| 967 planned sockets placed physically; GDE.Event stage scenes; escort mechanics | D |
| 79 pending acquisition triggers; AcquisitionRoll receipt budget | D/C/E |
| Secret route with clue in a live event window; anomaly weather with LivingWorld; night/day trail clue; patrol chase of a Red player; multi-client + published schedule agreement | H |

## Open seams (declared in A, closed later)
| Seam | Owner | What closes it |
|---|---|---|
| `ResearchTome` further sources: bosses, world events, secrets, authored hunts | D/E/F | base sources closed in B-1 (containers + elites rolling VaultSafe/BuriedTreasure) |
| Multi-player spell checks (Prism Seal/Constellation wards, Hoarfrost attacker slow, Cyclone haste, Searing Halo, Purity Wave on a squadmate, False Footsteps noise) | H | multi-client Studio run |
| `SpellCrossing` / `GlyphAnchor` anchors placed in regions | D | authored placements + traversal |
| School Archive station in a hand-built Tavern (placeholder builder has it) | D/H | station placed in the real Tavern |
| Tutorial step: choose your school | H | TutorialService step |
| 21 crafted-tome recipes (`SP.Recipe.<id>`) | F | crafting recipes granting physical tomes |
| Mastery behaviour branches | G | Progression mastery unlock + persistence |
| SP04 school journeys end to end (T2–T4 sites) | B/D/H | region sites + final playthrough |
