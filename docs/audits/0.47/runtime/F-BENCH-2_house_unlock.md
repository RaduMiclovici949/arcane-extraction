# F-BENCH-2: Chapter F re-check after FA-0.47-11 / FA-0.47-12 (Studio, 2026-12-04)

A Studio playtest of `integration/update-0.47` at `1ff0a17`, served by Rojo:
- mock profile, `StudioStartingLevel = 60`;
- Neighborhood `H.HOME` (Willowbrook), `FeatureProfile = Gameplay` + `Feature_Professions047`;
- every action fired through the real client remotes;
- items granted by the Studio-only `ServerStorage.DebugGrantItem` (mock saves only);
- no real data.

It replaces the four public-station sections of F-BENCH-1, which are marked "Superseded by FA-0.47-11".

## Neighborhood
- Booted with 85 services and no errors.
- **No public station stands.** No `PublicWorkshop` / `PublicCauldron` / `PublicResearch` / `PublicGarden` / `MaintenanceCourt` station exists.
- **Six hub site buildings remain:** Quiet pavilion, Guest gallery, Property registry, Furnishing showroom, Arrival lodge, Courier kiosk.

## Crafting needs the house (FA-0.47-11) and the Cauldron opens at the Cottage (FA-0.47-12)
**Without a house:**
- `GDE.Recipe.013` gives "Needs a Wand Workshop at your house."
- `GDE.Recipe.005` gives "Needs a Cauldron Hut at your house."
- Both inputs were kept.

**Buying and building:**
- `RequestHouseUpgrade` gives "You bought a Cottage!"
- `RequestBuild("CauldronHut")` **at the Cottage** gives "Built your Cauldron Hut!"
- `RequestBuild("WandWorkshop")` gives "Built your Wand Workshop!"

**Crafting at home:**
- At the home Cauldron, `GDE.Recipe.005` gives "Crafted Aldermark Clarity Tea!": 1 `GDE.Utility.0016`, gold −4.
- At the home Workshop, `GDE.Recipe.013` gives "Crafted Reedwheel Survey Chalk!": 1 `GDE.Utility.0024`, gold −4.
- `GDE.Recipe.055` (tier 3) gives "Needs facility tier 3 (house or neighborhood)." (M8.17).

## Research needs the Arcane Library
1. Without a Library, `RequestStartResearch("GDE.Research.061")` gives "Build an Arcane Library first."
2. `RequestBuild("ArcaneLibrary")` built it.
3. After `DebugAtlasRecord(H.D06)` and 3 `GDE.Material.0058`, at the Library: "Researching Lamplark Provenance Study...". Gold −120, and the 3 soot were taken.
4. After `DebugTimeOffset = 400`: "Research complete: Lamplark Provenance Study! Lore page added: Lamplark Provenance Study."

## Greenhouse only
**Building slots:**
- With Workshop + Cauldron + Library built, `RequestBuild("HerbGarden")` at the Cottage gave "No free building slots. Upgrade your house for more."
- This is the 0.46 rule (Cottage = 3 building slots, Townhouse = 4): a Cottage player chooses three home facilities.
- After "Upgraded to a Townhouse!", "Built your Healing Herb Bed!"

**At the Greenhouse station:**
- `Plant home1 GDE.Garden.H.D03` gives "Planted: Barleywake Cultivation."
- `home3` gives "You need a free Greenhouse slot at your home for this."
- The old `public` slot does nothing.
- An early harvest gives "Not ripe yet."
- After `DebugTimeOffset = 2200`: "Harvested 2x Barleywake Gold Chaff." (2 in the stash). A second harvest gives "Nothing is growing there."

## Stash restoration at the home Workshop
1. Away from the Workshop, both `RequestGarden("Restore")` and `RequestRestore` give "Walk up to the station first."
2. At the Workshop, `RequestGarden("Restore")` sent `ServiceDeskStock`: site "Workshop restoration (H)", listing `Market Engraved Rye Starter Box: D -> W, fee 40`.
3. `RequestRestore("GDE.Restore.H.D01", uid)` gives "Market Engraved Rye Starter Box restored one grade (fee 40 gold)."
   - The **same UID** is now `W`.
   - Gold −40.
   - The 2 `GDE.Material.0038` were taken.

## Outcome
FA-0.47-11 and FA-0.47-12 behave as specified through the real remotes. No defect was found.

**For the founder:**
- A Cottage has 3 building slots (0.46), so it can hold three of Workshop / Cauldron / Library / Herb Garden.
- The fourth needs the Townhouse.
- This is the preserved 0.46 slot rule, not a dependency dead end: every tier-1 recipe, research project and crop is reachable with a Cottage plus the right choice, or with the Townhouse.
