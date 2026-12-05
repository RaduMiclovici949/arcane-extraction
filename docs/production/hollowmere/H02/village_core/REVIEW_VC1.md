# H02 village core: batch review VC1 (A7)

Branch `development/hollowmere-production`. Nothing is merged, published or saved in Studio. No upload was made for this batch: see §6, which needs a founder decision.

## 1. What was built

The whole village core of masterplan r5 is built in Blender as one place on the H01v2 terrain:
- **12 finished buildings**, each with full interiors and its own yard;
- **the site works** between them;
- **the underground**: the Under-Market Cellar (U01) and the core section of the sewer (U02);
- **the Town Hall (P10, D02)** as a placed mass only, with its steps and the sewer shaft.

Builders: `tools/hollowmere/h02/village/` (`kit.py` construction rules from v006, `b_<plot>.py` per building, `site.py`, `under.py`, `scene.py`, `views.py`, `village_export.py`, `crosswalk_check.py`).

| Plot | Building | One-glance identity | Tris |
|---|---|---|---|
| P01 | Weighhouse | open ashlar arcade with the public scale; close-studded ochre hall above; hipped slate with the bell cupola; newel stair core down to U01 | 37.2k |
| P02 | Mayor's House | the only symmetric all-ashlar house: pedimented doorcase, stone mullion windows, twin end stacks, raised forecourt with ball-finial gate piers, walled garden | 43.8k |
| P03 | Watch Post | squat rubble lock-up: bell-cote on the front, barred cell window, rota board under a drip hood, mounting block, kit-store lean-to | 11.2k |
| P04 | Bakery | leaning jettied upper floor over a rubble shopfront with stall board; brick oven house with dome oven and flue; Perrin's garret | 38.7k |
| P05 | Jeweler | ashlar tower-house: barred windows, oriel lookout on brackets, external stair to the booth, crow-stepped gables; the trapdoor and the back breach slit reach an antechamber, the vaulted strongroom lies under the shop behind a breach door | 34.5k |
| P06 | Apothecary | thick sage walls under a half-hipped thatch, eyebrow hood over the door, raised stoep; walled herb court with drying shelter | 32.6k |
| P07 | Smithy | open front bay with oak lintel, forge hood and the massive stack, charcoal lean-to; Hobb Ember's loft | 20.3k |
| P08 | Linen Loft | rose plaster, double jetty, steep gable to the market with loft door, hoist beam and bale; loom floor; drying poles | 35.3k |
| P09 | Scalehand Cottage | rubble ground storey, timber cross gable, two dormers, long catslide over the rear outshot; Edda's front garden | 25.2k |
| P11 | Thorn House | rendered house with paired windows, kitchen yard, rain butt and lead downpipe | 21.9k |
| P12 | Holt House | rubble ground floor, jettied framed upper floor, steep slate gable to the street, woodstore | 22.7k |
| P13 | Granary | open undercroft sack bay, hoist door and pulley, chalk tally door, tile roof | 23.1k |
| KIT | shared units (casements, doors, furniture, lanterns...) | counted once (instanced) | 57.5k |
| SITE | quay wall, river steps, well, hatch, Market Street gutter + stepped footway, 5 stalls, belvedere, P10 mass, fences, back gardens, roof ladders | | 27.4k |
| UNDER | U01 cellar (7 rooms and passages) + U02 sewer core section | | 16.3k |
| | **total** | | **448k** |

## 2. Settlement logic

- **Street sequence:** bridge → quay (31) → upper square (33.5) → Market Street climbing to the market place on the crest (40–41) → Town Hall podium.
- **Who lives where and why:**
  - Edda Scalehand works in the Weighhouse and lives in Scalehand Cottage across the market;
  - the baker sleeps above the shop and Perrin in the oven-house garret;
  - Hobb Ember sleeps in the smithy loft;
  - the Mayor's house fronts the square; the Watch Post stands at the bridgehead.
- **Back of house:** the Back Lane yards are where daily life shows:
  - the Bakery yard wall on the Oven Passage;
  - Thorn House's garden with its woodpile, washing line and beds;
  - the Granary's hen house;
  - the Linen Loft drying poles and the Apothecary's herb court;
  - the roof ladders up from the Back Lane yards.

## 3. Underground and gameplay mapping

- **U01 Under-Market Cellar** (GDE.Site.H.D01.6), entered only by the restricted newel stair in the Weighhouse stair core:
  - The stair's foot (world 28.0) opens into a vestibule.
  - A stepped descent leads to the work room (bread-shaped stalactites, GDE.Quest.H.D01.4).
  - From there: the branch chamber (sealed vaults D01.06 and D01.12), storage (D01.18) and the hidden retreat (D01.24).
  - The exit is a part-broken bricked arch to a newel stair down to the sewer.
  - Rooms have 9–11 studs of headroom for the third-person camera, with 3 or more studs of cover kept under the market.
- **U02 sewer:**
  - a brick barrel on the plan line (floor 12, crown 18, under the river with 3.7 clearance);
  - side walkways and channel water;
  - shafts at the square hatch (break-in) and at the Town Hall steps;
  - six nooks: legacy 130–133 (SewerNook) and 134–135 (SmugglersLockbox);
  - eight GiantRat spawns;
  - the hidden Sewer Outfall extraction behind a grille.
- **Basements in buildings:**
  - the Jeweler strongroom (breach door);
  - the Granary undercroft;
  - the Weighhouse stair core.
- **Crosswalk:** `crosswalk_check.py` resolves **101 / 101** rows of `masterplan/CROSSWALK.md` to a placed socket in the right host. That covers:
  - legacy containers 036–039, 059–076, 130–135;
  - every NPC work, home and bed;
  - the 0.47 site anchors D01.1–6 (anchor + entry);
  - sealed vaults, quests and side quests;
  - WATCH.002, the well, the gates and the roof ladders.

  The full table is in `village_core/CROSSWALK_CHECK.md`.

## 4. Evidence

The Blender renders are in `village_core/renders/` (EEVEE, game-like sun):
- **aerials:** `core_aerial`, `core_aerial_se`;
- **street-level walks** (eye 7 studs over the ground): `walk_square`, `walk_square_north`, `walk_street`, `walk_weighhouse_west`, `walk_market_north`, `walk_market_south`, `walk_back_gardens`, `walk_oven_passage`;
- **underground:**
  - `xray_under` and `xray_u01` (terrain and buildings hidden);
  - `u01_vestibule` (the Weighhouse newel seen from the cellar);
  - `u01_work`, `u01_branch`, `u02_tunnel` (carried lantern only);
- **buildings:** `P*_front` and the other building views;
- **local GLB inspection:** `glb_reimport_aerial` shows both export files re-imported into an empty Blender. Everything lands in place on the shared anchors, textures intact:
  - A: 392 meshes, 299k triangles with instances;
  - B: 317 meshes, 212k triangles;
  - 31 materials;
  - largest mesh 14.5k triangles, under the 20k MeshPart cap.

The export files are `art/export/H02_VillageCore_v001_A.glb`, `_B.glb` and `.layout.json`. They are local only: not uploaded and not committed.

## 5. Known deficiencies (honest list)

- **No Studio views yet.** Studio integration needs the upload (§6).
- **P10 Town Hall** is a mass only, as planned (D02 is its own batch).
- **Underground finish** is first pass:
  - The vaults are faceted (10 segments).
  - The sewer has no silt, debris or rat runs as geometry yet.
  - The U01 rooms are furnished thinly beyond the work room and storage.
- **Small interiors are hard to frame:** the Jeweler shop view is left out (the stair and counter fill a 8 × 11 room). Its interior is built and listed in §1.
- **Market stalls:** the awnings read thin from below.
- **Colliders are exported per target but not yet verified in Studio.** Doors, stairs and the newel need a Studio walk.
- **The terrain grading** under the plots is applied in Blender. Basement carve volumes are in the layout (P01 newel shaft, P05 undercroft). The Studio form (Config/Landscape village-core layer + air-carve volumes for U01/U02) is not written yet.

## 6. Decision needed: upload budget

- **The limit:** Roblox Open Cloud accepts one model file of at most 20 MB per call.
- **The whole core does not fit:** it exports to a single 27.8 MB GLB (447k triangles, 1.8 MB of JPEG textures).
  - Even without any bevels it is 21.4 MB (314k triangles).
  - The bulk is the coursed stonework and slate that carry the look.
- **The split fits:** two GLBs, written locally and inspected:
  - **A**: P01, P04, P08, P06, P05, P02 (17.0 MB);
  - **B**: P03, P07, P09, P11, P12, P13 + site + underground (12.6 MB).
- **The cost:** the split uses uploads 3 **and** 4, which leaves no reserve upload for revisions after review.

| Option | What happens | Cost |
|---|---|---|
| **A. Split into two uploads (3 + 4)** (recommended) | The core goes into Studio at full quality; I take Studio views, wire the layout and verify colliders and sockets | No upload left for revisions; any fix after review needs new upload authority |
| B. Optimise to one upload (3) | Cut about 30% of the geometry: coarser stone courses, fewer separate slates, no bevels | Visibly coarser buildings; looks-first (A7) is compromised |
| C. Authorise more uploads | Upload 3 + 4 now and keep a reserve for revision | Needs an extension of the upload authority |
