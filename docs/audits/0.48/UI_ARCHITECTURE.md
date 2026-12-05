# 0.48 interface architecture (player-experience reassessment, 2026-12-05)

Founder directive: the game must explain itself. This is the functional foundation; **0.5 keeps full creative authority** to redesign compositions, layouts, HUD arrangement and navigation presentation, preserving only gameplay semantics, accessibility, capabilities and tested usability outcomes.

## 1. Principles

1. **Organise by intention, not by service.** A destination answers one question: what next, who am I, what can I cast, what do I own, where is it, who do I play with.
2. **Nothing clips, nothing hides.** Destinations sit on a vertical rail with a fixed count; a destination has at most four sections, which fit on one row.
3. **Every page has structure:** headings, cards, progress bars and actions (`Util/MenuKit`), never a flat wall of identical rows.
4. **Every goal is actionable:** what it is, where you stand, what to do now, where to go, with a button that takes you there (`Util/Nav`).
5. **No internal identifiers on screen.** Names come from display helpers with word fallbacks (`Shared/Util/StatNames`, `Shared/Util/DisplayNames`); `tests/Language048` guards it.
6. **The HUD shows what matters now.** The persistent HUD is health, mana, hotbar, gold, one Guide line and a small dock; everything else is contextual.

## 2. The book (menu)

| Before (WP08) | After |
|---|---|
| 8 groups in a horizontal strip that clipped ("Progres…") | 7 destinations on a vertical rail |
| 22 tabs in a second clipped strip, plus a stray selected-tab button | at most 4 sections per destination, on one row |
| opened on Settings | opens on Journal › Goals the first time, then where you left it |
| Identity: one 109-row page | Character › Overview / Lineage / Paths / Progress |
| Ascension, Professions, Chronicle, records: 4 separate tabs | Character › Progress (one page, headed parts) and Overview (records) |
| 460×520 px maximum | up to 880×620 px, fits the screen, rail narrows on small screens |

| Destination | Key | Sections (inherited pages) | Actions |
|---|---|---|---|
| Journal | dock | Goals (new: Guide + ambitions), Quests, Contracts, How it works (amendment: Handbook) | Browse all activities, Timers |
| Character | dock | Overview (identity, numbers, records), Lineage, Paths, Progress (Ascension, Professions, Chronicle) | Stat sheet |
| Spells | dock | Spellbook (amendment: SpellScreen), Mastery | |
| Items | dock, key I | Inventory (amendment), Vault & presets, Enhance, Market & store (Market + Store) | |
| World | | Atlas, Grimoire, People & places, Property (amendment: HomePagesController) | |
| Social | | Social | |
| Settings | | Settings | |

Data: `Config/MenuGroups048` (`Groups`, `Parts`, `Landing`). Rules: `Shared/Util/UiRules`.

## 3. Shared contracts for the lanes

- **`Util/Nav.open(destination, section?)`**: the only way to send the player into the book (Guide, ambitions, notices, dock).
- **`Util/MenuKit.new(list, touch)`**: `heading`, `text`, `row`, `progress`, `card`, `go`, `empty`. All page code uses it.
- **Display helpers** (Shared/Util): `StatNames` (stats), `DisplayNames` (items, spells, quests, contracts, NPCs, districts, products, factions), `ContractText` (contract title, objective, reward), `QuestText` (quest objective, progress, where). Every helper falls back to words, never to the id.
- **Strings:** new text in `Config/Strings048/<Lane>.luau`; no inline literals in client controllers (`tests/Strings046`).
- **`Util/MenuPages` (amendment):** a controller outside MenuController owns a book page with `MenuPages.register(id, { draw = function(kit), ready = function? })` and calls `MenuPages.changed(id)` when its data changes. Used by InventoryScreenController (Inventory, Spellbook), HomePagesController (Home, Professions) and HandbookController (Handbook). `MenuKit` adds `canvas(height?)` and `width()` for free layouts (grids, dolls).
- **Load-time snapshots (amendment):** Roblox gives remote events fired before any listener to the FIRST connection only. A passive observer must start after the owners (`StartAfter`); `tests/Ui048` checks CraftFeedbackController against every other listener.

## 3a. Entry screens (amendment, Tavern, `Entry048`)

| Screen | Controller | Notes |
|---|---|---|
| Main menu | MainMenuController | Play / Characters / Settings, showcase camera, next-step card; Settings opens the book with "Back to the main menu" |
| Characters | CharacterSelectController | one character (slot 1), slots 2–3 unavailable (0.6) |
| Lineage Awakening Chamber | AwakeningController (`Util/LineageViewport`) | sealed roll revealed by Awaken; Chances / All 49 lineages / Your lineage |
| School selection | SchoolSelectController (`Util/SchoolShowcase`) | 7 tiles, preview on hover / tap / focus, two-step confirm |

## 4. HUD

| Context | Shows |
|---|---|
| Hub (Tavern / home) | gold, hotbar, health / mana, the Guide card (title, where, one action, More), dock: Journal · Character · Items · Spells above Menu |
| Expedition | the above, plus the run column (time, bag, extraction); the dock stays (not yet checked in a map run with the redesigned menu) |
| Combat | the dock hides for 6 s after you are hurt (client-side, no server state); health, mana, hotbar, target and telegraphs stay |
| Station / NPC | the station window is the one modal; the HUD dock hides |

## 5. Lanes (parallel, file ownership)

| Lane | Owns |
|---|---|
| Shell (lead) | `MenuController`, `MenuGroups048`, `UiRules` nav, `Util/Ui`, `Util/MenuKit`, `Util/Nav`, `MenuSections046`, `IdentityView047`, HUD dock |
| Language | display helpers, `Config/Contracts` titles, server Notify text, every other client window, `tests/Language048` |
| Guidance | `GuideGoals`, `GuideRules`, `GuideSources`, `AdventureGuideService`, `GuideController` (incl. `GuideController:MenuGoals(kit)`), `QuestText`, Grimoire / Bestiary hints |
