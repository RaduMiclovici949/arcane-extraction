# WP16 batch 4 (inventory) + combat/law merge: Studio runtime evidence

Studio Play, 2026-12-03, commit ab926c6 plus the BulkQuote version fix. Rojo was synced. Calls went through the real remotes from Client `execute_luau`. Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards. Mock saves only.

## Tavern: bulk actions, storage, compare, undo
| Step | Result |
|---|---|
| RequestStorageOverview | Stash 0/50 and Eternal 0/10 (chests come from PropertyService in the Neighborhood) |
| Lock a chalice, then RequestBulkQuote("Salvage", whole stash) | 1 line, 3 Essence + 3 Metal. Skipped: robe (bound), FrostBolt (bound), 2 scrolls (can't be salvaged), the locked chalice (locked) |
| RequestBulkCommit with a stale version | Refused. A fresh quote was sent with "Something changed (stock, room or prices). Review the new quote." |
| Commit with the quoted version | "Salvaged 1 item(s) into 3 Essence, 3 Metal." Stash has one chalice fewer |
| RequestBulkQuote("Move", Stash -> Eternal) | 1 line, room after 1/10. Bound items skipped; scrolls skipped with "that can't go in the Eternal Vault" |
| Commit | "Moved 1 item(s) to Eternal Vault." The overview shows it in the Eternal Vault |
| RequestEquipPreview(robe, Armor) | Before/after: gear score 0 -> 0 (bound), max health 100 -> 100, plates 0 -> 1 |
| Equip, Undo, Undo | Robe equipped. "Equipment change undone." emptied the slot. The second undo was refused: "nothing to undo" |

Bug found and fixed in this pass: the quote version included the skipped items, so confirming only the quoted lines (which the client does) never matched. The version now covers only the lines and their results. There is a regression test in Inventory046.

## Map: movement (combat + law merge)
| Step | Result |
|---|---|
| RequestMoveMode Walk / Sprint / Crouch | WalkSpeed 16 / 23 / 9 |
| RequestDodge twice | First moved 9.6 studs. The second, inside the 3 s cooldown, was refused (0 studs) |
| RequestWandStrike at 100 mana | Nothing happened (only below 10 mana) |

The console showed no errors. Not run in Studio: heal-over-time (capturing the bag item's uid wasn't practical), the merchant bulk sale session, wind-ups, the remains bag, surrender, corruption, and the social/world recipes. These are covered by CombatLaw046, Social046 and Inventory046.
