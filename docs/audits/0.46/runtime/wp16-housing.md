# WP11 housing batch (merged wp16/housing 34f09f4): Studio runtime evidence

Studio Play, 2026-12-03, Neighborhood (`PlaceKind=Neighborhood`, `StudioStartingLevel=25`, `Feature_Monetization=true`, mock purchases only). Rojo synced. Calls went through the real remotes from Client `execute_luau`. Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards.

| Step | Result |
|---|---|
| Boot | "Ready (69 services)", no errors |
| RequestHouseUpgrade | "You bought a Cottage!", 50000 -> 48000 gold, house tier 1. Decor snapshot: owned themes include the level-earned StarlitStudy / IvyManor; max pieces 8 |
| RequestSetTheme("Interior", "StarlitStudy") | Theme Interior = StarlitStudy |
| RequestBuyDecor("Furniture", "Planter") | "Bought Herb Planter!" |
| RequestPlaceDecor at 4 spots outside the garden | Each refused: "Can't place that: outside the placement area." |
| Place at (-12, -14) in the Garden | Placed (decor count 1) |
| RequestMoveDecor(1, x + 2, rotation 90) | Moved: X = -10, R = 90 |
| Place on the house footprint | "Can't place that: something is already there."; count stays 1 |
| RequestUndoDecor | "Undone." The move was reverted (X = -12, R = 0) |
| RequestBusiness("HerbGarden") | "Herb Garden opened! Income 8 gold/hour." Neighborhood cap 30/h, till 8 h, level 25 |
| RequestShowcase(true), then RequestPropertyDirectory | "Your estate is in the showcase and the property directory."; the directory shows 1 row |
| RequestCommunity("Board") | Noticeboard snapshot: 3 template notices plus the community activity |

Not run in Studio, covered by `tests/Housing046.spec` only:
- timed craft jobs and their claim, research queues, the jobs overview station;
- the Alchemy Lab migration;
- two-player visits, recommendations and visitor ejection;
- the regional facilities and the construction-preview ghost.

## WP16 batch 6 (Tavern)
| Step | Result |
|---|---|
| RequestVaultExpand(250), the price shown in the snapshot | "Personal Vault expanded by 10 slots."; slots 50 -> 60, gold 50000 -> 49750, next price 350 |
| RequestVaultExpand(250) again (stale price) | "Can't expand the vault: the price changed; check it again." |
| QuestSnapshot.itemQuests | 16 catalog items indexed (H.I2: 17 authored quests). First pass found 0, because those quests name the item as a reward; fixed to index both needed and rewarded items |
| QuestItemState.line("H.I2") | "Reward of: Dry Rations, Parish Dispatch, Site Clearing, ..." |

Drag-and-drop, the context menu and hover tooltips are mouse/touch UI and were not driven in Studio (no input simulation).

## WP16 batch 6b: multi-stage treasure maps (M10.17), Hollowmere
Studio Play, Map (`PlaceKind=Map`, `MapId=Map1`). The Studio-only `ServerStorage.DebugTreasureMap:Fire(player)` started a hunt through the real TreasureMapService. Clue prompts were fired with `DebugPromptTrigger` after moving the player (with `MoveGuardReset`).

| Step | Result |
|---|---|
| Hunt start | Clue 1 placed at (296, 200), tagged TreasureClue, OwnerUserId = the player, prompt "Read clue" |
| Read clue 1, then clue 2 | Each read removed that clue and placed the next: (178, 153), then (45, 211) |
| Read clue 3 | One BuriedTreasure stash at (-18, 192), tagged Container (a single server instance) |
| Search the stash | Search accepted; 2 items revealed for the normal loot flow; no errors |

First run found a bug: `Prompts.create` was called without `maxDistance`, so each clue logged an error. Fixed (10 studs) and re-run clean, as above.

Token consumption on the finder's claim is covered by `tests/Loot046.spec` (TreasureHunt.consumesToken) and the LootService:OnFound hook. It was not driven in Studio, because the test player carried no map item.

## QA.Q54 mobile device run (Studio Device Simulator, iPhone 17 Pro 874x402, landscape)
Map run (Hollowmere), `UserInputService.TouchEnabled = true`, viewport 750x381.

Before:
- Cast (90 px) and Swap (70 px) touch buttons were present.
- Roblox created ContextActionService touch buttons for only some actions. **Dodge, Surrender, Bribe and the Stat sheet had no button** (GetButton returned nil), so they could not be used on a phone.
- The minimap (170 px) and the consumables panel covered the Cast button.

After (`Util/TouchActions`):
- Every context action is bound through one touch bar below the compass: two rows of six 44 px buttons. Present: Dodge, Sprint, Strike, Crouch, Heal (with count), Mend (with count), Broom, Map, Stats, Bounties.
- Surrender and Bribe show only while Red.
- On touch screens the minimap gives way to the bar's Map button (full map), and the consumable counts move onto the Heal / Mend buttons.
- An overlap scan found no interactive element over Cast or Swap. The screenshot was checked visually. No console errors.

Limit: MCP mouse clicks did not reach the game under device emulation, so taps were not driven. The buttons call the same handlers as the keyboard bindings. The loading screen's Continue button was removed by the test script for the same reason.
