# 0.48 founder amendment: inventory, equipment and spell screens (Inventory lane)

Founder intent: the Items interface opened on Vault & Presets and did not show what the player owns and wears. This lane adds a dedicated inventory / equipment page (Items › Inventory, the first Items section) and a spell page (Spells › Spellbook) that say clearly what is learned, equipped, available, locked and mastered. Flag `Ui048` (off in Release): with it off nothing registers and the old menu is unchanged.

## Files

| File | Role |
|---|---|
| `src/shared/Util/InventoryLayout.luau` | pure rules: grid packing by item size, gear / spell slot states (+ why locked), death / arrest fate per place and state, applicable actions, carry capacity, spell states, mastery rank |
| `src/client/Controllers/Common/InventoryScreenController.luau` | registers both pages (`Util/MenuPages`), keeps the snapshots + selection, `I` shortcut |
| `src/client/Util/InventoryScreen.luau` | Items › Inventory page |
| `src/client/Util/SpellScreen.luau` | Spells › Spellbook page (replaces the lead's spellbook cards while Ui048 is on) |
| `src/client/Util/InventoryGrid.luau` | item grid cells (rarity outline, risk strip, corner marks) |
| `src/client/Util/CharacterViewport.luau` | the avatar in a ViewportFrame (local display copy, drag to turn) |
| `src/shared/Config/Strings048/Inventory.luau` | all text (`Ui.Inventory.*`) |
| `tests/Inventory048.spec.luau` | 24 tests |
| `src/server/Services/Common/InventoryService.luau` | **one read-only snapshot field**: `brought` = `Run.Brought` uids (see below) |

No new remote. Every action is an existing request the server re-checks.

## Layout

- **Status card** (top): where you are and what is at risk now: home base / between expeditions / Ghost / Red / Watch duty, plus an armed or unarmed Restoration Sigil (`SigilArmed`, `SigilCredits` attributes).
- **Equipment doll** (left, ≤ 430 px; full width on narrow screens): Wand and Armor left, Trinket and Bag right, the avatar between them (drag to turn), the hotbar spell slots under it (filled / empty / locked), then gear score, health, armor plates (+HP), mana, bag use (base + bag) and open spell slots, with an "All stats" button (the existing stat sheet).
- **Inspector** (right of the doll; below it on narrow screens): the selected item or slot. Item: name in rarity colour; rarity · purpose · tier · condition; badges (bound, cursed, unidentified, locked, favorite, quest, certified); where it is; "If you fall: … If arrested: …"; size (2-slot); restrictions (bound / unidentified / locked / carried in hands / tome learned or not); the known details (`ItemCardView.advancedText`: stats, modifiers incl. curses, uses, collections); comparison with the item it would replace (`ItemCard.compare`) and, on request, the server's full comparison (`RequestEquipPreview` → `EquipPreview`: gear score, max health, plates, wand power, every stat change, curse disclosure); the action buttons. Empty slot: what goes there, how to get one, and up to 8 owned items that fit (one-tap equip). Locked spell slot: the research that opens it (Third / Fourth Circle) or the extra-slot entitlement.
- **Grids** (cell 48 px, 56 px on touch; a 2-slot item spans two cells; a coloured strip under each item = what death / arrest would do, legend at the bottom; corner marks ? unidentified, ! cursed, +N enhanced, * favorite; selected = thick gold outline): Bag (carried on an expedition, packed in a hub, `used / total` slots), Soulbound Pouch, Stash (purpose filter: Next filter), Eternal Vault, Recovery inbox (+ Claim all). On an expedition the stash and Eternal Vault show as "in the Tavern", read-only and without empty cells.
- **More**: links to Items › Storage (presets, pouch / vault tools), Enhance, Trade, and Spells.
- **Spell page**: the hotbar as tiles (slot, spell, mastery rank or why it is empty / locked); the selected spell or slot as a card (element, tier, mana, cooldown, description, state, how to get it, mastery rank and next rank; actions: study, equip its tome (opens the inventory on that tome), buy a replacement, mastery choices, work toward it); tomes to study; replacement tomes; learned spells as tiles; spells not learned yet grouped by source (Tavern shop / home research / expeditions), released spells only, police-issued spells never. On an expedition (SpellbookService is hub-only) the hotbar and mastery still show and the rest says where it is.

## Required facts and where they come from

| Fact | Source |
|---|---|
| equipped gear slots | `InventorySnapshot.equipped` (Spells[] + Wand + Armor + Trinket + Bag), `InventoryLayout.gearSlots` |
| empty / locked spell slots + why | `spellSlots` + `Config/Research.unlocksSpellSlots` (Third / Fourth Circle) else `ExtraSpellSlot` entitlement (`Config/Player.MaxSpellSlots`), `InventoryLayout.spellSlots` / `lockReason` |
| carried / packed / expedition loot | `carried` (in a run) / `packed` (hub) |
| item sizes, capacity | `ItemRules.slotsOf`; bag `bagSlots` = `BaseCarrySlots` + bag `bagSlots`; `stashSlots`; `pouchSlots`; `eternalSlots` |
| gear score, stats | `gearScore`; Humanoid MaxHealth, `MaxMana` attribute, armor plates × `PlateHealth`; full sheet via the existing `RequestStatSheet`; per item `EquipPreview` stats via `StatNames` |
| rarity, condition, purpose, badges, details | `ItemRules`, `ItemCard`, `ItemCardView` (unidentified stays redacted) |
| comparison | `ItemCard.compare` (same as the stash window) + `RequestEquipPreview` |
| protected vs at risk | `InventoryLayout.fate`: DESIGN §0 + `DeathService` (Ghost loses nothing; Red loses equipped + bag; bound = free to reclaim), `RaidService.endArrested` (arrest keeps equipped gear and brought items, takes found loot), `StorageRules` (pouch survives death; arrest takes pouch items found that run; Eternal Vault never lost), `SigilRules.restorable` (armed sigil restores brought, non-bound items, most valuable first, up to cover), Watch duty costs nothing |
| learned / studyable / replacements | `SpellbookSnapshot` (`RequestSpellbook`, hub only) |
| mastered | `MasterySnapshot.xp` (`RequestMasterySnapshot`) + `Progression03.MasteryRanks / MasteryNames` |
| how to get a spell | `Config/Spells.source` (Buy / Research / Loot), `ReleaseGates.spellLive` |

**Server addition (read-only, minimal):** `InventorySnapshot.brought` = the uids in `Run.Brought` (nil outside a run). Without it the client cannot tell brought items (kept on arrest) from found loot (confiscated). It changes no rule.

## Actions (all existing requests)

| Where | Action | Request |
|---|---|---|
| Stash (hub, not in a run) | Equip (tomes: Equip in slot N), Pack, Into Eternal Vault, Study, Full comparison | `RequestEquip`, `RequestPack`, `RequestEternal(uid, true)`, `RequestStudyTome`, `RequestEquipPreview` |
| Equipped (not in a run) | Take off | `RequestUnequip` |
| Packed (not in a run) | Back to stash | `RequestUnpack` |
| Carried (in a run) | Equip from the bag, Use now (non-aimed consumables, map), Into Soulbound Pouch, Drop on the ground (map, not bound; two taps, then the card's warnings) | `RequestEquip` (server `EquipFromBag`), `RequestUseConsumable`, `RequestPouch(uid, true)`, `RequestDropItem` |
| Pouch | Out of the pouch (to the bag in a run, to the stash in a hub) | `RequestPouch(uid, false)` |
| Eternal Vault (hub) | Back to stash | `RequestEternal(uid, false)` |
| Recovery inbox (hub) | Claim to stash / Claim all | `RequestRecoveryClaim` |
| any (Loot048) | Mark / unmark favorite | `RequestFavorite` |

**Discard:** the only item-removing path is `RequestDropItem` (map, bag items, not bound): the item lands on the ground as a drop bag that anyone in the run can pick up for 300 s. There is **no discard in a hub** and none was added; selling and salvage stay at the merchant / workbench stations. Aimed consumables (spell scrolls, route marks) are used from the HUD quick slots, not from the menu.

## Keyboard / touch

- `I` toggles Items › Inventory ([DEFAULT] 0.48 autonomous design): the only letter no controller binds and no Settings key pref uses by default. It is a fixed `ContextActionService` key (no touch button). A player can still bind another pref (e.g. Open menu) to I in Settings; both would then fire.
- Touch: the HUD dock's Items button already opens Items › Inventory (lead).

## For the lead

- Register rows: none required (no new ScreenGui, station window or touch button; the `tab:Inventory` / `tab:Spellbook` rows already exist). Optional for the input registry (`Config/InputActions`, needs `Access.Control.InventoryScreen` text): `InventoryScreen = { key = "I", context = "Any", owner = "InventoryScreenController" }`.
- Ui048 test: `Inventory` and `Spellbook` parts are now supplied (`MenuPages.register("Inventory"` / `("Spellbook"`); the remaining failure there is `Handbook` (another lane).

## Studio checks (lead)

1. Tavern, Ui048 on: press `I` → the book opens on Items › Inventory; press `I` again → it closes. HUD dock Items opens the same page.
2. The avatar shows between the gear slots and turns when dragged (mouse and touch). Respawn while open: the page redraws without errors.
3. Click each gear slot (filled / empty), a spell slot (filled / empty / locked 3–6: the reason names Third / Fourth Circle, then the store slot), a stash item, a packed item: the inspector updates, the selected cell has the thick gold outline.
4. Stash wand → "Full comparison" shows the server's numbers; "Equip" swaps it; the doll and grids update. Tome → "Equip in slot N". Pack / Back to stash moves cells between Stash and Bag; a 2-slot valuable spans two cells and the bag counter counts 2.
5. ExtraStorage on: stash wand → Into Eternal Vault; vault item → Back to stash; bound starter items offer no vault action.
6. Map run (PlaceKind = Map): Ghost card; stash / vault show "in the Tavern" read-only; carried heal scroll → Use now / Into Soulbound Pouch / Drop (two taps); a found item shows "If arrested: taken"; turn Red → strips turn red, card says Red; with a Restoration Sigil armed, brought non-bound items show "Insured".
7. Spells › Spellbook in the Tavern: hotbar tiles, learned tiles, not-learned groups; select a spell → card with how to get it / mastery; Study and replacement buttons work. On a map the page shows the hotbar and "opens in the Tavern or at home".
8. Narrow / touch (Device Simulator phone): doll full width, inspector under it, 56 px cells, no clipping.
9. Ui048 off: Items has no Inventory section and the old menu is unchanged.
