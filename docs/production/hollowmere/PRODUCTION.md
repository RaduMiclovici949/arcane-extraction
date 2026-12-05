# Hollowmere production record

Branch `development/hollowmere-production` (worktree `worktrees/hollowmere-production`), from
`integration-0.49` @ `b8245b3`. Never merged to main without founder approval; no tags, no publish.

## Continuity

| | |
|---|---|
| Stage | **H01 geography / terrain / world composition**: presented, awaiting founder review |
| Revision | H01-r9 (generator `tools/hollowmere/terrain.py`) |
| Next action | Founder walks the landscape, picks Option A or B, gives feedback → H01 revision or approval → H02 |
| Not started | H02-H10, Tavern |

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

## Revision log

r1 flat, circular cliff rings → r2 landform model rebuilt → r3 polder/marsh rims → r4 escarpment wall, river trench,
marsh size → r5 sloped bridges, west terrace → r6 trees (masses, clearings), grass blades off → r7 cobble tint, canopy
height → r8 region light, landmarks, waterfall → r9 plunge-pool bowl so the falls face the village, deeper foliage tones.

## Known deficiencies (H01-r9)

- Escarpment faces still read as grey slabs in places; needs stepped strata (art pass).
- Option A estuary water area is large; Option B reduces it.
- Hedgerows not visible at play distance; riverside trees sparse.
- Trees and landmarks are primitive blockout (no final foliage/architecture); waterfall is a single sheet (VFX later).
- Landscape is a Studio preview path, not yet the runtime map build (legacy `terrain()` still builds the live map).

## Walk it in Studio

Workspace attributes `PlaceKind = "Map"`, `MapId = "Map1"`, `LandscapePreview = "Hollowmere"`, Rojo serving this
worktree, press Play. Spawns: village square, inn, town hall. Remove `LandscapePreview` to get the legacy map back.

Evidence: `H01/plan_A.png`, `H01/plan_B.png`, `H01/oblique_*.png` (Blender), `H01/screens/*.jpg` (Studio).
