# Hollowmere asset register (GOV-10, A8)

Every Open Cloud upload for Hollowmere production: Model assets owned by user 7663381864, uploaded from `art/export` after
local inspection. A newer version supersedes an older one; superseded assets are kept (never deleted) so older places
and revisions still load. Studio loads assets through `Config/ArtAssets` + `Util/ArtAssembly`.

| # | Date | Asset id | File (`art/export/`) | Version | Purpose | Status |
|---|---|---|---|---|---|---|
| 1 | 2026-12-05 | 82746184324906 | `H02_Cottage_v005.glb` | cottage v005 | representative cottage (A4 approved as quality foundation) | superseded by #2 |
| 2 | 2026-12-05 | 114541267185009 | `H02_Cottage_v006.glb` | cottage v006 | representative cottage, golden sample (A7) | current (`ArtAssets.Cottage`) |
| 3 | 2026-12-06 | 81203154206798 | `H02_VillageCore_v001_A.glb` (17.0 MB) | village core v001 A | P01 Weighhouse, P04 Bakery, P08 Linen Loft, P06 Apothecary, P05 Jeweler, P02 Mayor's House (A8) | superseded by #5 |
| 4 | 2026-12-06 | 125495502835047 | `H02_VillageCore_v001_B.glb` (12.6 MB) | village core v001 B | P03 Watch Post, P07 Smithy, P09 Scalehand Cottage, P11 Thorn House, P12 Holt House, P13 Granary, site works, U01 cellar + U02 sewer (A8) | superseded by #6 |

| 5 | 2026-12-06 | 73473377534985 | `H02_VillageCore_v002_A.glb` (17.0 MB) | village core v002 A | correction from the Studio integration (A8): P05 floor-2 bedroom refitted clear of the stairwell and walls | current (`Config/VillageCore`) |
| 6 | 2026-12-06 | 104973149420661 | `H02_VillageCore_v002_B.glb` (12.6 MB) | village core v002 B | correction from the Studio integration (A8): U02 nooks cut into the sewer walls as real niches, outfall extraction on the walkway, shaft ladders | current (`Config/VillageCore`) |

Failed attempt (no asset created): 2026-12-06, first upload of `H02_VillageCore_v002_B.glb`, operation
`f055f6d7-e9b2-4cce-80ca-1765076794e9` ended with Open Cloud "Unknown Error" (a processing error, not a moderation
result); the identical file was submitted once more and became #6.

Both village-core files share the world frame (glTF metres = world studs × 0.28) and two anchor cubes (`ANCHOR_A` at world
(100, 0, -200), `ANCHOR_B` at (140, 0, -200)); `art/export/H02_VillageCore_v<NNN>.layout.json` (generated into `src/server/Config/VillageCore.luau`) holds the matching
colliders, air volumes, glass, lights, fx and sockets.
