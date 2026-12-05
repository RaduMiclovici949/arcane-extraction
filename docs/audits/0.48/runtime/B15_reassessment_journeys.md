# B15: founder reassessment journeys (2026-12-05, after the interface redesign)

Studio, PC (1846×932 viewport), Rojo-synced `redesign/048-amendment`, mock saves, `FeatureProfile = "Gameplay"`. Founder: "Re-test core spellcasting, expedition, extraction and inventory journeys after the interface changes."

## 1. Keyboard: tutorial dialogue versus the menu (founder: correct now)

| Check | Before | After |
|---|---|---|
| Book open over the tutorial card, keyboard selection on the rail, Enter | (found in §0.8 of the report) Enter could land on the tutorial's Next button | the tutorial card's buttons are not selectable while the book is open (`Modal.yieldSelection`); the book is a `SelectionGroup` with Stop edges, so arrows stay inside it |
| Enter on "Character", Down, Enter | selection pointed at a destroyed rail button after the redraw, so the second Enter did nothing | title "Character › Overview", then "Spells › Spellbook"; selection still on the rail ("›  Spells") |
| Close the book | n/a | the tutorial's Next is selectable again |

Cause of the redraw bug: the rail marks the open destination with "›", a 3-byte character; the restore pattern `^[›>]%s+` put it in a character class, so labels never matched. Fixed with `plainLabel` plus a last-selection fallback; `tests/Ui048` guards both.

## 2. Expedition: spellcasting, looting, extraction (Map1, Ghost)

| Step | Result |
|---|---|
| Arrive on the map | run HUD (GHOST card, bag, coins), dock (Journal · Character · Items · Spells), hotbar Fireball / Frost Bolt (`11_map_run_hud_search.jpg`) |
| Cast through real mouse clicks (camera held on a legal-hunt enemy, `Bramble Packrunner`, `LegalHunt = true`) | `RequestCast` received from SpellController; with a clear line of sight the enemy went 95 → 81 HP. From inside a building the shot hit the wall (correct) |
| Search public authored containers (real handler via `DebugPromptTrigger`) | four "Empty." results, then finds: bag 4/8 → 7/8, worth 146 g |
| Extract at the Town Hall Arch Waygate (real prompt, 8 s channel) | "Extracting...", then the recap "Extracted · You channeled out at a Waygate · Brought home" with the 7 items and tiers, "Do something else" / "Done for now" / Details / Close; the dock steps back while the recap is open (`12_map_extraction_recap.jpg`) |

## 3. Inventory, entry, lineage acquisition

Recorded below after the inventory and entry lanes are merged.
