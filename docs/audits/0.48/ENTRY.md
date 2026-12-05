# 0.48 founder amendment: the Entry lane

New character flow: **Main Menu → Character Selection → Lineage Awakening Chamber → School Selection → protected prologue → Wizard's Tavern.** Everything is behind the flag `Entry048` (needs `Identities`). The flag is off in Release and on in the Studio `Gameplay` profile. `Features.Version` is 42.

## Flag off (Release)
Nothing changes in play. The silent random Common lineage is rolled at load, saved, then revealed, and the prologue starts at load. The only addition is a save field: `Identity.Creation` becomes `"Done"` once a lineage is revealed, so turning the flag on later never re-runs creation for those players. Tests: `tests/Entry048` ("flag off").

## Save v35
`Identity.Creation = "Awaken" | "School" | "Done"`. The owner is IdentityService and the rules are in `Shared/Util/EntryRules`.
- New profiles start at `"Awaken"`.
- Migration step 35: a profile that has a lineage becomes `"Done"`; a profile without one becomes `"Awaken"`. The step writes only if the field is absent and rolls nothing.
- `SaveGuard.RECORDS` refuses a save whose stage is not a string.
- `EntryRules.stage` reads an unknown or damaged stage safely. A save with no lineage is always `"Awaken"`. A save with a lineage and a bad stage is `"Done"`, never a new roll.

## The roll: design choice
**The roll happens at creation, and the result is withheld from the client until the press.** It does not wait for the press with an empty lineage. Reasons:
- `Identity.Lineage` is never `""` after the first load, so no reader of `Identity.Lineage` or of the `Lineage` attribute needs a new `""` audit. Before the press the attribute is unset, which is the same state as the existing "roll not confirmed saved" path.
- At the first load of a profile with no lineage, IdentityService rolls with `Config/Identity.InitialRollOdds` (every rarity, Divine included) and calls `DataService:SaveAndWait`. This is the same rule as the old starting roll, with the same Studio mock exemption.
- Until the press, the player has no `Lineage` attribute, no snapshot field (`EntrySnapshot.lineage = nil`), no modifiers and no power identity (`revealed[player]` stays false).
- **Known gap:** GrimoireService (line 236) reads `data.Identity.Lineage` directly and may include it in a Grimoire view. The book is not reachable from the main menu, so the player cannot see it before the press.

## The no-re-roll guarantee
1. A roll happens only while the save has no lineage (`EntryRules.needsRoll`). Once rolled, the lineage is in the save.
2. The roll is saved before it can be shown. If the save is not confirmed, nothing is shown. `RequestEntry("Awaken")` retries the **save** of the same lineage and never rolls.
3. The press (`RequestEntry("Awaken")`) only reveals. It works in the Tavern, only at the `"Awaken"` stage, and only once a roll exists. It then moves the stage to `"School"`, or to `"Done"` when no school step applies.
4. Cancelling (Back or leaving), reconnecting or restarting before the press shows the same sealed lineage again. After the press, the player continues at the school step.
5. Tests: "the press reveals the saved roll; pressing again, reloading or re-pressing never re-rolls" and "an unconfirmed save is never revealed; the press retries the save, not the roll".

## Server
- **IdentityService** (`Entry048` branch of the load path):
  - `RequestEntry(action)` with action `"View"` or `"Awaken"`. Validation order: type → value → `RateLimit` (0.5 s) → flag → state (Tavern, stage).
  - `EntrySnapshot` carries the menu facts: stage, lineage (once revealed), awakened, path, school, school open, level, gold, runs, rank, lineages owned and lineage slots.
  - Player attributes: `Creation`, plus `EntryArrival` (`"Teleport"` when `GetJoinData().SourceGameId == game.GameId`, else `"Join"`).
  - `:CreationPending` and `:OnCreationDone`.
  - `SpellbookService:OnSchoolChosen` finishes creation.
  - Outside the Tavern nothing waits: the saved roll is revealed at load. This keeps Studio map tests working.
- **School step:** this uses the existing one-time `RequestSchoolStarter` (SpellbookService). It already works in the Tavern before any run under `SpellLearning047`, so no gate was changed. With `SpellLearning047` off, or a school already chosen, the press goes straight to `"Done"`. **SchoolStudyService needed no change.**
- **TutorialService:** under `Entry048` the load step (Begin, which creates the prologue state) waits while `IdentityService:CreationPending`. It runs on `OnCreationDone`, once.
- **PrologueService (two lines, outside the brief):** its `TutorialService:OnMilestone` hook now also starts the forecourt on `"Join"`. Before this change the forecourt started only at load. The call is idempotent at load.
- **TavernBuilderService:** adds the `LineageService` station, an altar and crystal at (30, 2.25, −31) across from the School Archive. It is built only while `Entry048` and `Identities` are on.

## Client
- `Controllers/Tavern/MainMenuController`: decides whether the menu shows (`EntryRules.showMenu`).
  - It waits for `LoadingScreen` to close. `src/first/LoadingScreen` now closes by itself once the client attribute `EntryMenu` is set.
  - While the menu is up: every other ScreenGui is hidden (except toasts and captions) and restored on close; the PlayerModule controls are off; the camera slowly circles the Tavern (placeholder showcase).
  - The left column has Play, Characters and Settings. Settings opens the book's Settings page via `Nav.open("Settings")`, with a "Back to the main menu" button.
  - It also registers the lineage station, which runs `Nav.open("Character", "Lineage")`.
- `CharacterSelectController`: 3 slots, 1 usable, and 2 marked as arriving in a later update. Shows a rotatable avatar viewport and the lineage, school, Path, level and progress. No deletion, purchase or second save.
- `AwakeningController`: the chamber.
  - A sealed figure is shown until the press.
  - The chances tab lists exact odds per rarity and per lineage ("1 in N").
  - All 49 lineages appear in a grid with a rarity filter. Picking one previews its look, benefits, chance and lore.
  - After the press it shows the result and a Continue button.
- `SchoolSelectController`: 7 schools in a grid.
  - Hover (PC) or tap previews a school: identity blurb, playstyle, characteristics, up to 4 representative spells and the showcase.
  - Choosing and confirming are separate steps, and Confirm asks a second time.
  - The text says plainly that a school is not a Path.
- `Util/LineageViewport`: a ViewportFrame stage. It shows an avatar clone or a mannequin tinted by family colour, with a rarity-coloured base and an aura from Rare up. Drag or the buttons turn it, and the wheel or buttons zoom.
- `Util/SchoolShowcase`: `.new(...)` then `show(schoolId)`, with a placeholder orb and motes. The animated showcases are 0.5.
- `MenuSections046`: under `Entry048` only.
  - `IdentityOverview` gets an active-lineage stage and the slot count.
  - `IdentityLineage` gets "Your 3 lineage slots": a strip with each owned lineage on a small stage and empty slots, and a "Need more lineage slots?" card that opens Items › Market & store.
  - The existing ticket, premium, guaranteed, Shard and pending-claim rules are unchanged.
- Text is in `Config/Strings048/Entry.luau` (`Ui.Entry.*`, `Entry.*`). The school playstyles and characteristics are `[DEFAULT]`.

## Open founder questions
See `FOUNDER_DECISIONS.md` → *Open questions (founder amendment, Entry lane)*:
- OQ-ENTRY-01: initial-roll probabilities. **Approved by FA-0.48-04** for private alpha: 10 / 20 / 30 / 23 / 12 / 4 / 1 %.
- OQ-ENTRY-02: lineage storage. **Approved by FA-0.48-04:** 3 starting slots, 99 per permanent slot (mock only), at most 49 lineage slots (`ArchiveMax` 48, `ArchiveSlot` cap 46), kept through Ascension.

## Register rows for `tools/audit/screens048.json` (lead)
`tests/Ui048` ("every client screen ... has a register row") needs the first two keys, which name the `Ui.screen` names. Until they are added it fails with `screen:EntryMenu` / `screen:EntryBack`. The other rows document the flow.
| key | group | access | label |
|---|---|---|---|
| `screen:EntryMenu` | World | auto (Tavern first arrival, creation) | Main menu (Play / Characters / Settings, Tavern showcase) and its content area: Character selection (3 slots, 1 usable, avatar viewport, lineage / school / Path / level / progress), Lineage Awakening Chamber (sealed free roll, exact odds, 49-lineage browser, 3D preview), School selection (7 schools, hover / tap preview, showcase, separate Confirm) |
| `screen:EntryBack` | World | main menu → Settings | "Back to the main menu" button over the book's Settings page |
| `station:LineageService` (action, no window) | World | station | Lineage services altar → Character › Lineage |

All of them: pc "OK", touch "OK (0.6 device)", wp08 "0.48 founder amendment", open "". (Use any group in `register.groups`; `World` is used for Tutorial / Prologue.)

## Studio check (lead)
**Setup**
1. Set Workspace `FeatureProfile = "Gameplay"` (Entry048, Identities and SpellLearning047 on, `PlaceKind` unset or `"Tavern"`). Press Play. The mock profile is new.

**New character**
2. The loading screen closes by itself and the main menu shows. The HUD is hidden, WASD does nothing and the camera circles the Tavern.
3. Characters: slot 1 shows your avatar (drag it, use the buttons); slots 2 and 3 read "unavailable". Back.
4. Settings: the book opens on Settings. Back returns to the menu. Closing the book also returns.
5. Play ("Continue creation") opens the chamber. Check:
   - The Chances tab adds up (Divine 1 % in total, 0.143 % each, 1 in 700).
   - All 49 lineages show, the filter works, and the preview turns.
   - Back, then Play again: still sealed.
6. Press Awaken. The result appears, and Server `execute_luau` shows `Players.<you>:GetAttribute("Lineage")` set and `Creation = "School"`.
7. Stop and Play again (new mock profile = new roll). Or, before pressing, read `DataService:GetData(p).Identity.Lineage` in Server `execute_luau`: it is set before the press and equals the revealed one.
8. Continue opens schools. Hover changes the preview. Choose → "Yes, choose…". The menu closes and the protected prologue forecourt starts (`Prologue` attribute set).

**Station**
9. After the prologue: the "LINEAGE SERVICES" altar right of the bar, by the back wall. Its prompt opens Character › Lineage with "Your 3 lineage slots", the stages and the store card.

**Flag off**
10. Set Workspace `Feature_Entry048 = false`. Play: no menu. A Common lineage is revealed at load and the prologue starts at once.

**Remote checks (Client `execute_luau`)**
- `Net.get("RequestEntry"):FireServer("Awaken")` repeated: same lineage.
- `FireServer("Reroll")` / `FireServer(5)`: ignored.
- Not tested: arrival by teleport. Studio always shows the menu. In a published place, travel Neighborhood → Tavern must skip it.
