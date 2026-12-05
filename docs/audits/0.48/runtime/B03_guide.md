# B03 Adventure Guide (GUIDE.md §9): Studio run 2026-12-05

Setup: Gameplay profile, Tavern, fresh mock profile, prologue skipped with two taps. Card buttons driven by keyboard UI navigation (`GuiService.SelectedObject` + Enter) because the MCP mouse tool's clicks reach the 3D world but never GUI buttons (`gameProcessed = false`, no `Activated`). This is a test-tool limit; the buttons work with Enter.

| Step | Result |
|---|---|
| 2 After Skip | the card shows at once: primary "Choose your free school spell" (Where / time / Safe / reward / Why / Needs), alternatives Hollowmere, quest board, keepsake |
| 3 Show me the way | gold beam from the player to `Tavern.SchoolArchive`; standing 6 studs from it clears the beam within 1.5 s |
| 4 Denial `Track Expedition.Silverport` | notice "Can't follow that right now: Silverport needs wizard level 10. <name> is level 1."; primary unchanged |
| 6 Something else | primary Expedition.Hollowmere; School.Starter kept in the alternatives (nothing abandoned) |
| 6 Not now | Hollowmere leaves the card and the alternatives; primary School.Starter |
| 8 Prefs Hidden | no card, the Guide button stays; O opens Browse all (4 goals with Follow / Pin) |
| invalid pref `mode = "Normal"` | refused by the server; snapshot unchanged |
| Output | clean (only Studio DataStore / plugin notices) |

**Defect found and fixed:** in Hidden mode the Guide button / O opened Browse but also silently flipped the card's open state. After switching back to Full, whether the card showed depended on how often the player had pressed it. In Hidden mode the toggle now only opens Browse (`GuideController`).

Not run: 5 (tier 2 gear), 7 (ambitions + reset), 9 (two clients), 10 (map + stopping point), 11 (touch), 12 (reduced effects on the beam), 13 (flag off: `tests/Guide048`, `tests/Release047H`).

Fix verified after a replay: Hidden, then O (Browse), then Full, then close Browse: the card shows.
