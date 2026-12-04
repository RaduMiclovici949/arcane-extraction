# 0.47 D03: functional exploration (area EXPLORE)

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
| 138 site briefs (23 districts x 6) + their 558 PLANNED sockets; 40 neighborhood (`*.HOME.*`) briefs | D (next batch) / F-G (neighborhoods) |
| 56 secrets and 23 rites in districts outside the batch | D |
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
2. **Public socket.** Move the player next to `GDE.Socket.H.D01.01` (Market Weighhouse at about 28,0,64). Set `MoveGuardReset` to the new root Position. Search with `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` as a Ghost. Expect loot (or the empty notice) and no crime. Repeat on a `GDE.Socket.H.D01.03` sample crate: refused without a permit.
3. **Restricted site.** At `GDE.Site.H.D01.6`, trigger the door's break-in prompt: the crime consent flow runs and you turn Red. Searching the sealed vault inside then works.
4. **Host sockets.** Open the Mill Basement (loose plank, as before) and search `GDE.Socket.H.D04.06`.
5. **Secret.** For `GDE.Secret.H.D01.1`, fire the prompts of its markers `GDE.Secret.H.D01.1.step.2` and then `.step.3` → "trail starts again" (no reward). Then fire `.step.1`, `.step.2` (on the roof of site 5) and `.step.3` → "Secret found", the item in the stash, `Receipts["discovery:GDE.Secret.H.D01.1"]` and `Progress.Atlas`. Fire all three again → "already recorded".
6. **Rite.** Give the player Read Rune, Detect Resonance and Ground Conduit (`ServerStorage.DebugSetLoadout:Fire(player, {"ReadRune","DetectResonance","GroundConduit"})`). In the Market Bread Oven (site 2), cast them on `Rite:GDE.Ritual.H.D01:1/2/3` in order. Ground needs the conductor charged; it starts charged. Expect "Rite ... complete" and step 1 of `GDE.Secret.H.D01.1` done. A wrong order → "falls apart".
7. **Lineage.** Set the profile's lineage to `Ashborn` (an IdentityService test hook, or read with whatever lineage you have) and read `Lineage:GDE.LineageLore.Ashborn` at Bramblewood site 1. Expect the rune text, plus the journal entry only for an Ashborn reader (`Unlocks.LineageLore_Ashborn`).
8. **Atlas / factions.** Trigger "Record in Atlas" on the H.D01 district record. Expect the Atlas entry and, on integration, a faction district visit credit.
9. **Other regions.** Set `MapId` to the Silverport map with its region flag. The annex south of S.D01 (z -80..-184) holds 6 sites; walk onto it from the district cell.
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
