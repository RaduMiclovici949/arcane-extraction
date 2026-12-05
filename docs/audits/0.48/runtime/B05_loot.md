# B05 Loot reveals (LOOT.md §7): Studio run 2026-12-05

Setup: Gameplay profile, fresh mock profile. Tavern for the shop; `PlaceKind = "Map"`, `MapId = "Map1"` for searches. Searches through the real prompts (`DebugPromptTrigger`, so the handler and distance checks run) at public authored sockets (`AuthoredLootAccess = "public"`), legal for a Ghost.

| Step | Result |
|---|---|
| 3 Shop, Fireball learned and a copy held | row "Fireball Tome · spell · Known · you already hold a copy", 150 g; buying took exactly 150 g (50000 to 49850) |
| 3 Studying a second copy | refused: "You already know that spell. Keep, sell or trade the spare tome." |
| 4 Search, public sockets | `LootFound` per search: Common, Uncommon, Rare finds plus a GDE material; the reveal card reads "First discovery · Brass Candlestick · COMMON · Fine · 15g · Carried: bring it home to keep it" |
| 4 Bag full | "Your bag is full."; dropping gives "Dropped. Anyone can pick it up." |
| 6 Reduced effects (Minimal, Reduced motion, Photosensitive safe, Captions) | captions "[Common find chime]", "[Uncommon find chime]", "First discovery: a new entry for your Grimoire"; no full-screen flash frame created |
| Extraction | recap "Extracted", "Brought home" lists all 8 carried items (see `B07_recovery.md`) |

Not run: the replacement-copy case (the held copy can't be removed in the Tavern: selling is map-only and studying is refused; the quote is in `tests/Loot048`), 1 (stash card / favorites / bulk), 2 (unidentified), 4 ring colours per container and "+N more", 5 ceremony (needs the real Tavern teleport after extraction; in Studio the map restarts the run), 7 touch.

Observation (Studio-only path): a mock profile that starts on a map has the tutorial and the unchosen Path card up during the run, so the reveal card sits on the tutorial card. A real player arrives from the Tavern after the opening.
