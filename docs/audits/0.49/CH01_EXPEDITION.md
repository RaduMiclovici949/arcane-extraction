# CH01: Expedition, crime and Watch (working record)

Bible chapter: `implementation/CH01_Expedition_Crime_and_Watch.md`, loops L01–L08, L14, L16–L20, plus M01 / M02; EN01–EN03, EN05–EN08 (EN04 rejected).
Judged profile: Studio `Gameplay` (FA-0.49-01 E-1). Evidence types are kept separate: technical, Studio and human (Not run).

## 1. Baseline expedition (Studio, fresh mock save, Hollowmere)

Journey: map load → Path chooser → spawn as Ghost → Witch's Hut → break in → first search → defeat.
Real key and mouse input was used throughout; the only teleports were to the hut door.

| Step | Observed | Verdict |
|---|---|---|
| Loading screen | "Ready", "Welcome, apprentice" and an extraction tip, then Continue. On the first load the bar sat at ~30 % under "Ready"; on the second load it was full | D49-16 (watch) |
| Spawn | A Path chooser stacks over the tutorial "Move" card, and the tutorial runs inside the map (3/17, "Aim and cast"). The minimap shows only the player arrow | D49-10, D49-17 |
| HUD | Consumables panel lists empty rows: "-: Mana 0", "-: Haste 0" | D49-11 |
| World | Large floating greybox labels (STORM CONDUCTOR, LANTERN, RUNE STONE, SURVEY STONE) | greybox signs; art = 0.5 (FA-0.47-08) |
| Hut door | Only "Witch's Hut · Break in (E, 4 s)" is enabled (Breach / Unlock / Pick lock are hidden until usable: correct). Nothing says the hut is guarded. The Swamp Witch (rank 4, 180 HP, summons 5 toads) and 4 toads stand idle as unlabelled green blocks | D49-14 |
| First burglary (tutorial still open) | 4 s hold → "Make the Ghost-or-Red choice in the tutorial panel first" → "I understand Red" → hold 4 s again → "Break in?" consent → "Do it" → "Understood. Do it again to commit the crime" → hold 4 s a third time | D49-13 |
| Red | Clear: "You are RED (broke into a Witch's Hut)", red outline, HUD says "Reach a **channel** to extract!" while the side text says "Waygate" | D49-15 |
| First search | During the first 2 s cauldron search, the player went from 100 to 0 HP in about 4 s, "Killed by Swamp Toad". The player was level 1, at tutorial step 4, and the combat steps were not reached yet | D49-14 |
| Defeat result | "Expedition lost": cause, every lost item (starter-kit items marked), what is still kept, a tip, "Claim the free starter kit", "Practise at the training dummy", "Done for now". It is clear, honest and offers a legal recovery path (L07 / EN08 direction met) | keep |

Second run (fresh save, Farmhouse 3, unguarded, 3 s break-in): 1 hold and 2 clicks to turn Red. The 3 containers took ~25 s and gave +30 g (2 items). The nearest Waygate is closed, and the open one is 290 studs away. Extracting at Town Hall Arch (E, 8 s channel, ground ring and "stay close and don't get hit") worked: "Extracted" lists what was brought home and offers "Do something else" / "Done for now" (`screens/ch01_extracted.jpg`). The result panel is half empty and shows no total value (CH01 L06 note).

Spatial facts: Hollowmere MapSpawn4 is 94 studs from the Witch's Hut, and the nearest Waygate from the hut (Mill Dock) is 304 studs away. Two authored fixtures (the lantern path and Marta's Ground Conduit) lead to the hut.

A13 "beginner protection" is matchmaking protection: the first five meaningful runs, used by analytics; 0.6 multiplayer. It is not PvE protection, so this run does not breach it.

## 2. Findings

| ID | Finding | Class | Action |
|---|---|---|---|
| D49-10 | The Path chooser and the tutorial card stack at the map spawn (fresh Studio save) | layout / one-teaching-card rule (`Foreground`) | CH06 (identity flow, with D49-05) |
| D49-11 | Empty consumable rows ("-: Mana 0") on the HUD | functional clarity | CH01 HUD pass |
| D49-13 | Choosing "Do it" on the first-crime consent did not do it: the player had to hold the 4 s prompt again. During the tutorial, a fresh player needed 3 holds and 3 confirmations for one burglary | defect (M02 phase 2, L18 "failed access recovers via normal controls") | **fixed** (§3) |
| D49-14 | A guarded building gives no readable access condition. The guards are idle unlabelled blocks (3-stud green toads in 3-stud grass; the witch stands inside) and the prompt names only the building. The first-ever burglary attempt killed the player in about 4 s during a search hold | defect vs M02 "readable access condition", L18 "clear icon+text warning" | **fixed** (readability, §3). Difficulty is unchanged (voluntary site): its tuning for a level-1 player is a CH02 encounter item |
| D49-15 | "Channel" and "Waygate" both name the extraction point | terminology | **fixed** (§3) |
| D49-16 | "Ready" with a partial bar on the first map load | watch (not reproduced) | CH01 replay |
| D49-17 | The minimap is empty at spawn | not a defect: the minimap is local, and it shows dots once known points are near (seen at Town Hall Arch) | closed |
| D49-18 | Full map: Waygates are dots told apart from services by colour alone (two blues), the "you" dot is the same green as merchants, nothing is labelled, and the "Way out" button text is clipped | readability (L05 "see reachable Waygates") | **fixed** (§3) |
| D49-19 | "Way out" points a Red player at the **nearest closed** Waygate (Old Oak Shrine, conditional, `Open=false`, 42 studs) instead of the nearest open one (Town Hall Arch, 290 studs). The map does not show open or closed state | defect (L05 "reachable Waygates with actual availability") | **fixed** (§3) |
| D49-20 | During the 8 s channel the "Extracting…" progress bar sits under the tutorial card, so the progress is hidden (`screens/ch01_D49-20_channel_bar_hidden.jpg`) | layout, one-teaching-card rule | CH01 HUD pass with D49-11 |

## 3. Fixes

| ID | Change | Evidence |
|---|---|---|
| D49-13 | `CrimeConsentService:Commit(player, category, reason, retry?)`: a crime handler passes itself as `retry`. Confirming within 20 s (`RETRY_SECONDS`, [DEFAULT] (0.49 autonomous design)) re-runs that handler, which re-checks range (`Prompts.inRange`), state and rules. If it can't run, the old "do it again" line is sent. While the tutorial lock is on, the attempt is kept: `TutorialService:OnDecided` resumes it on "I understand Red" (the consent dialog shows at once) and drops it on "Stay a Ghost". Burglary (`BreakInService`) and private-container theft (`LootService`) pass their handler. The per-kind confirmation (GC B.1 / B.8) and the tutorial decision (WP16) are unchanged | `tests/Consent049.spec.luau` (6 tests). Studio replay, fresh save, same door, real input. Before: 3 holds and 3 confirmations (`screens/ch01_D49-13_before_do_it_again.jpg`). After: **1 hold** → "I understand Red" → the consent dialog appears straight away (`ch01_D49-13_after_consent_resumes.jpg`) → "Do it" → Red and the door opens (`ch01_D49-13_after_red_one_hold.jpg`) |

| D49-14 | The door prompt of a guarded building names its guard: `BreakInService.objectText` → "Witch's Hut · guarded by Swamp Witch" (`BreakIn.Guarded`; every building type with `guards`). `EnemyIntentController` shows a resting enemy's name and rank within 40 studs (`RESTING_PLATE_DISTANCE`, [DEFAULT] (0.49 autonomous design)), where 0.46–0.48 showed nothing for Idle. Active states keep their 90-stud badge | `tests/Readable049.spec.luau`. Studio, fresh save at the same door: the client prompt reads "Witch's Hut · guarded by Swamp Witch / Break in" (`screens/ch01_D49-14_after_door.jpg`; the capture tool does not draw prompt or billboard UI). Six resting plates are enabled at the hut (5 × "Swamp Toad", "Swamp Witch · Elite ^^^"), read from client state |
| D49-15 | `Ui.RunHud.YouCanBeAttacked`: "Reach a Waygate to extract!" | `Readable049` |
| D49-18 / 19 | `MapLayers.nearest` prefers an open point over a nearer closed one; with every point closed it still returns the nearest. Map points carry the gate name (`ChannelName`) and `closed` (`Open == false`). On the full map a Waygate is a named diamond, and a closed one is hollow with "(closed)" (`Ui.Map.GateClosed`). "You" is a white ringed dot with a label (`Ui.Map.You`). The "Way out" button wraps its text | `Readable049` (3 more tests). Studio, inside Farmhouse 3 with Old Oak Shrine closed. Before: bare dots, a clipped button, and the pin on the closed shrine (`screens/ch01_D49-18_before_map.jpg`). After: named gates, "Old Oak Shrine (closed)" hollow, "You" (`ch01_D49-18_after_map.jpg`); "Way out" pins Town Hall Arch (open, 290 studs) |

## 4. Next

1. EN03 (FA-0.49-01 E-2): heist site choice. Candidates: the **Witch's Hut**, a guarded site with a magical side approach (Ground Conduit alcove), and the **Lord's Manor** (Manor Vault, 9 s break-in, manor guards).
3. Extraction run (8 s Waygate channel, interrupt and reroute), arrest run, then the spatial survey of the district layouts.
