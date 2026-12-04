# 0.47 E01: enemies (behavior families, rare variants, Bestiary)

Lane E01 of Chapter E. Branch `feature/0.47E-enemies`. Flag **`Enemies047`** (default off, in the Gameplay profile).
Bible: `Chapters/0.47E_Bosses_Enemies_and_World_Events/Data/Encounters_80.json` (32 `kind = "enemy"` rows without a
`source_definition` = GDE.Enemy.01-32), `Elite_Profiles_4.json`, `Bestiary_80.json`.

## 1. What was built

| Piece | File | Role |
|---|---|---|
| Enemy data (generated) | `src/shared/Config/Enemies047.luau` ← `tools/audit/enemies047.py` (+ `enemies047_tail.luau.in`) | 32 enemies with bible name, lore, attack, counter, signature, `stats_candidate`, `rare_variants`, habitat, `reward_pool`; per-enemy attack shape (`pattern`); family, elite and patrol numbers |
| Enemy types | `src/shared/Config/Guards.luau` | one `Config/Guards` type per bible id (`GDE.Enemy.NN`), `enemy047 = true`, `family` |
| Pure rules | `src/server/Util/EnemyFamilies.luau` | state, route + patrol (3 anchors, 2 s dwell), leash, contribution ledger (reset / commit), elite roll + modifiers, pattern resolve, damage factor, pack turn + separation, habitat spawn point, config validate |
| Family handlers | `src/server/Enemies/Families.luau` | `Families.Handlers.<family>` (6 distinct handlers), tell / strikes / recovery, hunter tracking, Resonant pulse, Warded shield, hidden ambusher, pack, patrol / investigate / return / full reset |
| Runtime host | `src/server/Services/Map/AIService.luau` | places the habitat spawns (`workspace.Enemies047`), attaches families on spawn, delegates their tick, contribution ledger for every guard, incoming damage modifier, district-pool drops, `OnDefeated` / `OnObserved` |
| Client tells | `src/client/Controllers/Map/EnemyIntentController.luau` | `EnemyTelegraph` kind `"Pattern"`: shapes via `Util/ShapeFx` (same `SpellPatterns` geometry the server hits with), safe areas green, decoys faint, a label |
| States | `src/shared/Config/EnemyBehavior.luau` | `Patrol` (".." pill) and `Recover` ("*" diamond, "Exposed") |
| Bestiary data (generated) | `src/shared/Config/Bestiary047.luau` | the 80 journal entries: lore, habitat, tell, counter notes; **no combat stats** |
| Grimoire | `Config/Grimoire.luau` (Bestiary **v2, 87**), `Util/GrimoireDetails.luau`, `GrimoireService.luau` | entries, journal pages, observed / verified-contribution unlocks, boss seam API |
| Tests | `tests/Enemies047.spec.luau` (24) | see §7 |

## 2. Behavior families (one handler each)

Every attack: the enemy stops and faces its target, the shaped tell is drawn for `telegraph_seconds` (bible 0.85 s),
strikes land at `windup + at` only on players this enemy may attack (AIService `isPrey`: Red players, or a Ghost who
provoked this legal-hunt creature; police / other Ghosts are never hit), each player capped at 2x base damage per attack,
then **Recover** (`AIState = "Recover"`, label "Exposed", damage taken x1.5) = the counter window.

| Family (n) | Handler | Tell / attack | Counter window |
|---|---|---|---|
| caster (10) | kiting band (`EnemyTactics.rangedMove`, strafe), casts only with line of sight | per-enemy pattern (crescent, channel, waves, symbol + 1 of 3, rotating beam with green safe wedge, rings, stamps, pools, polygon) | recovery after the last strike; `sight` strikes miss behind cover; Petition Echo interruptible |
| guardian (8) | holds its post (never > 14 studs from it), turns its shielded front (0.6x damage from the front 120°) | rows / lanes with random **unmarked safe row**, thrust strip, slam square, charge, tethers, 3-bolt volley, moving barriers, beam | step behind / to the side (full damage), recovery (1.5x; Diecast / Horizon longer) |
| skirmisher (4) | closes in, strikes one lane / circle, then **falls back 14 studs while exposed** | gear lane, soot circle leap, frost line + vial, replica arc | hit while it retreats ("climbing", landing); Soot Wisp / Pilferer interruptible |
| ambusher (4) | **hidden** (faint body, no name or boards) at a route anchor until an eligible target is within 12 studs (or it is hit); relocates to the next anchor on reset | front arc snap, root-trail lash, roll + brine burst, marked dash with two non-damaging decoy silhouettes | behind the hinge / off the trail; recovery |
| hunter (4) | **tracking line** follows the target (`Tracking` attribute, marker refreshed every 0.3 s) for `track` s, locks, then lunges along it (dash) | paper dash + thrown blade, two short dashes, stair charge, vine lash (no move) | sidestep after the lock; braking recovery |
| pack (2) | 3 members per spawn; **one attacks at a time** (pack token, same order for all), the rest circle at 11 studs; a member with no mate within 16 studs bites at 0.75x ("Alone"); hitting one provokes the whole pack | howl + echo circle (Packrunner, interruptible), swarm arrow + two cones (Folio, sight) | interrupt the howl, separate a member, recovery |

Interruptible = the bible counter says "interrupt": a hit taking >= the family's `interruptPct` of max health during the
tell cancels the pending strikes ("Interrupted!") and starts the recovery.

## 3. Bible id -> runtime

All 32 keep their bible id as `Config/Guards` type, `EnemyType` / `AuthoredEnemyId` attribute and Bestiary key
`Enemy:<id>`. Numbers = bible `stats_candidate` (H 95 hp / 10 dmg, S 150 / 14, M 230 / 19, A 340 / 25; telegraph 0.85,
cooldown 3.2, leash 34). Shapes per id: `Config/Enemies047` `pattern` (generator table `PATTERNS`).

| Region | Ids (family) | Habitat placement |
|---|---|---|
| H | 01 guardian, 02 skirmisher, 03 ambusher, 04 skirmisher, 05 caster, 06 ambusher, 07 pack, 08 guardian | built D03 site `GDE.Site.H.Dxx.6` (all 8 explored) |
| S | 09 hunter, 10 caster, 11 ambusher, 12 guardian, 13 hunter, 14 caster, 15 guardian, 16 caster | S.D01 / S.D10 sites; others district center + (-45, 0, -45) |
| M | 17 caster, 18 pack, 19 skirmisher, 20 hunter, 21 caster, 22 guardian, 23 guardian, 24 caster | M.D01 / M.D03 sites; others district fallback |
| A | 25 guardian, 26 caster, 27 hunter, 28 ambusher, 29 caster, 30 caster, 31 guardian, 32 skirmisher | A.D01 site; others district fallback |

Spawning: `AIService` builds one `EnemySpawn` part per enemy of the map's region in `workspace.Enemies047` (named the
bible id) when `Enemies047` is on and the authored region is built (`AuthoredWorld` + region flag). Post = 21 studs
outside a built site's door (`Exploration047` on), else the district fallback. The existing `runSpawnPoint` gives
individual respawn (120 s, no player within 60 studs), the tell/counter board over the enemy, night rules.

Patrol: three route anchors 9 studs around the post (random rotation per spawn), walked with `Enemies/Navigator`
(pathfinding), 2 s dwell. Noise (`AIService:Hear`) -> Investigate. Leash: a target beyond 34 studs of the post (or the
enemy 40 studs out) -> **Return** ("Leash", ignores players, Navigator home) -> **full reset** on arrival: full health,
provokers and target cleared, Warded shield closed, ambusher re-hidden at the next anchor, **uncommitted contribution
cleared** (`EnemyFamilies.reset`; settled claims are never touched). Quiet server: every family fights one player; a lone
pack member keeps its turn.

Drops: `LootRoll.roll("SupplyCrate" | "HouseChest" for a rare variant, ..., tier, enemy.pool)` = the existing district
pool path (`LootTables.DistrictPools[GDE.Pool.<district>.Trade]`, C01 bound items); killer only, Red or legal Ghost hunter,
overflow -> `ReservedDropService`. No new roll path.

## 4. Rare variants (Elite_Profiles_4)

Rolled once per spawn, 8 % [DEFAULT], one of the enemy's own `rare_variants` (guardians: Warded / Resonant; all others:
Roving / Ancient). Model attribute `EliteProfile`, name "<Profile> <Name>", a colored `Highlight` and a board with the
bible telegraph + counter.

| Profile | Bible modifier | Runtime mechanic | Counter |
|---|---|---|---|
| Warded | hp +15 % | shield closed (fill visible, `Shielded = true`): damage x0.25; opens 4 s after each telegraphed attack ("Shield open!") | dodge the tell, hit during recovery / open window |
| Roving | ground speed +10 % | its three route anchors turn 60° after each attack | hold the open lane |
| Resonant | damage +8 % | one warned 10-stud halo pulse every 8 s while fighting (1 s tell, 0.6x damage) | leave the halo |
| Ancient | hp +20 % | aged stone look; windup x1.4, damage x1.2, recovery x2 | sidestep, exploit the long recovery |

## 5. Bestiary (Bestiary_80)

`Config/Bestiary047`: 80 entries (32 catalog enemies H.E1..A.E8, 32 new, 8 catalog bosses H.B1..A.B2, 8 new bosses),
fields id / subject / key / kind / name / lore / habitat / district / tell / counter / live only (test rejects any other
field: no stats). Grimoire Bestiary chapter **v2, size 87** (= 23 legacy Guards types + 32 new types + 32 catalog
journal keys). Unlock (`GrimoireService`): **Discovered** when you damage one or are within 45 studs when it starts an
attack (`AIService:OnObserved`); **Catalogued** for every player whose own damage landed on a defeated one
(`AIService:OnDefeated`, contribution ledger) and the killer. Page (`GrimoireDetails`): Unknown = habitat; Discovered = +
lore + tell, counter locked; Catalogued = full counter notes. Never health / damage.

## 6. [DEFAULT] (0.47 autonomous design)

Attack shapes per enemy; family movement / sight / range / recovery / interrupt %; guardian front 0.6x + guard radius 14;
skirmisher retreat 14; ambusher reveal 12; pack size 3, separation 16, alone 0.75x, circle 11; hunter marker step 0.3 s;
Exposed 1.5x; per-attack cap 2x; elite chance 8 %; Warded 0.25x / open 4 s; Resonant pulse radius 10, 1 s, 0.6x;
Ancient windup x1.4 / damage x1.2 / recovery x2; Roving turn 60°; route radius 9; leash slack 6; habitat: 12 studs
outside a site door, district fallback (-45, 0, -45); observe radius 45; rare variant drops roll `HouseChest`.

## 7. Tests (`tests/Enemies047.spec.luau`, 24)

Ids / family counts / Guards types with bible numbers / config valid; six handler bodies pairwise different and
AIService delegates; per-family mechanic data; every enemy over 6 seeds: strikes valid, a never-struck spot within 16
studs, marked safe areas safe from their wave, recovery > 0, exposed > 1; bible counter "interrupt" <=> interruptible,
"cover" => sight; frontal arc; client draws Pattern; habitat post (outside the site footprint / district center); pool
exists and `LootRoll` yields pool items; elites (modifiers, roll rate, listed only, forced only if listed, Warded /
Ancient mechanics); patrol dwell exactly 2 s and the 1->2->3->1 cycle; leash; ledger reset keeps settled, commit once;
pack token (solo, dead skipped); Bestiary 80 / no stats / live set = chapter entries (v2) / pages lock counter notes;
GrimoireService hooks + boss seam; flag off + Gameplay profile; dynamic string keys.

## 8. Open seams

| Seam | Owner |
|---|---|
| 16 boss Bestiary entries are data-only (`live = false`): the bosses lane calls `GrimoireService:BestiaryObserved(player, "<boss id>")` / `:BestiaryVerified(player, "<boss id>")`, flips `live` (generator: `live = kind == "enemy"`) and bumps Bestiary to v3 (size 103) | E02 (bosses lane) / parent at merge |
| D02 finale branches naming `GDE.Enemy.*` (27 incl. bosses): rerun `tools/audit/quests047.py` so `encounter_type` maps `GDE.Enemy.NN` -> the Guards type of the same id (today it only reads catalog mechanics) | D / parent |
| 19 habitats outside the D03 explored batch use the district-center fallback; Hollowmere fallback positions are only used with `Exploration047` off (all 8 H habitats are explored sites) | D (next batch) / H |
| 32 Wildlife_32 NPCs (D seam) not built here | E / F |
| Studio benchmark of this lane (script §9), multi-client pack / contribution | parent / H |
| Numbers (shapes, factors, elite chance) | 0.65 calibration |

## 9. Studio test script (parent)

Setup (Edit mode, Workspace attributes): `PlaceKind = "Map"`, `MapId = "Map1"`, `Feature_AuthoredWorld = true`,
`Feature_Exploration047 = true`, `Feature_Enemies047 = true`. Optional `Enemy047Elite = "GDE.Elite.Warded"` (forces that
variant where listed; Studio only). For the S hunters: `MapId = "Silverport"`, `Feature_RegionSilverport = true`.
Remove the attributes afterwards.

1. **Spawn.** Play. Server `execute_luau`:
   `for _, p in workspace.Enemies047:GetChildren() do print(p.Name, p:GetAttribute("Family"), p.Position) end` (8 parts in
   Map1) and `for _, m in workspace:GetChildren() do if m:GetAttribute("Family") then print(m:GetAttribute("EnemyType"), m:GetAttribute("AIState"), m:GetAttribute("EliteProfile"), m:GetAttribute("Hidden")) end end`
   (3 for GDE.Enemy.07 pack; 03 / 06 `Hidden = true`, state Idle).
2. **Patrol.** Sample a guardian's root position every 0.5 s for 15 s: three points ~9 studs from its part, `AIState =
   "Patrol"`, ~2 s stops.
3. **Fight one of each family** (Ghost = legal hunt): Server `ServerStorage.DebugSetLoadout:Fire(player, {"Fireball"})`;
   move the player 15 studs from the enemy (root CFrame + `player:SetAttribute("MoveGuardReset", <pos>)`); Client
   `ReplicatedStorage.Remotes.RequestCast:FireServer(1, <enemy root position>, 1)`. Listen on the client to
   `EnemyTelegraph` (expect `kind = "Pattern"` with `frame`, `strikes`, `safe` for 01 / 25 / 21). Expect `AIState`
   Telegraph -> Recover ("Exposed") -> Attack/Chase. Standing in a marked shape costs health; standing in the green /
   unmarked lane does not. During Recover the same spell deals ~1.5x (`DamageNumber` / health delta). Guardian 01: hits
   from behind deal more than from the front. Skirmisher 02 / 04: walks away during Recover. Ambusher 03: becomes visible
   (`Hidden = false`) when hit. Pack 07: only one member shows Telegraph at a time; the others circle. Hunter 09 / 13
   (Silverport): `Tracking = true` with a moving line before the lunge. Interrupt: hit Soot Wisp 04 with a big spell
   during its tell -> "Interrupted!" and Recover.
4. **Leash + reset.** While it chases, move the player 40+ studs from its spawn part: `AIState = "Leash"`, it walks home,
   then `Health == MaxHealth`, `AIState = "Patrol"` (ambusher: Hidden again at another anchor).
5. **Rare variant.** With `Enemy047Elite = "GDE.Elite.Warded"`: 01 / 08 carry `EliteProfile`, a blue outline,
   `Shielded = true`; damage is ~0.25x until it attacks, then "Shield open!" and `Shielded = false` for 4 s.
6. **Drop + Bestiary.** Kill one (repeat 3): `LootFound` on the client (items from `GDE.Pool.H.Dxx.Trade` possible).
   Client fire `RequestGrimoire`; `GrimoireSnapshot.entries["Enemy:GDE.Enemy.01"] == true` (catalogued), and an enemy you
   only watched attack (within 45 studs, never hit) is `false` (discovered).
7. **Law.** As a Ghost who never hit it, stand in a marked shape: no damage, no target (prey rule). Police role
   (`StudioRole = "Police"`): never targeted.

## 10. OB-E-29: the 32 inherited catalog enemies (H.E1..A.E8)

Each keeps its id (`AuthoredEnemyId`, Bestiary `Enemy:<id>`), its shared `Config/Guards` type (health, damage, cooldown,
leash, speed: `AuthoredWorld.enemyTypes`), drop pool, quests and spawns. With `Enemies047` on, `AIService:Spawn(..., {
authored = id })` attaches its own binding `Enemies047.CatalogById[id]` (generated: `tools/audit/enemies047.py` `CATALOG`)
to `server/Enemies/Families`; off = the 0.46 think + text board. Tell = its bible telegraph as shapes (>= 0.85 s
`CatalogWindup`); counter = its bible counter as safe shapes / sight / interrupt / severable posts / shield side / recovery.

| Role (family) | Ids: shaped tell -> counter |
|---|---|
| ambush (ambusher, hidden until 12 studs) | H.E1 dash lane -> sidestep; S.E1 hook line + 14-stud sweep -> stay beyond reach; M.E1 gravel lane then leap circle -> cross the slope; A.E1 true-facing wedge + faint copy -> follow the true one |
| patrol (guardian) | H.E2 pennant cone; S.E2 4 lanes, green public lane; M.E2 announced zone (0.7 s to exit); A.E2 writ wedge extends, green public markers beyond |
| pressure (skirmisher) | H.E3 two-hit chain, interruptible; S.E3 alternating left / right blows; M.E3 page shows a side, the swing repeats there (switch sides); A.E3 chain ring, safe inside the loose end |
| caster (caster) | H.E4 curse circle on your spot (0.4 s late); S.E4 tide surge, green beyond the line; M.E4 mirror mark + reflected beam; A.E4 two rings, green gap markers |
| armor (guardian) | H.E5 broad slam, long exposed axle (2.6 s); S.E5 / M.E5 plate shift: guarded arc turns 180 / 90 degrees during tell + recovery (hit the uncovered side); A.E5 front locked, rear vent (flank) |
| control (caster, tether) | H.E6 hedge-post tether + Root 1 s, needs line of sight; S.E6 crate barrier, M.E6 slowing ribbon (Slow 0.5, 2 s): hit a post to sever; A.E6 three plots, two links, a mid-link valve breaks one |
| flee (new **fleer**) | H.E7 / S.E7 / M.E7 / A.E7 run from the nearest player, mark the next perch (trail / shadow / lit side / filament); a player on the green catch area when it lands = "Caught!" (exposed 3 s) |
| elite | H.E8 stamps left / right then one charge (guardian); S.E8 assay beam then circle, green dry markers (caster); M.E8 labeled overloaded circuit lane (guardian); A.E8 one unlit lane, lit lanes swept in turn (guardian) |

New family action only where none fit: `fleer`; pattern extras `tether` (posts are legal hit boxes, never killed; any hit
breaks its links: "Severed!"), `status`, `shield`, `lanes.alternate`; dash / leap now move with the strike they name
(GDE enemies unchanged). [DEFAULT] (0.47 autonomous design): role -> family, every shape / time above, CatalogWindup 0.85,
post health 10, fleer range 30 / recover 3 / flight 0.6. Tests: `tests/CatalogEnemies047E.spec.luau` (14).

**Studio script (parent).** Setup as §9 (`Feature_AuthoredWorld`, `Feature_Enemies047`, `PlaceKind = "Map"`, `MapId =
"Map1"`). 1. Server: `for _, m in workspace:GetChildren() do if m:GetAttribute("BehaviorBinding") then print(m.Name,
m:GetAttribute("BehaviorBinding"), m:GetAttribute("Family"), m:GetAttribute("EnemyType")) end end` -> 8 H.E* rows on their
0.46 types. 2. As a Red player (or a Ghost after a hit), stand 10 studs from H.E2: `EnemyTelegraph` `kind = "Pattern"`
cone, then Recover; standing outside it costs nothing. 3. H.E6 (Hedge Coven Echo): two green posts appear; a strike
through cover misses; a hit Roots 1 s. 4. Approach H.E7 (Amber Skitter): `AIState = "Flee"`, a green trail; stand on it as
it lands -> "Caught!", `AIState = "Recover"`. 5. `Feature_Enemies047 = false`: the same spawns show only the text board
and no `BehaviorBinding`. Severable posts (S/M/A.E6) need `MapId` of Silverport / Moonspire / Astral.
