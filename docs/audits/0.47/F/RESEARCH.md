# 0.47 Chapter F, lane F-research (wave 2)

Branch `feature/0.47F-research` (base `909c52f`). Status levels follow FA-0.47-03: everything here is **IMPLEMENTED** (code + Lune tests); nothing is RUNTIME_VERIFIED. The Studio script at the end is for the parent's runtime pass. Tests: `tests/Research047F.spec.luau` (22). **No save change**: research keeps `Research.Done` / `Active` / `Queue`; effects use `Grimoire`, `Unlocks` and `Receipts` through their owners. **No new feature flag**: research is neighborhood behaviour, not a live-expedition system (same reasoning as the housing lane). **No new remote**: the reading room fires `RequestStartResearch`.

## 1. Catalogue (bible F04 `Research_100`, `Research_Lore_Entries`)

The generator `tools/audit/research047.py` reads the bible (JSON only) and writes `Config/Research047` plus the test fixture `tests/fixtures/Research047F.json`.

- **27 canonical research projects: unchanged.** Ids, order, tiers, gold, inputs, durations and unlocks are pinned against the 27 bible `legacy_reference` rows. They get no access tag (home Library only, as in 0.46), no experiment and no Laboratory gate.
- **73 new rows → 68 built.** Each row has:
  - its exact bible id `GDE.Research.NNN` and name;
  - `minHouseTier` = bible `facility_tier`, `gold` = `gold_fee_candidate`, `seconds` = `duration_seconds`;
  - `valuables` = the bible inputs (stash items by template);
  - `unlock` = the bible `unlock` (kind + target);
  - `region`, `district`, `site`, and the field `observation`.
  
  `Config/Research` appends them after every inherited row. ResearchService therefore runs them with the 0.46 job model: gold and inputs are paid at start in one `Transact`, research runs in real time, completes offline, uses the queues (1 / +1 at level 25 / +1 mock entitlement), and the Archmage Club speed-up applies.
- **5 rows are not built (FA-0.47-09).** Their only effect is the knowledge of a fishing-bait recipe: `GDE.Research.006 / 011 / 016 / 030 / 033`. They are listed in `Config/Research047.Blocked` and in **OB-F-41** (ACCEPTED_BLOCKED). There is no substitute unlock.
- **Unlock kinds.** The bible has 36 / 25 / 12 rows; 31 / 25 / 12 are built. The effects are in `Shared/Util/ResearchKnowledge`:

| Kind | Runtime record | Owner API |
|---|---|---|
| `recipe_knowledge` (31) | the id in `Research.Done`. The recipe lane gates its recipes on `table.find(data.Research.Done, "GDE.Research.NNN")` | ResearchService |
| `grimoire_entry`: a Path oath (12) | Chronicles `Quest:GDE.Quest.Path.<Path>` is **Discovered**; completing the oath catalogues it (`GrimoireRules.derive`) | ProgressionService:DiscoverEntry |
| `grimoire_entry`: a lore entry (13) | Chronicles `Lore:GDE.Lore.*` is **Catalogued**, plus the readable page unlock `Lore_GDE.Lore.*` (the house lore shelf counts it; the Lorekeeper title still needs the 20 numbered pages) | ProgressionService:CatalogueEntries, UnlockService:Grant |
| `clue_index` (12) | Atlas `Place:GDE.Secret.*` is **Discovered**. Its Grimoire page shows the clue and the district (`GrimoireDetails`). Nothing is solved, claimed or granted: `ExploreRules.discovered` stays false | ProgressionService:DiscoverEntry |

- **Grimoire Chronicles v2.** The chapter goes from 12 to 37 entries: + 12 Path oath quests + 13 research lore entries. `GrimoireDetails` adds pages for Quests047 oath quests (bible title, offer, giver, reward) and for lore entries (title; the text once catalogued). Milestones paid at v1 stay paid (versioned denominator, M9.8).
- **Lore (13 `Research_Lore_Entries`).** They are in `Config/Research047.Lore`. Each is granted when its `source` research finishes: GDE.Research.061-073 → GDE.Lore.*.61-73. The text is readable on its Chronicles page, and the Library window shows "lore: <title>" on the finished row.

## 2. Experiment: a real prerequisite, never a bare click

`ResearchKnowledge.prerequisite` is checked before anything is paid:
- **Specimen inputs** in the stash (paid at start).
- **Field observation:** the project's district must be recorded in the Atlas (`Progress.Atlas[district]`). Only `AchievementService:Discover` writes it, when the player uses that district's record stone (in front of `GDE.Site.<district>.2`, Util/ExploreWorld; flags Achievements + AuthoredWorld) [DEFAULT]. Refusal: `Research.NeedsObservation` (names the district and the record-stone site).
- **Clue studies** only while the secret is unsolved (`ExploreRules.discovered`). Refusal: `Research.ClueSolved`.
- **Tier 3-4 projects are Laboratory experiments:** `PropertyRooms.laboratoryAllows(data, tier)`, i.e. the home Laboratory room (house tier ≥ 3 + Arcane Library) and facility tier ≥ the research tier. Refusal: `Research.NeedsLaboratory`. This applies only to 0.47 projects; inherited research is unchanged.
- The windows show the reason a project waits as server text (`ResearchService:Describe().waiting`).

## 3. Public research (founder FA-0.47-10, OB-F-30)

- **Access classes.** `access = "public"` + `publicStation = SP.Public.<region>.Research` for tier ≤ 2 (32 projects). Tier 3-4 is `home` (36 projects). Nothing is `mandatory`: no quest, admission or tutorial needs a research output.
  - Per hub: H desk 11 projects (tier 1), S desk 21 (tier 2).
  - The M and A desks serve none: every Moonspire / Astral project is tier 3-4 and home-only. Their windows say "This desk serves no public research."
- **Routes in ResearchService.**
  - The **home route** comes first: own Arcane Library, facility tier, and the Laboratory for tier 3-4.
  - Only if the home route refuses does a public project try its **reading room**, through `Util/PublicStations.blocked` with kind `Research`:
    - in that hub;
    - at the hub's relocation level gate;
    - within reach of the desk anchor;
    - no house, plot or building needed.
  - **One slot, no queue:** a public start uses the research slot only when no research is running or queued (`researchBlocked(..., 1)`; refusal `Research.PublicSlotBusy`). Price and time are the same as at home (the bible: "same eligibility and pricing").
  - **Refusal shown:** a home-exclusive project (tier 3-4, or inherited) is never served at a desk, and the player sees the home refusal. In the desk's own hub, the public refusal is shown when it is the useful answer (too far, level gate).
- **Reading room desk.**
  - The Reading room booth (`GDE.Site.<R>.HOME.4`) is now station `PublicResearch`; it was the home `Library` window. Its window is `Controllers/Neighborhood/ReadingRoomController`. It lists only the projects that desk serves (`ResearchKnowledge.served`) and shows the slot state.
  - Changed to match: `Config/HomeSites047`, `Util/HomeSites`, `tools/audit/sites047_reconcile.py` and `E/SITES.md`.

## 4. Settlement: one persistent knowledge receipt

- **On completion** (online tick, or on load for research that finished offline), ResearchService claims `research:<id>` (kind `Research`, `ReceiptService:Claim`). Inside the claim it applies the effect through the owners.
- **Retry.** A refused claim leaves the effect missing. `settleMissing` retries it on every check, until `ResearchKnowledge.applied` is true.
- **No double grant.** A duplicate never grants again: every effect is an upgrade-only fact, and the notification is sent only on the finishing tick.
- **Ascension** preserves Grimoire, Unlocks and Receipts. Research is in neither the reset nor the preserve list (as before: kept).

## 5. School projects (bible "57 school projects")

The 57 rows of `0.47A Data/New_Spell_Research_57.json` are the existing Chapter A spell research rows: all 57 ids are in `Config/Research`, with home research plus public school study at the Tavern School Archive. They are mapped; nothing new was invented.

**OPEN point, OB-F-42:** Archive study serves tier 3-4 spells without property. FA-0.47-10 makes tier 3-4 research home-exclusive. The parent or the founder must decide: restrict the Archive, or record an exception.

## 6. Bible id → runtime (68 built rows)

| Research | Name | Tier | Access | Inputs | Gold / time | Unlock -> runtime effect |

|---|---|---|---|---|---|---|

| `GDE.Research.001` | Study: Quaymark Repair Paste | 2 | public | 4x `GDE.Item.BondingLacquer` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.002`: Research.Done (recipe lane gate) |

| `GDE.Research.002` | Study: Courtscribe Warmth Elixir | 3 | home | 5x `GDE.Material.0040` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.003`: Research.Done (recipe lane gate) |

| `GDE.Research.003` | Study: Ringward Appraisal Lens | 4 | home | 6x `GDE.Item.ThresholdGlass` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.004`: Research.Done (recipe lane gate) |

| `GDE.Research.004` | Study: Canalweft Survey Chalk | 2 | public | 4x `GDE.Item.CanalPearlSilt` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.006`: Research.Done (recipe lane gate) |

| `GDE.Research.005` | Study: Quietquill Mending Tonic | 3 | home | 5x `GDE.Item.QuietstackParchment` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.007`: Research.Done (recipe lane gate) |

| `GDE.Research.007` | Study: Bondwake Warmth Elixir | 2 | public | 4x `GDE.Material.0047` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.010`: Research.Done (recipe lane gate) |

| `GDE.Research.008` | Study: Frostglass Appraisal Lens | 3 | home | 5x `GDE.Item.CryostaticSalt`, 1x `GDE.Item.ThermalWitnessStrip` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.011`: Research.Done (recipe lane gate) |

| `GDE.Research.009` | Study: Starbloom Focus Draught | 4 | home | 6x `GDE.Item.SuspendedGardenNectar` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.012`: Research.Done (recipe lane gate) |

| `GDE.Research.010` | Study: Mintward Mending Tonic | 2 | public | 4x `GDE.Item.TreasurySilverFilings` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.014`: Research.Done (recipe lane gate) |

| `GDE.Research.012` | Study: Mirrorway Clarity Tea | 4 | home | 6x `GDE.Item.CausewayMirrorSliver` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.016`: Research.Done (recipe lane gate) |

| `GDE.Research.013` | Study: Bridgegleam Appraisal Lens | 2 | public | 4x `GDE.Item.StormwickThread` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.018`: Research.Done (recipe lane gate) |

| `GDE.Research.014` | Study: Starwatch Focus Draught | 3 | home | 5x `GDE.Item.ObservatoryLensDust` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.019`: Research.Done (recipe lane gate) |

| `GDE.Research.015` | Study: Anchorforge Repair Paste | 4 | home | 6x `GDE.Item.AnchorFoundrySlag` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.020`: Research.Done (recipe lane gate) |

| `GDE.Research.017` | Study: Cloisterink Clarity Tea | 3 | home | 5x `GDE.Material.0060` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.023`: Research.Done (recipe lane gate) |

| `GDE.Research.018` | Study: Crownwalk Survey Chalk | 4 | home | 6x `GDE.Material.0061` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.024`: Research.Done (recipe lane gate) |

| `GDE.Research.019` | Study: Lowwater Focus Draught | 2 | public | 4x `GDE.Item.LowwaterLumenMoss` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.026`: Research.Done (recipe lane gate) |

| `GDE.Research.020` | Study: Erratamark Repair Paste | 3 | home | 5x `GDE.Item.ArchiveNullInk` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.027`: Research.Done (recipe lane gate) |

| `GDE.Research.021` | Study: Crownfolio Warmth Elixir | 4 | home | 6x `GDE.Item.CrownArchiveMemoryFoil` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.028`: Research.Done (recipe lane gate) |

| `GDE.Research.022` | Study: Basinwatch Clarity Tea | 2 | public | 4x `GDE.Material.0067` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.030`: Research.Done (recipe lane gate) |

| `GDE.Research.023` | Study: Northseal Survey Chalk | 3 | home | 5x `GDE.Material.0068` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.031`: Research.Done (recipe lane gate) |

| `GDE.Research.024` | Study: Horizonward Mending Tonic | 4 | home | 6x `GDE.Item.HorizonLockResonatorChip` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.032`: Research.Done (recipe lane gate) |

| `GDE.Research.025` | Study: Dockforge Repair Paste | 2 | public | 4x `GDE.Item.DryDockAnchorScale` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.034`: Research.Done (recipe lane gate) |

| `GDE.Research.026` | Study: Screeshard Warmth Elixir | 3 | home | 5x `GDE.Item.ScreeStarshard` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.035`: Research.Done (recipe lane gate) |

| `GDE.Research.027` | Study: Farrelic Appraisal Lens | 4 | home | 6x `GDE.Material.0073` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.036`: Research.Done (recipe lane gate) |

| `GDE.Research.028` | Study: Breakwatch Survey Chalk | 2 | public | 4x `GDE.Item.BreakwaterStormOre` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.038`: Research.Done (recipe lane gate) |

| `GDE.Research.029` | Study: Relayrime Mending Tonic | 3 | home | 5x `GDE.Item.SnowlineRelayCeramic` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.039`: Research.Done (recipe lane gate) |

| `GDE.Research.031` | Study: Quaymark Survey Chalk | 2 | public | 4x `GDE.Item.BondingLacquer` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.042`: Research.Done (recipe lane gate) |

| `GDE.Research.032` | Study: Courtscribe Mending Tonic | 3 | home | 5x `GDE.Material.0040` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.043`: Research.Done (recipe lane gate) |

| `GDE.Research.034` | Study: Canalweft Warmth Elixir | 2 | public | 4x `GDE.Item.CanalPearlSilt` | 450 g / 15 min | recipe_knowledge: `GDE.Recipe.046`: Research.Done (recipe lane gate) |

| `GDE.Research.035` | Study: Quietquill Appraisal Lens | 3 | home | 5x `GDE.Item.QuietstackParchment` | 1500 g / 30 min | recipe_knowledge: `GDE.Recipe.047`: Research.Done (recipe lane gate) |

| `GDE.Research.036` | Study: Petitiongold Focus Draught | 4 | home | 6x `GDE.Material.0045` | 4200 g / 60 min | recipe_knowledge: `GDE.Recipe.048`: Research.Done (recipe lane gate) |

| `GDE.Research.037` | Pyromancer Field Notes | 1 | public | 3x `GDE.Material.0074` | 120 g / 5 min | grimoire_entry: `Quest:GDE.Quest.Path.Pyromancer` Discovered (Chronicles) |

| `GDE.Research.038` | Cryomancer Field Notes | 2 | public | 4x `GDE.Item.BreakwaterStormOre` | 450 g / 15 min | grimoire_entry: `Quest:GDE.Quest.Path.Cryomancer` Discovered (Chronicles) |

| `GDE.Research.039` | Stormcaller Field Notes | 3 | home | 5x `GDE.Item.SnowlineRelayCeramic` | 1500 g / 30 min | grimoire_entry: `Quest:GDE.Quest.Path.Stormcaller` Discovered (Chronicles) |

| `GDE.Research.040` | Arcanist Field Notes | 4 | home | 6x `GDE.Item.LastAnchorageVoidglass` | 4200 g / 60 min | grimoire_entry: `Quest:GDE.Quest.Path.Arcanist` Discovered (Chronicles) |

| `GDE.Research.041` | Nightweaver Field Notes | 1 | public | 3x `GDE.Item.FloodlineReedFiber` | 120 g / 5 min | grimoire_entry: `Quest:GDE.Quest.Path.Nightweaver` Discovered (Chronicles) |

| `GDE.Research.042` | Geomancer Field Notes | 2 | public | 4x `GDE.Item.BondingLacquer` | 450 g / 15 min | grimoire_entry: `Quest:GDE.Quest.Path.Geomancer` Discovered (Chronicles) |

| `GDE.Research.043` | Lifebinder Field Notes | 3 | home | 5x `GDE.Material.0040` | 1500 g / 30 min | grimoire_entry: `Quest:GDE.Quest.Path.Lifebinder` Discovered (Chronicles) |

| `GDE.Research.044` | Luminary Field Notes | 4 | home | 6x `GDE.Item.ThresholdGlass` | 4200 g / 60 min | grimoire_entry: `Quest:GDE.Quest.Path.Luminary` Discovered (Chronicles) |

| `GDE.Research.045` | Trickster Field Notes | 1 | public | 3x `GDE.Material.0042` | 120 g / 5 min | grimoire_entry: `Quest:GDE.Quest.Path.Trickster` Discovered (Chronicles) |

| `GDE.Research.046` | Wayfarer Field Notes | 2 | public | 4x `GDE.Item.CanalPearlSilt` | 450 g / 15 min | grimoire_entry: `Quest:GDE.Quest.Path.Wayfarer` Discovered (Chronicles) |

| `GDE.Research.047` | Spellwarden Field Notes | 3 | home | 5x `GDE.Item.QuietstackParchment` | 1500 g / 30 min | grimoire_entry: `Quest:GDE.Quest.Path.Spellwarden` Discovered (Chronicles) |

| `GDE.Research.048` | Battlemage Field Notes | 4 | home | 6x `GDE.Material.0045` | 4200 g / 60 min | grimoire_entry: `Quest:GDE.Quest.Path.Battlemage` Discovered (Chronicles) |

| `GDE.Research.049` | Market Hidden Record Archive Study | 1 | public | 3x `GDE.Item.FloodlineReedFiber` | 120 g / 5 min | clue_index: `Place:GDE.Secret.H.D01.1` Discovered (Atlas clue) |

| `GDE.Research.050` | Barleywake Weather Witness Archive Study | 1 | public | 3x `GDE.Item.AmberBarleyHusk` | 120 g / 5 min | clue_index: `Place:GDE.Secret.H.D03.3` Discovered (Atlas clue) |

| `GDE.Research.051` | Lamplark Upper Route Archive Study | 1 | public | 3x `GDE.Material.0058` | 120 g / 5 min | clue_index: `Place:GDE.Secret.H.D06.2` Discovered (Atlas clue) |

| `GDE.Research.052` | Brambleward Upper Route Archive Study | 1 | public | 3x `GDE.Item.BrambleResin` | 120 g / 5 min | clue_index: `Place:GDE.Secret.H.D09.2` Discovered (Atlas clue) |

| `GDE.Research.053` | Canalweft Hidden Record Archive Study | 2 | public | 4x `GDE.Item.CanalPearlSilt` | 450 g / 15 min | clue_index: `Place:GDE.Secret.S.D02.1` Discovered (Atlas clue) |

| `GDE.Research.054` | Bridgegleam Hidden Record Archive Study | 2 | public | 4x `GDE.Item.StormwickThread` | 450 g / 15 min | clue_index: `Place:GDE.Secret.S.D05.1` Discovered (Atlas clue) |

| `GDE.Research.055` | Lowwater Weather Witness Archive Study | 2 | public | 4x `GDE.Item.LowwaterLumenMoss` | 450 g / 15 min | clue_index: `Place:GDE.Secret.S.D07.3` Discovered (Atlas clue) |

| `GDE.Research.056` | Breakwatch Upper Route Archive Study | 2 | public | 4x `GDE.Item.BreakwaterStormOre` | 450 g / 15 min | clue_index: `Place:GDE.Secret.S.D10.2` Discovered (Atlas clue) |

| `GDE.Research.057` | Frostglass Upper Route Archive Study | 3 | home | 5x `GDE.Item.CryostaticSalt`, 1x `GDE.Item.ThermalWitnessStrip` | 1500 g / 30 min | clue_index: `Place:GDE.Secret.M.D03.2` Discovered (Atlas clue) |

| `GDE.Research.058` | Cloisterink Hidden Record Archive Study | 3 | home | 5x `GDE.Material.0060` | 1500 g / 30 min | clue_index: `Place:GDE.Secret.M.D06.1` Discovered (Atlas clue) |

| `GDE.Research.059` | Screeshard Hidden Record Archive Study | 3 | home | 5x `GDE.Item.ScreeStarshard` | 1500 g / 30 min | clue_index: `Place:GDE.Secret.M.D09.1` Discovered (Atlas clue) |

| `GDE.Research.060` | Ringward Weather Witness Archive Study | 4 | home | 6x `GDE.Item.ThresholdGlass` | 4200 g / 60 min | clue_index: `Place:GDE.Secret.A.D01.3` Discovered (Atlas clue) |

| `GDE.Research.061` | Lamplark Provenance Study | 1 | public | 3x `GDE.Material.0058` | 120 g / 5 min | grimoire_entry: `Lore:GDE.Lore.H.D06.61` Catalogued + `Lore_GDE.Lore.H.D06.61` |

| `GDE.Research.062` | Giltbloom Weather Survey | 2 | public | 4x `GDE.Material.0059` | 450 g / 15 min | grimoire_entry: `Lore:GDE.Lore.S.D06.62` Catalogued + `Lore_GDE.Lore.S.D06.62` |

| `GDE.Research.063` | Cloisterink Restoration Notes | 3 | home | 5x `GDE.Material.0060` | 1500 g / 30 min | grimoire_entry: `Lore:GDE.Lore.M.D06.63` Catalogued + `Lore_GDE.Lore.M.D06.63` |

| `GDE.Research.064` | Crownwalk Habitat Index | 4 | home | 6x `GDE.Material.0061` | 4200 g / 60 min | grimoire_entry: `Lore:GDE.Lore.A.D06.64` Catalogued + `Lore_GDE.Lore.A.D06.64` |

| `GDE.Research.065` | Waxwatch Provenance Study | 1 | public | 3x `GDE.Item.MemorialWax` | 120 g / 5 min | grimoire_entry: `Lore:GDE.Lore.H.D07.65` Catalogued + `Lore_GDE.Lore.H.D07.65` |

| `GDE.Research.066` | Lowwater Weather Survey | 2 | public | 4x `GDE.Item.LowwaterLumenMoss` | 450 g / 15 min | grimoire_entry: `Lore:GDE.Lore.S.D07.66` Catalogued + `Lore_GDE.Lore.S.D07.66` |

| `GDE.Research.067` | Erratamark Restoration Notes | 3 | home | 5x `GDE.Item.ArchiveNullInk` | 1500 g / 30 min | grimoire_entry: `Lore:GDE.Lore.M.D07.67` Catalogued + `Lore_GDE.Lore.M.D07.67` |

| `GDE.Research.068` | Crownfolio Habitat Index | 4 | home | 6x `GDE.Item.CrownArchiveMemoryFoil` | 4200 g / 60 min | grimoire_entry: `Lore:GDE.Lore.A.D07.68` Catalogued + `Lore_GDE.Lore.A.D07.68` |

| `GDE.Research.069` | Duskroot Provenance Study | 1 | public | 3x `GDE.Item.WeatheredBoneShard` | 120 g / 5 min | grimoire_entry: `Lore:GDE.Lore.H.D08.69` Catalogued + `Lore_GDE.Lore.H.D08.69` |

| `GDE.Research.070` | Basinwatch Weather Survey | 2 | public | 4x `GDE.Material.0067` | 450 g / 15 min | grimoire_entry: `Lore:GDE.Lore.S.D08.70` Catalogued + `Lore_GDE.Lore.S.D08.70` |

| `GDE.Research.071` | Northseal Restoration Notes | 3 | home | 5x `GDE.Material.0068` | 1500 g / 30 min | grimoire_entry: `Lore:GDE.Lore.M.D08.71` Catalogued + `Lore_GDE.Lore.M.D08.71` |

| `GDE.Research.072` | Horizonward Habitat Index | 4 | home | 6x `GDE.Item.HorizonLockResonatorChip` | 4200 g / 60 min | grimoire_entry: `Lore:GDE.Lore.A.D08.72` Catalogued + `Lore_GDE.Lore.A.D08.72` |

| `GDE.Research.073` | Brambleward Provenance Study | 1 | public | 3x `GDE.Item.BrambleResin` | 120 g / 5 min | grimoire_entry: `Lore:GDE.Lore.H.D09.73` Catalogued + `Lore_GDE.Lore.H.D09.73` |

Not built (FA-0.47-09, OB-F-41): `GDE.Research.006` (Recipe.008 → bait GDE.Utility.0019), `GDE.Research.011` (015 → 0026), `GDE.Research.016` (022 → 0033), `GDE.Research.030` (040 → 0051), `GDE.Research.033` (044 → 0055).

## [DEFAULT] (0.47 autonomous design)

- **Field observation proof:** the district Atlas record (the district record stone).
- **Thermal Witness Strip:** ×1 is an extra input of the two Cryostatic Salt studies (`GDE.Research.008`, `057`). This is its bible use: "record whether a research specimen kept its temperature band" (OB-F-24).
- **Grimoire states:**
  - Path oath research marks the entry Discovered; completing the oath catalogues it.
  - Lore research catalogues its entry.
  - A clue study marks the secret Discovered with its clue shown.
- **Chronicles chapter:** it holds the oath and lore entries.
- **Public price:** the same price and time as at home (the bible says so; Chapter A's 1.25x / 1.5x applies only to Archive spell study).
- **Bible candidate numbers:** fees, durations and quantities are kept unchanged.

## Obligation rows

| Row | Change |
|---|---|
| OB-F-30 | IMPLEMENTED (public research + Laboratory gate) |
| OB-F-24 | F-research part IMPLEMENTED (strip use); row stays OPEN for the 4 F-professions gather sources |
| OB-F-25 | F-research part IMPLEMENTED (research inputs by template); OPEN for recipes / sinks / restoration |
| OB-F-03 | research specimen use noted (row was already IMPLEMENTED) |
| OB-F-40 (new, OPEN) | 19 research inputs whose bible source is a pending acquisition source: 18 gather / site-work (F-professions), 1 commission (G) |
| OB-F-41 (new, ACCEPTED_BLOCKED FA-0.47-09) | the 5 bait-recipe research rows |
| OB-F-42 (new, OPEN) | Chapter A Archive study of tier 3-4 spells vs FA-0.47-10 |

## Studio test script (not run; Studio was not used in this lane)

1. **Setup.** Edit mode: Workspace `PlaceKind = "Neighborhood"`, `NeighborhoodId = "H.HOME"`, `FeatureProfile = "Gameplay"`, `StudioStartingLevel = 60`. Play with a fresh mock profile (no house).
2. **Reading room desk, no property.**
   - Walk to the site row (z ≈ 100), slot 4, READING ROOM DESK. The window lists the Hollowmere tier-1 projects (`GDE.Research.037, 041, 045, 049-052, 061, 065, 069, 073`).
   - Press **Study** on `GDE.Research.061`. Expect "Field observation needed: record H.D06 ..." and nothing paid.
3. **Field observation and inputs.** From a Server `execute_luau`:
   - `game.ServerStorage.DebugAtlasRecord:Fire(player, "H.D06")` (Studio hook, AchievementService:Discover);
   - `game.ServerStorage.DebugGrantItem:Fire(player, "GDE.Material.0058", 3)`.
   
   Press Study again. Expect: gold −120, the 3 soot taken, and the status line "Researching ... The desk takes no queue."
4. **No queue.** Prepare `GDE.Research.037` the same way (district `H.D10`, 3x `GDE.Material.0074`) and press Study. Expect "The reading room desk runs one project at a time..." and nothing paid.
5. **Home-only.** Fire `RequestStartResearch("ShadowBolt")` from a Client `execute_luau`. Expect "Build an Arcane Library first."
   - With `NeighborhoodId = "M.HOME"` and a tier-3 project (`GDE.Research.002`, district `M.D01`, 5x `GDE.Material.0040`): refused at the M desk (whose list is empty: every M project is tier 3-4).
6. **Completion and effects.** Set Workspace `DebugTimeOffset` to 400 (seconds; Util/Clock), or wait 5 minutes. Within 5 s, expect:
   - "Research complete: Study ...! Lore page added: Lamplark Provenance Study ...";
   - the Grimoire Chronicles shows the lore entry catalogued, with its text;
   - the house lore shelf counts it.
   
   Rejoin (or restart the server): no second message.
7. **Clue.** Do the same for `GDE.Research.049` (district `H.D01`, 3x `GDE.Item.FloodlineReedFiber`). On completion the Atlas page "Undiscovered secret" shows "Studied clue: A tiny loaf casts ...". The secret is not solved: no Atlas record, no reward.
8. **Laboratory at home.**
   - Buy a house with an Arcane Library. At house tier 2, a tier-3 project says "needs the Laboratory".
   - At house tier 3 with the Library, `GDE.Research.008` starts with 5x Cryostatic Salt (grant it in Studio; its live source is OB-F-24) + 1x Thermal Witness Strip, and both are taken.
