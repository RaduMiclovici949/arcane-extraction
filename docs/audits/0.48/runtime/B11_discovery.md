# B11 Discovery (DISCOVERY.md §9): partial Studio run 2026-12-05

Setup: Gameplay profile, Tavern, fresh mock profile.

| Check | Result |
|---|---|
| Quest board prompt | `ProximityPromptService.PromptTriggered` fires for the `Quests` station; feature `Quest.Tracker` is live, and after the first open its state is 2 (explained). The client sends `Seen` only after showing the hint, as a card that counts only time on screen or as a toast. Re-opening the board shows nothing again, as specified. |
| One modal | the quest board window and the pending Path card were not shown together (Path card back after the board closed; see `B04_ui.md`) |

The hint card's on-screen form was not captured. Not run: 2-7 (Knowledge search, quest tracker "+1 more", map layers, denials, touch, text scale; `tests/Discovery048`).
