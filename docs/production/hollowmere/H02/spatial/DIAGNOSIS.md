# H02 A9 step 1: diagnosis of the village core v002 (2026-12-06)

This step measured v002 with the game's own avatar and camera, during a Studio playtest of `LandscapePreview = "HollowmereVillage"`.
- **Avatar and movement:** R15 avatar 3.4 wide (with arms) and 5.3 tall; walk 16, sprint 23, dodge 8.
- **Camera:** CameraDistance 14 (6–30), FOV 70, Classic mode, Popper occlusion; pitch about 26° down; focus 1.5 above the root.
- **Probe:** `tools/hollowmere/spatial/probe_spaces.luau`. Every walkable floor point on a 2-stud grid, inside every building, along the streets and in the underground, measures:
  - the avatar's clearance (16 directions × 3 body heights; "free" means at least 1.9);
  - the default camera's reach (spherecast r 0.4, 8 headings) against everything opaque.

## Finding 1: the camera ignores every wall (as shipped)

`VillageAssembly.dress` sets every visual mesh `CanCollide = false, CanQuery = false`. The invisible gameplay colliders are transparent. Roblox's Popper only stops on parts that are opaque (transparency under 0.25) and collide with the Default group. So nothing in the village stops the camera:
- indoors it passes through the walls and shows the street, or the inside of the oven-house brick;
- in the sewer the near plane cuts the vault open to the sky.

Captures: `diagnosis/bakery_shop_camera_as_shipped.jpg`, `diagnosis/u02_sewer_camera.jpg`.

**Fix (validated live):** put the visual meshes in a `VillageVisual` collision group that collides only with `Default`, and set them `CanCollide = true`. Characters, NPCs, spells and ghosts pass through them as before, and only the camera respects them. With this fix the Bakery shop camera pulls in to 3.2–11 studs (`diagnosis/bakery_shop_camera_walls_occlude.jpg`). The fix goes into `VillageAssembly` with the architecture adaptation (step 6).

## Finding 2: with a correct camera, the spaces are too small

Metric glossary for the tables in this folder:
- **Camera p50:** median distance the camera can get back from the player, out of 14.
- **Headings < 6:** share of the 8 camera headings that get less than 6 studs (a camera jammed into the player's back).
- **Free floor:** share of floor points where the avatar stands clear of everything (clearance at least 1.9).

| Space (v002) | Camera p50 | Headings < 6 | Free floor |
|---|---|---|---|
| Interiors (all floors) | 0.8–4.9 | 55–97% | 0–10% on most floors |
| P05 Jeweler shop | 0.8 | 97% | 0% |
| P02 Mayor's House L0 | 1.8 | 93% | 3% |
| P04 Bakery L0 | 2.7 | 73% | 10% |
| Square / Market Street | 14 (p10 1.8–3.1) | — | 33–50% |
| Oven Passage | — | — | 11% |
| U01 cellar | 4.0 | 64% | — |
| U02 sewer | 2.8 | 76% | — |

- **Doors:** 2.6–4.8 wide and 7–9 high, against an avatar 3.4 wide.
- **Market Street:** a three-player squad doesn't fit across it. The third avatar stands inside the facade (`diagnosis/market_street_squad.jpg`).

**Cause:** the rooms, streets and doors were sized at realistic real-world scale. A third-person camera at 14 studs needs about twice that.
