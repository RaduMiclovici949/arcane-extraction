# F-BENCH-1: Chapter F runtime bench (Studio, 2026-12-04)

Studio playtests of the integration branch (base `cf9b736` plus the fixes below), served by Rojo from the worktree.
- **Profiles:** mock only (`Data.UseMockInStudio`), at `StudioStartingLevel = 60`.
- **Inputs:** every action was fired through the real client remotes from a Client `execute_luau`.
- **Prompts:** gather prompts were driven by `ServerStorage.DebugPromptTrigger`, which runs the real handler and its distance check.
- **Items:** granted with `ServerStorage.DebugGrantItem`. This bench extended the hook, Studio and mock only, so that:
  - a legacy material name (`Glass`, `Bone`, ...) adds to the `Materials` counter;
  - a `{ c = "D" }` fixture sets the condition grade.
- **No real data** was used, and no real transactions were made.

## Neighborhood (`PlaceKind = Neighborhood`, `NeighborhoodId = H.HOME`, `FeatureProfile = Gameplay`)
Booted with 83 services and no errors. The site row stands: the Willowbrook Community workshop (`SP.Public.H.Workshop`, `SP.Public.H.Cauldron`), the Reading room (`SP.Public.H.Research`), the Public garden, the Maintenance court, the Showroom and the Courier kiosk.
*Superseded by FA-0.47-11 (2026-12-04): the Community workshop, Reading room, Public garden and Maintenance court were removed; the six other briefs stand.*

### Public crafting with no house (FA-0.47-10)
> **Superseded by FA-0.47-11** (2026-12-04): the public workshop / cauldron was removed; every 0.47 recipe is made at the home Workshop / Cauldron. No longer runtime evidence (the F catalogue audit skips this section); re-verify with `F/HOUSE_UNLOCK.md`.
**`GDE.Recipe.005` at the public cauldron:**
- 2 `GDE.Material.0138` + 1 Glass + 4 gold made `GDE.Utility.0016` (Aldermark Clarity Tea).
- Glass went 5 → 4 and gold 50000 → 49996.

**`GDE.Recipe.055` (tier 3, home only)** was refused with "Needs a Cauldron Hut at your house." Nothing was taken.

**Bone sink:**
- `GDE.Recipe.141` at the public workshop made `GDE.Furniture.0037` (Gravebloom Boneware Planter). Bone went 2 → 0, and both input items were consumed.
- Notices: "Crafted Gravebloom Boneware Planter!" and "Unlocked: Gravebloom Boneware Planter" (it became a furniture right).

### Meteor tome (0.46 benchmark, kept)
After buying a Cottage and building a Wand Workshop:
1. `StarforgedMeteor` at Workshop level 1 was refused: "Needs a level 2 Wand Workshop."
2. After `RequestUpgradeBuilding`, it started a timed job: "ready in 15 min", taking 5 Star Shards, Essence 20 → 8 and Gem 6 → 2.
3. After `DebugTimeOffset = 905`, `RequestCraftClaim("Workshop")` gave "Claimed Meteor Tome!", with 1 `Spell_Meteor` in the stash.
4. A second claim did nothing.

### Public research (`GDE.Research.061`, FA-0.47-10 one slot, no queue)
> **Superseded by FA-0.47-11** (2026-12-04): the reading room desk was removed; research runs at the home Arcane Library. No longer runtime evidence (the F catalogue audit skips this section); re-verify with `F/HOUSE_UNLOCK.md`.
1. **Without the field observation:** "Field observation needed: record H.D06 in your Atlas at its district record stone (by Lamplark Common Room)." Gold was unchanged.
2. **After `DebugAtlasRecord(H.D06)`:** "Researching Lamplark Provenance Study...", with gold −120 and the 3 `GDE.Material.0058` taken.
3. **A second project (`GDE.Research.037`)** was refused: "The reading room desk runs one project at a time and keeps no queue." Nothing was paid.
4. **After fast-forward:** "Research complete: Lamplark Provenance Study! Lore page added: Lamplark Provenance Study. Read it in the Grimoire Chronicles."

### Trophy Gallery (`GDE.Boss.0005`, OB-F-08)
- `RequestPlaceDecor("GDE.Boss.0005", "Interior", 0, 0, 0)` placed the Weir Bell Arena Diorama. Its model's `ItemUid` equals the stash item's uid, and the gallery reads `count = 1, capacity = 12`.
- The Garden zone refuses it ("that piece doesn't go in the Garden").
- **Defect found and fixed:**
  - *Found:* after `RequestSalvage` of the displayed item, the display stayed in the house until the next redraw.
  - *Fix:* DecorService now listens to `InventoryService:OnChanged` and redraws when a display loses its item. This is pinned by `Regression | F-BENCH-1` in `Housing047F`.
  - *Re-run:* salvaging gave "1 display(s) came down: that item is no longer in your stash." The model is gone and the gallery count is 0.

### Public garden (`GDE.Garden.H.D03`, `GDE.Garden.A.D03`)
> **Superseded by FA-0.47-11** (2026-12-04): the public garden was removed; gardening is the home Greenhouse. (The clock fix below stays.) No longer runtime evidence (the F catalogue audit skips this section); re-verify with `F/HOUSE_UNLOCK.md`.
1. `RequestGarden("Plant", "public", "GDE.Garden.A.D03")` (tier 4) was refused: "This crop needs a home Greenhouse."
2. Planting `GDE.Garden.H.D03` took 1 `GDE.Material.0046`.
3. An early harvest was refused: "Not ripe yet."
4. After `DebugTimeOffset = 2200`, the harvest gave "Harvested 2x Barleywake Gold Chaff." (2 in the stash).
5. A second harvest was refused: "Nothing is growing there."

**Defect found and fixed:**
- *Found:* GardenService checked ripeness with `os.time()` while ProfessionService plants with `Clock.now()`. In Studio, with an offset set, the two clocks disagreed and the harvest was refused.
- *Fix:* GardenService, GatherService and ServiceDeskService now use `Util/Clock`, as the project rule requires. Live behaviour is unchanged.

### Maintenance court restoration (`GDE.Restore.H.D01`)
> **Superseded by FA-0.47-11** (2026-12-04): the Maintenance court was removed; stash restoration runs at the home Workshop. No longer runtime evidence (the F catalogue audit skips this section); re-verify with `F/HOUSE_UNLOCK.md`.
- A stash `GDE.Valuable.0235` of grade D was restored to grade W on the **same UID**: "Market Engraved Rye Starter Box restored one grade (fee 40 gold)."
- Gold went 50000 → 49960, the 2 `GDE.Material.0038` were taken, and `Prof_Restoration` = 1.
- A retry was refused: "You need more of the restoration material."

### Home appraisal desk (OB-F-06, FA-0.47-07)
- At the Neighborhood Appraiser, with `Unidentified047` + `RareProvenance` on, `RequestAppraise(uid, false)` on an unidentified relic cost 20 gold, the same as the Tavern.
- It gave the same `AppraisalReport` (`GDE.Item.TheUnbrokenTownSeal`) and the notice "Identified: The Unbroken Town Seal!". The UID kept its identity, with `u` cleared.

## Map (`PlaceKind = Map`, `MapId = Map1`; flags `Gathering047`, `Professions047`, `AuthoredWorld`, `Exploration047`, `CrimePolicy`)
Booted with 120 services and no errors. 36 Hollowmere gather nodes stand under `Workspace.Gathering`, and 10 service desks stand (`GDE.Site.H.D01.2` … `H.D10.2`).

### Gathering (`GDE.Gather.H.D01.1`, item `GDE.Material.0038`)
1. The prompt reads "Gather", with a 2.5 s hold.
2. **Before the tutorial decision:** "Make the Ghost-or-Red choice in the tutorial panel first." This is the baseline TutorialService crime lock. The bench then skipped the tutorial.
3. **As a Ghost:**
   - the first trigger sent the `CrimeWarning` (theft consent);
   - after `RequestCrimeConsent("theft")`, the next trigger gave "You are RED (gathered at a commission site)" and "Gathered Market Brass Shaving."
4. **After the gather:** the item went to the bag with condition `F`. The node turned translucent (0.8) and its prompt was disabled.
5. **After the 120 s respawn:** the node gathered again. The new sample's quality was seeded anew (`W`), and the old sample kept `F`.

### Material service sink (`GDE.Service.Material.GDE.Material.0038` at `GDE.Site.H.D01.2`)
1. With 1 in the bag: "Bring 2x Market Brass Shaving in your bag."
2. With 2: "Delivered 2x Market Brass Shaving. The steward thanks you." Both UIDs left the bag, and `Rep_RegionH` went nil → 1.
3. A second delivery was refused: "Already delivered this cycle. Come back tomorrow."

## Not run in Studio
These are covered by the lane specs (`Recipes047F`, `Professions047F`, `Research047F`, `Housing047F`, `Items047F`):
- **Quest craft** (`SIDE.007` custody outputs).
- **Boss forge recipes.**
- **Spell-tome inscription** (`SP.Recipe.*`).
- **Site-bench restoration of a carried item.** The same rules were verified at the Maintenance court (superseded by FA-0.47-11: now the home Workshop).
- **Restoration cache** (`GDE.Socket.S.D09.02`, Silverport).
- **The Moonspire work-source safe task.**
- **The Gatherer Brooch** `gatherTime`.
- **The home Laboratory / Greenhouse tiers.**
- **The crafted field-kit consumables in a hazard.**
- **Furniture right from a quest / chronicle.**
- **Overflow to the Recovery inbox.**

## Outcome
Every Chapter F system benched above behaves as specified through the real remotes. The two defects found here are fixed and pinned: the display takedown, and the garden, gather and desk clock.
