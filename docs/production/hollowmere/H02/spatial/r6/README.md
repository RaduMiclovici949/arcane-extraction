# A9 steps 3–4: expanded village-core blockout r6 and its validation (2026-12-06)

The r6 blockout is the proposed spatial direction for the founder's review (A9 step 5). It is grey geometry: plain opaque
parts that collide and stop the camera like real architecture, on the H01v2 terrain. No detailed building has been
touched (step 6 waits for the review).

- **Generator:** `tools/hollowmere/spatial/r6_blockout.py` writes `src/server/Config/SpatialBlockout.luau`,
  `src/server/Config/Landscape/HollowmereBlockoutR6.luau` (terrain grading), `layout_r6.json` and `siteplan_r6.png`.
  `src/server/Util/SpatialBlockout.luau` builds it; `MapBuilderService` places it.
- **Walk it:** Workspace `PlaceKind = "Map"`, `LandscapePreview = "HollowmereBlockout"`, Play. Review only; the place
  is never saved with it.
- **Content:** 13 plots + the oven house, 999 parts, 4 ladders, 168 gameplay sockets carrying their stable ids. The
  101-row crosswalk resolves 101/101 (`CROSSWALK_r6.md`).
- **Probe:** `tools/hollowmere/spatial/probe_blockout.luau` (metrics defined in `../DIAGNOSIS.md`; thresholds in
  `../STANDARDS.md`).

![site plan](siteplan_r6.png)

## What changed against v002 (same buildings, same content)

- **Footprints:** every building is larger in plan, never scaled; doors, windows and furniture keep their proportions.
  Representative buildings grew most (Bakery 30 × 44, Jeweler 28 × 36, Weighhouse 40 × 28, Thorn House 26 × 32).
- **Settlement:** the core spreads over about 280 × 240 studs instead of the v002 cluster. Market Street is 24 wide,
  streets 16, paths 12; the Oven Passage stays as the one named 8-wide alley.
- **Open spaces:** a Village Square (~78 × 84), a Market Place (86 × 66, Weighhouse standing in it as an island
  arcade), a Lower Court, and yards of 17+ behind the Bakery and the Linen Loft.
- **Underground:** U01 cellar rooms of 16–28 joined by 10-wide passages; the U02 sewer 18 × 14 with walkways both sides
  and sloped floors; stairs between levels, ladder shafts 10 × 10 for the hatch, the Town Hall and the outfall.

## Probe (current build)

Pass/fail against the `STANDARDS.md` acceptance thresholds. v002 for comparison: interiors p50 0.8–4.9, 55–97% of
camera headings under 6.

| Space | Free floor | Camera p50 | Headings < 6 | Verdict |
|---|---|---|---|---|
| Bakery shop (public) | 48% | 11.4 | 31% | marginal: 2 points short on free floor and on < 6 |
| Bakery bakehouse | 39% | 10.5 | 29% | camera passes; free floor low (work furniture) |
| Bakery Agnes room / flour store | 60% / 54% | 13.5 / 11.9 | 24% / 22% | pass |
| Jeweler shop / booth (public) | 56% / 60% | 10.5 / 10.4 | 27% / 30% | pass |
| Jeweler Edmund room | 59% | 14.0 | 20% | pass |
| Jeweler stair halls | 25–29% | 6.5–7.2 | 41–47% | circulation (not held to room thresholds) |
| Weighhouse arcade hall / office (public) | 43% / 45% | 10.4 / 10.4 | 34% / 34% | **fail** on free floor and < 6 |
| Thorn House hall-kitchen (home) | 38% | 9.8 | 33% | camera passes; **free floor fails** |
| Thorn House Maeve room | 64% | 13.1 | 22% | pass |
| Oven house L0 (outbuilding) | 67% | 7.4 | 42% | **camera fails** (24 × 20 with the ladder well) |
| Other shells (P02, P03, P06–P10, P12, P13) | 50–87% | 9.1–14.0 | 12–33% | pass as homes; shops still to be furnished |
| U01 cellar rooms | 59–98% | 9.8–14.0 | 9–27% | pass (vestibule 9.8, a small room) |
| U02 sewer, 7 segments | 62–77% | 11.6–14.0 | 14–25% | pass |
| Streets, Village Square, Market Place | 100% | 14.0 | 0–5% | pass |
| Oven Passage (named alley) | 81% | 14.0 | 20% | pass as the exception |
| Bakery yard | 90% | 14.0 | 29% | pass (yard threshold, see below) |

The probe shows three shortfalls and one standard to correct:

1. **Weighhouse:** the island arcade's piers and the stair crowd a 40 × 28 hall. Proposed: 44 × 32, with the up stair
   in the office wing.
2. **Thorn House hall-kitchen and Bakery shop:** furniture takes the free floor. Proposed: the table cluster against
   the hearth wall, the shop counter 2 studs closer to the back partition. No footprint change needed.
3. **Oven house:** 24 × 20 is too small once the ladder well is cut. Proposed: 28 × 22, ladder in a corner.
4. **Yard threshold:** `STANDARDS.md` first held yards to the street limit (< 6 at most 12%). The gym's 16-wide lane
   measures 25%, so a 16-wide yard can never meet it; yards and alleys are now held to at most 30%.

These would be fixed in the same pass as the founder's review comments, before step 6.

## Walks (real avatar, real pathfinding)

PathfindingService (agent radius 2, height 5, jump and climb on) from the Village Square spawn:

| Destination | Result |
|---|---|
| Thorn House hall-kitchen / Maeve room (L1) | Success 73 / 121 studs (L1 failed with a 6-wide flight; now 8 wide) |
| Bakery shop / bakehouse / Agnes room / flour store / yard | Success 157 / 183 / 254 / 246 / 193 studs |
| Oven house | Success 209 studs |
| Jeweler shop / L1 booth / L2 | Success 144 / 220 / 263 studs |
| Weighhouse arcade / L1 office | Success 152 / 194 studs |
| U01 work room (via the Weighhouse stair) / retreat | Success 186 / 216 studs |
| U02 sewer via the U01 stairwell / under the square / outfall end | Success 271 / 343 / 445 studs |
| Town Hall L0, Back Lane, Mill Lane | Success 253 / 238 / 51 studs |
| Oven garret (ladder) | Pathfinder NoPath (it doesn't plan TrussPart climbs); walked with the avatar: climbed 53 → 67, stepped onto the garret floor |

Thorn House L1 was also walked physically with `Humanoid:MoveTo` before the widening (y 41.7 → 54.7, arrived within
0.8 studs). Not yet walked with the avatar: the square hatch, Town Hall and outfall ladder shafts (same TrussPart
construction as the oven-house ladder).

## Squad captures (three avatars, camera where Popper puts it)

| Capture | Reads as |
|---|---|
| `bakery_shop_squad.jpg` | three abreast between counter and shelves, the double door and street framed ahead; camera 11.2 back |
| `market_street_squad.jpg` | the 24-wide high street with room either side of the squad; the market and Weighhouse at its end |
| `thorn_hall_squad.jpg` | the hall-kitchen with the flight on the left and the hearth on the right; squad fits, camera full 14 |
| `market_place_squad.jpg` | the Weighhouse arcade across open paving, stalls and the Bakery behind |
| `u02_sewer_squad.jpg` | the sewer with the channel and both walkways, the U01 stairwell door and a shaft ladder ahead |
| `overview.jpg` | the whole core from the south-west: square, Market Street, market, the outer plots and the yards |

## Four bars (A9)

- **Reachable:** every representative room, floor, yard, cellar and sewer reached by the pathfinder; the oven-house
  ladder by the avatar. Three ladder shafts not yet walked.
- **Comfortably navigable:** streets, open spaces, underground and most rooms pass; the Weighhouse, the Thorn House
  hall-kitchen, the Bakery shop (marginally) and the oven house fall short (list above).
- **Visually readable:** in the captures every space reads at a glance with a full squad and a free camera; v002 could
  not show a squad indoors at all.
- **Enjoyable:** for the founder to judge from the captures and a walk.

## Deliberately not done

- No detailed building adapted (step 6 waits for the review).
- The v002 camera fix (`VillageVisual` collision group) lands with step 6.
- Shops other than the representative ones are empty shells with a stair.

## A10 correction round (2026-12-06, after the founder approved r6)

The four approved corrections, then a walk of every remaining ladder and stair. Probe (same model; free floor without
the stair footprint in brackets, see `STANDARDS.md`):

| Space | Before | After | Change |
|---|---|---|---|
| Weighhouse arcade hall | 43% / p50 10.4 / 34% < 6 | **80% / 14.0 / 14%** | 44 × 32; both stairs stacked on the closed back wall (the restricted flight down to U01 under the public flight up, thin steps); arcade on three sides |
| Weighhouse office / records | 45% / 10.4 / 34% | **62% / 12.8 / 25%**, **57% / 12.3 / 29%** | the up flight tops out sideways into the office wing; records room on the left |
| Bakery shop | 48% / 11.4 / 31% | **52% / 10.7 / 23%** | display table to the right-wall window, counter 1.2 back, the side shelf a narrow case |
| Thorn House hall-kitchen | 38% (−) / 9.8 / 33% | **43% (58%) / 9.8 / 36%** | hearth, table and bench lined up along the right wall, dresser off the back door, window over the table |
| Oven house | 67% / 7.4 / 42% | **74% / 9.6 / 37%** | 28 × 22, ladder in the back-left corner |

The Thorn House's remaining shortfall over all floor points is its 8-wide flight (40 of 154 points); without it the room
has 58% free.

The walk also found and fixed four defects the step-4 pathfinding could not see:

- **Square hatch:** the sewer vault roof was unbroken under the shaft, and the square's well and the spawn pad stood on
  the hatch. The vault now opens 10 × 10 under both shafts, the well moved to (60, −188), the spawn to (70, −214).
  Climbed with the avatar from the sewer (y 9) out onto the square.
- **Town Hall shaft:** terrain voxels closed the 10-wide shaft to ~4 at y 29–31 (tight surface carve). Shafts opening
  inside a building now carve 3.5 behind their walls all the way up (`airShaft`). Climbed from the sewer to the Town
  Hall ground floor (y 55.7).
- **Outfall:** the old westward run surfaced under the Lantern Inn's H01 massing. The sewer now ends in a chamber under
  the west bank and the outfall climbs north to a ladder shaft in the meadow north of the inn; the `SewerOutfall`
  extraction gate stays in the sewer. Climbed out to the meadow (y 40).
- **Oven garret:** climbed again after the move (y 53 → 67, onto the garret floor).

Pathfinding from the square spawn: Weighhouse hall, office, records, U01 work room (down the restricted flight),
vestibule, Thorn House L1, Bakery shop, oven house, sewer end, outfall landing, Town Hall: all Success. Crosswalk
101/101. Market stalls moved to 10 studs clear of the wider Weighhouse.

## Step 6 spatial pass: room plans for every building (2026-12-06)

A10 §5 puts spatial proportions before heavy detail. Before any Blender construction, the nine shells that were empty
boxes with a stair (P02, P03, P06–P10, P12, P13) got designed room plans from their v002 identities. Every room was then
probed, every stair and ladder walked, and every socket checked. Generator: `tools/hollowmere/spatial/r6_blockout.py`
(`LAYOUTS`); 13 plots + oven house, 1142 parts, 6 ladders, 168 sockets, crosswalk 101/101.

**Plan and massing changes against the approved r6:**

| Building | Change | Why |
|---|---|---|
| P03 Watch Post | 20 × 18 → **24 × 22**, moved 4 west (gap to the Mayor's House 7.8, water 12.5) | guardroom p50 9.2 / 35% < 6, under the public-room bar; the cell moved to the lean-to behind |
| P08 Linen Loft | 28 × 36 → **28 × 40**, an 8-wide dog-leg in a 16-deep stair hall | the generic flight floated over the floor-0 well; Nora sleeps on floor 2 |
| P09 Scalehand Cottage | 28 → **30 wide**; **1.75 storeys** | a 4.4 approach at the stair foot; Edda's room under the roof |
| P07 Smithy, oven house | **1.75 storeys** (knee walls 10.5) | garrets at 1.5 storeys measured p50 6.8 and 4.7 (see `STANDARDS.md`) |
| P05 Jeweler | **strongroom undercroft** restored (v002 identity): trapdoor and ladder from the shop, antechamber, breach-locked strongroom; the back wall stands 6.5 out of a sunken **back court** at Mere Road level with the breach slit | `P05.Trapdoor`, `P05.Strongbox` and `P05.Undercroft.Slit` had no space to stand in |
| P02 Mayor's House | stair moved to the back wall with a 4-stud approach; the chamber across the front of floor 1 | the west-wall flight had 0.8 slack and failed pathfinding |

**Probe** (free floor; without the stair footprint in brackets):

| Space | Free | p50 | < 6 | Bar |
|---|---|---|---|---|
| P02 great hall / Mayor chamber | 42% (54%) / 56% | 11.4 / 14.0 | 29% / 19% | public / home: pass |
| P03 guardroom | 64% | 11.4 | 27% | public: pass |
| P05 shop (with the trapdoor well) / booth / Edmund room | 58% / 60% / 58% | 10.4 / 10.4 / 14.0 | 26% / 30% / 20% | pass |
| P05 undercroft antechamber | 57% | 11.4 | 23% | cellar: pass |
| P05 strongroom | 43% | 7.3 | 41% | named exception (small vault) |
| P06 shop / Marta room | 37% (51%) / 49% | 11.4 / 12.3 | 24% / 24% | pass |
| P07 forge hall / loft | 69% / 76% | 13.1 / 11.7 | 22% / 23% | pass |
| P08 shop / workroom / loft | 51% / 57% / 67% | 10.3 / 9.7 / 14.0 | 29% / 37% / 17% | public / home-work / home: pass |
| P09 hall-kitchen / Edda room | 43% (56%) / 60% | 9.3 / 9.4 | 36% / 27% | home: pass |
| P10 Town Hall L0 / L1 | 67% / 84% | 14.0 / 14.0 | 16% / 12% | pass |
| P12 hall-kitchen / Holt room | 39% (54%) / 56% | 9.1 / 10.0 | 37% / 29% | home: pass |
| P13 sack bay / granary | 40% (57%) / 60% | 10.0 / 11.4 | 26% / 25% | pass |
| Oven house bake room / garret | 72% / 66% | 9.6 / 9.4 | 37% / 27% | outbuilding: pass |
| P01, P04, P11 (unchanged) | as §A10 | | | pass |

**Walks:**
- **Pathfinding from the square spawn:** every ground floor and 12 of 19 upper rooms Success.
- **Ladder garrets (NoPath, 2):** the Smithy loft and the oven garret; the pathfinder doesn't plan TrussPart climbs.
- **Single-call NoPath (5 rooms):** the Linen Loft workroom, floor-1 stair hall and floor-2 loft, Scalehand L1 and Town Hall L1. Each flight and landing paths on its own, and the avatar walked all of them (`Humanoid:MoveTo`):
  - Linen Loft up both dog-legs to floor 2;
  - Scalehand stair to Edda's room;
  - Town Hall flight to floor 1.
- **Ladders, climbed by the avatar:**
  - Smithy loft and oven garret, 2.3 s each, after the trusses were centred in their wells and squared to the building (the rotated Smithy's axis-aligned truss stalled at y 10);
  - the Jeweler's trapdoor, down to the antechamber, through the strongroom door and back up into the shop.

**Sockets:**
- **Before the fix:** 43 of the 168 carried sockets stood inside a stair, rail, wall or piece of furniture, or had no floor under them.
- **Moved to clear floor:** every building socket now goes to the nearest clear floor (`clear_spot`).
- **Mapped into U01:** the Weighhouse's two cellar-level sockets (`U01.Entry.Door`, `GDE.Quest.H.D01.1`).
- **Placed by hand (6):**
  - the Jeweler's trapdoor, strongbox and slit;
  - the Town Hall shaft top;
  - the Smithy-corner roof ladder;
  - the U01 sealed vault.

Result: 168/168 clear, crosswalk 101/101.
