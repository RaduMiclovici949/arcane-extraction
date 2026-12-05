# Hollowmere — golden-sample review and production scope reconciliation

> **Superseded as the requirement source by [`FOUNDER_PRODUCTION_CONTRACT.md`](FOUNDER_PRODUCTION_CONTRACT.md)** (2026-12-05).
> This file stays as the evidence and audit behind it. Corrections in the contract: 40 named NPCs (not 22),
> triangle figures are investigation targets (OPT-01), and §8 typology and §9 refinements are expanded (ARC-02, GS-07/09).

Answer to the founder's "Golden Sample Review & Complete Production Scope Reconciliation" (2026-12-05).
Verified against the repository at `development/hollowmere-production`, the 0.5 Bible v1.3
(`reference-archives/05_bible_v1.3/ae05_bible`: Contracts 06/07/08, Chapters 06/07, `QA/OPEN_GATES.md`),
the 0.47 bible data (`Buildings_280`, `Districts`, `NPCs_180`), the 0.4.2 catalog (`content/0.4.2/catalog`) and
`docs/audits/0.49/CHECKPOINT.md`. **[C]** = canonical requirement (source named). **[P]** = my proposal, open to
founder change. Counts are from the files, not from memory.

## 0. Stage definitions (until now only in the founder's chat; recorded here)

| Stage | Founder definition (condensed) |
|---|---|
| H01 | Geography (approved as H01v2) |
| H02 | Architecture and interiors: one representative building, then batches; stairs to real levels; coherent interiors |
| H03 | Environmental art and life: vegetation, materials, furniture, props, lighting, water, atmosphere, movement, storytelling; grass and fog never obstruct |
| H04 | Player experience and traversal: camera, walk, sprint, jump, dodge, climb, broom flight (up/down-only defect), collision, interaction targeting |
| H05 | Combat, enemies, bosses: projectile origins, aim, raycasts, grass not obstructing, no phantom projectiles, enemy heal/reset/oscillation; founder fights every boss |
| H06 | NPCs: placement, appearance, movement, idle, dialogue, stacking, prompts respect walls, no internal terms |
| H07 | Loot, building exploration, burglary: container content (founder saw ≤ 2 items), differentiation, infiltration, heists (0.49 EN03) |
| H08 | Quests, events, secrets, discoveries: Last Harvest, permits, objective lifecycle |
| H09 | Extraction and regional integration: full expeditions, Watch, arrest, Waygates, settlement |
| H10 | Complete founder acceptance |
| Then | The Wizard's Tavern |

## 1. Implemented (with evidence)

- **H01v2 geography** — approved. It is a **Studio preview only** (`Workspace.LandscapePreview = "Hollowmere"`,
  `MapBuilderService.landscapePreview`): terrain, placeholder massing, falls, trees. No runtime consumer uses it yet.
- **H02 cottage v005** — approved as the quality foundation. In Studio: break-in, door swing and relock, window climb,
  both containers, night lights (`H02/cottage/screens/`).
- **Persistence (new, this pass):**
  - *Runtime*: `Util/ArtAssembly` + generated `Config/ArtAssets` rebuild `ServerStorage.MapAssets.Cottage` from Roblox
    asset 82746184324906. Proof: with the session model moved out of the place, Play built the preview cottage from the
    asset in 2 s with all 7 prompts; a part-by-part comparison against the session model gives 55/55 parts equal
    (≤ 0.01 stud), the same mesh ids and the same hinge.
  - *Source*: `tools/hollowmere/h02/rebuild.py` rebuilds textures, scene, GLB, layout and .blend headless from the repo.
    Two runs with different `PYTHONHASHSEED` give identical layout JSON and GLB JSON chunk. Positions, indices, normals
    and images are bit-identical; UVs/tangents differ by float noise only (≤ 2.4e-7 / 1.5e-3). All 23 textures
    regenerate byte-identically.
  - The audit found two non-reproducible recipe defects, now fixed:
    - v002–v005 were built with a run-time source patch (no Props bevel) that was never committed. The patch is now in
      `cottage_scene.py`.
    - Plinth stones were seeded with Python `hash()`, which changes per process. They now use `zlib.crc32`.

    Consequence: v005's exact plinth stone pattern exists only in the v005 GLB and the Roblox asset. Both are preserved;
    v006 onward is fully reproducible.
- **Runtime gameplay world (0.47–0.49), on the legacy coordinate system:**
  - legacy layout `Config/Layouts/Hollowmere` with 43 building entries (incl. 4 inn rooms, 4 tents and the 5 underground spaces) and 135 containers;
  - 60 Exploration047 sites, of which 10 are basements, with 240 sockets and 25 secrets;
  - 20 roster NPCs plus 22 catalog NPCs, 80 Quests047 and 60 catalog quests;
  - 16 enemy types, 2 bosses plus a wandering boss, 8 wildlife, 21 events, 43 gathering nodes, 10 trails, 3 deep routes.
- **0.47 micro-dungeon removal did not remove ordinary underground spaces.** The exclusion covers only GDE-C06
  procedural micro-dungeons (`Config/Activities` ExcludedScopes/Categories, `tests/Discovery048`). Bible Ch.06 [C]:
  "Do not model micro-dungeon room sets; ordinary basements/underground remain." Both kinds are built at runtime:
  legacy underground rooms by `MapBuilderService.undergroundShell`, the 10 basements by `ExploreWorld` + `terrainCuts`.

## 2. Scheduled later (in an existing stage, not started)

H03 global light/atmosphere/vegetation; H04 traversal and broom; H05 combat/bosses; H06 NPCs; H07 loot/heists;
H08 quests/secrets; H09 extraction/Watch. The 0.49 open items in `CHECKPOINT.md` are assigned in §7.

## 3. Partial or underspecified

- **Settlement layout**: H01v2 massing is placeholder. Buildings intersect roads and do not cover the canonical roster
  (founder finding; confirmed by the generator, which places fixed blocks with no road test, `tools/hollowmere/hollow.py`
  `massing`).
- **Underground in H01v2**: none is built in the preview. Legacy depths assume flat ground at y = 0 (Crypt −18, Mill
  Basement −14, Sewers −16, basements −10). H01v2 ground is at +11…+131 and terrain is solid down to −40, so there is
  ample depth, but every underground space needs re-deriving from its new host's floor.
- **NPC homes**: all 22 catalog NPC `home` anchors point at the site `H.HOME` with `runtimeBinding: "pending"`
  (301/301 H anchors pending). No canonical NPC has a physical home yet.
- **Window/door/container rules for non-cottage types**: proven on one type only.
- **The character knockdown** (§6, item 5).

## 4. Missing (no owner or no artefact yet)

1. **The runtime binding of H01v2 (Contract 06 §3 crosswalk) [C].** Every gameplay coordinate is still the legacy grid,
   for example Salt Harbor sites at x 310–404 / z −78…−266, while H01v2 puts the harbour at (150, 388). Nothing maps
   the 43 legacy building entries, 60 sites, 240 sockets, 301 anchors, spawns, routes and extraction points onto H01v2.
   No stage owned this.
2. **Spatial review manifest [C]** (Contract 08 §7, `QA/SPATIAL_REVIEW_TEMPLATE.json`): not populated for any building.
3. **Room/door graphs** for the 60 sites and legacy buildings [C] (Contract 06 workflow 2).
4. **Real-device mobile and representative-settlement performance [C]** (Ch.06 "World lighting and validation").
   Blocked: a real phone needs a published test place, which is not authorized (§10).
5. **Atlas/minimap rebuild** after relocation [C] (Contract 08 §4): no stage named it.

## 5. Source files

- **Art:**
  - `tools/hollowmere/h02/` holds `cottage*.py`, `textures.py`, `rebuild.py` and `studio_assemble.py --module`;
  - export `art/export/H02_Cottage_v005.layout.json`;
  - binaries (GLB 10 MB, .blend 26 MB, textures 3.5 MB) are regenerable and untracked; the repo has no LFS.
- **Runtime:**
  - `src/server/Config/ArtAssets.luau` is generated; `src/server/Util/ArtAssembly.luau`;
  - `MapBuilderService.previewCottage` / `landscapePreview`;
  - landscape `src/server/Config/Landscape/*`.
- **Gameplay data to crosswalk:**
  - `Config/Layouts/Hollowmere.luau`, `Config/Exploration047.luau`, `Config/Quests047.luau`, `Config/Bosses047.luau`;
  - `server/Config/NpcRoster047.luau`, `Config/DeepExpeditions.luau`, `server/Config/TreasureTrails.luau`;
  - `content/0.4.2/catalog/{anchors,npcs,regions}.json`.
- **Canon:**
  - Bible v1.3 Contracts 06–08 and Ch.06/07;
  - 0.47 D data `Buildings_280.json` (70 H briefs: 60 bound to runtime sites, 10 = Willowbrook `H.HOME`, the
    neighbourhood place, out of expedition scope) and `Districts.json`.

## 6. Corrections needed before scaling

1. **Founder approval of the settlement masterplan (§8) before any building batch.** No art at the current massing
   coordinates.
2. **One crosswalk, one switch [P].** Build the relocation crosswalk with the masterplan. Move the runtime from the
   legacy grid to H01v2 at the end of H02, in one integration step that updates every consumer together, so H03–H09
   are tested in the real world. The alternative (legacy runtime until H09) means re-testing everything twice.
3. **v006 golden-sample refinements (§9)** and Box collision fidelity set at import. Game scripts cannot write
   `CollisionFidelity`; the v005 meshes run at Default with collisions off.
4. **Per-type complexity allocation (§10)**: v005 is 87.6k triangles. Whether that is too heavy at settlement scale is a
   measurement question, not a count rule (founder 2026-12-05: contract OPT-01..05).
5. **The knockdown.** Not reproduced in two traced replays (Red after burglary + theft; teleport and real walk; 65 s
   Red at the window), with a server health trace and every remote logged. Facts:
   - the original "You're down!" came within 4 s of a window hold while the prompt was disabled, so no climb code ran;
   - no damage was seen in the replays.

   Ruled out: the climb, a fall from the teleport, the wall collider (split earlier, unchanged). Remaining candidates:
   Watch/constable or hazard/event damage while Red. Next [P]: assign it to H04 (collision/traversal) with H05
   (damage). Keep the remote logger, and add a Studio-only death-cause print from `DeathService` `lastHit`, so the next
   occurrence names its source.

## 7. H01–H10 responsibility matrix (gaps filled)

| Requirement | Stage | Status / note |
|---|---|---|
| Terrain/geography | H01 | done; refinement allowed throughout |
| Settlement masterplan, roads, plots, building placement | **H02** | **added to H02** (was implicit) |
| Crosswalk + runtime switch to H01v2 (all consumers) | **H02 end** | **new task, no prior owner** |
| Building shells, interiors, stairs, basements/cellars, hatches, foundations vs terrain | H02 | cottage only |
| Underground spaces (5 legacy + 10 basements), shells and connections | H02 (host building's batch) | not started |
| Golden-sample artistic refinements v006 | H02 | §9 |
| Attachment points: smoke, window glow, lanterns, signs | H02 (sockets) → H03 (effects) | partial |
| Global light, grade, fog, weather, day/night, wind, fireflies, water, falls, vegetation, ambient audio | H03 | — |
| Camera/collision in interiors and tunnels, doors, ladders, broom, mobile controls | H04 | broom defect open |
| Atlas/minimap and navigation rebuild | **H04** | **added** (no owner) |
| Knockdown investigation | **H04/H05** | **added** |
| Bosses in their arenas (Reedwheel in the D04.6 culvert, Mournroot in the D08.6 ossuary), boss reset heals to full | H05 | 0.49 open |
| NPC placement, homes/work/routes from the roster, Talk steals E | H06 | 0.49 open |
| Container content, burglary, heists (EN03), all deep-site prompts enabled at once | H07 | 0.49 open |
| Last Harvest 2–3, permits, secrets, QuestCopy wording | H08 | 0.49 open |
| Extraction total, arrest run, Watch, Waygates, deep expeditions | H09 | 0.49 open |
| Performance: per-stage budget check; representative settlement PC + mobile | every stage → H10 | §10 |
| Spatial manifest (SC01–08) per building family | H02 → H10 | missing |
| Willowbrook (`H.HOME`, neighbourhood place) | **unassigned** | **founder decision**: after the Tavern? |

**H10 gate must include:**
- every row above;
- the 0.49 `CHECKPOINT.md` items;
- crosswalk regression: no stale coordinates, every socket reachable, legal/criminal access;
- real-device mobile;
- the full test suite, which was not run at the 0.49 checkpoint.

## 8. Settlement methodology [P, within Contract 06/08 authority]

1. **SC01 functional inventory per district** [C inputs]:
   - `Districts.json` (intent, living detail, npc_ids, quest_ids, container ids);
   - the 6 sites per district from `Buildings_280` (rooms, adjacency, signature feature);
   - the legacy buildings that host sockets;
   - NPC home/work/leisure anchors;
   - quest targets.

   Output: a table of required buildings and spaces per district. No building exists without a function.
2. **Streets before buildings.**
   - Classify the H01v2 roads: high street (Market Street), lanes, back alleys, farm tracks, harbour quay.
   - Squares at junctions.
   - Reroute or widen where frontage needs it; level terraces locally (voxel-aligned pads as on the cottage).
3. **Plots along frontages.**
   - Plots perpendicular to the street, doors onto the street, varied widths.
   - Back gardens and yards; alleys to the backs; farm groups around a yard.
   - Workshops by water and the mill; shops on the commercial route; the inn on the square.
4. **Assign the inventory to plots** by function and adjacency (bible `adjacency`, `layout_connections`). Choose a
   typology per building (§9 list), not one template.
5. **Automated checks** (a script, re-run on every change):
   - footprint × road buffer;
   - footprint × footprint;
   - slope and cut/fill under each footprint;
   - door approach clear and connected to the road graph;
   - no floating or buried plinths;
   - underground volume inside solid terrain, clear of river beds;
   - sightlines to landmarks kept.
6. **Evidence:**
   - an aerial plan render;
   - Studio aerial and street-level views from the same scene revision;
   - the crosswalk table (stable id, old → new transform/site/room, access, consumers, test status).
7. **Founder review** of the village masterplan (Village Square + Market Street first), then the outlying districts.
   Art batches come only after that.

**NPC storytelling** [C roles, P homes]: each canonical NPC's role and district become a home and workplace.
- Agnes Crust (baker, H.D01): the Market Bread Oven site, with rooms above.
- Edmund Gilt (jeweler): the secure work tray in his shop, wealth shown in the house.
- Corvin Dusk (gravedigger, H.D08): a lodge by the cemetery.
- Pip the Fence (criminal contact, H.D06): a back-room near the inn.
- Lyra Moss (witch, H.D09): the bog hut.

No new identities; wealth is shown only where the catalog role implies it.

## 9. Golden-sample refinements (v006, H02) and staging

v006 refines v005 in Blender (same scripts). It does not rebuild it.

| Refinement | Stage |
|---|---|
| Desaturate wood | H02 |
| Plaster tonal variation and weathering (base damp, sun-bleach, patching) | H02 |
| Slate colour/thickness variation | H02 |
| Timber irregularity (sag, checks, uneven ends) | H02 |
| Fix window lattice artefacts | H02 |
| Detail on the empty side elevations (east/west gables: openings, logs, tools, climbing plant support) | H02 |
| Dormer valley slates and apex vertices, clipping, gaps, floor coverage | H02 |
| Props: flowers, herbs, food, decor, at the cottage's own scale | H02 |
| Furniture/door/window/container proportions and collision | H02 |
| Signs of habitation | H02 |
| Interior light localisation: smaller ranges, practical placement, shadows on the hearth | H02 |
| Sockets for smoke, window glow and lanterns | H02 |
| Box fidelity at import; budget cuts §10 | H02 |
| Global grade, ambient, fog, day/night, smoke/fire effects, window-glow switching, ambient audio | H03 |

## 10. Optimization and performance validation [P]

- **Measured now:** v005 is 87,562 triangles in 15 meshes. The heaviest are Stone_Chimney 14.4k, Props 12.2k,
  Stone_Plinth 11.7k and Furniture 10.5k. Textures: 15 at 1024², 7 at 512², 1 at 256², shared by material.
- **Investigation targets, not caps** (founder 2026-12-05, contract OPT-01): ~35k triangles is a figure to
  *investigate* for a cottage-class building (where invisible or redundant geometry can go), never a cap that overrides
  artistic quality. No detail, furnishing, silhouette or material is cut to reach it; a low count is not success. Every
  substantial optimization gets the OPT-04 before/after comparison. Complexity is allocated by importance, prominence,
  interior access, reuse and *measured* whole-scene cost (OPT-05/06).
  Get there by:
  - merging or normal-mapping individual stones on chimney and plinth;
  - shared kit meshes (windows, doors, props, furniture) reused by MeshId so Roblox deduplicates them;
  - texture sets shared region-wide (memory stays flat as buildings increase).
- **Engine:**
  - MeshParts `RenderFidelity = Automatic` (Roblox LOD);
  - collision only on invisible box colliders (as v005);
  - `CastShadow` off on small props; light count per building capped, with Shadows only on the hearth;
  - StreamingEnabled with per-building model streaming (Atomic), so interiors stream with the building.
- **Measurement protocol** (every batch):
  - Studio Stats and MicroProfiler in a fixed representative scene (Village Square + Market Street with its full
    building set, at noon and at night);
  - record frame time, render triangles, draw calls and memory (GraphicsMeshParts/Texture), against a cumulative
    budget sheet.
- **Mobile:**
  - Studio device emulation for layout only;
  - real-device numbers need a private unlisted test place. **Publishing is not authorized**, so this stays
    **BLOCKED** until the founder authorizes a private test place or runs the device test.
