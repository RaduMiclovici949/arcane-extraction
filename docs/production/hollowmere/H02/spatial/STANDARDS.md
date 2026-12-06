# Spatial standards for third-person Roblox spaces (A9, SPA-01..08)

These standards bind Hollowmere, the Tavern, Willowbrook and every later settlement or region (founder A9; approved
as the binding foundation with r6 in A10). They are **minimums, not maximums**: never a reason to constrain a design
that wants more space. Every number below was measured with the game's real avatar and camera:
- in the A9 spatial gym (`tools/hollowmere/spatial/gym.luau`);
- in the r6 blockout (`r6/README.md`).

Furniture, doors and windows keep their real proportions. The space around them grows; nothing is scaled up.

The metrics (camera p50, headings < 6, free floor) are defined in `DIAGNOSIS.md`.

## How a space is accepted (all four bars)

1. **Reachable**
   - PathfindingService (agent radius 2, height 5, jump and climb on) finds a route from the arrival point to every room, floor, yard and underground space.
   - Ladders and anything else the pathfinder can't handle are walked with the real avatar instead.
2. **Comfortably navigable:** the probe (`probe_blockout.luau`) passes these thresholds.

   | Space | Camera p50 | Headings < 6 | Free floor |
   |---|---|---|---|
   | Public room (shop, hall, office) | at least 10 | at most 30% | at least 50% |
   | Home main room | at least 9 | — | at least 45% |
   | Street, square, market | 14 | at most 12% | — |
   | Yard, named alley | 14 | at most 30% | — |
   | Cellar room or sewer | at least 10 | — | — |

   Workrooms in a home (the Linen Loft workroom) are held to the home main room. Named exceptions, measured and
   reported but not held to a threshold: the Oven Passage (alley) and the Jeweler's strongroom (a small vault by
   identity, 25.2 × 11.6, p50 7.3).

   Stair halls and landings are circulation. They are reported but not held to room thresholds. For the same reason,
   a room's free floor is judged without the footprint of a stair that stands in it (the probe reports both figures;
   A10 correction round: the Thorn House hall-kitchen has 43% over all its floor, 58% without its 8-wide flight).
3. **Readable:** a squad of three is captured in every representative space with the camera where Popper puts it. The space has to read at a glance.
4. **Enjoyable:** the founder judges this from the captures and a walk. The probe can't measure it.

## Measured basis (gym)

| Space | Camera p50 | Headings < 6 | Free floor | Notes |
|---|---|---|---|---|
| Open lane 6 | 4.1 | 58% | — | |
| Open lane 8 | 5.7 | 50% | — | single file |
| Open lane 10 | 7.2 | 33% | — | |
| Open lane 12 | 8.8 | 25% | — | |
| Open lane 16 | 13.8 | 25% | — | three abreast |
| Open lane 20 | 14 | 25% | — | |
| Open lane 24 | 14 | 8% | — | |
| Room 12 | 5.1 | 53% | 33% | |
| Room 16 | 7.3 | 42% | 37% | cramped with a squad |
| Room 20 | 10.4 | 34% | 50% | |
| Room 24 | 11.8 | 29% | 58% | reads as a room |
| Room 28 | 14 | 25% | 63% | |
| Room 32 | 14 | 22% | 64% | generous |

- **Corridors:** roofed corridors behave like open lanes of the same width.
- **Ceiling height:** ceilings of 10, 13 and 16 barely change the camera (R24: 11.4 / 11.8 / 11.8).
- **Stairs:** at riser 1 and tread 1.6 they climb fine at any width from 4 up.

## Rules

### Exterior
- **High street:** at least 24 clear between facades.
- **Streets:** at least 16.
- **Paths:** at least 12.
- **Alleys:** 8 wide only as a named, deliberate exception, at most about 40 long. The Oven Passage measures camera p50 14 with 20% of headings under 6, which is fine because it is short.
- **Square:** at least 60 × 60. **Market:** at least 70 × 50, with stalls covering at most 30%.
- **Yards and gardens:** at least 16 clear each way (lane 16 measures 13.8).
- **Separation:** buildings stand at least 8 apart unless there is a named alley.
- **Doors:** an 8 × 8 clear landing outside every door. No spawn, prop or collider stands in front of a door.

### Interiors
- **Public rooms:** at least 22 on the short axis (measured: the Bakery shop at 27 × 22 has p50 11.4). Main halls 28–32.
- **Home main room:** at least 20 on the short axis. **Secondary rooms:** at least 16. Outbuildings follow the same rule (the Oven House at 24 × 20 with a ladder well measured p50 7.4, too small; at
28 × 22 with the ladder in a corner, 9.6).
- **Storeys:** 14 (13 clear).
- **Garrets:** knee walls at least 10.5 (1.75 storeys), the room open into the roof. With 7-stud knee walls (1.5
  storeys) the camera hits the roof slope: the Smithy loft, Edda's room and the oven garret measured p50 6.8 / 6.0 / 4.7;
  at 10.5 they measure 11.7 / 9.4 / 9.4. Probe boxes stop under the storey's ceiling or wall plate (a box reaching
  above the ceiling slab samples its top and reports open sky).
- **Doors:** exterior 6 × 10, shop 8 × 11, interior 5 × 9. Never under 5 wide.
- **Furniture:** against walls or in clusters; nothing free-standing in the middle of a room unless it is the room's focus (counter, scale, table).
- **Clear zones:** a 6-stud path from each door to the stair and every interactable, and a 4-stud standing zone in front of every container.

### Stairs and ladders
- **Dimensions:** riser 1, tread 1.6. Width 8 public, 6–8 in homes; use 8 wherever NPCs must path-find (a 6-wide flight in a rotated house failed pathfinding).
- **Approach:** at least 2.8 of floor before the first tread, wider than the flight's own width where it starts
  beside a wall (A10: the pathfinder could not stand on the first treads of a flight starting flush against the back
  wall; the Mayor's House and Scalehand Cottage flights failed until they had a 4-stud approach).
- **Straight flight:** hug a long wall. This is best in homes because it takes the least of the room (the Bakery bakehouse went from p50 6.8 with a dog-leg to 10.5).
- **Dog-leg stairs:**
  - Start at the open end, with the landing at the wall. Never start a flight against a wall; its own return flight would box the first step in.
  - Give a dog-leg its own stair hall.
  - Above the ground floor, steps and landings are thin slabs (sloped soffit), so the flight below keeps 12+ headroom.
- **Wells:** cut over the whole flight. Balustrades go round the well but stay open where the stair meets the floor. For a straight flight, also leave the side rail open for the last 8, so the top can be left sideways. Landings are at least 8 deep, or the top exits sideways.
- **Ladders (TrussParts):** only for garrets, hatches, shafts and private trapdoors. The floor continues past the far side of the truss, and the truss top sits flush with that floor.
  - Centre the truss in its well and square it to the building. The climber drifts to whichever side has room and stalls against a side rail. The rotated Smithy's axis-aligned truss stalled at y 10 every time; squared and centred, it climbs in 2.3 s.
  - Climb from behind toward the well's open edge.
- **Pathfinder limits:** on some upper floors reached by stacked flights (the Linen Loft's two dog-legs, the Scalehand and Town Hall flights) one PathfindingService call from the street returns NoPath, although each flight and landing paths on its own and the avatar walks the whole route. Such floors are accepted on the avatar walk. NPC routes put a node on every landing and at every stair top (RouteNetwork walks node to node).

### Sockets
- Every carried gameplay socket stands on open floor: nothing collidable within 1.2 of it from knee to head height and a floor under it (`r6_blockout.py` `clear_spot`). A socket whose carried spot can't stand is placed by hand and listed (`SOCKET_AT`, `SITE_AT`).

### Underground
- **Sewer:** 18 wide × 14 high, with a 6-stud channel and walkways either side. Floors slope gently and never step between segments.
- **Cellar rooms:** at least 20 (vestibules 16). Passages are 10 wide and 11 high.
- **Connections:** stairs (a dog-leg in its own stairwell) between levels; ladder shafts at least 10 × 10 for hatches. A door in a tunnel wall is 6 × 10.

### Camera
- **Visual meshes stop the camera:** collision group `VillageVisual` (collides only with `Default`) and CanCollide on. Players, NPCs and spells pass through visuals as before; gameplay collision stays on the dedicated colliders.
- **Colliders:** invisible colliders never stand where the camera needs to stop, and visible blockers never lack one.

## Research (translated into the rules above)
- **Bigger doors and corridors for the camera:** third-person games build doors and corridors far larger than real scale ("realistic scale looks tiny" through a third-person camera). Overbuild for camera clearance and test every space with a reference character.
  - https://www.gamesradar.com/why-are-the-doors-so-big-in-video-games-some-developers-explain
  - https://worldofleveldesign.com/categories/ue5/guide-to-scale-dimensions-proportions.php
- **Metrics from the camera and the squad:** take metrics from the camera and from squad play, not from architecture.
  - https://coreydelorenzo.squarespace.com/designblog/2019/6/22/level-design-metrics
  - https://gamedeveloper.com/design/the-metrics-of-space-tactical-level-design
- **Camera collision in corridors:** wall collision in narrow corridors is the most common third-person camera problem, and the fix is space, not camera tricks.
  - https://www.gamedeveloper.com/design/third-person-camera-view-in-games-a-record-of-the-most-common-problems-in-modern-games-solutions-taken-from-new-and-retro-games
  - https://gamedeveloper.com/design/making-better-hallways
  - https://forums.unrealengine.com/t/a-level-design-question/1976/7
