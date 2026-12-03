# WP16 NPC + enemy batch (merged wp16/npc-enemy 5763e7d): Studio runtime evidence

Studio Play, 2026-12-03, Hollowmere (`PlaceKind=Map`, `MapId=Map1`, mock profile). Rojo synced. Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards.

| Id | Step | Result |
|---|---|---|
| WS.56 | Enemy census | 33 enemies with ranks replicated (`EnemyRankName`): Minion 15, Soldier 7, Veteran 7, Elite 4 |
| WS.53 | Idle state | **Bug found:** 23 of 33 idle enemies showed `AIState = Leash` forever. The "away from post" check used 3D distance, and the root stands above the post's ground point. Fixed (horizontal distance). After the fix: Idle 33 |
| WS.53 | Enter the bandit camp (crime consent confirmed, player turns Red) next to a Bandit Soldier | State sequence Idle -> Chase -> Telegraph -> Attack -> Leash. The client received 20 `EnemyTelegraph` markers; the player died to the camp (100 -> 0) and the Studio run restarted |
| WS.28 | NPC simulation | All 24 authored NPCs far from the player had `Simulated = false`. Teleporting 20 studs from Ced Vale gave `Simulated = true` |
| WS.29 | Danger response | Ced Vale (simulated, no danger) `Response = Routine`; the other priorities are covered by tests/NpcEnemy046.spec |
| GC.B.18 | Red player (camp), `Feature_CrimePolicy` on, RequestHubBounties | One row `{ region = Hollowmere, district = SouthWest, count = 1, level = 1 }`: no names or positions. With CrimePolicy off there are no wanted rows, by design |
| GC.B.23 | `StudioRole = Police`, Recruit rank | Client welded the issued "Armband" onto the officer, non-colliding |

Not driven in Studio (tests/NpcEnemy046.spec only):
- FD42.14 pathfinding around obstacles;
- hazard combos;
- dodging out of a telegraph ring;
- kit growth past Recruit (the rank comes from the save).
