# 0.47 D03: functional exploration (area EXPLORE)

> **0.47 E OB-D-01 update** (branch `feature/0.47E-dworld`): the D03 batch below is no longer the whole picture. All **40 districts** are explored now, and every site is built from its `Buildings_280` spec. Read the section [0.47 E OB-D-01: all 40 districts](#047-e-ob-d-01-all-40-districts) at the end first; the D03 text describes the first batch and its greybox, which no longer exists.

Branch `feature/0.47D-explore`. Bible inputs, adapted rather than imported (Chapter D `Data/`): `Buildings_280.json`, `Secrets_120.json`, `Rituals_40.json`, `Lineage_Discoveries_49.json` (plus `Districts.json` / `District_Design_Seeds.json` for context), and the B02 planning sockets (`docs/audits/0.47/B/SOCKETS.csv`). Greybox only. No micro-dungeons and no generator: every placement is fixed data.

New flag: **`Exploration047`** (default off; in the Gameplay profile). Everything physical needs `AuthoredWorld`, the region flag and `Exploration047`. With the flag off nothing is built and no prompt exists. One live-data change does not depend on the flag: the 153 pool items below lose `sourcePending` (C seams precedent).

## What was built

| Piece | File | What it does |
|---|---|---|
| Batch data (generated) | `src/shared/Config/Exploration047.luau` | Built by `tools/audit/explore047.py` from the bible and SOCKETS.csv. Holds 17 districts, 102 sites, 409 sockets, 44 secrets, 17 rites, 49 lineage inscriptions, 7 annex floors and 66 runes, with world positions. |
| Placement tool | `tools/audit/explore047.luau` + `tools/audit/explore047.py` | Lune dumps the real obstacles: the retained Hollowmere layout and every part `AuthoredWorld` builds. Python places each Hollowmere district as two rows of three sites on free ground. It uses a 2-stud occupancy raster with margins around buildings, props, roads, river, hill, swamp, woods, square, inn, gates, spawns, hostile zone, overlay sockets/storehouses/anchors and the 0.4.2 secret puzzle controls. Placement is global greedy (nearest free spot first), and each site stays on its district's river bank. The other regions get a 160x104 greybox annex floor on the outer edge of the district cell. |
| Builder | `src/server/Util/ExploreWorld.luau` | Builds sites (floor, walls, flat roof, TrussPart ladder to the roof, sign, doorway), sockets, secret step markers, district record stones and annex floors. It also returns the rite and lineage fixtures in the layout `fixtures` shape. |
| Hook | `Services/Map/MapBuilderService` (+8 lines) | After the authored region (so retained host buildings exist), when `Exploration047` is on: `ExploreWorld.region` plus the existing `fixtures()` builder. |
| Runtime | `src/server/Services/Map/ExplorationService.luau` | Handles secret step prompts, rites (`FixtureService:OnUsed`), lineage journal entries and the faction district-visit credit. Owns no save data. |
| Pure rules | `src/shared/Util/ExploreRules.luau` | Ordered steps and rites, receipt / claim keys, `solved(data, id)`, `parseRite`. |
| Registries | `Config/Secrets`, `Config/Runes` | Append the 44 secrets (Atlas entries, World solution plus a Spell solution where a rite exists) and the 66 runes. |
| Item sourcing | `tools/audit/items047.py` (`sourced()`) → `Config/Items/Catalog047` | The bound items of the 51 district pools of the batch roll at physical sockets, so they are no longer `sourcePending` (153 items; 277 stay pending). |
| Grimoire | `Config/Grimoire` | Arcana v5/198 (+38 materials/consumables), Artifacts v5/253 (+14 valuables), Armory v3/165 (+101 gear), Atlas v2/50 (+44 secrets). Milestone receipts are versioned, so nothing is revoked or granted twice. |
| Strings | `Config/Strings` (one generated block at the end, between `0.47 D03 exploration` markers) | 216 keys: 18 service keys, 51 rite keys, 147 lineage keys. |
| Tests | `tests/Explore047.spec.luau` (15) | Listed below. Also adjusted: `Items047` (explored pool items excluded from "still pending"), `Seams047C` (Armory v3 / Arcana v5), `UtilityMagic047` (exploration runes are placed by ExploreWorld). |

No save change, no new remote, no new MapBuildings type. Locked sites reuse `Cottage`, the AuthoredWorld storehouse convention, so the daily prophecy list is unchanged.

## Sites and sockets (Buildings_280 → runtime)

- **Batch:** all 10 Hollowmere districts, plus S.D01, S.D10, M.D01, M.D03, M.D07, A.D01 and A.D06. The S/M/A districts were chosen so that all 49 lineage inscriptions are physical. That is 102 of the 240 regional site briefs.
  - The 40 neighborhood briefs (`*.HOME.*`) are not built. They are seam F/G.
- **Building:** greybox 22x10x18, `[DEFAULT]`. Each has:
  - a door toward its row's lane;
  - a flat roof that is part of the site (reached by ladder or broom);
  - a site-name sign.
- **Access per site** (bible access → runtime):
  - Sites 1, 2 and 4 are `public`.
  - Site 3 is `commission`: its sample crates need the district permit or a commission (LootService `permit or public commission`).
  - Site 5 is `route`: public route caches.
  - Site 6 is `restricted`: a **locked building** (`Tags.Building`, `BuildingType`, `Door` and `Window`). Break-in, lockpick, key and window go through EntryService / BreakInService, the crime goes through their existing flow, and Ghost theft through `CrimeConsentService` (LootService).
- **Sockets:** all **409 PLANNED sockets** of the 17 districts are physical containers, each at its planned site with its archetype (`LootTables.SocketArchetypes`) and `DistrictLootPool`. The C catalogue items of those 51 pools roll through the existing `LootRoll` pool hook.
  - Of the 160 retained sealed-vault sockets, 68 belong to the batch: 65 are placed now and 3 were already live (Manor Vault).
  - **Retained hosts (B02):** the sockets of H.D04.6, H.D07.6 and H.D10.6 stand inside the Mill Basement (4), The Crypt (4) and the Manor Vault (1, `.24`), behind those buildings' own break-in. The three Manor Vault semantic bindings (`.06/.12/.18` = `H.LegacySocket.104-106`) are untouched.
  - Those host sites get a public approach building in the cluster (it carries secret markers and lineage plaques).
- **Preserved:** every existing alias and physical anchor, the 707 live sockets (Loot047 unchanged), the 20 catalog secrets and their puzzle controls (kept clear), doors and windows, lore anchors and the treasure hunts. New socket ids never collide with live ids (tested).
- **Hollowmere quarters** (row centers x,z; `[DEFAULT]`):

| District | Row 1 (sites 1-3) | Row 2 (sites 4-6) | Note |
|---|---|---|---|
| H.D01 | 58,64 | 58,104 | |
| H.D02 | -208,6 | -208,86 | west of the cottages: the core is full |
| H.D03 | -70,232 | -70,272 | |
| H.D04 | 144,198 | 60,144 | site 6 host: Mill Basement |
| H.D05 | 310,-88 | 322,-270 | east bank, like the docks |
| H.D06 | -60,-106 | -208,-66 | |
| H.D07 | 130,-74 | 74,-338 | site 6 host: The Crypt |
| H.D08 | 144,-258 | 144,-298 | |
| H.D09 | -238,178 | -170,258 | |
| H.D10 | -284,-224 | -284,-184 | site 6 host: Manor Vault |

S/M/A annex lanes are at the cell center ±132 on z (row 0 to the south, row 1 to the north), with rows at ±22 from the lane.

## Secrets (Secrets_120 → runtime)

- **Batch:** the 44 new `GDE.Secret.*` of the batch districts. The other 20 rows are the existing catalog secrets (H.X1...), which stay as they are.
  - The remaining 56 new secrets are seam D (they need the other 23 districts' sites).
- **Mechanic:** three ordered world steps at the bible step sites:
  1. **examine** a marking (ground);
  2. **search** a loose roof slate on the site roof (the rooftop, via ladder or broom);
  3. **open** a hidden compartment.

  The markers are tagged `ExploreStep` and get server-checked prompts (`Util/Prompts`).
  - A skipped step resets the trail. This is a safe reset: nothing is consumed, nothing is granted.
  - Step 1 shows the bible clue and each step names the next place.
  - Steps on a restricted site 6 are outside its walls, so the public route is always reachable.
- **Spell route:** the district rite solves step 1 (below). Config/Secrets keeps a World solution for every secret (ConfigCheck).
- **Reward, once per account across Ascension (FD46-03):**
  - `ReceiptService:Claim("discovery:<id>", "Secret")` grants it.
  - The durable claim `Quests.ItemClaims["CLAIM.<id>"]` guards it after the receipt's 90-day pruning (tested).
  - The item is delivered with `InventoryService:Deliver` (stash or recovery inbox; the 0.46 peaceful exception).
  - The Atlas entry is recorded with `AchievementService:Discover`, which makes it a Grimoire Atlas entry.
  - The lore is the bible `reward_reveal`.
- **Reward item:** the bible `GDE.Flex.*` artifacts have no runtime template (C seam). Each secret grants the first unused district-pool valuable or gear of its district, preferring the Rare pool, then Trade, then Work. This is `[DEFAULT]`. The `bibleReward` field keeps the bible id for C.
- **Progress** toward a trail lives in memory for this server (one expedition). Only the reward is saved.

## Rites (Rituals_40 → runtime)

All 40 rites are Read Rune → Detect Resonance → Ground Conduit, which are real Chapter A fixture spells. The 17 rites of the batch districts are built at their site (site 2, inside):
- a RuneRead fixture: the rune `Rite<district>`, whose text is the bible step 1;
- a Detect fixture: the clue is the bible step 2;
- a Ground conductor: the existing charge cycle, so timing is part of the rite.

ExplorationService tracks the order through `FixtureService:OnUsed`. A wrong spell or order resets the rite. Completing it solves **step 1 of `result.target_id`** (bible `secret_step`).
- Cost: mana only (the spell's).
- No item comes from a rite; the reward stays with the secret.
- The other 23 rites are seam D.

## Lineage discoveries (Lineage_Discoveries_49 → runtime)

All **49** are physical: a Read Rune inscription at the bible site, on the outside back wall (public).
- Rune `Lineage<LineageId>` (display name without spaces = the `Config/Lineages` id; six bible names have spaces).
- **Everyone** reading it gets the general record: unlock `Rune_<id>`, once ever, through FixtureService.
- A reader **of that lineage** (player attribute `Lineage`, IdentityService) also gets the lineage journal entry: unlock `LineageLore_<lineage>` (UnlockService, kept across Ascension). It gives zero power and locks no progression.
- Grimoire: runes have no Grimoire chapter (Chapter A decision). See the seam below.

## Atlas district records and factions (parent request)

- Every batch district gets a **district record** stone in front of its site 2. It is tagged `AtlasSite` with `AtlasId = <district id>`, and AchievementService gives it the "Record in Atlas" prompt. All 10 Hollowmere districts are covered.
  - AuthoredWorld's district signs carry the same tag too.
- ExplorationService listens to `AchievementService:OnDiscovered`. When the id is a district (`^%u%.D%d%d$`), it calls `FactionService:CreditDistrictVisit(player, districtId)`.
  - `FactionService` is an `OptionalDependency`: it is nil on this branch and live after the merge with factions.
  - Secrets are not credited here (factions credits them already).

## [DEFAULT] (0.47 autonomous design)

- The batch district choice.
- Site size 22x10x18, row spacing 30, the cluster placement and margins, the annex floors.
- Locked sites reuse `Cottage`.
- Step kinds (examine / rooftop / compartment) and hold times 1 / 1.5 / 2 s.
- The secret reward fallback rule.
- Trail progress per server session.
- District record stone placement.
- Lineage general / perspective texts (built from the bible lore and interaction).

## Open seams

| Seam | Owner |
|---|---|
| ~~138 site briefs + their 558 PLANNED sockets~~ (E SITES + OB-D-01); 40 neighborhood (`*.HOME.*`) briefs | F-G (neighborhoods, OB-F-02) |
| ~~56 secrets and 23 rites in districts outside the batch~~ | closed by OB-D-01 |
| `GDE.Flex.*` secret artifacts have no template; swap `reward` to `bibleReward` once C templates them | C |
| The bible site work verbs (`GDE.*.Work.N`, e.g. "weigh two loaves") as quest/NPC interactions | D (quests / NPCs) |
| Underground shafts and cellar rooms for sealed vaults (sockets currently in a locked surface building) | D / E |
| Rooftop traversal beyond ladders (roof-to-roof routes, broom landings) | E |
| A lineage page in the Grimoire (runes have no chapter) | C / H |
| Hollowmere commission crates use the district permit desk at the overlay center, which is far from some quarters; a desk per quarter | D |
| WorldClock windows for "at dusk" / "at midnight" steps (bible clues) | E |
| Regenerate `B/SOCKETS.md` with the exploration sockets as live | B tool / H |
| Studio traversal and benchmark | parent / H |

## Studio test script (parent session)

Setup: Workspace attributes `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_AuthoredWorld = true`, `Feature_Exploration047 = true` (and `Feature_Achievements = true` for the Atlas). Press Play.

1. **Built.** From a Server `execute_luau`:
   - `workspace.Exploration` exists and holds 60 site models and 10 `District record` parts.
   - `#CollectionService:GetTagged("ExploreStep") == 75` (25 H secrets x 3).
   - The containers whose `SocketId` matches `^GDE%.Socket%.H%.` number 240 (231 in sites + 9 in the Mill Basement, The Crypt and the Manor Vault).
   - No Output errors.
2. **Public socket.** Move the player next to `GDE.Socket.H.D01.01` (Market Weighhouse; since OB-D-01 its position is in `Config/Exploration047`). Set `MoveGuardReset` to the new root Position. Search with `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` as a Ghost. Expect loot (or the empty notice) and no crime. Repeat on a `GDE.Socket.H.D01.03` sample crate: refused without a permit.
3. **Restricted site.** At `GDE.Site.H.D01.6`, trigger the door's break-in prompt: the crime consent flow runs and you turn Red. Searching the sealed vault inside then works.
4. **Host sockets.** Open the Mill Basement (loose plank, as before) and search `GDE.Socket.H.D04.06`.
5. **Secret.** For `GDE.Secret.H.D01.1`, fire the prompts of its markers `GDE.Secret.H.D01.1.step.2` and then `.step.3` → "trail starts again" (no reward). Then fire `.step.1`, `.step.2` (on the roof of site 5) and `.step.3` → "Secret found", the item in the stash, `Receipts["discovery:GDE.Secret.H.D01.1"]` and `Progress.Atlas`. Fire all three again → "already recorded".
6. **Rite.** Give the player Read Rune, Detect Resonance and Ground Conduit (`ServerStorage.DebugSetLoadout:Fire(player, {"ReadRune","DetectResonance","GroundConduit"})`). In the Market Bread Oven (site 2), cast them on `Rite:GDE.Ritual.H.D01:1/2/3` in order. Ground needs the conductor charged; it starts charged. Expect "Rite ... complete" and step 1 of `GDE.Secret.H.D01.1` done. A wrong order → "falls apart".
7. **Lineage.** Set the profile's lineage to `Ashborn` (an IdentityService test hook, or read with whatever lineage you have) and read `Lineage:GDE.LineageLore.Ashborn` at Bramblewood site 1. Expect the rune text, plus the journal entry only for an Ashborn reader (`Unlocks.LineageLore_Ashborn`).
8. **Atlas / factions.** Trigger "Record in Atlas" on the H.D01 district record. Expect the Atlas entry and, on integration, a faction district visit credit.
9. **Other regions.** Set `MapId` to the Silverport map with its region flag. The annex south of S.D01 (z -80..-220 since OB-D-01) holds 6 sites; walk onto it from the district cell.
10. Remove the Workspace attributes afterwards.

## Re-generating

```
rojo sourcemap default.project.json -o sourcemap.json
lune run tools/audit/explore047 <scratch>/obstacles.json
python -I tools/audit/explore047.py --bible <bible root> --obstacles <scratch>/obstacles.json
python -I tools/audit/items047.py gen --bible <bible root>
stylua src
```
Then bump the Grimoire chapter versions if their counts change (`tests/Explore047` and `Grimoire046` fail until you do).

## 0.47 E OB-D-01: all 40 districts

Founder rules FA-0.47-02 / FA-0.47-03: no generic stand-in for authored content. Same generator, same builder, same runtime; no new flag, remote, save change or service.

### A. The 102 D03 batch sites are rebuilt from their spec

- **Generator** (`tools/audit/explore047.py`): one site maker (`make_site`) for all 240 sites: bible footprint (`suggested_footprint_studs`), floor (1 = upper storey, -1 = basement), rooms (zones on their level) and access. `DISTRICTS` is now all 40 (`D03_BATCH` + `E_DISTRICTS`), so `Exploration.Districts` lists 40.
  - **S / M / A batch districts** (S.D01, S.D10, M.D01, M.D03, M.D07, A.D01, A.D06) use the E SITES annex layout (`place_e_district`: 160 x 140 annex, two facing rows, 56-stud lane). Their old 160 x 104 annex is gone.
  - **Hollowmere** (`place_hollowmere`): the bible buildings are 2-3x larger than the greybox, so the old row-of-three clusters no longer fit the retained town. Each site is now placed on its own, on the same 2-stud occupancy raster (retained layout, AuthoredWorld overlay, catalog secret controls, river bank), as near its district center as free ground allows (global greedy), door toward the center. Clear ground kept: 2 studs beside the walls and ladder, 4 behind (lineage plaques), 12 in front over at least 42 studs (quest props), plus the arena of a boss habitat (H.D04.6, H.D08.6: pads radius 24 at `Bosses047.SiteGap` from the door wall), and 2 more around all of it. `[DEFAULT] (0.47 autonomous design)`.
  - The core of Hollowmere is full, so some quarters spread out: median distance to the district center 99 studs, max 339 (H.D08.6, which needs its boss arena); the D03 greybox had median 91, max 284.
- **Builder** (`Util/ExploreWorld`): the old greybox `shell` is removed; every site goes through `bibleShell`. New pure `ExploreWorld.terrainCuts(region)`: a Hollowmere basement site (floor -1; 10 sites, the 3 host sites included) gets an air block cut into the terrain over its walls; `MapBuilderService` carves it right before building the sites (3 lines). Annex regions keep `annexPieces`.
- **Host sites** (H.D04.6 Mill Basement, H.D07.6 The Crypt, H.D10.6 Manor Vault): their building now has the spec footprint and basement, still open (the B02 sockets stay inside the retained host, behind its own break-in).
- **Content re-derived from the new geometry** (ids unchanged; `[DEFAULT]` slots):
  - sockets: rows in the site's `storage` room on its level (2 columns 4.5 apart when the room is 9+ wide, rows 3 apart from the room's back);
  - secret ground markers 2.5 studs out of the side walls (left wall first); rooftop markers on the roof at `size.Y + 1` (21 on a two-storey site);
  - rite fixtures: Read Rune / Detect / Ground in a line through the site 2 `work` room (4 apart);
  - lineage plaques 2.5 out of the back wall, beside the back doorway;
  - district record stone, `<site>` / `.entry` / `.work` anchors, quest frames, enemy posts, boss arenas, event phase anchors and hazards: derived at runtime from `site.at` / `size` / `facing` as before.
- **Positions moved:** all 102 batch sites (table below); with them every socket, step marker, rite fixture, lineage plaque, record stone and derived anchor of those sites. The 138 E SITES sites are byte-for-byte unchanged (checked against the previous `Exploration047`).

### B. The 23 other districts get their content

S.D02-S.D09, M.D02, M.D04-M.D06, M.D08-M.D10, A.D02-A.D05, A.D07-A.D10, through the same generator:

| Content | Placed | How |
|---|---|---|
| PLANNED sockets (B02 `SOCKETS.csv`) | 558 (967 in all) | storage room of their planned site, archetype + district pool as D03 |
| Secrets (`Secrets_120`) | 56 (100 in all) | three ordered steps at the bible step sites; same `discovery:<id>` receipt and `CLAIM.<id>` durable claim, Atlas entry, reward rule as D03 |
| Rites (`Rituals_40`) | 23 (40 in all) | Read Rune -> Detect Resonance -> Ground Conduit in the site 2 work room; solves step 1 of its secret; runes `Rite<district>` + 69 strings in the generated block |
| Lineage inscriptions | 0 new | all 49 `Lineage_Discoveries_49` sites are in the D03 batch districts (already physical) |
| District record stones | 23 (40 in all) | `AtlasSite` stone in front of site 2 |

- **Items:** `items047.py gen` clears `sourcePending` on the 207 pool items of these districts (now 70 catalogue items stay pending). Grimoire (Chapter C rule, versioned receipts): Arcana v6/258 (+60), Artifacts v6/269 (+16), Armory v4/296 (+131), Atlas v3/106 (+56 secrets).
- **Quests:** the two finales gated on secrets outside the old batch (`GDE.Quest.S.D06.4` on `GDE.Secret.S.D06.1`, `GDE.Quest.M.D06.4` on `GDE.Secret.M.D06.1`) are no longer seams: `QuestRules047.secretSeams` reads `Exploration047`, so they (and `GDE.Quest.Region.S.2` / `Region.M.2` after them) are offered once the secret is found. No `quests047.py` change was needed. All 40 NPC rumors now point at an explored secret.
- **Secret rewards:** the bible `GDE.Flex.*` artifacts still have no template (C seam); the D03 fallback rule picks the first unused district-pool valuable / gear, so the 56 new rewards are district items too.

### Tests

- `tests/World047D.spec.luau` (new, 11): spec conformance of all 240 sites (footprint, floor, rooms, access, locks, host sites), Hollowmere terrain cuts, socket counts per district and site against the plan, every secret and rite of the 40 districts bound at a built site, built markers / containers / fixtures / record stones, pool items live, content in the right room and nothing overlapping.
- Adjusted: `Explore047` (967 sockets, 100 secrets, 40 rites, 374 live pool items, 70 pending, Grimoire versions), `Sites047` (all 240 SPEC-BUILT, the builder test covers H, boss arenas clear the retained Hollowmere buildings too), `Seams047D` (8 gated finales offered; 40 rumor targets), `Seams047C` (Armory v4 / Arcana v6).
- Green and unchanged: `Npcs047`, `Quests047`, `Enemies047`, `Bosses047`, `Events047`, `Caravans047`, `UtilityMagic047`, `Items047`, `Grimoire046`.

### Studio check (parent)

Setup: Workspace attributes `PlaceKind = "Map"`, `Feature_AuthoredWorld`, `Feature_Exploration047`, `Feature_Achievements` = true, plus the map:
- part 1: `MapId = "Silverport"` and `Feature_RegionSilverport = true`;
- part 2: `MapId = "Map1"`.

1. **Built (Silverport).** Press Play. No `[ExploreWorld]` warning in Output. Server `execute_luau`:
   - `workspace.Exploration` holds 60 site models and 10 `District record` parts;
   - `#CollectionService:GetTagged("ExploreStep")` is 75 (25 S secrets x 3);
   - containers with `SocketId` matching `^GDE%.Socket%.S%.` number 242.
2. **Socket search (S.D02).** Teleport next to `GDE.Socket.S.D02.01` (in the storage room of Canalweft site 1) and set `MoveGuardReset` to the root Position. Fire `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` on its search prompt as a Ghost: loot or the empty notice, no crime.
3. **Secret (S.D02).** For `GDE.Secret.S.D02.1`, fire the markers `.step.2` then `.step.3` → "trail starts again". Then `.step.1`, `.step.2` (on a roof: ladder) and `.step.3` → "Secret found", the reward in the stash, `Receipts["discovery:GDE.Secret.S.D02.1"]`, `Quests.ItemClaims["CLAIM.GDE.Secret.S.D02.1"]` and `Progress.Atlas`. Again → "already recorded".
4. **Rite (S.D02).** `ServerStorage.DebugSetLoadout:Fire(player, {"ReadRune","DetectResonance","GroundConduit"})`. In the work room of `GDE.Site.S.D02.2`, cast them on `Rite:GDE.Ritual.S.D02:1/2/3` in order → "Rite ... complete" and step 1 of its secret (`Exploration047.RiteById["GDE.Ritual.S.D02"].secret`) done. A wrong order → "falls apart".
5. **Record.** "Record in Atlas" on the S.D02 `District record` stone → Atlas entry `S.D02`.
6. **Rebuilt H site (Map1).** Stop, set `MapId = "Map1"`, Play. `workspace.Exploration` holds 60 site models.
   - Walk to `workspace.Exploration["Site anchors"]["GDE.Site.H.D01.6.entry"]` (set `MoveGuardReset`). The Under-Market Cellar is a 44 x 34 locked building. Break in through the door (crime consent, you turn Red), take the `Descent` truss down into the basement (the terrain is cut open, no grass inside) and search a sealed vault in the storage room.
   - `GDE.Site.H.D01.5` (Coin Repair Booth): stairs to the upper floor, where its sockets stand; ladder to the roof.
   - Room zones: parts named `Room` with `RoomId` / `RoomLevel` in each site model.
7. Remove the Workspace attributes afterwards.

### Positions moved (the 102 D03 batch sites; generated once from the previous and the new `Exploration047`)

<details><summary>102 rows</summary>

| Site | D03 greybox (x, z, door) 22x18 | Now (x, z, door, WxD) |
|---|---|---|
| GDE.Site.H.D01.1 | 28, 64, N | 34, 118, N, 36x28 |
| GDE.Site.H.D01.2 | 58, 64, N | 34, 72, N, 28x24 |
| GDE.Site.H.D01.3 | 88, 64, N | 52, 240, N, 32x30 |
| GDE.Site.H.D01.4 | 28, 104, N | -34, 174, N, 32x26 |
| GDE.Site.H.D01.5 | 58, 104, N | -74, 56, N, 18x24 |
| GDE.Site.H.D01.6 | 88, 104, N | -244, 80, N, 44x34 |
| GDE.Site.H.D02.1 | -238, 6, N | 98, 258, N, 36x28 |
| GDE.Site.H.D02.2 | -208, 6, N | -230, -142, S, 28x24 |
| GDE.Site.H.D02.3 | -178, 6, N | -168, -252, S, 32x30 |
| GDE.Site.H.D02.4 | -238, 86, N | -176, -204, S, 32x26 |
| GDE.Site.H.D02.5 | -208, 86, N | -260, -22, N, 18x24 |
| GDE.Site.H.D02.6 | -178, 86, N | -278, -78, S, 44x34 |
| GDE.Site.H.D03.1 | -100, 232, N | -88, 282, N, 36x28 |
| GDE.Site.H.D03.2 | -70, 232, N | -94, 236, N, 28x24 |
| GDE.Site.H.D03.3 | -40, 232, N | -40, 288, N, 32x30 |
| GDE.Site.H.D03.4 | -100, 272, N | -84, 98, S, 32x26 |
| GDE.Site.H.D03.5 | -70, 272, N | -48, 240, N, 18x24 |
| GDE.Site.H.D03.6 | -40, 272, N | -188, 102, S, 44x34 |
| GDE.Site.H.D04.1 | 114, 198, N | 168, 208, N, 36x28 |
| GDE.Site.H.D04.2 | 144, 198, N | 86, 154, N, 28x24 |
| GDE.Site.H.D04.3 | 174, 198, N | 122, 210, N, 32x30 |
| GDE.Site.H.D04.4 | 30, 144, N | 96, 58, S, 32x26 |
| GDE.Site.H.D04.5 | 60, 144, N | 94, 110, N, 18x24 |
| GDE.Site.H.D04.6 | 90, 144, N | 162, 302, N, 44x34 |
| GDE.Site.H.D05.1 | 280, -88, N | 310, -78, N, 36x28 |
| GDE.Site.H.D05.2 | 310, -88, N | 360, -118, N, 28x24 |
| GDE.Site.H.D05.3 | 340, -88, N | 404, -160, N, 32x30 |
| GDE.Site.H.D05.4 | 292, -270, S | 358, -170, S, 32x26 |
| GDE.Site.H.D05.5 | 322, -270, S | 374, -216, S, 18x24 |
| GDE.Site.H.D05.6 | 352, -270, S | 366, -266, S, 44x34 |
| GDE.Site.H.D06.1 | -90, -106, S | -184, -156, S, 36x28 |
| GDE.Site.H.D06.2 | -60, -106, S | -94, -114, S, 28x24 |
| GDE.Site.H.D06.3 | -30, -106, S | -216, -40, S, 32x30 |
| GDE.Site.H.D06.4 | -238, -66, S | -50, -92, S, 32x26 |
| GDE.Site.H.D06.5 | -208, -66, S | -90, -40, S, 18x24 |
| GDE.Site.H.D06.6 | -178, -66, S | -222, -92, S, 44x34 |
| GDE.Site.H.D07.1 | 100, -74, N | -82, -326, S, 36x28 |
| GDE.Site.H.D07.2 | 130, -74, N | 138, -74, N, 28x24 |
| GDE.Site.H.D07.3 | 160, -74, N | -34, -328, S, 32x30 |
| GDE.Site.H.D07.4 | 44, -338, S | 38, -282, S, 32x26 |
| GDE.Site.H.D07.5 | 74, -338, S | 76, -328, S, 18x24 |
| GDE.Site.H.D07.6 | 104, -338, S | -40, -380, S, 44x34 |
| GDE.Site.H.D08.1 | 114, -258, S | 166, -308, S, 36x28 |
| GDE.Site.H.D08.2 | 144, -258, S | 122, -266, S, 28x24 |
| GDE.Site.H.D08.3 | 174, -258, S | 120, -314, S, 32x30 |
| GDE.Site.H.D08.4 | 114, -298, S | 168, -260, S, 32x26 |
| GDE.Site.H.D08.5 | 144, -298, S | 76, -266, S, 18x24 |
| GDE.Site.H.D08.6 | 174, -298, S | -136, -368, S, 44x34 |
| GDE.Site.H.D09.1 | -268, 178, S | -138, 264, N, 36x28 |
| GDE.Site.H.D09.2 | -238, 178, S | -184, 260, N, 28x24 |
| GDE.Site.H.D09.3 | -208, 178, S | -264, 214, S, 32x30 |
| GDE.Site.H.D09.4 | -200, 258, N | -250, 166, S, 32x26 |
| GDE.Site.H.D09.5 | -170, 258, N | -204, 170, S, 18x24 |
| GDE.Site.H.D09.6 | -140, 258, N | -194, 310, N, 44x34 |
| GDE.Site.H.D10.1 | -314, -224, N | -266, -198, N, 36x28 |
| GDE.Site.H.D10.2 | -284, -224, N | -310, -216, N, 28x24 |
| GDE.Site.H.D10.3 | -254, -224, N | -216, -244, N, 32x30 |
| GDE.Site.H.D10.4 | -314, -184, N | -392, -242, N, 32x26 |
| GDE.Site.H.D10.5 | -284, -184, N | -262, -244, N, 18x24 |
| GDE.Site.H.D10.6 | -254, -184, N | -318, -160, N, 44x34 |
| GDE.Site.S.D01.1 | -30, -110, N | -47, -106, N, 36x28 |
| GDE.Site.S.D01.2 | 0, -110, N | 2, -108, N, 28x24 |
| GDE.Site.S.D01.3 | 30, -110, N | 49, -105, N, 32x30 |
| GDE.Site.S.D01.4 | -30, -154, S | 13, -189, S, 32x26 |
| GDE.Site.S.D01.5 | 0, -154, S | 55.5, -188, S, 18x24 |
| GDE.Site.S.D01.6 | 30, -154, S | -42.5, -193, S, 44x34 |
| GDE.Site.S.D10.1 | 610, 270, S | 593, 266, S, 36x28 |
| GDE.Site.S.D10.2 | 640, 270, S | 642, 268, S, 28x24 |
| GDE.Site.S.D10.3 | 670, 270, S | 689, 265, S, 32x30 |
| GDE.Site.S.D10.4 | 610, 314, N | 653, 349, N, 32x26 |
| GDE.Site.S.D10.5 | 640, 314, N | 695.5, 348, N, 18x24 |
| GDE.Site.S.D10.6 | 670, 314, N | 597.5, 353, N, 44x34 |
| GDE.Site.M.D01.1 | -30, -110, N | -47, -106, N, 36x28 |
| GDE.Site.M.D01.2 | 0, -110, N | 2, -108, N, 28x24 |
| GDE.Site.M.D01.3 | 30, -110, N | 49, -105, N, 32x30 |
| GDE.Site.M.D01.4 | -30, -154, S | 13, -189, S, 32x26 |
| GDE.Site.M.D01.5 | 0, -154, S | 55.5, -188, S, 18x24 |
| GDE.Site.M.D01.6 | 30, -154, S | -42.5, -193, S, 44x34 |
| GDE.Site.M.D03.1 | 290, -110, N | 273, -106, N, 36x28 |
| GDE.Site.M.D03.2 | 320, -110, N | 322, -108, N, 28x24 |
| GDE.Site.M.D03.3 | 350, -110, N | 369, -105, N, 32x30 |
| GDE.Site.M.D03.4 | 290, -154, S | 333, -189, S, 32x26 |
| GDE.Site.M.D03.5 | 320, -154, S | 375.5, -188, S, 18x24 |
| GDE.Site.M.D03.6 | 350, -154, S | 277.5, -193, S, 44x34 |
| GDE.Site.M.D07.1 | 130, 270, S | 113, 266, S, 36x28 |
| GDE.Site.M.D07.2 | 160, 270, S | 162, 268, S, 28x24 |
| GDE.Site.M.D07.3 | 190, 270, S | 209, 265, S, 32x30 |
| GDE.Site.M.D07.4 | 130, 314, N | 173, 349, N, 32x26 |
| GDE.Site.M.D07.5 | 160, 314, N | 215.5, 348, N, 18x24 |
| GDE.Site.M.D07.6 | 190, 314, N | 117.5, 353, N, 44x34 |
| GDE.Site.A.D01.1 | -30, -110, N | -47, -106, N, 36x28 |
| GDE.Site.A.D01.2 | 0, -110, N | 2, -108, N, 28x24 |
| GDE.Site.A.D01.3 | 30, -110, N | 49, -105, N, 32x30 |
| GDE.Site.A.D01.4 | -30, -154, S | 13, -189, S, 32x26 |
| GDE.Site.A.D01.5 | 0, -154, S | 55.5, -188, S, 18x24 |
| GDE.Site.A.D01.6 | 30, -154, S | -42.5, -193, S, 44x34 |
| GDE.Site.A.D06.1 | -30, 270, S | -47, 266, S, 36x28 |
| GDE.Site.A.D06.2 | 0, 270, S | 2, 268, S, 28x24 |
| GDE.Site.A.D06.3 | 30, 270, S | 49, 265, S, 32x30 |
| GDE.Site.A.D06.4 | -30, 314, N | 13, 349, N, 32x26 |
| GDE.Site.A.D06.5 | 0, 314, N | 55.5, 348, N, 18x24 |
| GDE.Site.A.D06.6 | 30, 314, N | -42.5, 353, N, 44x34 |

</details>
