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

## 3. Inventory, entry, lineage acquisition, handbook, home (after the lane merges)

Mouse input from the MCP stopped reaching the game during this session (even the book's close button ignored clicks; the console asks for a Studio restart). From then on, buttons were driven by keyboard selection (`GuiService.SelectedObject`) plus Enter, which fires the same `Activated` handlers. Prompts were driven with `InputHoldBegin` / `InputHoldEnd`; house purchase and building used the real remotes.

### 3a. Inventory and spells (Tavern, then Map1 as Ghost)

| Step | Result |
|---|---|
| `I` right after login, no item granted | Items › Inventory opens. Before the fix: no Inventory tab, Enhance showed its old line, and `I` threw (`GetFocusedTextBox` on GuiService). Fixed: the load-time snapshot reaches InventoryController (CraftFeedbackController now starts after the owners) |
| Doll, slots, numbers | Wand / Armor / Trinket / Bag around the avatar; 6 spell slots (3–6 "Locked"); numbers card with gear score and its meaning (`17_items_inventory_doll.jpg`) |
| Select a stash wand (keyboard) | Inspector opens under the stash: Legendary · Equipment · Tier 1, "In your stash", "If you fall: kept. If arrested: kept.", trait, comparison, Equip / Pack / Into Eternal Vault / Full comparison (`18_items_inventory_inspector.jpg`) |
| Equip | Wand slot shows the item; gear score 0 → 1; the inspector beside the doll offers Take off |
| Pack a coat | Bag 4/8 → 5/8, stash 2 → 0 |
| Spells › Spellbook | Hotbar tiles with lock reasons (home research / extra slot), learned (0), not learned grouped by source; the Mastery tab now goes live (its snapshot is requested at start) |
| Map1 as Ghost, `I` | "Ghost: nothing is at risk yet" card, "Bag: carried now", stash "in the Tavern" and read-only; a heal scroll offers Use now / Into Soulbound Pouch / Drop on the ground, "If you fall: safe while you are a Ghost" (`19_map_inventory_carried.jpg`) |

### 3b. Entry journey (fresh mock profile, Tavern)

| Step | Result |
|---|---|
| Load | Main menu: Continue creation / Characters / Settings, circling Tavern showcase, next-step card (`20_entry_main_menu.jpg`) |
| Before Awaken | Player attribute `Lineage` nil, `Creation = "Awaken"`: nothing is revealed |
| Chamber | Sealed placeholder model; Chances as rarity cards with exact shares (`21_entry_awakening_chances.jpg`) |
| Awaken | "You awakened as Skykin · Uncommon · Storm family", benefits, chance 2.86 % (1 in 35) |
| Anti-reroll | 3× `Awaken`, `"Reroll"`, `5`, `("Awaken", "Phoenixborn")` through the real remote: still Skykin; stage School |
| School | 7 tiles; Frost previews identity, playstyle, characteristics and 4 spells (`22_entry_school_preview.jpg`); Choose Frost → "Yes, choose Frost for good" |
| After school | `Creation = "Done"`, `Prologue = "Fight"`, menu closed, Frost Bolt on slot 1 (`23_entry_prologue_after_school.jpg`) |
| Characters (new profile) | Slot 1 avatar + summary (lineage sealed, school / Path not chosen, progress); slots 2–3 unavailable (`27_entry_characters.jpg`) |
| Lineage services altar | Opens Character › Lineage: 3 slots (active Skykin model + 2 empty), storage card, store link (`26_lineage_service_slots.jpg`) |

Fixed during the run: the odds were 12 px text with a large blank area (now cards); school tiles did not preview on keyboard focus, and the panel opened empty (both fixed).

### 3c. Handbook

| Step | Result |
|---|---|
| Tavern gold "?" | Journal › How it works › Gold and other currencies: a card per currency (what, how to get it, what for, can I lose it, "You have N", Open) (`24_handbook_currencies.jpg`) |
| Ghost, Red and Watch | Three state cards with can / can't chips, how Red starts and ends, Watch requirements from config, squad rule (`25_handbook_states.jpg`) |

### 3d. Home (Neighborhood)

| Step | Result |
|---|---|
| World › Property, no house | "No house yet" card, next step (buy a Cottage, 2000 gold, where), 0 of 6 steps, facility grid with costs and lock reasons (`28_world_property.jpg`) |
| Character › Progress | Professions: a card per track with rank, how, where, next reward, XP bar (`29_character_professions.jpg`) |
| Buy house + Wand Workshop (remotes) | Gold 50000 → 45500. Workshop window: material chips, state filters with counts, recipe cards with have / need and "Not yet" reasons, Craft / Track, salvage panel (`30_home_workshop_cards.jpg`) |
| Arcane Library | Status line, state filters, research cards (cost, time, what it opens, reason) (`31_home_library_cards.jpg`) |

Fixed during the run: station windows let world signs show through (now opaque under Ui048); a research reason showed `H.D03` (now the district name).

Not run in Studio: the Greenhouse and furniture cards, chests and visits (need a built Greenhouse / the Property flag), and touch layouts. They are covered by `tests/Home048`.
