# 0.47 B02: loot sockets, district pools and special-acquisition sources

Chapter B, area LOOT (branch `feature/0.47B-loot`). Bible inputs (candidate data, adapted rather than imported as-is):
`Loot_Sockets_1600.json`, `New_Loot_Pools_120.json`, `Special_Acquisition_80.json`. The generated tables are in [`SOCKETS.md`](SOCKETS.md), with the rows in [`SOCKETS.csv`](SOCKETS.csv), [`POOLS.csv`](POOLS.csv) and [`ACQUISITION.csv`](ACQUISITION.csv).

## What was built

| Piece | File | What it does |
|---|---|---|
| Live socket enumeration | `tests/lib/Sockets.luau` | Builds every region with the real `Util/AuthoredWorld` and reads the retained `Layouts/Hollowmere` containers the way `MapBuilderService` places them. It returns all 707 live sockets with id, catalog alias, district, container type, access, pool, building, door, refill and position. |
| Reconciliation tool | `tools/audit/sockets047.luau` + `tools/audit/sockets047.py` | Lune dumps the runtime (sockets, pools, archetypes, sources) to a scratch JSON. Python maps the 1600 planning sockets onto it and writes `SOCKETS.md/.csv`, `POOLS.csv` and `ACQUISITION.csv`. It exits 1 on any failed check. |
| Socket archetypes | `Config/LootTables` `SocketArchetypes` + 6 new containers | Maps the six planning container types to the runtime `ContainerType`, access, pool kind and refill time that Chapter D will place. |
| 120 district pools | `Config/LootTables` `DistrictPools` | One pool per district and kind (`GDE.Pool.<district>.<Trade/Work/Rare>`): the district's themes plus a kind theme, and the kind's empty chance. |
| Pool roll | `Util/LootRoll` (`withPool`, `roll(..., districtPool)`, `possibleValuables(..., districtPool)`) | A container searched at a socket with `DistrictLootPool` rolls the district's themes. A missing or unknown pool leaves the container unchanged, so it is never empty. |
| Runtime hook | `Services/Map/LootService` (3 lines) | Passes the part's `DistrictLootPool` attribute into the roll. No live socket has that attribute yet. |
| Jackpot source | `Config/Jackpots` | `SealedVault` (restricted) = protected `residential`. Every other new archetype stays `legal`, so it can't give Divine. |
| Reachability fix | `Util/AuthoredWorld` `hollowmereYards` | Six Hollowmere overlay sockets (H.C5.9, H.C8.6-10) and two storehouses were built inside the retained Fish Market and Chapel. The H.D05 and H.D08 socket yards now sit beside those buildings instead (`[DEFAULT]` positions). Ids, types, access and pools are unchanged. |
| Source registry | `Config/AcquisitionSources` + `Shared/Util/AcquisitionKeys` | The 80 special sources with stable ids, nine families (including Trail and Craft, which have no candidate rows yet), owners, trigger status, and the receipt key and Kind format. |
| Tests | `tests/Loot047.spec.luau` (16 tests) | Covers sockets, pools, archetypes, seeded distributions and the registry (details below). |

No save change, no new remote, no new feature flag. Nothing changes live expedition behavior except the six moved Hollowmere sockets. The new archetypes, pools and sources are only used once a socket or grant names them, and Chapters C to F add those.

## B02 socket reconciliation (summary; numbers from SOCKETS.md)

- **Live: 707** = Hollowmere 135 retained layout + 77 authored, Silverport 150, Moonspire 165, Astral Dominion 180. Each is enumerated from the real builders, not from counts.
- **630 inherited planning ids:** 572 are **MAPPED_ID** (same `SocketId`; district, access and pool checked) and 58 are **MAPPED_ALIAS** (the 0.45 founder-authorized alias; the retained building's break-in access, loot table and position govern).
- **970 new planning ids (GDE.Socket.\*):**
  - 3 are **MAPPED_SEMANTIC**. Blackstone Manor's retained site 6, the "Sealed Wine Vault" (restricted: permit or crime flow), is the legacy **Manor Vault** (break-in, crime flow, same district, same role). `GDE.Socket.H.D10.06/.12/.18` map to `H.LegacySocket.104/105/106` (Safe, Safe, JewelCase), which had no other planning identity. The legacy loot table is kept, with no pool swap.
  - 967 are **PLANNED**, owner **D** (physical anchor), each with its runtime archetype and district pool. Two retained sites have a retained host building where D places the anchors instead of a new shell: H.D07.6 is The Crypt, and H.D04.6 is the Mill Basement.
- **74 RUNTIME_ONLY:** retained Hollowmere containers that no planning id names. They are kept as they are, with their district by nearest overlay center.
- **The 40 retained sites** (GDE-C06 removal crosswalk) each keep 4 sealed-vault sockets on their district Rare pool. All 160 are present, with no cache roll and no extra grant.
- **Rejected:** semantic bindings of public planning sockets to retained break-in containers (for example Bread Oven to Bakery). The access would be wrong: a public socket would become a crime container. The IdCrosswalk is not extended. Its `socket` kind is reserved for the 58 catalog aliases (ConfigCheck and Integration045), so the semantic bindings stay planning-level and D adds the runtime identity when it activates them.

## Pools: the candidate model mapped onto the runtime model

The 120 candidate pools are lists of Chapter C items: 611 distinct `GDE.Equipment/Valuable/Material/Flex/Furniture/Utility` ids, none of which exist yet. Following "do not invent items", a pool rolls through the existing runtime model:

- **Archetype** (from the socket's container type): rolls 1, search 3 s / 5 s, tiers T1 (shifted to the region tier by `LootRoll.forRegion`), rarity (sealed vault starts at Uncommon), extras. The extras are a small Gear / Lockpick / Blueprint / scroll / draught / TreasureMap chance, all `[DEFAULT]`.
- **Pool**: the district's 1-2 existing valuable themes plus the kind theme (Trade +Market, Work +Living, Rare +Treasure), with the kind's candidate empty chance (Trade 12 %, Work 15 %, Rare 22 %).
- **Preserved:** every existing container and its tables (all nonempty pools, the tier-shift cross-tier exceptions such as Safe/Lectern T3 and the FA-0.47-01 ResearchTome bands; `TomeLoot047` and `Completeness046` still pass). The new archetypes carry no ResearchTome extra.
- **Explicit empty outcomes** are the candidate kind empties only. No pool or archetype is empty by accident: a test checks that each pool rolls valuables of exactly its region's tier and nothing above it.
- **Open seam C:** when C creates the items, it adds them to the pools as `extras` (`{ id = ..., chance = ... }`) or `dropPool`s at the candidate weights. Every entry is in `POOLS.csv` (`candidate_item_ids`, `entries_pending_C`). The 40 Rare-pool `Flex` Mythical/Divine entries ("authorized special cache during local anomaly if Divine") are left to the existing FD46-02 jackpot rates until C/E define the anomaly source.

## Special-acquisition source registry (interface for C to F)

`Config/AcquisitionSources` holds the 80 candidate rows: `id` (bible id kept verbatim), `family`, `item`, `district`, `site`, `trigger`, `socket`, `chance`, `price`, `conditions`, `status` and `owner`.

| Family | Bible source kind | Trigger names | Owner | Rows |
|---|---|---|---|---|
| Cache | authorized_cache | a site special container, overlaid on its counted socket | D | 24 |
| Secret | puzzle_cache | a secret (catalog / D Secrets) | D | 11 |
| Gather | work_or_gather | a site work / gather interaction | D | 26 |
| Commission | commission | a quest (catalog / D Quests) | D | 9 |
| Vendor | vendor | an NPC vendor stock (legal, atomic payment) | C | 6 |
| Event | event_roll | a world event variant `EVn:<region>` | E | 3 (1 bound: `EV1:H`, Bramble Squall) |
| Boss | boss_challenge | a boss encounter | E | 1 |
| Trail | (none yet) | a B05 treasure trail | B | 0 |
| Craft | (none yet) | a `Config/Crafting` recipe | F | 0 |

**Receipt keys** (`Shared/Util/AcquisitionKeys.forSource`) follow the `ReceiptLedger` key rules:
- A deterministic source (chance 1) is claimed once per character, with key `acq:<sourceId>` and Kind `Acquisition`.
- A rolled source (chance below 1) is claimed once per committed eligible instance, with key `acqroll:<sourceId>:<instanceId>` and Kind `AcquisitionRoll`. The roll is resolved once per instance, with no retry roll, and there is no key without a server instance id.

Grants go through `ReceiptService:Claim` + `InventoryService:Deliver`. A Cache source is an overlay on its counted socket and never adds a socket or a fallback generic grant. Of the 35 overlay sockets, one is already live: `GDE.Socket.H.D10.06` is `H.LegacySocket.104` (PortraitOfTheEmptyChair).

## [DEFAULT] decisions (0.47 autonomous design)

- The themes, extras and rarity of the six archetypes. Their search time, rolls, empty chance and refill time are candidate values.
- The 40 district theme lists and the three kind themes.
- `SealedVault` = jackpot source `residential` (restricted like Lockbox; vault rates stay with the five secure stores).
- The route cache is runtime access `public`; its route / event condition belongs to the route (B01) or event (E).
- `hollowmereYards`: H.D05 at (340, 0, -176) and H.D08 at (190, 0, -178).
- The Manor Vault semantic binding (3 sockets).
- The receipt key prefixes `acq:` / `acqroll:` and Kinds `Acquisition` / `AcquisitionRoll`.

## Open seams

| Seam | Owner |
|---|---|
| 967 PLANNED sockets need physical anchors: a part tagged `Container` with `SocketId`, `ContainerType`, `AuthoredLootAccess`, `DistrictLootPool`, `RefillSeconds`, `RegionTier`, `DistrictId`, from `LootTables.SocketArchetypes`. Restricted / guarded sockets go behind a locked building with a Door. Put them behind a flag when they go live. | D |
| Add a runtime alias identity for the 3 semantic Manor Vault bindings when GDE socket ids become runtime ids. Do not reuse the IdCrosswalk `socket` kind. | D |
| 611 candidate pool items + 80 source items (all `GDE.*`) | C |
| Rare-pool Flex Mythical/Divine "local anomaly" special cache | C / E |
| Pending triggers: 24 Cache, 11 Secret, 26 Gather and 9 Commission (D), 6 Vendor (C), 2 Event and 1 Boss (E) | D / C / E |
| The `AcquisitionRoll` receipt family needs its own `ReceiptLedger` budget and short retention when the first per-instance roll is wired (today it falls under the default 500 / 90 d) | E |
| Trail and Craft sources register in `AcquisitionSources` | B05 / F |
| Final acquisition reachability gate | H |

## Tests (`tests/Loot047.spec.luau`)

- **Live sockets.** There are 707 (212/150/165/180), with unique ids and aliases. All 630 catalog sockets are live. Every `ContainerType` is in `LootTables` and rolls its own region's loot. Access is valid and enforced by placement: legacy sockets are in a `MapBuildings` building with a door, guarded / restricted sockets are in a locked room with a Door, and open sockets are not. The access-to-type pairing matches `AuthoredWorld.containerTypes`. Refill times are set. Every authored pool resolves to the region catalog pool and a registered local item. Every socket is reachable: inside the playable map or its district cell, and no socket or storehouse sits inside a retained building's footprint.
- **Pools.** 120 = 40 districts x 3 kinds. Themes are real. Each pool rolls exactly its region tier (tiers 1-4 covered) and nothing above it. The six archetypes map with valid access and their pool's empty chance. Jackpot sources are as listed above. Rates are sane (one roll, empty 10-25 %, extras at most 15 %). An unknown pool is a no-op. Two seeded runs check the distributions: North Vault sealed vault (6000 searches: empty about 22 %, over 95 % tier 3, no Common) and Exchange Quay trade chest (tier 2 only).
- **Registry.** 80 sources with stable ids, known families, owners and districts, and socket ids that match the district. Every receipt key is valid (`ReceiptLedger.validKey`) and has the right scope. A bound trigger resolves at runtime and a pending one does not (exactly 1 bound). Items are C candidates that collide with no runtime id.

## Studio test script (parent session)

Hollowmere uses the Workspace attributes `PlaceKind = "Map"` and `MapId = "Map1"`. Press Play, then:

1. **Moved sockets are reachable.** From a Server `execute_luau`, for each `CollectionService:GetTagged("Container")` whose `SocketId` matches `^H%.C[58]%.`, print the `SocketId` and `Position`. Expect H.C5.\* around x 308-333 / z -155..-103 and H.C8.\* around x 158-178 / z -157..-111. None should be inside the Fish Market (x 267-281, z -138..-118) or the Chapel (x 107-129, z -155..-121). Teleport the player next to `H.C8.1`: set `MoveGuardReset` to the new root Position, as CLAUDE.md describes. Search it through `ServerStorage.DebugPromptTrigger:Fire(prompt, player)` and expect a LootFound / Remaining change.
2. **The district pool hook rolls through the real LootService.** From a Server `execute_luau`, create an anchored `Part` near the player. Set its attributes *before* tagging: `ContainerType = "SealedVault"`, `DistrictLootPool = "GDE.Pool.H.D10.Rare"`, `AuthoredLootAccess = "public"` (test only, so a Ghost may search), `RefillSeconds = 600`, `RegionTier = 1`, `DistrictId = "H.D10"`. Parent it to `workspace`, then `CollectionService:AddTag(part, "Container")`. Read `part:GetAttribute("Remaining")` / `TopRarity`: over several fresh parts some are 0 (about 22 % empty) and the others Uncommon or better. Trigger its prompt with `DebugPromptTrigger` and check that the found valuables have themes Living / Treasure / Jackpot. Destroy the part afterwards.
3. **Unknown pool fallback.** Repeat step 2 with `DistrictLootPool = "GDE.Pool.Nope.Rare"`. The part must still roll as a plain SealedVault, with no warning and no error in Output.
4. **No regression.** A normal Hollowmere run (break in, search the Manor Vault Safe `H.LegacySocket.104`) behaves as before; no Output errors.
5. Remove the Workspace attributes afterwards.

## Re-generating

```
rojo sourcemap default.project.json -o sourcemap.json
lune run tools/audit/sockets047 <scratch>/runtime.json
python -I tools/audit/sockets047.py --bible <bible root> --runtime <scratch>/runtime.json --repo .
```
