# 0.47 D01: NPC roster and routines

Flag: **`NpcRoster047`** (default off; on in the Gameplay profile; needs `LivingNpcs`, and `AuthoredWorld` for district anchors and services). Tests: `tests/Npcs047.spec.luau` (26). Generator: `python -I -X utf8 tools/audit/npcs047.py <bible_root> <repo_root>`, then `stylua src`.

## What was built

| Piece | Where | What it does |
|---|---|---|
| Reconciliation | `tools/audit/npcs047.py` → `docs/audits/0.47/D/NPCS.csv` | Bible `NPCs_180` against the 101 runtime NPCs (`content/0.4.2/catalog/npcs.json`): exact id, then alias (legacy giver / fixture ids such as `Pip`), then name. Result: 101 matched by exact id, 79 new (no alias or name match). Wildlife rows are listed as seams. |
| Roster config | `src/server/Config/NpcRoster047.luau` (generated, server only) | The 79 new NPCs under their **bible ids** (`GDE.NPC.<R>.D<nn>.<k>` = runtime id, so no alias map is needed), role, kind, service, schedule, anchors, rumor, relationship anchor; 317 derived anchors; 40 rumors; the essential Tavern list. |
| Roster rules | `src/server/Util/NpcRoster047.luau` (pure) | `records()` in the `AuthoredNpcContent.Record` shape; `derive(bound)` derived anchor positions; `isEssential` / `anchored(record)` for the Tavern staff. |
| Relationship, memory, rumors | `src/server/Util/NpcRapport.luau` (pure) | Tier from saved facts, dialogue lines, rumor target resolution. |
| Runtime | `NpcService` (Common) | With the flag: places derived anchor markers (folder `NpcRoster047 Anchors` in workspace, parts tagged `Anchor`, attribute `DerivedFrom`), adds the 79 records to the same route network / simulation / danger framework, anchors essential Tavern staff, talks through `NpcRapport`. Model attributes `NpcKind`, `DistrictId`, `Essential`, `NpcRole` (bible role). `TownsfolkService` keeps roster names out of the ambient name pool. |
| Dialogue | `Config/Strings` block `NpcRoster.*` / `NpcRapport.*` (generated, between BEGIN/END markers) | Greeting, Personal, Trust, Success per NPC; 40 rumor texts; shared public-desk (crime) line. |

### Roles
- **service (23):** the bible role is mapped to an existing service role of `Util/AuthoredNpcServices` (buyer, smith repair, healer cleanse, Watch standing desk). Open only while `Activity == "work"`, exactly like the 101. Mapping (all `[DEFAULT] (0.47 autonomous design)`): weights inspector→weighmaster, bakery apprentice→baker, millwright / estate repairer / shipwright→wright, chapel caretaker→chapel keeper, cargo appraiser→assayer, barrel cooper→cooper, estate / book / palace conservator→conservator, Watch quartermaster→patrol supervisor, index keeper→cataloguer, laboratory mechanic / archive ward technician / signal engineer / ring mechanic / garden rig technician→technician, restricted archive custodian / crown archivist→record keeper, anchor smith→anchor smith, ceremonial tailor→tailor, reliquary curator→curator.
- **questGiver (56):** every new NPC is the giver of 2-3 bible quests (`Quests_400.giver_id`). Each body carries `Station = "Quests"` and `Giver = <bible id>` like the 101, so quests the D02 lane binds to these ids show up at the NPC. The quest content itself is D02's.
- **flavor:** none (every candidate has quests).

### Anchors (the bible anchors resolved to real map positions)
The bible's `GDE.Site.<district>.<k>.work|entry` and `GDE.NPC.*.private_rest` anchors have no part in the runtime. Each is derived from a **real catalog anchor of the same district** placed by the existing builders (`Util/AuthoredWorld.anchors`), plus an offset of at most 1.5 studs inside that 3-stud anchor grid `[DEFAULT]`:

| Bible anchor | Catalog base |
|---|---|
| `<k=1>.work` (and `1.entry`, the public fallback) | `<district>.public-intake` (the staffed public desk) |
| `<k=2>.work` | the district's first existing NPC workstation (`<NPC>.work`) |
| `3.entry`, `5.entry` (survey / deliver / pray) | `<district>.boundary` |
| `4.entry` (break) | `<district>.route` (H.D05: `H.D05.shelter`, the route junction lies inside the retained Harbor Office) |
| `private_rest` | `<district>.shelter` (a public shelter, never another NPC's home) |

A part that already carries the GDE anchor id wins (no marker is made): when the D03 exploration lane places real `GDE.Site.*` buildings with their anchors, the NPCs walk there with no change here. Tested: every derived spot is inside its district cell and outside every retained Hollowmere building / authored room; every NPC resolves a bound destination at every half hour; base not bound = fail closed.

### Schedules
Bible schedules unchanged (5 rows: rest / work / survey|deliver|pray / break / return). The new NPCs rest at their district shelter, so in a map they are present around the clock (the 101 rest in the regional neighborhood). Walking: the place's route network (`Util/RouteNetwork`, all bound anchors attached) + `Enemies/Navigator`; WS.28 simulation, WS.29 danger response (shelter = the district's catalog shelter), blocked-leg recovery: all inherited.

### Essential Tavern NPCs
`T.N1`-`T.N11`, `T.N13`: every Tavern NPC whose role binds a permanent service (station, buyer, smith, healer, Watch desk or FD46-06 duty). With the flag they get one schedule row (`00:00 work <T.Nx.work>`), no routes, shelter = the station, and ignore noises: they never wander and their service is open 24 h. `T.N12` Felix (traveling merchant, a scheduled vendor) keeps his rounds. The source records are unchanged (flag off = 0.46 behavior).

### Relationships, memory, rumors (verified state only, no new save fields)
Read only: `Quests.Done` (quests this NPC gave, quests of its district via catalog `location`), receipt `trail:<id>`, `Progress.Atlas[<secret>]`, the `RunState` attribute. Nothing is written.

- Tiers `[DEFAULT]`: **trusted** = a quest this NPC gave is done, or 3 quests of its district; **acquainted** = 1 district quest, or the rumor's mystery solved; **stranger** otherwise.
- Lines (precedence: active quest from this NPC first): solved-mystery line (only once the target is really completed: no spoiler), trust line (trusted), personal line (acquainted+), rumor (until its target is done: no clue after the source is spent), greeting. A Red (wanted) wizard gets only the public-desk line and the greeting.
- Rumors: the bible target (`GDE.Secret.<district>.1`) resolves to a live runtime secret (`Config/Secrets`, catalog secrets) or to the treasure trail built for it (server `Config/TreasureTrails`, `bibleSecret`). **All 40 resolve to their live B05 trail** (the rumor text is that trail's first clue; the NPC adds "a treasure map found around here could lead you to it"). Trails count only with `TreasureTrails` + `AuthoredWorld` on; otherwise the rumor is not told.

## Bible ids → runtime
- 101 inherited ids (`T.N*`, `H.N*`, `S.N*`, `M.N*`, `A.N*`): unchanged, matched by exact id.
- 79 `GDE.NPC.*`: runtime id = bible id (full list with kind, service and work base in `NPCS.csv`).
- 40 `GDE.Rumor.*`: `Config/NpcRoster047.Rumors`, told by the `.1` NPC of each district, target = live trail `GDE.Trail.<district>`.
- 32 `GDE.Wildlife.*`: seam (below).

## [DEFAULT] decisions (0.47 autonomous design)
Anchor bases and offsets (table above); the role→service mapping; rest at the district shelter; trust thresholds (1 own quest or 3 district quests); essential = Tavern staff with a permanent service; shelter of essential staff = their station.

## Open seams
| Seam | Owner |
|---|---|
| Quest content for the 79 givers (`Quests_400`, 2-3 each) and their offer lines (`dialogue.offer` not imported: it describes D02 quest mechanics) | D02 quests lane |
| Real `GDE.Site.*` buildings / anchors and `GDE.Secret.*` secrets (the derived anchors give way automatically; a rumor resolves to the secret once it is in `Config/Secrets` or the catalog, else to its trail) | D03 exploration lane |
| Faction-standing tier input (not read: the faction lane is changing reputation) | D04, then H |
| **Wildlife (32)**: no ambient creature framework exists (Townsfolk are human witnesses, AIService is combat); building one is a new system | E |
| Relationship-context text (`relationship_context`) kept editorial only, as the bible says (no kinship / authority mechanic) | none |
| Studio walk run, collision / accessibility check of the derived spots in the retained Hollowmere art | parent / H |

## Studio test script (parent)
Mock profiles only. Use the Gameplay profile (all needed flags) or the single flags.
1. Edit mode, Workspace attributes: `FeatureProfile = "Gameplay"` (or `Feature_LivingNpcs`, `Feature_AuthoredWorld`, `Feature_TreasureTrails`, `Feature_NpcRoster047` = true), `PlaceKind = "Map"`, `MapId = "Map1"`. Play.
2. Server `execute_luau`: `#workspace["NpcRoster047 Anchors"]:GetChildren()` > 0; every child has `Anchor`, `DerivedFrom`. List models with `NpcId` starting `GDE.NPC.H.`: expect 20, each with `NpcKind`, `DistrictId`, `Activity`, `Occupying` (a `GDE.*` anchor id) and `Simulated`.
3. Walk the player (set `MoveGuardReset`) to `GDE.NPC.H.D01.1` (Edda Scalehand). Watch `Response = "Routine"` and the body standing near `H.D01.public-intake` during work hours. Check it is not inside a wall or prop.
4. Talk: `ServerStorage.DebugPromptTrigger:Fire(<the Talk prompt under its HumanoidRootPart>, player)` 3-4 times within 45 s: Notify shows the greeting, then the rumor ("…A tiny loaf casts the silhouette… (A treasure map found around here could lead you to it.)").
5. Service: during work hours the NPC (weighmaster role) has the merchant sell prompt; outside work it is disabled.
6. Red: commit a confirmed crime (break-in through `CrimeConsentService`), talk again: only the public-desk line and the greeting.
7. Memory: `ServerStorage.DebugTreasureMap:Fire(player)` until the trail `GDE.Trail.H.D01` starts, finish it and extract (receipt `trail:GDE.Trail.H.D01`); next run, talk: the first line is the solved-mystery line and the rumor is gone.
8. Tavern: remove `PlaceKind` / `MapId`, keep the flags, Play. `T.N1`-`T.N11` and `T.N13` have `Essential = true`, `Activity = "work"` and stand at `T.Nx.work` at any world time (check again after the in-game hour passes a schedule row such as 12:30 / 22:50): they stay. `T.N12` Felix moves on his schedule.
9. Flag off (`Feature_NpcRoster047 = false`): no `GDE.NPC` bodies, no derived anchor folder, Tavern staff walk their 0.46 schedules.
10. Repeat 1-2 for `Silverport`, `Moonspire`, `AstralDominion` (20, 20, 19 roster NPCs).
