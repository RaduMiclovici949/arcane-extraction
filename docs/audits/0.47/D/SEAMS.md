# 0.47 D seams: the four lanes as one chapter

Branch `feature/0.47D-seams` (on the merged D01 NPCs + D02 quests + D03 exploration + D04 factions). No new flag, no `Features.Version` bump (26), no save change, no new remote. Tests: `tests/Seams047D.spec.luau` (19).

## 1. Quest givers = roster NPCs

| Before | Now |
|---|---|
| D02 served every new quest at the NPC (if on duty) **or always** at `<district>.public-intake`, because it assumed the 79 bible givers did not exist. | `QuestRules047.giverMode(rosterOn, actorOnDuty)`: with `NpcRoster047` on and the giver's body (`NpcId = GDE.NPC.*`, the 79 of `Config/NpcRoster047`) in the map and not resting, **only that NPC** offers and takes the quest. The desk serves only when the flag is off, the NPC is absent from this map or resting. At the desk while the NPC is on duty: `Quest.Quest047GiverOnDuty` ("{name} is on duty in this district..."). |

- All 180 `Quests047` givers are roster NPCs (tested: id and name match).
- Journal waypoint: once every step is done, the row's `nextAnchor` is the giver's id (or the desk anchor when the desk serves) and `nextLabel` = "Return to {name}" (`Quest.Quest047ReturnTo`). `QuestController.anchorPart` now also resolves a `Npc`-tagged model by `NpcId` (its `PrimaryPart`), so the marker follows the walking NPC. While a step is open the waypoint stays on that step's prop (D02 behavior).
- The NPC's own talk lines now know its Quests047 quests: an active one comes first (title + current step), and a finished one counts for the trust tier (`NpcRapport.questIndex` takes `Quests047.ById`; district = `def.district`).

## 2. Finale secret gates

- **One predicate:** `Shared/Util/ExploreRules.discovered(data, secretId)`. A `GDE.Secret.*` counts once the exploration lane's reward was claimed (`Receipts["discovery:<id>"]` or the durable `Quests.ItemClaims["CLAIM.<id>"]`, FD46-03); an older catalog / legacy secret counts once it is in `Progress.Atlas` (unchanged). Atlas alone never opens a GDE gate.
- QuestService's `secretRevealed` reads only that predicate; the D02 `Progress.Puzzles[id].revealed` read is gone (nothing ever wrote it for these ids). NpcRapport reads the same predicate for rumor targets.
- **Not in the batch:** `QuestRules047.secretSeams(def)` lists gated secrets missing from `Config/Exploration047`; `Rules.available` returns `false, "seam"` for them (never offered, not just locked).

| Finale | Gate | State |
|---|---|---|
| H.D01.4, H.D06.4, S.D01.4, M.D01.4, A.D01.4, A.D06.4 | `GDE.Secret.<district>.1` explored | offered once discovered |
| **S.D06.4**, **M.D06.4** | S.D06.1 / M.D06.1 not in the batch | **not offered (seam)**; the chronicles `GDE.Quest.Region.S.2` / `Region.M.2` need them and wait too |

## 3. Sites and anchors

Finding: the exploration sites carried the bible id only as a **Model attribute `ExploreSiteId`**; nothing was tagged `Anchor`. The quest lane (`DistrictQuestService.indexAnchor`) and the NPC lane (`NpcService.anchors`, `NpcRoster047.derive`) both look for **parts tagged `Anchor` (`MapTags.Anchor`) with attribute `Anchor` = id** (tag and attribute names match between those two lanes). So neither snapped.

Fix (`Util/ExploreWorld`, folder `Exploration/Site anchors`): every built site gets invisible, non-colliding anchor parts tagged `Anchor`, `AnchorKind = "explore047"`, `ExploreSiteId`:

| Anchor | Where | Used by |
|---|---|---|
| `<site>.entry` | 2 studs out of the doorway | NPC schedules (`3/4/5.entry`, `1.entry` fallback) |
| `<site>.work` | 4 studs inside the door | NPC work posts (`1.work`, `2.work`) |
| `<site>` | quest frame: first clear spot around the site (door side, then sides, then back; 12-30 studs off the wall, slid along it), facing out | DistrictQuestService site base |

- `NpcRoster047.derive` skips ids that are bound, so in the 17 batch districts the 102 site `.work` / `.entry` anchors the roster uses come from the real buildings; elsewhere the derived markers stay.
- **Quest props now use the anchor's frame** (`DistrictQuestService.siteBase` returns a CFrame; offsets via `off(base, ...)`): on the ring fallback the frame has world axes, so the D02 layout is unchanged there. The quest frame is chosen so the whole prop envelope (identify / fixture rows, both finale branches, records desk + copy, encounter spawn; plus the sealed archive on site 5) is clear of every explored site, the retained Hollowmere buildings, props and river, everything AuthoredWorld built (collidable parts above 1.5 studs) and stays on the playable square / the district annex. Where the default archive spot (24 studs out) is blocked, the archive goes beside the props (`ArchiveOffset` attribute on the anchor, read by DistrictQuestService); the archive door always faces the props. Result: **102/102 sites have a clear quest frame** (tested against AuthoredWorld + legacy footprints); 97 of the 236 new quest steps stand on an explored site, the rest keep the D02 ring around `<district>.route`.
- Before the frame search, a fixed front-of-door placement collided at most sites (the archive ran into the opposite row in every annex, props into retained cottages, warehouses, the Chapel...); that probe is why the search exists.

## 4. Reputation

- `FactionCredit.forQuest(def)` / `applyQuest(ProgressExtrasService, player, def)`, called by QuestService's Quests047 grant hook **inside the quest's own `quest047:<id>` receipt claim** (no `fac:` receipt), only with `Factions047` (and `ProgressExtras`) on. A refusal errors, so the whole claim (gold, XP, permits, standing) rolls back.
- Numbers (`Config/Factions.Quest047`): regional `Region<R>` +2 district quest, +5 finale (the bible numbers that D02 listed as "faction binding pending"), Region chronicle +5 `[DEFAULT]`, Path trial 0. Scholar +10 `[DEFAULT]` when one of the quest's own steps is record / study work (kind `present`, or verb Identify, Trace, Name, Match, Observe, Listen, Reconstruct, Record, Unfold, Discover, Expose); Explorer +10 `[DEFAULT]` when one is route / survey work (kind `route`, or verb Follow, Cross, Guide, Navigate, Escort, Land, Climb, Descend, Find, Locate, Track, Enter). Branch options of finales are not classified (whichever branch the player took gets the same credit).
- Titles at thresholds: the quest receipt's `ReceiptCommitted` event already makes FactionService reconcile, which grants due titles.
- **NpcRapport** (read only, dialogue tone only): with `Factions047` on, the NPC region's standing counts: Familiar (20) = at least acquainted, Trusted (60) = trusted (the `Factions.Regional` thresholds, no new numbers). Another region's standing does not count. It gates nothing (lines only).

## 5. Rumors

- `NpcRapport.resolve`: a live secret wins and carries the trail built for it as `trail` (fallback); otherwise the trail alone.
- NpcService offers an exploration secret as a target only where its batch is built (`Exploration047` + `AuthoredWorld`; the 44 were already appended to `Config/Secrets`, which made every such rumor point at a secret even with the batch off). **17 of the 40 rumors** (`GDE.Secret.<district>.1` of the 17 batch districts) now point at the secret; the other 23 keep their trail. With the batch off all 40 use the trail.
- The rumor is spent (and the solved line unlocks) when the secret is discovered (`ExploreRules.discovered`) **or** its fallback trail is completed (same mystery).

## [DEFAULT] (0.47 autonomous design)
Giver precedence (NPC on duty, desk only as fallback; resting = absent); quest-anchor search (sides order, 12/16/22/30 studs, slides 0/±8/±16, envelope 42 x 11.5 + archive 20 x 18, archive offsets out 24 / beside ±33); NPC entry 2 out, work 4 in; region chronicle +5, Path 0, Scholar / Explorer +10 and their verb lists; regional standing in rapport at Familiar / Trusted.

## Chapter D open seams (after this pass)

| Seam | Owner |
|---|---|
| S.D06.4 and M.D06.4 finales (and Region.S.2 / Region.M.2) wait for `GDE.Secret.S.D06.1` / `M.D06.1` in the next exploration batch | D (next batch) |
| 138 site briefs + 558 sockets, 56 secrets, 23 rites outside the batch (their quest steps keep the route ring, their NPCs the derived anchors) | D (next batch) |
| 27 finale branches with no runtime enemy (`GDE.Enemy/Boss`) | E |
| 40 finale furniture rewards, 16 title rewards | F / G |
| Wildlife (32) | E |
| Faction discounts / sidegrade offers | D vendors / E |
| Route waypoint pads (up to 34 studs out) are not collision-checked; they may stand beside or in a building (reach radius 8) | H (Studio) |
| Studio benchmark of the merged chapter (script below), multi-client squad credit | parent / H |

## Studio test script (parent; mock profiles only)

Edit mode, Workspace attributes: `FeatureProfile = "Gameplay"` (or `Feature_AuthoredWorld`, `Feature_LivingNpcs`, `Feature_TreasureTrails`, `Feature_NpcRoster047`, `Feature_Quests047`, `Feature_Exploration047`, `Feature_ProgressExtras`, `Feature_Factions047`, `Feature_Achievements` = true), `PlaceKind = "Map"`, `MapId = "Map1"`. Play.

1. **Anchors.** Server `execute_luau`: `workspace.Exploration["Site anchors"]` holds 180 parts (60 sites x 3) with `Anchor`, `AnchorKind = "explore047"`. `workspace["NpcRoster047 Anchors"]` has no child whose `Anchor` starts `GDE.Site.H.` (all Hollowmere districts are in the batch). Output: no errors.
2. **Giver.** Find the model with `NpcId = "GDE.NPC.H.D01.1"` (Edda Scalehand) during work hours: it stands near `GDE.Site.H.D01.1.work` (inside the Market Weighhouse door). Move the player to `H.D01.public-intake` (`MoveGuardReset`) and fire `RequestQuestAccept:FireServer("GDE.Quest.H.D01.1")` from the client: Notify "Edda Scalehand is on duty in this district...", no quest. Move next to Edda (within 16 studs): accept works.
3. **Props on the site.** `workspace.DistrictQuests047["GDE.Quest.H.D01.1.S1@<UserId>"]` candidates stand around the `GDE.Site.H.D01.1` anchor part (not on the old ring), outside every building. Finish the step (DistrictQuest examine / commit prompts via `ServerStorage.DebugPromptTrigger`).
4. **Waypoint.** Client: `LocalPlayer:SetAttribute("QuestWaypoints", true)`; the `QuestWaypoint` billboard is adorned to Edda's `HumanoidRootPart` with "Return to Edda Scalehand". Turn in near Edda: +24 gold, +40 XP, `Rep_RegionH` = 2.
5. **Explorer credit.** Do `GDE.Quest.H.D01.2` (route, Perrin Rye): `Rep_RegionH` +2, `Rep_Explorer` +10.
6. **Desk fallback.** Fast-forward to the NPC's rest hours (21:00-07:00 world time, Workspace `DebugTimeOffset`): Edda has `Activity = "rest"` and the desk accepts / takes the quest again. Flag `Feature_NpcRoster047 = false` (restart): the desk serves every new quest.
7. **Secret gate.** With H.D01.1-3 done on the mock profile, `GDE.Quest.H.D01.4` is not in the journal at the desk / NPC. Solve `GDE.Secret.H.D01.1` (EXPLORE.md step 5): the finale appears. `GDE.Quest.S.D06.4` never appears (seam).
8. **Rumor.** Talk to `GDE.NPC.H.D01.1` a few times before the secret: the rumor line has no "treasure map" hint (it points at the secret). After step 7 the rumor is gone and the solved line comes first. With `Feature_Exploration047 = false` the rumor carries the treasure-map hint again.
9. **Rapport from standing.** Server: set `Extras.Reputation.RegionH = 60` on the mock profile (DataService GetData), talk to a fresh roster NPC of Hollowmere: the trust line appears. With `Feature_Factions047 = false`: it does not.
10. **Archive beside the props.** Accept a `.3` recover quest of a district whose site 5 anchor has an `ArchiveOffset` other than (0,0,-24) (check `GetAttribute("ArchiveOffset")`): the *Sealed archive* stands beside the desk, door toward it, clear of the site buildings.
11. Remove the Workspace attributes afterwards.
