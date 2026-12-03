# WP16 batch 3 (progression, save v25): Studio runtime evidence

Studio Play on 2026-12-03, at commit 3318f73 (Rojo synced). The flags Identities, Achievements, Social, ProgressExtras, Monetization (mock), Ascension and Contracts were set as Studio Workspace overrides. StudioStartingLevel was 100. Every action went through the real remotes from a Client `execute_luau`; map prompts were driven with `DebugPromptTrigger`, which runs the real handler and its distance check. All Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards. These are mock saves only.

## Tavern
| Step | Result |
|---|---|
| RequestUnlockPath("Cryomancer") | Gold 50000 -> 49000; "Path of the Cryomancer unlocked." |
| Same request again | Refused: "You already know that Path." |
| RequestIdentitySwitch({path="Cryomancer"}) | Gold 49000 -> 48750; Path attribute = Cryomancer; the snapshot lists Pyromancer as owned (keeps its mastery) and 10 unowned Paths |
| RequestAscension Preview -> Confirm (token) | "You ascended to rank 1." Level 100 -> 1 and Gold -> 0 were re-replicated at once (they used to stay stale until rejoin). Granted +10 Aether Shards and +1 lineage ticket |
| RequestLineageRoll(false) | "Ticket roll: Infernal joins your Essence Archive."; tickets 1 -> 0 |
| Roll again | Refused: "No lineage tickets." |
| RequestRedeemLineage(Ashborn) | Shards 10 -> 5; archive [Infernal, Ashborn] (2/2) |
| RequestRedeemLineage(Northerner), archive full | Pending claim: "... is waiting: your archive is full, choose what it replaces." |
| RequestArchiveResolve(1) | Archive [Northerner, Ashborn]; Infernal replaced only by explicit choice |
| RequestIdentitySwitch({lineage=1}) with 0 gold | Refused: "Not enough gold (250)." |
| RequestMockPurchase("IdentitySwitch", {lineage=1}) | Granted; Lineage Human -> Northerner |
| RequestEquipCosmetic("Title", "TitleAscendant1") | Title attribute = TitleAscendant1 (the rank title is owned and wearable) |
| RequestEmote("Wave") | EmoteShown arrived; an EmoteBubble "👋 Wave" appeared over the head |
| RequestInspect(self) | Card shows title TitleAscendant1 and badges (0) |
| MenuSections046 Identity + Chronicle sections with the live snapshot | Render without errors: stat lines per Path and lineage, Switch (250g) / Unlock / Mock buy (1/10 = 10%) rows, archive 2/2, five faction standings |

## Hollowmere map run (PlaceKind=Map)
| Step | Result |
|---|---|
| Sell at Pip the Fence as a Ghost | RunState Red, CarriedGold 120 |
| Extract at North Gate (8 s channel) | Run ended after 9.7 s; Gold +120. Rep_Criminal 0 -> 10: a Red extraction now counts; before batch 3 the settlement summary never carried wasRed, so it never did. Rep_Merchant 0 -> 5 |
| Achievement on settlement | OwnedCosmetics = TitleFirstEscape: First Escape granted a wearable title |

Console: no errors (only the known Studio DataStore and asset warnings).

Not run in Studio: weekly-contract tickets, level-milestone tickets, kill/craft/trade counters, Veiled and Exchange reputation, and emote privacy filtering between two players. Their rules are covered by tests/Progression046.spec and the existing service specs.
