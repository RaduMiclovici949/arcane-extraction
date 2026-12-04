# 0.47 Chapter F, lane F-professions (wave 3)

> **Founder FA-0.47-11 (lane F-correction):** house ownership unlocks gardening and restoration. The public garden (HOME.5, `PublicGarden`, the 1 public slot) and the Maintenance court (HOME.9, `MaintenanceCourt`) are removed (OB-F-61). Gardening is the home Greenhouse only; stash restoration runs at the home Workshop for the profiles of the house's neighborhood region (same rules, fee, receipt and UID; `RestorationRules.workshopProfiles`, formerly `courtProfiles`). The sections below are corrected; design note `F/HOUSE_UNLOCK.md`.

Branch `feature/0.47F-professions` (base `1f2803c`). Status levels follow FA-0.47-03: everything here is **IMPLEMENTED** (code + Lune tests). Nothing is RUNTIME_VERIFIED: Studio was not used in this lane, and the Studio script at the end is for the parent's runtime pass. Tests: `tests/Professions047F.spec.luau` plus the v30 migration checks in `SaveData`, `Characterization`, `Foundation03`.

- **Flags** (new, `default = false`, in the Gameplay profile, `Features.Version` unchanged):
  - `Professions047`: profession ranks, desks, restoration, gardens.
  - `Gathering047`: gather nodes and work sources.
- **Save v30** (DataVersion 29 -> 30): `Professions = { Xp, Day, Daily, Done, Garden, Restored }`.
  - Owner: ProfessionService.
  - Migration: a write-if-absent step in `Util/SaveMigrations`.
  - Validation: `SaveGuard.REQUIRED_SINCE` and `RECORDS`.

## 1. Generator and catalogue

`tools/audit/professions047.py` reads only the bible JSON: F `Profession_Tracks_8`, `Gather_Nodes`, `Gardening_Profiles`, `Restoration_Profiles_40`, `Material_Service_Sinks`, `Fishing_16_New_Species`, and the 26 `work_or_gather` rows of B `Special_Acquisition_80`. It writes these files, keeping the bible ids:

| File | Records |
|---|---|
| `Config/Professions047` | 7 tracks: bible thresholds 0/80/240/600/1200/2400, bible reward text, `xp_rule` 20 per action and 100 per target per day. Fishing is in `Blocked`. |
| `Config/Gathering047` | 143 nodes `GDE.Gather.<d>.<slot>` and 26 work sources (keyed by the bible trigger `GDE.<d>.Work.3`). `LiveItems` feeds `Config/Items`. |
| `Config/Gardening047` | 6 profiles |
| `Config/Restoration047` | 40 profiles, plus the 2 OB-F-28 cache overlays (`Caches`, `CacheItems`) |
| `Config/MaterialSinks047` | 203 sinks; 32 of them are boss-material rows (FA-0.47-06) |
| `tests/fixtures/Professions047F.json` | bible facts for the tests |

`Config/Items/init` clears `sourcePending` for every item a node, work source or cache gives. The regenerated `Config/Recipes047F` has 196 of 197 outputs live; only `SP.Recipe.ThunderRelay` still waits (OB-F-50). Grimoire: Arcana v12/461, Artifacts v13/678, Armory v8/392.

## 2. Runtime

| Part | Where | Rules |
|---|---|---|
| Profession xp, ranks, titles | `Services/Common/ProfessionService`, pure `Shared/Util/ProfessionRules` | See below. |
| Gathering | `Services/Map/GatherService`, pure `Server/Util/GatherRules` | See below. |
| Material sinks | `Services/Map/ServiceDeskService`, pure `Server/Util/ServiceDeskRules` | See below. |
| Restoration | ServiceDeskService (site bench, carried items), `Services/Neighborhood/GardenService` (home Workshop, stash items, FA-0.47-11), pure `Shared/Util/RestorationRules` | See below. |
| OB-F-28 caches | `ServiceDeskService:SearchCache`, called by LootService | See below. |
| Gardening | GardenService + `Controllers/Neighborhood/GardenController`, pure `Shared/Util/GardenRules` | See below. |

**Profession xp, ranks, titles**
- XP comes only from a committed outcome, named by a unique action key. Each key credits once, and each `track:target` pays at most 100 per UTC day.
- Sources:

  | Source | Track |
  |---|---|
  | gather | Herbalism |
  | maintenance-task work source, restoration, sink | Restoration |
  | Cauldron consumable craft | Alchemy |
  | runestone recipe / socket | Runecrafting |
  | a `discovery:` receipt | Archaeology |
  | a `research:` receipt | Arcane Scholarship |
  | a garden harvest | Gardening |

- Rank 2 shows the gathered sample quality. Ranks 5 and 6 grant the titles `TitleProf<Track>Collector` / `Grandmaster`. Ranks 3 and 4 are OB-F-51.
- Ascension keeps the xp and clears crops that are still growing.

**Gathering**
- Where things stand:
  - Nodes stand in the `work` room of `GDE.Site.<d>.3`, a commission site.
  - Work sources stand in the `work` room of `GDE.Site.<d>.2`, a public site.
- Respawn: a node uses its bible `respawn_seconds`. A work source rests 300 s.
- Quality is seeded by the server for each spawn and stored as the condition code `c`.
- Hold time is 2.5 s × the gear stat `gatherTime` (Prompts hold kind `Gather`, OB-F-23).
- Access:
  - lawful with a district permit or an active district commission (`LootService:HasCommission`);
  - otherwise a Ghost confirms theft (`CrimeConsentService:Commit`);
  - the Watch is refused.
- Work conditions: dry weather (or the rack), ebb, weather or a district event, or a safe task.
- Each committed work instance writes the receipt `acqwork:<source>:<instance>`.

**Material sinks**
- An intake desk stands in the `service_gallery` of the `.2` site. The site NPC also serves while on duty.
- One `ReceiptService:Claim` (`sink:<id>:<day>`, Kind `MaterialSink`) takes the bag items (each UID is gone) and adds the regional reputation.
- After the claim, the bible xp is credited. Lawful: Ghosts and Red players may deliver; the Watch may not.

**Restoration**
- One condition grade per service, D -> W -> F, on the same UID.
- Cost: `inputQty` × input + a fee of max(bible fee, vendor gain + 1).
- One receipt per service: `<profile.receipt>:<uid>:<grade>`.
- Unidentified and bound items are refused.
- Stash items (FA-0.47-11): at the player's own Wand Workshop (`RequestGarden("Restore")` from the Workshop window's Restoration button lists them; `RequestRestore` settles), in reach of the `Workshop` station, only for the profiles whose region is the house's neighborhood region (`Restoration.NeedsWorkshop`, `Restoration.OtherRegion`).

**OB-F-28 caches**
- The piece appears at its socket once per committed restoration of that district (GDE.Restore.S.D09 / A.D03).
- The searcher must not already hold the piece.
- The answered service count is kept in `Professions.Restored["cache:<source>"]`.

**Gardening**
- The home Greenhouse (`Greenhouse` station) is the only place to garden (FA-0.47-11). It has `PropertyRooms.greenhouseSlots` = min(4, facility tier) slots once the room is open (house + Healing Herb Bed): a tier-1 house has 1 slot. A crop needs facility tier ≥ its seed tier; every profile is plantable at tier ≤ 4.
- The seed is an owned stash reagent.
- Growth runs on the server clock, offline too.
- A harvest gives min(harvest, cap) and empties the slot inside one receipt (`garden:<slot>:<plantedAt>`). A per-player lock prevents simultaneous harvests.

Remotes (`Shared/Net`): `ProfessionSnapshot`, `RequestProfessionSnapshot`, `ServiceDeskStock`, `RequestMaterialSink`, `RequestRestore`, `RequestGarden`. Client: `Controllers/Common/ServiceDeskController`, `GardenController`, and the menu tab Professions (`Util/MenuTabs.professions`). Neighborhood sites: HOME.5 and HOME.9 were removed by FA-0.47-11 (`sites047_reconcile`: 24 BUILT, 16 ACCEPTED_BLOCKED).

**Removed:** the OB-F-33 stand-in offers `GDE.Utility.0014` / `0017` in `Config/Shops`.

## 3. [DEFAULT] (0.47 autonomous design)

- **XP.** 20 per gather / craft / restoration / harvest; sinks pay their bible `xp`. A server cycle is a UTC day.
- **Gathering.**
  - Times: GatherSeconds 2.5, TaskSeconds 6, WorkRespawn 300 s, reach 10 / 12 studs, CombatWindow 5 s.
  - Quality weights: W 30 / F 55 / P 15.
  - Weather sets of the 5 weather sources: StormwickThread Thunderstorm; GlacierStairMica Clear; ScreeStarshard Aurora; SuspendedGardenNectar Clear, Aurora; LastAnchorageVoidglass Aurora, Fog. A district event also satisfies them.
  - Work-to-track mapping: a task is Restoration; anything else is Herbalism.
- **Restoration.** Grades D -> W -> F only; Pristine is a find, not a repair. Bound items are refused.
- **Ranks.** Title names "<Track> Collector" / "<Track> Grandmaster".
- **Gardening.**
  - The Greenhouse offers all 6 profiles (the bible's per-garden lists were for the removed public gardens).
  - A greenhouse slot above the current capacity keeps its crop until harvested.
- **Caches.** The "committed service" condition of the 2 caches means that district's restoration service.

## 4. Obligations

- **IMPLEMENTED:** OB-F-22, 23, 24, 25 (sinks + restoration part), 28, 29, 32, 33, 40 (the 18 gather inputs).
- **Updated:** OB-F-03, the fishing part.
- **New rows:**
  - OB-F-50: the Resonator Chip commission source, owner G.
  - OB-F-51: rank 3-4 service / commission rewards, owner G.
  - OB-F-52: the effect of sample quality, owner H calibration.
  - OB-F-53: the Fishing track + 16 species, ACCEPTED_BLOCKED (FA-0.47-09).

## Studio test script (not run; Studio was not used in this lane)

1. **Setup.**
   - In Edit mode, set the Workspace attributes `FeatureProfile = "Gameplay"` (or `Feature_Professions047 = true`, `Feature_Gathering047 = true`, plus the 0.47 world flags `AuthoredWorld`, `Exploration047`).
   - Set `PlaceKind = "Map"`, `MapId = "Map1"` (Hollowmere).
   - Play with a fresh mock profile.
2. **Gather a node.**
   1. Walk to the work room of `GDE.Site.H.D01.3` (folder `Workspace.Gathering`, part `GDE.Gather.H.D01.1`). The node's prompt reads "Gather" with a 2.5 s hold.
   2. As a Ghost without a permit, the first hold shows the theft confirmation. Confirm it: you turn Red and get the material in the bag, with a `c` code.
   3. The node turns translucent and comes back after 120 s with a new quality.
   4. Equip the Gatherer Brooch (`GDE.Equipment.0078`). The hold becomes 2.05 s (Player attribute `GatherTime = 0.82`).
   5. If the window does not render, use `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` instead.
3. **Work source.** At `GDE.Site.M.D03.2` (Moonspire map), the Cryostatic Salt is a safe task: a 6 s hold. Being hit within 5 s refuses it ("Get out of the fight first").
4. **Deliver a sink.**
   1. Carry the sink's item, for example the H.D04 Millstone Grit from its work source.
   2. Open the service desk in the service gallery of `GDE.Site.H.D04.2`, or talk to `GDE.NPC.H.D04.1` while they are on duty.
   3. Press Deliver. The item leaves the bag; `Rep_RegionH` rises by the bible points; the Professions tab shows +xp.
   4. A second delivery the same day is refused.
5. **Restore an item.**
   1. Carry a Damaged eligible item of that district's profile, for example `GDE.Valuable.0235` at H.D01 (give it via `Data.StudioStartingPacked`), plus 2× its input `GDE.Material.0038`.
   2. Press Restore at the desk. The same UID becomes `W`; the fee and the inputs are taken.
   3. In the Neighborhood (FA-0.47-11): see `F/HOUSE_UNLOCK.md` step 4 (home Workshop restoration of stash items).
6. **Plant and harvest.**
   1. Set Edit mode `PlaceKind = "Neighborhood"`, `NeighborhoodId = "H.HOME"`, and give the stash 1× `GDE.Material.0046`.
   2. Buy a Cottage and a Healing Herb Bed. At the home Greenhouse, plant Barleywake Cultivation in `[home1]`.
   3. Fast-forward with the Workspace attribute `DebugTimeOffset = 2200`. The row says "ripe"; Harvest puts 2× `GDE.Material.0046` in the stash and empties the slot.
   4. A second Harvest says "Nothing is growing there".
   5. A tier-4 crop is refused at facility tier 1 ("Your home's facility tier is too low for this crop.").
7. **Restoration cache (OB-F-28).** After one restoration at `GDE.Site.S.D09.2` (Silverport), search the container at socket `GDE.Socket.S.D09.02`. The Shipwright's Half-Hull Model is in the loot, once per committed service.

## G commissions: Studio script for ranks 3 / 4 and the Resonator Chip (lane G-commissions)

Lane G-commissions (branch `feature/0.47G-commissions`) closed OB-F-50 (the Resonator Chip commission source, bound to quest `GDE.Quest.A.D08.4`) and OB-F-51 (the rank 3 / 4 profession orders, `Config/ProfessionOrders047`). The design is in `docs/audits/0.47/G/COMMISSIONS.md`. Not run: Studio was not used in that lane.

1. **Rank 3 service.**
   1. In Edit mode, set the Workspace attributes `Feature_Professions047`, `Feature_Gathering047`, `Feature_AuthoredWorld` and `Feature_Exploration047` to `true`, plus `PlaceKind = "Map"` and `MapId = "Map1"`. Play.
   2. Set `data.Professions.Xp.Herbalism = 80` and carry 3 gathered samples.
   3. At the `GDE.Site.H.D01.2` service desk, fire `RequestProfessionOrder:FireServer("Prof047.Herbalism.Service")`. It is refused with "needs Herbalism rank 3" and nothing is taken.
   4. Set the xp to 240 and fire it again. The samples leave the bag, you get +90 gold and `Rep_RegionH` +1, and the Professions tab row reads "(done today)".
   5. Fire it once more the same day: "done for today".
2. **Rank 4 commission.**
   1. Set the xp to 600 and carry a tier 3+ gathered sample with `c = "P"`.
   2. Fire `Prof047.Herbalism.Commission`: +450 gold and +60 Herbalism xp. The row reads "(done this week)".
3. **Away from the desk.** Fulfil anything: "Walk up to the desk first."
4. **Resonator Chip.**
   1. Set `Feature_Quests047 = true`. Complete `GDE.Quest.A.D08.4` (prerequisite A.D08.3 done; seal the threshold) and turn it in.
   2. Exactly one `GDE.Item.HorizonLockResonatorChip` reaches the stash, with the receipt `acq:GDE.SpecialSource.GdeItemHorizonlockresonatorchip`.
   3. Rejoin: still one.
5. **Salvage commission (FA-0.47-15).** At the `GDE.Site.A.D08.2` desk, `RequestProfessionOrder:FireServer("Prof047.Salvage.HorizonLock")`:
   1. Fire it with no A.D08 restoration this week: refused.
   2. After one restoration there: one chip.
   3. After three: three chips. A 4th fire reads "full this week".
   4. Next week (`DebugTimeOffset = 604800`): a new repair is needed.
