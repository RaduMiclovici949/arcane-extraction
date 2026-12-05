# H02 village-core production batch: plan (A7)

Founder approval A7 (contract Appendix A7): cottage v006 is the construction-language benchmark and masterplan r5 is the foundation. This batch builds the village core **as one place**, not as separate hero assets.

## 1. One settlement family, distinct members

All buildings share the **Hollowmere construction language** proven by v006:
- hewn oak frames with plastered panels;
- coursed rubble plinths, dressed quoins, blue slate with diminishing courses;
- leaded diamond-quarry casements, carved brackets, iron strap hinges;
- stud scale (avatar 5 studs), storeys about 12 studs, door openings 6 × 9;
- PBR texture sets from `textures.py`.

Each building differs in what an occupant and a trade would actually build: wall material per storey, jetties, roof form and covering, openings, annexes, yard, plinth/terrain response, and interior plan. No building reuses the cottage mesh. The kit reuses only construction rules (how a frame, a course of stone, a slate row or a window is made).

| Plot | Building | Identity (the one-glance signature in **bold**) | Walls | Roof | Annexes, yard, terrain |
|---|---|---|---|---|---|
| P01 | Weighhouse | **Open stone arcade below, timber hall above, lantern on a hipped roof**: the civic heart; weighing done in public | ashlar piers + round arches (ground, vaulted); close-studded oak + ochre plaster (upper) | hipped slate, timber lantern with the weigh bell | balcony over the stalls (east); public scale + noticeboard in the west arcade; stair core with the restricted stair to U01 |
| P04 | Bakery | **A crooked, leaning, jettied shop-house under warm clay tiles, with a brick oven house and tall flue in the yard** | rubble ground floor with a wide shop window and fold-down counter; jettied oak + flour-white plaster above, visibly racked | red clay tile (fire-safe), swept valley | brick oven house + flue with the draft rune (SIDE.013), Perrin's garret over it; cooling-niche hatch on the Oven Passage; woodstore; flour sacks |
| P08 | Linen Loft | **Tallest gable to the market, two jetties, hoist beam and loft door** | stone ground floor (shop), two jettied close-studded storeys, rose-tinted plaster | steep slate, gable to the market | hoist + loft door, waxed cloth drying on poles, back yard to the Back Lane |
| P06 | Apothecary | **The only thatch: low, old and stubborn, on a walled herb courtyard that climbs behind** | rubble with large quoins, small deep windows, sage-limewashed timber gable | half-hipped long-straw thatch with an eyebrow over the door, ridge pattern | walled herb court with raised beds above flood height, drying shelter, gate to the Back Lane |
| P05 | Jeweler | **Tall, narrow, best-secured house: external stair to a projecting lookout booth, barred windows, strongroom undercroft** | coursed ashlar with heavy quoins; timber oriel (the booth/lookout) on floor 1 | steep slate, coped gables | external oak stair to floor 1; iron bars; undercroft strongroom reachable only from inside (the plot falls south) |
| P07 | Smithy | **Massive forge chimney and an open-fronted shelter on oak posts onto the forge yard** | heavy rubble, soot-stained; loft gable boarded | low, heavy slate; lean-to shelter roof | forge yard by the bridge road: anvil, quench trough, shoeing post, charcoal store (Lark Ember's sacks) |
| P03 | Watch Post | **Small fortified stone lock-up with a bell-cote and a barred cell window** at the bridgehead | thick rubble, ashlar door surround | hipped slate with bell-cote | rota board, lamp bracket, kit store, mounting block |
| P02 | Mayor's House | **The only symmetric, all-ashlar house: central doorcase, matched chimneys, walled garden** | dressed ashlar, string course, stone mullion windows | hipped slate, twin end stacks | walled garden with a gate to the square, steps up from the square |
| P09 | Scalehand Cottage | Cottage family, not the v006 copy: **stone ground storey, timber gable to the market, catslide roof at the back**, two small gabled dormers | stone ground, oak + cream plaster gable | slate, catslide rear | front garden wall facing the Weighhouse |
| P11 | Thorn House | **Plain, square, Watch-neat** two-storey house, rendered stone with a timber upper gable | limewashed rubble, timber upper gable | slate, plain verges | small kitchen yard, rain butt |
| P12 | Holt House | **Narrow gable-fronted townhouse with a single jetty**, close to the street | rubble ground, jettied oak + pale plaster | slate, gable to the street | lean-to woodstore at the back |
| P13 | Bakery Granary | **Blind stone walls, ventilation slits, hoist gable, raised on a stone undercroft** | rubble, slit vents, ashlar quoins | clay tile (matching the bakery: same owner) | hoist door, flour-debt chalk door, sack bay |
| P10 | Town Hall (D02) | Placement and mass only in this batch; exterior and interior with the D02 design (next batch) | — | — | podium + steps are site work in this batch |

## 2. Interiors in this batch

Every building gets its **architectural interior**:
- floors, ceilings and beams;
- real stairs to real levels, with openings and headroom;
- partitions and doors per the r5 programme;
- fireplaces and flues;
- the **trade's hero furniture** (counter, ovens, forge and anvil, presses, scale, booth, cell).

Containers and gameplay sockets are placed in the furnished positions.

Household dressing (beds, tables, clutter) is a follow-up pass, stated in the review, not hidden.

## 3. Site works (the place between buildings)

- **Grading:** the core is graded to the plan:
  - market place on the crest at 40–41;
  - Market Street grade about 1 in 8, with a stepped footway where it is steeper;
  - yards level with their back doors.

  Grading is **data** (`Config/Landscape` village-core layer, generated from the plan), applied by `LandscapeBuilder`, never terrain baked into meshes.
- **Surfaces:** terrain paint (Cobblestone streets and places, packed Ground lanes, Pavement yards).
- **Meshes:** kerbs, gutters, steps, retaining walls with copings where plots and streets change level, the quay edge with river steps, the well, market stalls, plot boundaries (walls, hedges, fences, gates), the podium steps.

## 4. Underground (UND-01/03), built with the surface

| Space | Built in this batch |
|---|---|
| U01 Under-Market Cellar (D01.6) | Vaulted brick and stone cellar under the market place. Entry from the restricted stair in the Weighhouse stair core; descent, work room, branch chamber, storage, retreat; exit through the bricked arch to the sewer |
| U02 Sewers (core section) | Brick barrel sewer from the square hatch under Market Street and the market place to the Town Hall shaft, and west under the river to the hidden outfall. 3 shafts, 6 nooks (2 SmugglersLockbox) |
| Basements | Jeweler strongroom undercroft; Bakery cellar under the shop (flour store) [P]; Granary undercroft |

Terrain is carved where they run (data, as for the grading). Evidence: section views and a Studio walk from the surface into each.

## 5. Gameplay mapping preserved

Every crosswalk row (`../masterplan/CROSSWALK.md`, 101 rows) gets a **physical socket** in the built geometry:
- container positions;
- NPC work and home points;
- quest targets;
- doors and entries (lockpick, breach, window);
- fixtures (well, noticeboard, constable post);
- underground entries.

These are exported in each building's layout JSON in building space. The batch evidence includes a socket overlay that checks every row resolves to a socket. Nothing is re-bound in the live game until the end-of-H02 migration (GPL-03).

## 6. Pipeline and evidence

- **Builders:** `tools/hollowmere/h02/village/`:
  - `kit.py`: construction rules generalised from v006;
  - one `b_<plot>.py` per building;
  - `site.py`, `under.py`;
  - `scene.py`: H01v2 terrain, lights, review cameras;
  - `export.py`.
- **Studio:** one upload for the whole core (upload 3 of 4, from `art/export`, inspected locally first), assembled by `Util/ArtAssembly` in the Studio landscape preview. Upload 4 stays in reserve for revisions after founder review.
- **Review evidence:**
  - Blender: aerial, street-level walks (square → Market Street → market place → lanes), interiors, sections through the underground;
  - Studio: player-height views, interiors, underground walk, aerial;
  - socket overlay, triangle table.
- **Triangles:** measured per building and reported. Looks first (OPT-01); optimization only after the look is approved.
