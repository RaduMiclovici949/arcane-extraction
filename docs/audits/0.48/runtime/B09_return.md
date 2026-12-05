# B09 Return (RETURN.md §8): Studio run 2026-12-05

Setup: Gameplay profile, Tavern, fresh mock profile, tutorial skipped.

| Step | Result |
|---|---|
| 1 Fresh profile | no welcome-back card |
| 2 `DebugReturnAway:Fire(player, 2 * 86400)` | card: "Welcome back", "Here is what is waiting for you.", the login gift line + Claim, the keepsake line + "Claim keepsake", "Everything here is optional. Your goals and items wait for you.", Play / More; no guilt copy |
| 6 `RequestRecap("Keepsake")` | "Your Flood Bell keepsake is in your stash. It rang once as you picked it up."; one bell in the stash |
| 6 Second claim | "There is no keepsake to claim here right now." |
| 7 `RequestRecap("Grant")`, `("Open", 1)` | nothing happens, no error |
| Play | the card collapses to a "Summary" button |

Not run: 3 (pending settlement), 4 (pinned goal), 5 (month notes), 7 map half, 8 prefs, touch (`tests/Return048`).
