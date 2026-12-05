# 0.48 WP08 Unified UI (flag `Ui048`)

Lane: `feature/0.48-ui`. Rows PX02-67..76, PX06-21..30, plus the handed-over seams PX01-17 (WP01), PX04-41 / 42 (WP06) and PX05-44 (WP07).
Status lives in `status/WP08.json`; tests are in `tests/Ui048.spec.luau`; the screen register is `SCREENS.md` (generated).
Everything new is presentation only. It adds no remote, no flag, no save field and no `Features.Version` bump.
With `Ui048` off, the menu, HUD, windows and touch bar are exactly as in 0.47 / earlier 0.48 lanes.

## What was built

### Pure rules: `Shared/Util/UiRules`, tested by Lune
- **Menu groups:** `groups`, `groupOf`, `isAction` and `hubOnlyIn`, all read from the `Config/MenuGroups048` data.
- **Navigation:** `newNav` / `go` / `back` / `entryFor` / `restoreScroll`. Back pops to the last tab that is still available, and closes the menu when none is left. Each group reopens on its last tab, and its scroll offset is restored and clamped.
- **Modals:** `newModals` / `openModal` / `closeModal`, `closesOn` and `transactionalTab`. Only one modal is open at a time. Death, Teleport and RunEnd close every modal. A StateChange closes only station windows and transactional tabs (Storage, Enhance, Market, Shop, Home, Ascension, Identity, Spellbook).
- **Foreground:** `foreground(wants)` decides the single teaching / hint surface on screen. Order: Safety > Tutorial > Modal > Hint > Goal > Guide.
- **HUD:** `hud(mode, ctx)` returns the minimal default plus a context layer (wanted / extraction / event, shown only in that state). The detailed mode adds the level line, the bag list and event contributions.
- **Run column:** `runLayout(showBag, viewportH, touch)` stacks the run panel, the district line and the Recovery session line without overlap. On a short touch screen the session line moves beside the panel, away from the thumb zone.
- **Contrast:** `contrast` / `MIN_CONTRAST` give the WCAG ratio. Every shared `Ui.Colors` text colour passes AA on its panel.
- **Identity:** `identityLines(lineageId, pathId)` returns the lineage name / family / rarity, then look, then lore, then Path and its playstyle, then Path lore. `appearance` and `playstyle` turn `Config/IdentityLore047` art and use notes into player text by dropping "not ..." / "distinct from" design clauses and test notes.
- **Crafting:** `craftActions(facility, job, now, live)` and `craftReason(status, busy)`.

### Client helpers (all no-ops while the flag is off)
- **`Util/Modal`:** `register` / `opened` / `closed` / `interrupt`. It watches Humanoid.Died, `OnTeleport` Started, InRun true→false and the RunState change. Registered so far: station windows (every `Stations:window`), Menu, StatSheet, RecoveryStatus and GuideWindow.
- **`Util/Foreground`:** `want` / `allowed` / `onChanged`. The tutorial panel, discovery card, onboarding goal banner and Guide card each ask it before showing. A hidden card comes back by itself, and the discovery read timer counts only on-screen time.
- **`Util/HudLayout`:** the viewport-aware run column. RunHud and Recovery both read it.
- **`Ui.fit(frame, max)`:** a window fits any viewport (16 px margin, `UISizeConstraint`).

### Surfaces
- **Menu.** Eight groups: Character, Magic, Possessions, Adventure, Progression, Home, Social, Settings.
  - Controls: Back "<" at the top left, Close "X" at the top right, and a second row for the group's entries.
  - Group actions (Stats, Adventure Guide, Timers) open existing surfaces.
  - The Spellbook is split out of the Journal into Magic.
  - On a map, hub-only tabs (Spellbook, Directory) appear as "(in town)" and say why. Flag-gated features stay hidden, so there are no teasers.
  - Selection has a "> " text cue, not colour alone. Touch rows are 34 px and wrap.
- **HUD.** A new `HudDetail` setting (Minimal / Detailed, default Minimal, `flag = "Ui048"`) controls it.
  - The HUD level line shows in the detailed mode only.
  - Minimal run panel: compact, with a Bag button to expand the bag list and event lines limited to name and time.
  - Detailed: the 0.47 panel.
- **Touch budget.** StatSheet (K) and Recovery status (L) no longer bind touch buttons. They are reachable through Menu > Character > Stats and Progression > Timers, and on PC their keys go through ContextActionService.
- **Notifications (PX01-17).** `NoticeRules.held(notice, inCombat, quiet)`: while the Player attribute `Prologue` is set, reward / info / ambient wait. Critical and action notices still show, and anything that expires while held is dropped, never shown late. This extends the WP00 queue rather than replacing it.
- **Identity before numbers (PX04-41 / 42).**
  - The stat sheet leads with the identity lines, then "The numbers", then the stats, and gets a close button.
  - The Identity tab leads with the lines and skips the duplicate lore block.
  - The reveal shows look and lore under the name; each Path button reads "Path: playstyle (numbers)", and the list scrolls.
- **Crafting (PX05-44, PX06-27).**
  - A finished job offers **Claim + start again**. It sends exactly the two calls of the old flow, `RequestCraftClaim(facility)` then `RequestCraft(recipe)`, and only when the recipe is still live at this facility.
  - Recipes, costs, timers, `ReleaseGates.recipeLive` and the server's station checks are untouched, so there is no remote crafting.
  - Each recipe row that cannot start names why: the station is busy, or the first missing input with have / need.
- **Small screens (seam 4).** The Guide card, tutorial panel, discovery card and goal banner can no longer overlap. The Recovery session line sits under the run column, and the recap and run result fit a phone.

## Requirement → evidence
| id | where | test (`Ui048`) |
|---|---|---|
| PX02-67 / 68 / 75 | UiRules.hud, HudController, RunHudController, Settings.HudDetail | HUD |
| PX02-69 / 70 / 76 | NoticeRules (WP00 queue + `held`), NotifyController | notices + NoticeRules048 |
| PX02-71 / PX06-21 | MenuGroups048, UiRules.groups, MenuController.renderGrouped | menu groups |
| PX02-72 / PX06-26 | Ui.fit, Back / Close placement, crafting buttons, SCREENS.md | modal, register |
| PX02-73 | UiRules.contrast, "> " cue | readability |
| PX02-74 / PX06-28 | HudLayout, runLayout, touch buttons removed, Ui.fit, touch rows | HUD (no overlap) |
| PX06-22 | desk stations, live-only group actions | menu groups |
| PX06-23 / 24 | UiRules nav, MenuController | Back and context restore |
| PX06-25 / 29 | Util/Modal, Util/Foreground, Stations | modal, foreground |
| PX06-27 | craftReason, hubOnlyIn | crafting, menu groups |
| PX06-30 | tools/audit/screens048.py + .json → SCREENS.md | register |
| PX01-17 | NoticeRules quiet hold | notices |
| PX04-41 / 42 | UiRules.identityLines over IdentityLore047 | identity |
| PX05-44 | UiRules.craftActions, CraftingWindow | crafting |

## [DEFAULT] (0.48 autonomous design)
- `MAX_BACK = 10` Back entries.
- Foreground order: Safety > Tutorial > Modal > Hint > Goal > Guide. A safety card beats everything, and the tutorial beats an open menu so a tutorial step that asks you to open a menu stays readable.
- `RUN_PANEL` is x 12, y 60, width 240, full height 230, compact 120. `SHORT_SCREEN = 520` px and `THUMB_ZONE = 200` px.
- `HudDetail` default is "Minimal".
- Touch menu rows are 34 px (PC 26). The menu's maximum size is 460 × 520, and the `Ui.fit` margin is 16 px.
- Window sizes: stat sheet 340 × 440, identity 380 × 460, recovery 380 × 360, recap 440 × 470, run result 400 × 400.
- Menu labels: Identity → "Lineage & Path", Storage → "Vault & presets", Home → "Property", Social → "Players", Status → "Timers".
- Readability target is WCAG AA 4.5:1 for text colours on panels. The Ghost / Red state colours are checked on the run panel only.

## Bible candidates adapted or rejected
- **Lore copy.** IdentityLore047 `art` / `use` are design notes. Player text keeps their positive clauses and drops "not white holy wings" style contrasts and test instructions. No new copy was invented.
- **Commercial screens.** Marketplace, Black Market (Veiled Exchange), Season pass, VIP shop and Business overview are mapped in SCREENS.md as gated. None was activated, and no locked teaser was added.
- **Button budget.** HUD button consolidation removes touch buttons only for surfaces that the menu now reaches. No new HUD button was added except the run panel's Bag toggle, which replaces an always-open list.

## Unflagged changes
- `NoticeRules.take` gained an optional `quiet` argument, and NotifyController passes `Prologue ~= nil`. This is inert unless the flagged prologue (Prologue048) sets that attribute.
- `IdentityView047.rows` gained an optional `loreShown` argument. With it nil (flag off) the output is unchanged.

## Open seams
- **Key conflict (Access / Guide lanes).** The Guide binds N, and the `Key_Menu` default is also N, so both toggle. While the menu is open, the Modal layer hides the Guide card. The Access lane should pick a different Guide default.
- **TouchActions relayout (Access lane).** `relayout` does not skip hidden buttons, so `setVisible(false)` leaves gaps. That is why this lane does not bind instead of hiding.
- **Rarity cue (Loot lane).** Loot and item rows still need a non-colour rarity cue in `ItemUi` beyond the card label.
- **Windows not yet under Modal (0.5 window pass).** Bulk, Social prompts, TradeWindow (a two-sided session), Caravan and Trials.
- **Deferred.** Art and icons are 0.5 (FA-0.47-08). Real phone / tablet / console runs are 0.6 (EXTERNAL, founder-deferred). Tuning of the budgets above is 0.65.

## Studio bench (not run: this lane may not use Studio)
Use the Gameplay profile, or Workspace `Feature_Ui048 = true`, and a mock profile.
1. **PC hub.** Press N.
   - Expect: eight groups. The selected one is marked "> ".
   - Open Possessions > Storage, then Magic > Grimoire, then press "<". Expect: Storage again, at the same scroll.
   - Press "X". Expect: closed.
2. **Station + menu.** Open the Stash station window, then press N. Expect: the Stash window closes first, so only one modal is open.
3. **Interruption.** With Storage open, die (map) or start a teleport. Expect: the menu closes.
   - Turn Red with Settings open. Expect: it stays open, while Storage would close.
4. **Touch** (Device Simulator, phone):
   - No Stats / Timers buttons on the touch bar. Menu > Character > Stats opens the sheet, and it fits the screen.
   - In a run, the minimal panel has a Bag button, and the session line does not overlap the panel or the district line.
5. **Foreground.** As a new player in the tutorial, trigger a discovery hint. Expect: one card at a time; the hint reappears after the tutorial panel hides.
6. **Prologue.** While `Prologue` is set, grant gold. Expect: no toast until the prologue ends; a crime warning still shows.
7. **Crafting.** At the home Workshop with a finished job:
   - "Claim + start again" claims the item and restarts the same recipe. The server log shows the same two remotes.
   - A recipe with missing inputs says "needs X have/need".
8. **Identity.** Open the stat sheet. Expect: the lineage name, look and lore, Path and playstyle, then "The numbers".
9. **Map menu.** On a map, open Magic. Expect: "Spellbook (in town)", which explains when clicked.
10. **Flag off** (Release). Repeat steps 1, 4 and 8. Expect: the 0.47 menu strip, touch buttons and stat-sheet order, with no Back / Close row.
