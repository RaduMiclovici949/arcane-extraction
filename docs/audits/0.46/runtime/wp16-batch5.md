# WP16 batch 5 (loot and in-run inventory): Studio runtime evidence

Studio Play, 2026-12-03, Map1 (`PlaceKind=Map`, `MapId=Map1`), Rojo synced. Calls went through the real remotes from Client `execute_luau`. Prompts were fired with `ServerStorage.DebugPromptTrigger`. Bag uids came from the new Studio-only `ServerStorage.DebugInventoryRefresh` hook. Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards. Mock saves only. Account ids are left out of this record.

| Step | Result |
|---|---|
| Boot | "Ready (91 services)"; no errors from CurseService, RunEquipService or AnnounceService |
| Bag at start | Minor Heal scroll, Mend Plate scroll, 2 Silver Chalices (in run) |
| RequestDropItem(chalice uid) | "Dropped. Anyone can pick it up." |
| RequestDropItem("nonexistent") | "Can't drop: that isn't in your bag." |
| Ground object (M6.12 / M7.3) | `Remains/DroppedItem`: Neon, PointLight, floating sign "Silver Chalice", prompt "Pick up", expires in 296 s, `DroppedBy` = the player |
| Prompt triggered by a player in the run | Part removed; the bag again holds both chalices |

Not run in Studio, covered by `tests/Loot046.spec` only:
- Container refresh (FB.8): every Hollowmere container is inside a building, so it needs a full break-in.
- In-run equip (GC.A.11): no gear in the Studio bag.
- Curse penalties (GC.D.13): no cursed item in the Studio bag.
- Consumable refill and preset names (FD42.31, QOL.17).
- Cross-server announcements (M7.9): need a published universe (B1).

## Grimoire (merged wp16/grimoire e9f6a9b)
| Step | Result |
|---|---|
| Tavern: RequestGrimoire -> GrimoireSnapshot | Starting items (robe, Frost Bolt, Fireball, pouch) are Discovered (`false`), with 0 catalogued |
| Chapters (client Config/Grimoire) | Arcana 87, Artifacts 228 (version 2 after the Hollow Heart), Bestiary 23, Armory 47, Atlas 6, Chronicles 12, Feats 23, Spell Mastery 60, Event Records 3 |
| Item inspection line | "Grimoire (Armory, 0%): Discovered. Extract with it to catalogue it (counts toward chapter rewards)." |
| Entry page Enemy:SwampWitch | Title, chapter Bestiary, state Unknown, 4 info lines, 2 hints, 2 history lines |
| Map: extract at North Gate (8 s channel) | "3 new item(s) in your Grimoire!" Afterwards robe, pouch, scrolls, spells, chalice and Place:H are Catalogued (`true`); Feats with started stats are Discovered |
| Console | "Ready (92 services)", no errors |

The chapter milestone rewards (M9.8) were not reached in Studio: a new profile has 0-2% per chapter. They are covered by Grimoire046.
