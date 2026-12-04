# 0.47 Chapter F correction: house ownership unlocks crafting, gardening, research and restoration (FA-0.47-11)

Branch `feature/0.47F-correction` (base `c162884`). The founder decision and its follow-up are in `docs/audits/0.47/FOUNDER_DECISIONS.md` (FA-0.47-11). Status levels follow FA-0.47-03: everything here is **IMPLEMENTED** (code + Lune tests). Nothing is RUNTIME_VERIFIED: Studio was not used in this lane, and the script at the end is for the parent's runtime pass. **No save change, no new flag, no new remote.** Invariants: `tests/HouseUnlock047F.spec.luau`.

## 1. Removed

| What | Where it was |
|---|---|
| 12 public stations `SP.Public.<R>.Workshop / Cauldron / Research` | `Config/PublicStations047`, `Shared/Util/PublicStations`, `Server/Util/PublicStationReach` (deleted) |
| Briefs HOME.3 Community workshop, HOME.4 Reading room, HOME.5 Public garden, HOME.9 Maintenance court (16) | `Config/HomeSites047` (now 6 briefs per hub, laid out compactly by `Server/Util/HomeSites`) |
| Reading room window | `Controllers/Neighborhood/ReadingRoomController` (deleted) |
| Public windows | `HousingController` (now the Showroom only), `GardenController` (now the Greenhouse only) |
| Fields `access`, `publicStation`, `publicStations`, `mandatory` | `Config/Crafting` recipe type, `Config/Research` def type, generators `recipes047f.py`, `research047.py` |
| Slots | `Crafting.Jobs.PublicStation`, `FacilityNames.PublicStation`, `PropertyRooms047.PublicPlotSlots`, `PropertyRooms.cultivationSlots`, `Gardening047.PublicSlot / MaxPublicTier`, the public research slot (`Research.PublicSlotBusy`) |
| Dead code | `CraftingService` `recipeBlocked`, `ResearchService` `publicBlocked`, `ResearchKnowledge.servedAt / served`, `GardenRules.slotAt`, `CraftingWindow` options `filter / jobKeys / empty` |
| Strings | `PublicStations.*`, `Ui.ReadingRoom.*`, `Research.PublicSlotBusy`, `Ui.HomeSites.BoothWorkshop / Cauldron / Research / Garden / Court`, `Ui.Housing.PublicTitle / PublicEmpty`, `Ui.Garden.PublicTitle / PublicNote / CourtAction / CourtTitle`, `Garden.NoSlot`, `Garden.HomeOnly`, `Ui.Professions.CourtTitle`, `Ui.ServiceDesk.CourtNote` |

No published save can hold a `Crafting.Jobs.PublicStation` job or a `Professions.Garden.public` planting: 0.47 (save v30) never shipped. The generic claim handler still settles any facility key, so no shim is needed.

## 2. Moved to the home

| Activity | Runtime |
|---|---|
| Crafting | Every 0.47 recipe (169 bible recipes: 129 Workshop, 40 Cauldron; 28 boss forges; inscriptions; masterwork upgrades) runs only at the player's own Workshop / Cauldron: `CraftingService` `homeBlocked` (building, level, `Relocation.facilityTier` ≥ `facilityTier`, M8.17). |
| Research | Every project at the player's own Arcane Library: `ResearchService` `homeBlocked` first (Library, facility tier, Laboratory for tier 3-4), then the 0.46 queue rules. |
| Gardening | Home Greenhouse only: `GardenRules` slots `home1..homeN`, N = `PropertyRooms.greenhouseSlots` = min(4, facility tier) once the Greenhouse room is open (house + Healing Herb Bed). A tier-1 house has 1 slot; every profile (seed tier 1-4) is plantable at a facility tier ≥ its seed tier. |
| Stash restoration | Home Workshop (founder-approved, not a [DEFAULT]): `GardenService` stations `Greenhouse` / `Workshop`; `RequestGarden("Restore")` (the Workshop window's Restoration button) lists the stash items of `RestorationRules.workshopProfiles(<house's neighborhood region>)` (formerly `courtProfiles`); `RequestRestore` settles with the same rules, fee, receipt and UID. Refusals `Restoration.NeedsWorkshop` (no Wand Workshop), `Garden.TooFar`, `Restoration.OtherRegion`. |

Unchanged: the Tavern workbench and School Archive, the Community Hall regional benches (0.46 CAT.nb.5: they serve only their 0.46 recipes), expedition gather nodes, work sources, material sinks, site-bench restoration of carried items, and the 21 quest crafts at their quest anchors. The 0.46 housing tests are untouched.

## 3. Dependency reconciliation (pinned in `tests/HouseUnlock047F`)

- **Materials stay live.** Every input of a 0.47 recipe, research project, garden seed and restoration is a live template, except the Resonator Chip (`GDE.Item.HorizonLockResonatorChip`, input of `GDE.Research.024 / 072` and `SP.Recipe.ThunderRelay`), whose commission source is the existing OPEN row OB-F-50 (owner G). That gap predates FA-0.47-11. The six garden crops (`GDE.Material.0039 / 0046 / 0049 / 0050 / 0066 / 0070`) are also gathered or looted (`Gathering047.LiveItems`, `DistrictPoolItems`), so removing the public garden removes no source.
- **Nothing before the house needs a home-only result.** No quest (`Config/Quests`, `Quests047`, `QuestCrafts047`, the 0.4.2 quest catalogue), contract, quest giver (`NpcRoster047`), treasure trail, tutorial (`Config/Tutorial`, TutorialService), onboarding (OnboardingService), admission, ascension, deep expedition or school-study rule names a 0.47 recipe output, recipe, research, garden or restoration id. The `craft.complete` / `job.claim` / `fixture.restore` quest steps run at their quest anchors.
- **OB-F-05 items `GDE.Utility.0014-0017`** are optional consumables (NaturalWard, NaturalCleanse, RouteMark) and an appraisal lens that only replaces the appraisal fee. Nothing requires them; the kit templates list them only as bible wishes (`bibleItems`), never as equipped slots.
- **No circular requirement.** The Cottage (2000 gold, Willowbrook at level 1 is free), the Wand Workshop (2500 / 7000), Cauldron Hut (3500), Arcane Library (3000) and Healing Herb Bed (800 / 2500) cost gold only. The research → recipe graph (31 built recipes gated on research; every producer of every input counted) has no cycle.

## 4. Register, generators and audits

- **OB rows.** OB-F-29 / 30 / 31 restated as FA-0.47-11 (IMPLEMENTED on this branch); OB-F-02 / 21 / 42 annotated; **OB-F-61** new, ACCEPTED_BLOCKED: "public facility removed by founder FA-0.47-11" (the 12 station bindings and the 16 briefs).
- **Generators.** `recipes047f.py` / `research047.py` / `professions047.py` emit no public field; the bible `public_station_id` is kept only in `tests/fixtures/Recipes047F.json`, `F/RECIPES.csv` (column "bible_public_station (overridden, FA-0.47-11)") and the F catalogue rows (`publicStationBible`, note `overridden`).
- **F catalogue audit** (`f047_catalogue.py`, `tests/lib/Catalogue047F`): the 12 `publicStation` rows and the HOME.3 / 4 / 5 / 9 `homeBrief` rows are ACCEPTED_BLOCKED (OB-F-61), with facts proving that no config, site, booth or offer stands in for them; recipe / research / garden / restoration rows check the home binding. F-BENCH sections marked "Superseded by FA-0.47-11" no longer count as runtime evidence, so the 11 rows benched only at a removed facility (e.g. `GDE.Recipe.005`, `GDE.Research.061`, `GDE.Garden.H.D03`, `GDE.Restore.H.D01`) went from RUNTIME_VERIFIED back to INTEGRATED until this script is run.
- **E catalogue / sites.** `e047_catalogue.py` gives the 16 removed briefs ACCEPTED_BLOCKED (OB-F-61, new report column); `sites047_reconcile.py` lists them `ACCEPTED_BLOCKED: OB-F-61` (24 BUILT).
- `tools/audit/regen047.py` ends with no drift.

## 5. For the founder

- **Cauldron needs a Townhouse.** The Cauldron Hut has `minHouseTier = 2` (0.46 baseline), so the 40 Cauldron recipes (11 of them tier 1) need a Townhouse (8000 gold); under FA-0.47-10 the tier 1-2 ones were public. Unchanged here (scope); say if the Cauldron should open at the Cottage.
- **Community Hall.** The four regional benches stay with their 0.46 recipes only; a regression test fails if any Chapter F recipe, research, garden or restoration is offered there.
- **Runtime evidence.** The F-BENCH-1 public-crafting, reading-room, public-garden and Maintenance-court sections are marked superseded; their rows need this Studio script for RUNTIME_VERIFIED again.

## Studio test script (not run; Studio was not used in this lane)

Setup: Edit mode, Workspace `PlaceKind = "Neighborhood"`, `NeighborhoodId = "H.HOME"`, `FeatureProfile = "Gameplay"`, `StudioStartingLevel = 60`, `StudioStartingGold` ≥ 20000; Play with a fresh mock profile (no house). Grant items with a Server `execute_luau`: `game.ServerStorage.DebugGrantItem:Fire(player, templateId, count)`; fire remotes from a Client `execute_luau` (`ReplicatedStorage.Remotes`).

1. **Crafting needs the house.** Grant `GDE.Material.0130` ×2 and `GDE.Material.0170` ×1. `RequestCraft:FireServer("GDE.Recipe.013")` → "Needs a Wand Workshop at your house.", nothing taken. `RequestHouseUpgrade:FireServer()` (Cottage), `RequestBuild:FireServer("WandWorkshop")`, then the same craft → `GDE.Utility.0024` in the stash, gold −4. The site row shows six buildings per hub and no public workshop / cauldron / reading room / garden / court.
2. **Research needs the Library.** `RequestStartResearch:FireServer("GDE.Research.061")` → "Build an Arcane Library first.". `RequestBuild:FireServer("ArcaneLibrary")`, `game.ServerStorage.DebugAtlasRecord:Fire(player, "H.D06")`, grant `GDE.Material.0058` ×3, start again → gold −120, the 3 soot taken; `DebugTimeOffset = 400` completes it ("Lore page added ...").
3. **Greenhouse.** `RequestBuild:FireServer("HerbGarden")`; grant `GDE.Material.0046` ×1. At the Greenhouse station, `RequestGarden:FireServer("Plant", "home1", "GDE.Garden.H.D03")` → planted; `"home2"` → "You need a free Greenhouse slot at your home for this." (tier-1 house = 1 slot); `"public"` → nothing happens. `DebugTimeOffset = 2200`, `RequestGarden:FireServer("Harvest", "home1")` → 2× `GDE.Material.0046`.
4. **Home Workshop restoration.** Grant a stash `GDE.Valuable.0235` with `{ c = "D" }` and `GDE.Material.0038` ×2. Away from the Workshop: `RequestGarden:FireServer("Restore")` → "Walk up to the station first."; at the Workshop window press **Restoration** → the ServiceDesk panel lists the item (Willowbrook = region H); press Restore → same UID now `W`, fee 40 gold, the 2 inputs taken. A stash item of another region's profile is not listed and `RequestRestore` answers "Your home Workshop restores the items of your house's neighborhood region.".

## FA-0.47-12: Cauldron Hut at the Cottage
- The founder overrode the 0.46 baseline: `Config/Buildings` CauldronHut has `minHouseTier = 1` (it was 2).
- Each facility a tier-1 recipe needs (Wand Workshop, Cauldron Hut, Arcane Library, Herb Garden) can now be built at a Cottage. The Cottage has 3 building slots (0.46), so it holds three of the four; the fourth needs the Townhouse (F-BENCH-2).
- Unchanged: the build cost of 3500, the levels, recipe tiers and facility tiers (M8.17), and the neighborhood gates.
- Pinned by `Regression | FA-0.47-12` in `HouseUnlock047F`.
- Studio-verified in `runtime/F-BENCH-2_house_unlock.md`: the Cauldron Hut was built at a Cottage and a tier-1 Cauldron recipe was crafted there.
