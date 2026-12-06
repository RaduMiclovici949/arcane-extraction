# Hollowmere production record

Branch `development/hollowmere-production` (worktree `worktrees/hollowmere-production`), from
`integration-0.49` @ `b8245b3`. Never merged to main without founder approval; no tags, no publish.

**Mandatory first read: [`FOUNDER_PRODUCTION_CONTRACT.md`](FOUNDER_PRODUCTION_CONTRACT.md)**: every founder requirement
with id, stage and acceptance obligation, plus the founder directives verbatim (Appendix A governs). This file is live
state only; it never overrides the contract.

## Continuity

| | |
|---|---|
| Stage | **H02 village core, A9 step 6: detailed architecture on the approved r6 layout** (r6 approved by the founder 2026-12-06, A10) |
| H01 | **H01v2 approved as the geographical foundation** (founder, 2026-12-05). Not final art acceptance of placeholder trees, vegetation, bridges, falls, rocks, materials or lighting; terrain refinement stays authorized; H01 weaknesses carry into later stages |
| Revision | H01v2-r1 (generator `tools/hollowmere/hollow.py`, replaces `terrain.py`'s method; `terrain.py` kept) |
| H02 | Cottage **v005 approved as the architectural/technical quality foundation** (founder, 2026-12-05), subject to refinements; not approval of the settlement layout or of duplicating it. Scope reconciliation: [`RECONCILIATION.md`](RECONCILIATION.md) (stage definitions H01-H10, underground audit, crosswalk gap, settlement method, budgets). Persistence: `Util/ArtAssembly` + `Config/ArtAssets` rebuild the art from the asset; `tools/hollowmere/h02/rebuild.py` rebuilds the source headless |
| Decisions 2026-12-05 | Contract §D: migration onto H01v2 at end of H02; Willowbrook after the Tavern, before spell production; no private mobile test place yet (device validation = open H10 gate OPT-07); triangle figures are investigation targets, not caps (OPT-01..05); knockdown deferred (DBG-01, Studio-only death-cause log in `DeathService`) |
| Uploads | A8: as needed in H02; register `ASSET_REGISTER.md` (6 so far: cottage v005, v006; village core v001 A + B, superseded by v002 A + B; one failed processing attempt recorded) |
| Next action | **A10 (contract Appendix A10): r6 approved; adapt the detailed v002 architecture to it.** Done: the four approved corrections (Weighhouse 44 × 32, Thorn House and Bakery furniture, oven house 28 × 22) and a walk of every ladder, stair and underground link (`H02/spatial/r6/README.md` §A10); format failures fixed at their generators (`tools/hollowmere/luaufmt.py`). Step 6 spatial pass done: designed room plans for the nine shells, garrets raised to 1.75 storeys, the Jeweler's strongroom undercroft and sunken back court, the Watch Post 24 × 22, every room at its probe threshold, every stair and ladder walked by the avatar, all 168 sockets on clear floor (`r6/README.md` §Step 6). Next: rebuild each building's Blender construction on its r6 footprint and rooms (not stretched; breathing room kept), underground art raised toward the surface standard, the `VillageVisual` camera-collision fix in `VillageAssembly`, export/upload (A8), Studio integration, validation by avatar and camera, representative performance; then the next founder review: the complete detailed village core in Studio. |
| Spatial standards | **Binding for every settlement, interior and underground space from now on** (A9): [`H02/spatial/STANDARDS.md`](H02/spatial/STANDARDS.md). Every new space is blocked out and passes its four bars (probe, pathfinding, squad captures, founder) before detailed art |
| Not started | H03-H10, Tavern; H02 beyond the first cottage |

## 0.49 reconciliation (concise)

- **Done in 0.49** (`docs/audits/0.49/CHECKPOINT.md`): CH00, CH01 first fixes, FA-0.49-02 F1-F20 fixes
  (broom input, prompt sight, spell timing, enemy leash, NPC placement, fog/night readability, F16 ground).
- **Unfinished 0.49, preserved untouched on `integration-0.49`**: replays F2/F3/F4/F14, Last Harvest stages 2-3,
  permit purchase; known issues (NPC Talk steals E, all deep-site prompts enabled at once, boss reset heals to full,
  Witch's Hut difficulty, beams/cones/zones without crime consent, QuestCopy wording); D49-10, D49-16, extraction
  total, EN03 heist, arrest run, spatial survey, end-to-end benchmark journey; full suite not run.
- **How they meet Hollowmere production**: gameplay defects stay 0.49 backlog and are re-checked when their
  district is rebuilt (H-stage that owns the space). The new landscape replaces only the *geography*; stable ids,
  `GDE.Site.*` / `GDE.NPC.*` anchors, tags and services are kept (Contract 06 crosswalk comes with the H01 → H02 handover).
- Legacy flat map (`Config/Layouts/Hollowmere.luau`) is not deleted; the landscape runs as a Studio-only preview.

## H01 masterplan

**Core idea.** The canonical district graph is a ladder: east chain Town Hall → Barley Fields → Reed Windmill →
Salt Harbor, west chain Oswin Chapel → Dusk Cemetery → Bramblewood → Blackstone Manor, rungs D02-D07, D03-D08,
D04-D09, D05-D10, Market Street and Lantern Inn on top. Hollowmere becomes a **river valley**: the river is the
spine, the two chains are its banks, the four rungs are four crossings.

- **North:** a terraced escarpment with a gorge and a 48-stud waterfall (the valley's main landmark from the village);
  North Gate pass on the west, Old Mine on the east rim.
- **Village** straddles the river at the top: Market Street + square (east), Lantern Inn on a low west terrace,
  Town Hall on the east rise. Village bridge.
- **East bank (working land):** Old Mill, polder barley fields, the reed marsh, windmill on its knoll, Salt Harbor on the headland.
- **West bank (old, darker land):** chapel knoll, cemetery hill, Bramblewood (densest forest), Witch's Bog, Old Oak
  Shrine, Bandit Hollow in the west woods, Blackstone Manor on a basalt bluff over the water.
- **South:** Option A, tidal estuary and sea harbour; Option B, inland mere and lake harbour.
- **Landmarks for navigation:** falls, Old Oak, chapel tower, windmill, manor keep, watchtower (massing volumes only,
  marked `H01Massing`; architecture is H02).
- **Light (Config/World.RegionLight.H, VB04):** warm sun tint, gentle grade, warm horizon; Readability floor untouched.

## H01v2: the redesign (after the r9 rejection)

**Founder verdict on r9:** a generic procedural heightmap, a slab in empty space, artificial cliff walls, no
composition. **Response:** a new method, not a re-tune. Composition taken from VB04/VB01 (village where the river
leaves tiered uplands in broken cascades; framing trees → village → forested slopes → blue mountains) and from the
name: Holl**ow** + **mere** — a green hollow ringed by named fells around a two-lobed lake.

Method (`hollow.py`, one source for Blender and Studio):
1. **Authored macro form:** the bowl; tiered uplands with meandering edges and walkable ramps; 15 named ridge splines
   (Greyback, Hollow Fell, the chapel spur, Blackstone headland, Eastfold downs, ...) whose width scales with height,
   so slopes stay hills, not walls; a far ring of rolling hills; snow mountains to the north with a glacial valley and
   the North Gate saddle; an indented coast with beaches, cliffs, islands and sea stacks (no slab edge: the sea runs
   on to the horizon).
2. **Natural irregularity:** domain warp + fbm, then stream-power erosion and diffusion.
3. **Hydrography:** hand-drawn mere shoreline (two lobes, the narrows, the Old Oak islet); the river comes down the
   tiers in 5 pools and cascades, banks steepen into gorges only at the falls; the outflow drops to the sea in a gorge
   crossed by the high Sea Bridge.
4. **Roads** are routed (grade + meander cost, water blocked, shared trunks), smoothed and graded; 25 routes reach
   every district, 6 bridges.
5. **Materials** by slope, height and strata (VB04 ledges); fields from Voronoi parcels with hedgerows.
6. **Ecology trees** (3.4k) from density masks with glades and five protected sightline corridors.
7. **Landmark silhouettes** (placeholder massing, `H01Massing`): chapel tower, windmill, Old Oak, watchtower, manor
   keep, mill, cascades.

Districts and their geographic signature: Market Street / square / Lantern Inn on the river terrace below the falls;
Town Hall on its rise; Oswin Chapel on a promontory over the mere; Dusk Cemetery on its spur; Barley Fields on the
east slope under the watchtower crag; Reed Windmill on a knoll with reeds; Salt Harbor in a cove; Bramblewood in the
densest wood; Blackstone Manor on the basalt headland; Witch's Bog in a kettle; Bandit Hollow in a hidden basin; Old
Mine in the eastern fells; North Gate in the mountain saddle.

Evidence: `H01v2/plan.png`, `H01v2/blender/*.png` (aerials + eye-level), `H01v2/screens/*.jpg` (Studio, player
height; 03-05 are a walked route: square → chapel promontory → North Road → North Gate, Humanoid:MoveTo legs, no
teleport; the leg at the inn's terrace edge and one ramp corner needed a second leg).

Regenerate: `python -I tools/hollowmere/hollow.py --luau src/server/Config/Landscape` (writes the 4 Landscape
modules + `H01v2/plan.png` + `landscape.npz`). Blender: `tools/hollowmere/blender_preview2.py`, `blender_views2.py`
(no world volume: it renders black in Blender 5.3 EEVEE).

## Revision log

r1 flat, circular cliff rings → r2 landform model rebuilt → r3 polder/marsh rims → r4 escarpment wall, river trench,
marsh size → r5 sloped bridges, west terrace → r6 trees (masses, clearings), grass blades off → r7 cobble tint, canopy
height → r8 region light, landmarks, waterfall → r9 plunge-pool bowl so the falls face the village, deeper foliage tones.
**r9 rejected** → H01v2-r1 new method (above); in-review fixes: ridge widths, authored coast, glacial valley, tier
ramps, contour streaks, strata balance, harbour cove, narrower beaches, open sea to the horizon, stepped cascades.

## Known deficiencies (H01v2-r1)

- All trees, buildings, bridges and falls are placeholder silhouettes (cascades are stepped translucent ribbons).
- The Mill Footbridge crosses the gorge low and long in the square-to-falls view; bridge placement wants a pass in H02.
- Village-shore beach is wide sand; reeds intended there do not show yet.
- Some upland strata bands may read as quarry cuts at close range.
- Western hollow meadow is open by design (sightline), but may feel empty until H02 dressing.
- `character_navigation` and MoveTo walks succeeded; two legs needed re-routing (inn terrace edge, a tier ramp corner).
- Landscape remains a Studio preview path (`LandscapePreview`), not the runtime map build.

## H02: the representative cottage

Brief, plan, materials, budgets and the v005 result: `H02/cottage/BRIEF.md`. Evidence: Blender `H02/cottage/renders/`
(`v004_*` = the full 11-camera set, `v005_*` = the final exterior / roof re-renders), Studio `H02/cottage/screens/`.

Revisions: v001 shell blockout (walls, frame, plinth, chimney, roof) → v002 furnished interior → v003-v005 review
fixes: roof slates laid along the ridge, truss / gable collars kept inside the roof, dormer slates clipped at the
valley, door planks upright, partition posts upright (they were floating beams), herbs as stems and leaves, roof
notch beside the dormer closed, subfloor under the boards, export with clean names and tangents.

Studio integration (code): `MapBuilderService` uses the art door and the `ArtContainers` flag of a
`MapAssets` model; `BreakInService` swings a Door with `SwingDegrees` + `HingeOffset`; `Layouts/Hollowmere`
cottage = 30 × 12 × 22 with the new sockets, stable ids keyed on `legacyAt`; the landscape preview places one cottage
on a levelled pad east of the Village Square (`PREVIEW_COTTAGE`). Studio light levels are lower than Blender's
(`studio_assemble.py` `STUDIO_LIGHT`: the region grade adds saturation and a warm tint).

Verified in Studio (playtest, Map1 landscape preview): asset scale and orientation match Blender (door centre
(0, 4.48, 10.20), chimney x −14.03); break-in → door swings inward, passable, swings back shut after the 300 s reset;
`character_navigation` walked in through the doorway; Cupboard search (after the theft consent) gave 2 items and
refreshed; HouseChest search ran (empty roll); window climb (4 s) landed at (11.0, 3.1, 4.0) in the bed chamber.
No new console errors. Targeted specs 385 / 0 (filtered run, not the full suite).

### Known deficiencies (H02 v005; v006 status in `H02/cottage/BRIEF.md`)

v006 resolved: dormer valley slates and apex, jumbled hearth, primitive herbs/flowers, plain elevations, clean plaster,
warm-orange interior at asset level. Still open after v006: PER-03 fidelity, global night/ambient (H03), the preview
pad cut, and `MapAssets.Cottage` not saved in the place (ArtAssembly rebuilds it from the asset on Play).

- From inside, slate edges show at the dormer valley; 4 dormer slate vertices sit at the apex inside the main roof.
- Hearth stones are somewhat jumbled; herbs and window-box flowers are stylized palette props.
- Back roof slope is plain (no dormer or chimney there); plaster is very clean (no weathering or staining yet).
- Interior is warm-orange under the hearth light + region grade; light levels were lowered once, may want another pass.
- Only one cottage uses the art; the 6 legacy cottages in the old layout and the H01 massing blocks in the village are
  unchanged (the preview hides the massing under the new cottage only).
- The preview pad sits on a voxel-aligned cut; the ground meets the plinth ~2 studs below the floor (hidden by the skirt).
- `ServerStorage.MapAssets.Cottage` lives in the open Studio session and is not saved to the place file yet; rebuild it
  with `studio_assemble.py` from the asset id if lost.

## Walk it in Studio

Workspace attributes `PlaceKind = "Map"`, `MapId = "Map1"`, `LandscapePreview = "Hollowmere"`, Rojo serving this
worktree, press Play. Spawns: village square, Lantern Inn, Town Hall. The build takes ~8 s after Play (terrain + trees stream in). Remove `LandscapePreview` to get the legacy map back. H02: with `ServerStorage.MapAssets.Cottage` present, the cottage
stands east of the square ("Cottage H02 (preview)"), a full gameplay building.

A9 r6 spatial blockout: `LandscapePreview = "HollowmereBlockout"` instead (grey blockout over the H01v2 terrain, one
spawn in the Village Square; review only, never saved).

r9 evidence (rejected): `H01/plan_A.png`, `H01/plan_B.png`, `H01/oblique_*.png` (Blender), `H01/screens/*.jpg` (Studio).
