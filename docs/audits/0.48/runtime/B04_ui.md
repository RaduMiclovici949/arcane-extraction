# B04 Unified UI (UI.md Studio bench): Studio run 2026-12-05

Setup: Gameplay profile, Tavern, fresh mock profile, prologue skipped. Buttons driven by keyboard UI navigation (`GuiService.SelectedObject` + Enter); the MCP mouse tool cannot click GUI buttons (see `B03_guide.md`).

| Step | Result |
|---|---|
| 1 N | menu opens with the groups Character / Magic / Possessions / Adventure / Progression / Social / Settings, the selected one shown "> Settings". Home is hidden in the Tavern (no live tab here; MenuTabs hides an empty group) |
| 1 Possessions, Magic > Grimoire, "<", "<" | Back walks the history: Grimoire, then Spellbook, then Possessions > Vault & presets; X closes |
| 2 Stash station, then N | the Stash window closes when the menu opens: one modal |
| 8 K stat sheet | "Dawnfolk · Light family · Common", look, lore, "Path: not chosen yet.", then "The numbers"; the menu closed when the sheet opened |

**Defect found and fixed:** the free Path chooser (IdentityController) was not under `Util/Modal`. The menu and the Stash window opened on top of it and both showed at once, with its text bleeding through the menu. With Ui048 on, the pending Path card now steps aside while any modal is open and returns when it closes (verified after a replay: menu open = card hidden; menu closed = card back).

**Pre-existing (0.46):** the stat sheet's gear-trait rows printed the raw stat key ("healBonus: +3%"). Fixed in the final corrections (founder 2026-12-05): `Shared/Util/StatNames`, record `B14_final_corrections.md`.

Not run: 3 (interruptions on a map), 4 (touch), 5 / 6 (foreground with tutorial / prologue toasts; `tests/Ui048`), 7 (home Workshop), 9 (map menu), 10 (flag off: `tests/Ui048`, `tests/Release047H`).

Follow-up (`B07_recovery.md`): the run recap opened while a tutorial card held the foreground, so the Path card did not hide. It now listens to `Modal.onChanged`.
