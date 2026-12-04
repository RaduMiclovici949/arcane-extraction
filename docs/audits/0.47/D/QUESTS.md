# 0.47 D02: quest framework and branch law

Flag `Quests047` (new, default off, in the Gameplay profile; needs `AuthoredWorld`). No save change: the new quests use the records the 220 catalog quests already use (`Quests.Authored[id]` = instance, `Quests.Done[id]` = completion time, `Receipts`).

Generator and reconciliation: `python -I -X utf8 tools/audit/quests047.py <bible_root> <repo_root>` (then `stylua src`). It writes `src/shared/Config/Quests047.luau`, `src/shared/Config/Items/Quests047.luau` and [`QUESTS.csv`](QUESTS.csv) (one row per bible candidate: disposition, runtime mechanic, branch rule, squad credit, live, seams).

## Reconciliation (400 candidates)

| Bible set | Count | Disposition |
|---|---|---|
| `SIDE/MAIN/CONTRACT/MERCHANT/WATCH/HAND/HIDDEN/TUTORIAL.*` | 220 | **PRESERVED_EXACT** 220/220: same id, title, giver, objective kind and requirement ids as `content/0.4.2/catalog/quests.json`. Nothing about them changed (43 cooperative, 5 legal/criminal branch-law quests, journal / replay / prerequisites / hint / waypoint untouched). |
| `GDE.Quest.<region>.D<nn>.<1-4>` | 160 | **NEW**: 120 district quests + 40 district finales. |
| `GDE.Quest.Path.<Path>` | 12 | **NEW**: Path Grandmaster trials. |
| `GDE.Quest.Region.<region>.<1-2>` | 8 | **NEW**: regional chronicles. |

All 180 new quests are in the live set (none blocked). Ids are the bible ids.

## What was built

| File | Role |
|---|---|
| `src/shared/Config/Quests047.luau` | the 180 quests as data (generated): giver (bible `GDE.NPC.*` id + name), dialogue, lore, prerequisites, Path / secret gates, ordered steps with their mechanic, reward, seams |
| `src/shared/Util/QuestRules047.luau` | pure rules: availability, ordered step commit with unique receipts, branch law, permit loss / reopen, mechanic failure rules, journal row |
| `src/server/Util/Quests047Runtime.luau` | the rules on QuestService's save: issue, record, abandon, lost permit, turn-in through one `ReceiptService:Claim` |
| `src/server/Services/Common/QuestService.luau` | routes the existing remotes (`RequestQuestAccept/Abandon/TurnIn`) for the new ids, appends the new rows to the same `QuestSnapshot.authored` list (one journal), `RecordQuest047` (+ squad credit through `Util/CoopCredit`), `Quest047Steps`, `QuestDone`, extract steps in its existing settlement step, permit reconciliation after a death |
| `src/server/Services/Map/DistrictQuestService.luau` | NEW service: builds the sites in the region's map and turns observed facts into step proofs; no remotes |
| `src/shared/Config/Items/Quests047.luau` | the 83 bible permits (`GDE.Key.*`, theme Quest, value 0) the quests hand out |
| `src/server/Util/QuestJournal.luau` + `QuestJournalService` | finished new quests in the same journal, with the branch used ("Resolved by") |
| `tests/Quests047.spec.luau` | 24 tests (below) |

### Mechanics (bible objective -> runtime step)

| Bible objective | Runtime | Existing system | Failure and recovery |
|---|---|---|---|
| discover (40) | `identify`: three candidates; *Examine* tells which one answers the sign; *<verb>* (F) commits | ProximityPrompts (`Util/Prompts`) | a wrong commit fails the attempt: 15 s cooldown, candidates reshuffle |
| field_action (40) | by verb: `route` (20: guide / escort / follow / cross ...), `fixture` (32: Illuminate 5, Restore 12, Ground 4, Levitate 11), `identify` (otherwise) | FixtureService utility magic (`OnUsed`), server position checks | route: 75 s timer, death or timeout resets; fixture: touching the protected decoy or a wrong order resets the set |
| retrieve_evidence (40) | `recover` with the branch law (below); hands out the bible permit | BreakInService crime path, InventoryService | the permit is a carried item: lost on death; its step reopens and is recovered again |
| branch (40 finales) | `branch`: the two bible branches, each its own mechanic (defeat 32, fixture 37, identify 9, route 2) converging on `<id>.proof`; identical reward | AIService (legal hunt), FixtureService, prompts | defeat: the encounter despawns after 180 s or when its owner dies or leaves; retry by confronting again |
| trial (12 x 3) | first two trials by verb; the finale trial is `extract`: a real extraction in the quest's region (QuestService settlement step) | RaidService settlement | a Red run or another region does not count |
| assemble_evidence (8 x 5) | `present`: enter each district finale's record at its chronicle stone | prompts + `Quests.Done` | refused while Red; refused if that finale was not completed |

A step that hands out a permit creates it into the bag first; a full bag refuses the step (nothing changes). Turn-in needs every handed-out permit still held (bag, packed or stash); a missing one reopens its step instead of paying (`Quest.Quest047PermitMissing`). Abandon removes the permits; the quest is offered again (no lockout).

### Branch law

* **Recover (40 quests, all post-Prologue district quests):** legal branch `permit` = request a records permit at the site's records desk (refused while Red), then collect the attested copy; criminal branch `covert` = break into the quest's *Sealed archive* (a Cottage-rules building: the ordinary BreakInService door, CrimeConsentService first-crime confirmation, the player turns Red) and take the concealed original, accepted only while the archive is open and the player is Red. Both produce the same permit item, the same `convergenceId` (`<id>.proof`) and the same reward receipt `quest047:<id>`. The Watch never gets the criminal branch. A legal branch always remains: declining crime never locks a quest.
* **Finales (40):** the two bible branches converge on one proof and one receipt; a branch whose bible enemy has no runtime enemy (27 `GDE.Enemy/GDE.Boss` ids) is not offered (E seam), the other branch is.
* **Civic and trials:** the 8 regional chronicles (civic record deliveries) and the 12 Path trials are legal-only: no criminal branch, and no step counts while Red.
* The branch used is remembered by a reward-free receipt `quest047:<id>:via:<branch>` and shown in the journal ("Resolved by").

### One reward, squad credit

* One `ReceiptService:Claim("quest047:<id>", "AuthoredQuest")` per quest: gold + XP, permits consumed, `Quests.Done` set, all or nothing. A duplicate claim repairs the record and pays nothing. Steps commit once each, in order, only with a fresh receipt id, only for the player's own active instance, never before acceptance.
* The 40 district finales are squad-creditable: a committed step is shared through `Util/CoopCredit` with present, alive squadmates who accepted the same quest (each against their own instance). Everything else credits the individual. A squadmate who kills the owner's encounter while on the same step is credited too.

### Givers, sites, anchors

* Giver = the bible NPC id (`GDE.NPC.<district>.<n>`, kept by the NPC lane) when an actor with that `NpcId` is in the map and not resting; always also the district's existing public intake desk (`<district>.public-intake`, a catalog provider). The journal shows the giver's bible name and the district.
* Site = a placed `GDE.Site.*` anchor when the exploration lane adds one; until then a ring position around the district's catalog `.route` anchor (`QuestRules047.siteOffset`, 30 studs, by site ordinal), grounded by a raycast. Props are per player and per current step; each carries the waypoint anchor `<step>@<userId>` (QuestController's opt-in waypoint).
* Prompts are quest-specific: the bible verb and objective sentence (no generic "Inspect").

## [DEFAULT] (0.47 autonomous design)

| Decision | Value |
|---|---|
| reward gold / XP | the bible candidate numbers (24-96 / 40-160 district by order, Path 400 / 600, region 600-2400 / 900-3600); calibration 0.65 |
| Path mastery rank 5 | Path level >= 25 (5 Path levels per rank) |
| squad credit | the 40 district finales |
| identify cooldown / route timer / waypoint radius / encounter timeout / site ring | 15 s / 75 s / 8 studs / 180 s / 30 studs |
| field-action verb -> mechanic | keyword table in `tools/audit/quests047.py` |
| fixture repair / ground steps | 1 per fixture in multi-fixture sets, 3 (Restore) / 2 (Ground) for a single fixture |
| permits | created into the bag (lost on death like any carried item), consumed at settlement |
| legal permit refused while Red | the records desk serves no wanted wizard |

## Open seams

| Seam | Owner |
|---|---|
| 27 finale branches name bible enemies (`GDE.Enemy.*`, `GDE.Boss.*`) with no runtime enemy: branch not offered until E adds them (rerun the generator) | E |
| 40 finale reward items `GDE.Furniture.*` (furniture templates) | F |
| 16 title rewards (12 Path Grandmaster, 4 region Witness) | G |
| bible district reputation (+2 / +5) has no faction binding | D04 |
| 8 finales are offered once `GDE.Secret.<district>.1` is revealed: the gate reads the existing authored-secret record `Progress.Puzzles[id].revealed`; the exploration lane must record its secrets there | D03 |
| physical `GDE.Site.*` buildings: quest sites move onto them automatically when their anchors exist | D03 |
| NPC actors with `NpcId = GDE.NPC.*` (79); until then the district intake desk serves every new quest | D01 |
| Studio run of the representative batch below; multi-client squad credit | parent / H |

## Tests (`tests/Quests047.spec.luau`)

220 preserved (count, 43 cooperative, 5 branch-law quests converge); no id collision; 180 valid (givers, intake fallback, prerequisites, sites -> real district centers and route anchors, permits are Quest items, fixture kinds, live enemies match `AuthoredWorld.enemyTypes`, civic records, valid receipt keys); 83 permits; differentiated mechanics (every district chain >= 3 kinds); flag; branch law (legal and criminal same receipt, crime facts required, no Red at the desk, no second branch after convergence, a legal branch always remains incl. for the Watch, civic / trials legal-only, finale convergence, seam branches never offered); availability (prerequisites, Path level, secret); one reward per receipt (repeat and duplicate pay nothing); lost permit reopens and is recovered; abandon is not a lockout; ordered steps, own instance, fresh receipts; extraction region; mechanic failures; squad credit; journal entry with method; journal row waypoint.

## Studio test script (parent)

Edit mode, Workspace attributes: `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_Quests047 = true` (and `Feature_AuthoredWorld = true` if the profile has it off). Play.

1. **Accept.** Server `execute_luau`: `local p = game.Players:GetPlayers()[1]`; move the player to the `H.D01.public-intake` anchor part (`p:SetAttribute("MoveGuardReset", pos)` then pivot). Client: `RequestQuestAccept:FireServer("GDE.Quest.H.D01.1")`. Expect the Notify with the offer and a `QuestSnapshot.authored` row `GDE.Quest.H.D01.1` with `nextAnchor = "GDE.Quest.H.D01.1.S1@<UserId>"`.
2. **Identify.** Within 1 s `workspace.DistrictQuests047["GDE.Quest.H.D01.1.S1@<UserId>"]` holds three *Candidate* parts. Move next to them; `ServerStorage.DebugPromptTrigger:Fire(prompt, p)` on each *Examine* prompt (one answers "This one answers the sign"). Fire a wrong *Weigh* prompt first: expect "Wrong one ... 15 s" and the folder gone; after 15 s it is rebuilt with a new answer. Fire the right one: "Done: ..." and the bag holds `GDE.Key.0010`.
3. **Turn in** at the intake desk: `RequestQuestTurnIn:FireServer("GDE.Quest.H.D01.1")`: +24 gold, +40 XP, the permit is gone, `ReceiptService:Has(p, "quest047:GDE.Quest.H.D01.1")`; a second turn-in does nothing.
4. **Route** (`GDE.Quest.H.D01.2`): trigger the start marker prompt, then move the player onto the three *Marker* parts in order (MoveGuardReset each time) within 75 s: commit. Repeat but wait 76 s: "The route broke".
5. **Branch law, legal** (`GDE.Quest.H.D01.3`): *Request records permit* at the *District records desk*, then *Collect attested copy*: permit item, step done. Turn in; check `quest047:GDE.Quest.H.D01.3:via:permit`.
6. **Branch law, criminal** (fresh Studio session): accept H.D01.3 with H.D01.1-2 done (set `Quests.Done` on the mock profile), break into the *Sealed archive* door (BreakInService prompt; CrimeConsent asks first), take the concealed original: same permit item, the player is Red. Turn in: same receipt key `quest047:GDE.Quest.H.D01.3`, method `:via:covert`. Try the desk while Red: refused.
7. **Recovery:** with the permit in the bag, set the humanoid's Health to 0: after the death settles, "the permit you recovered is gone"; the step is current again and can be redone.
8. **Finale** (`GDE.Quest.H.D01.4`): on the mock profile set `Progress.Puzzles["GDE.Secret.H.D01.1"] = { revealed = true }` and finish D01.1-3. Branch *repair* = Restore fixtures: `ServerStorage.DebugSetLoadout:Fire(p, { "MendFixture" })` and cast at the purple *Fixture* parts through `RequestCast`; casting at the red *Protected* part resets. Branch *investigation* = *Confront* spawns the H.E6 encounter (GuardHound); kill it: commit. Only one branch pays.
9. **Civic** (Region quests need all five finales): set the finales done on the mock profile, accept `GDE.Quest.Region.H.1` from H.D10, *Record* at each chronicle stone; turn Red and try again: refused.
10. **Path trial** (`GDE.Quest.Path.Pyromancer`, needs Path Pyromancer level 25): after the two trials, extract through a Waygate: the extract step commits in the settlement.
