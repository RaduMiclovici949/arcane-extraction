# 0.47 B01 — Extraction route profiles and expedition modifiers (ROUTES)

Chapter: `0.47B_Expeditions_Loot_and_Extraction`, B01 (REUSE_EXTEND).
Bible data: `Data/Extraction_Route_Profiles_16.json`, `Data/Expedition_Modifiers_16.json`.
Flags (both `default = false`, both in the Studio `Gameplay` profile): `ExtractionRoutes`, `ExpeditionModifiers` (Config/Features Version 21).
Tests: `tests/Routes047.spec.luau`. No save change, no new remote.

## 1. Route profiles

| Piece | File |
|---|---|
| Profiles (data) | `src/shared/Config/ExtractionRoutes.luau` |
| Decisions (pure) | `src/server/Util/RouteRules.luau` (`canBegin`, `shouldCancel`, `clueKnown`, `fallbackFor`, `signState`, `validate`) |
| Runtime | `src/server/Services/Map/ExtractionService.luau` (only with `ExtractionRoutes` on) |

Bible id → runtime (every region R ∈ H/S/M/A; gate ids are the catalog Waygates in `content/0.4.2/catalog/regions.json`, Hollowmere G1/G5/G6 also in `Config/Layouts/Hollowmere`):

| Bible id | Type | Gate | Runtime behaviour |
|---|---|---|---|
| GDE.Extraction.R.1 | standard | R.G1 | unchanged (permanent gate, inherited rules) |
| GDE.Extraction.R.2 | conditional | R.G6 | channel begins only while the gate's inherited live window has it `Open == true` (catalog event signal + lane clearance through `ExtractionService:EventWindow`, or the legacy H.G6 `OpenEvery 360 / OpenFor 120` cadence). A gate with no window is closed. |
| GDE.Extraction.R.3 | secret_route | R.G7 | the same window **and** the route clue: `RouteRules.clueKnown(data.Progress, clue)` = Atlas discovery, revealed secret puzzle, or the puzzle's first stage solved (the in-run clue at the site). No bypass. |
| GDE.Extraction.R.4 | emergency_recovery | R.G5 | permanent gate marked "PUBLIC RECOVERY ROUTE" (sign + `RouteProfile` attribute); eligibility unchanged |

All four: fallback = R.G1, channel = the inherited 8 s (`Config/Expedition.ExtractionSeconds`; a test keeps them equal), same `RaidService:Extract(player, gateId)` settlement.

Fallback: conditional / secret / recovery gates get a `RouteSign` billboard above the channel (all players see it). Closed → "CLOSED · USE <fallback name>"; open → "EVENT ROUTE OPEN" / "HIDDEN ROUTE OPEN · CLUE NEEDED". A refused begin (closed or no clue) and a window that closes mid-channel both Notify the player with the nearest permanent gate. Attributes on the channel part: `RouteProfile`, `RouteId`, `RouteFallback`.

Preserved: in-run, not downed, not already channeling, damage / own accepted cast / status interrupt / distance / death cancels, a window closing mid-channel cancels ("the channel closed"). No teleport, no new gate part (the test scans ExtractionService for `PivotTo` / `AddTag`).

Secret clues `[DEFAULT] (0.47 autonomous design)`: H.X4 (Dusk Cemetery, same district as H.G7), M.X4 (same district as M.G7), S.X5 (Dry Dock, neighbour of S.D08), A.X4 (Crown Archive, neighbour of A.D08). Test: every clue is a catalog secret of the region in the gate's district or a neighbour.

## 2. Expedition modifiers

| Piece | File |
|---|---|
| Modifiers (data, effect numbers) | `src/shared/Config/ExpeditionModifiers.luau` |
| Schedule + once-ledger (pure) | `src/shared/Util/ModifierRules.luau` |
| Owner of the active modifier | `src/server/Services/Map/ExpeditionModifierService.luau` (new, Map) |
| Before-entry announcement | `QueueService` (Tavern / Neighborhood) publishes Workspace `ExpeditionModifier_<mapId>` (id, `""` = none) and `ExpeditionModifierEndsAt_<mapId>`; `client/Util/MapBoardWindow` shows it on the map's row and in the deploy preview |
| Owner APIs added | `WorldService:SetWeatherOverride(id?, endsAt?)`, `AIService:SetPost(model, position)` |

Schedule: windows of 900 s (`WindowSeconds` = bible duration). `ModifierRules.at(region, Clock.now())` hashes `"<region>:<window>"` into 6 slots: slots 1–4 = the region's four modifiers, 5–6 quiet `[DEFAULT]`. Same answer on the hub and the map server with no messaging (Studio `DebugTimeOffset` moves both). At most one per region (`ConcurrencyCap = 1`); windows never overlap. Announced before entry (board), at start and end (in-run players), and to each arriving player (`DataService:OnLoaded` + 3 s).

| Bible id | Kind | Runtime effect (reused system) |
|---|---|---|
| GDE.Modifier.R.1 | Anomaly Watch | weather window via `WorldService:SetWeatherOverride` (H Rain "Floodline Surge", S Thunderstorm "Saltglass Squall", M Fog "Rime Meridian", A Aurora "Astral Shear"; real `Config/World` ids, visibility only); 3 telegraphed hazard pads (warning 3 s / hot 3 s / 12 s cycle, 8 damage via `CombatService:ApplyDamage`, like event hazards) and 4 lawful resource nodes (15 run gold, first valid gather) in the anomaly district; **one rare cache attempt per player per run** (guard `ModifierRules.cacheKey(run.Id)`; `LootRoll.roll("BuriedTreasure", …, "<R>.P4", tier)` → `InventoryService:CreateIntoBag`, overflow → `ReservedDropService:Drop`, `LootFound`). No route is closed. |
| GDE.Modifier.R.2 | Heightened Watch | one extra lawful `ConstableT<tier>` (`AIService:Spawn(..., { lawful = true })`) per patrol route, walking the bound anchors of two catalog NPC routes (H.N17/H.N20, S.N18/S.N08, M.N11/M.N17, A.N01/A.N18 `.route.break`); legacy layout without anchors → a stretch of townsfolk waypoints. Constables chase Red players only (inherited `isPrey`), so crimes stay crimes and Ghost legal work stays open. A missing patroller (90 s lifetime or defeated) returns after 30 s; all leave at window end. |
| GDE.Modifier.R.3 | Roaming Infestation | one elite (`AIService:Spawn(type, pos, { elite = true })`) per affected habitat (catalog ambush + pressure enemies R.E1 / R.E3 → `Bandit` / `BanditBrute` via `AuthoredWorld.enemyTypes`; legacy Hollowmere camp spawn of the same type when the authored one is absent); roams (`SetPost`) within 45 studs; legal hunt; reward = its normal verified kill drops (`AuthoredEnemyId` copied so drops follow the habitat pool); never respawned in the window, removed at its end (no idle farming). Normal routes unchanged. |
| GDE.Modifier.R.4 | Recovery Shift | the district (H.D04, S.D02, M.D04, A.D05) gets a "DAMAGED: <name> · REPAIR WORK OPEN" sign, 4 repair fixtures (3 s hold, 25 run gold each, 2 per player per window) and 2 salvage nodes (lawful gathering). No PvP / crime change. |

Run gold is the existing carried gold: secured by extracting, lost on death. Police never take modifier rewards. Everything placed lives in Workspace folder `ExpeditionModifier` and is destroyed when the window ends.

## 3. [DEFAULT] (0.47 autonomous design)

Secret clue ids (above); 6 schedule slots with 2 quiet; anomaly weather / district per region; hazard numbers (3 pads, 12/3/3 s, 8 dmg, radius 6); 4 nodes × 15 gold; rare cache = `BuriedTreasure` + region P4 pool, 2 s hold; patrol routes per region, 1 constable per route, 30 s respawn, 8 stud arrival, 40 s leg timeout; habitats R.E1 + R.E3, roam radius 45 / every 20 s; recovery districts, 4 fixtures × 25 gold, 2 repairs per player, 2 salvage nodes. All in `Config/ExpeditionModifiers` / `Config/ExtractionRoutes`.

## 4. Open seams

- **C (items/sources):** the rare cache and nodes use existing containers / run gold; a dedicated anomaly reward source id and receipt family belong to C/F if wanted.
- **D/E (world/anchors):** hazards, nodes, fixtures and roamers are placed at district route anchors; Hollowmere without anchors falls back to townsfolk waypoints / legacy spawns. Hand-placed physical sites (and real "damaged" art for Recovery Shift) are D/E.
- **D (Watch):** patrol constables count toward ConstableService's `MAX_ALIVE` 4 (alarm response then sends fewer). Dedicated patrol actors would be a D Watch extension.
- **LivingWorld off:** WorldService does not run its weather loop, so the Anomaly weather window only shows with `LivingWorld` on (it is on in the Gameplay profile).
- **H:** multi-client proof (two players, one cache each; Red vs Ghost against patrols), published-server schedule agreement between hub and map.
- Region maps S/M/A need their region flags + AuthoredWorld for their gates (inherited).

## 5. Studio test script (parent session)

Setup in Edit mode: Workspace attributes `FeatureProfile = "Gameplay"` (or `Feature_ExtractionRoutes = true`, `Feature_ExpeditionModifiers = true`, `Feature_AuthoredWorld = true`, `Feature_LivingWorld = true`), `PlaceKind = "Map"`, `MapId = "Map1"`. Remove them afterwards.

Routes:
1. Play. Server `execute_luau`: list channels — `for _, p in CollectionService:GetTagged("Channel") do print(p:GetAttribute("GateId"), p:GetAttribute("RouteProfile"), p:GetAttribute("Open")) end`. Expect H.G1 (no profile), H.G5 `emergency_recovery`, H.G6 `conditional`, H.G7 `secret_route`, each with a `RouteSign` child part.
2. Normal route: move the player to H.G1 (set `MoveGuardReset`), `DebugPromptTrigger:Fire(<H.G1 prompt>, player)`; expect `ExtractEndsAt` set and extraction after 8 s.
3. Closed conditional: with H.G6 `Open == false`, fire its prompt → nothing begins (prompt disabled; sign "CLOSED · USE NORTH GATE"). Wait for the legacy 360 s cadence to open it (announced "The Old Oak Shrine is open for 2 minutes!") or start the EV8 field event with `ServerStorage.DebugStartEvent`, then begin → channel runs. Begin a channel ~5 s before the 120 s window closes and confirm the cancel ("the channel closed") plus the "Nearest permanent gate: North Gate" notify.
4. Secret route: open H.G7's window (`DebugStartEvent` for EV14 Hollowmere), fire its prompt without the clue → Notify "needs its clue", no `ExtractEndsAt`. Give the clue through the real puzzle (solve H.X4 stage 1 via its `SecretPuzzleControl` prompts) and retry → channel begins.
5. Damage during any profile's channel → "you took damage" cancel (inherited).

Modifiers:
6. Find a window of each kind: Server `execute_luau` with `require(ReplicatedStorage.Shared.Util.ModifierRules).at("H", os.time() + k * 900)` for k = 0..20; set Workspace `DebugTimeOffset = k * 900` for the kind you want. Within ~1 s: Workspace `ExpeditionModifier` = the id, a Notify to in-run players.
7. Anomaly: `Workspace.Weather` shows the override; folder `ExpeditionModifier` holds 3 `AnomalyHazard`, 4 `ResourceNode`, 1 `AnomalyCache`. Trigger the cache twice via `DebugPromptTrigger` → first: loot (LootFound), second: "already tried".
8. Heightened Watch: 2 models with attribute `ModifierPatrol`, walking; a Ghost is ignored, a Red player is chased.
9. Roaming: models with `ModifierElite`, `EnemyRank` one higher; kill one as a Ghost hunter → drops; none respawns.
10. Recovery: `DamagedFixture` ×4; repair 3 → third refused ("share of repairs"); `CarriedGold` +50.
11. Tavern: `PlaceKind = "Tavern"`, open the map board: the Hollowmere row shows "<name>: <condition> · N min left" when `ExpeditionModifier_Map1` is set.
