# 0.48 WP03: Discovery and Grimoire (Discovery lane)

Branch `feature/0.48-discovery`. Flag `Discovery048` (Release off, Gameplay on). Owner of `Experience.Discovery` / `Experience.DiscoveryMode` (save v34, C-OWN). Bible: `Work_Packages/PX-WP03.md`, §12, §13, `Registers/Great_depth_exposure.csv`. Contracts: C-DISC, C-PROJ, C-NOTE. ED-0.48-01 (Grimoire live denominator) is an **unflagged correctness fix**.

## 1. What was built

| Piece | File | What it does |
|---|---|---|
| Feature registry (data) | `src/shared/Config/Discovery.luau` | 38 features (every §12 trigger, the executive additions, each active 0.47 family), safety / advanced / flag per row, station and client triggers, 16 plain-language terms, the 132-row GDE trace map, excluded scope. |
| Rules (pure) | `src/shared/Util/DiscoveryRules.luau` | State machine unseen → encountered → explained / dismissed → used (never backwards), hint presentation by mode + safety, struggle help, listing (advanced), request validation, load sanitising, search. |
| Live Grimoire (pure) | `src/shared/Util/GrimoireLive.luau` + `GrimoireRules.progress / due / liveEntries / isLive` | ED-0.48-01: an entry is counted and listed only when one of its acquisition sources is live under the current flags. |
| Service | `src/server/Services/Common/DiscoveryService.luau` | Owner of the record. Marks from real owner hooks, pushes first-use hints, `RequestDiscovery` (Seen / Dismiss / Mode / Reset / View), `DiscoverySnapshot`, struggle help, the map service directory (`RequestMapDirectory`). |
| Owner hooks (new, additive) | `AppraisalService:OnAppraised`, `CursedGearService:OnPurified`, `RunestoneService:OnSocketed` | Fire after the committed transaction only; used for "discover by doing". |
| Text | `src/shared/Config/Strings048/Discovery.luau` | Every player string. |
| Quest copy (pure, server) | `src/server/Util/QuestCopy.luau` | Generated for every quest id (13 board + 220 catalogue + 180 district): summary, place, tier, requirements, missing prerequisites + how to get them, steps, finish / claim, failure, spoiler-safe clue, story, state lines. `QuestSnapshot.copy` (each id once per session, Discovery048 only). |
| Primary tracker (pure) | `src/shared/Util/QuestTracker.luau` | Pin, else lowest tier, else nearest done; quest state for the giver line. |
| Map layers (pure) | `src/shared/Util/MapLayers.luau` | Categories + switches, known gates / sites (ExploreRules.discovered), nearest known gate, current district. |
| Client | `DiscoveryController` (Common), `Util/DiscoveryState`, `Util/KnowledgeView`, `QuestController`, `MapController` | Hint card / quiet line, Knowledge page (search, terms, mode, reset, lessons), quest Details rows + one primary tracker, map layers, Way out, district banner, service directory. |
| Tests | `tests/Discovery048.spec.luau` | See §4. |

## 2. ED-0.48-01: the Grimoire counts only live content (unflagged)

`GrimoireLive.need(key)` gives each entry key its requirement (`all` flags + `any` of flags; nil = always live). `GrimoireRules.progress / due` take an optional flag reader (server default: `FeatureFlags.isEnabled`; client: `GrimoireLive.fromTable(snapshot.liveFlags)`). `GrimoireService` sends `liveFlags` in `GrimoireSnapshot`, so the client lists and counts exactly what the server pays on. The Grimoire tab hides a chapter with no live entry. Paid milestones keep their permanent marker (`Grimoire_<chapter>_<pct>`), so nothing is paid twice; an unpaid milestone is judged on the current live denominator. Whole-Grimoire completion (OB-G-51 shards) keeps its every-chapter rule (not widened by the smaller Release set).

| Entry | Live when |
|---|---|
| item, Chapter A tome / scroll | its spell's flag (`ReleaseGates.itemFlag`) |
| item of a generated 0.47 part / 0.47 furniture | any flag running that part's sources (`GrimoireLive.PartFlags`) |
| regional catalogue valuable S / M / A | the region flag |
| `Enemy:` journal subject / 0.47 type / wildlife | Enemies047 (bosses: Bosses047 or Encounters; wildlife + Exploration047) + region flag |
| `Enemy:ConstableT2..T4`, night variants | region flag; LivingWorld |
| `Place:` region / secret | region flag (+ Exploration047 for 0.47 secrets) |
| `Quest:` oath, `Lore:` | Recipes047 / Quests047; Recipes047 |
| `Feat:`, `Spell:`, `Event:` | Achievements; ProgressExtras (+ the spell's flag); LivingWorld |

Gameplay: every entry is live, every 0.47 denominator unchanged (test). Release: only the 0.46 Hollowmere game counts; Feats, Spell Mastery and Event Records have no live entry and are hidden. Guide `Grimoire.Chapter` now reads the live denominator (`GuideSources`, `Config/Activities` source). `tests/Grimoire046` M9.8 cases pin the full catalogue, so they now run under the Gameplay profile (assertions unchanged; the Release047H precedent).

## 3. Requirements → evidence

Status file `status/WP03.json` (44 rows): 41 IMPLEMENTED, PX02-59 / PX02-65 DEFERRED_0.5 (district architecture, signs, silhouettes, lighting: environment art, FA-0.47-08), PX02-80 EXTERNAL (independent comprehension test). Highlights:

| Ids | Built in | Test (`tests/Discovery048`) |
|---|---|---|
| PX01-25 / 26, PX02-01..06, 08, 39..46 | Config/Discovery, DiscoveryRules, DiscoveryService, DiscoveryController, KnowledgeView | state machine; safety override; struggle help; advanced toast-only; persistence / sanitize; service harness (marks, requests, flag off); "no gating" static scan |
| PX02-07 | KnowledgeView Lessons → `RequestPrologue("Replay" / "Lessons")` | (Prologue lane owns the replay; its specs) |
| PX02-27..38, 79 | QuestCopy, QuestTracker, QuestController, QuestService (`copy`) | every quest id; tiers; prerequisites; spoiler scan; tracker |
| PX02-57, 58, 60..64, 66 | MapLayers, MapController, DiscoveryService:MapDirectory | secret-route gate hiding; site hiding; filter / nearest / district |
| PX02-77, 78 | §5 register; Config/Discovery.Terms | terms worded |

## 4. Tests and checks

`tests/Discovery048.spec.luau` (34 cases): registry wording and flags, GDE trace (132 rows, exclusions), excluded words never in Discovery text, state machine, presentation by mode / safety / advanced, struggle help, request validation, sanitising, ED-0.48-01 denominators (Gameplay = 0.47 totals for every chapter, Release smaller, Chapter A tomes, flag reality, milestone edge cases: unpaid judged on the live denominator, paid never twice, empty chapter never due, non-live entry not counted), quest copy for all 413 ids, tiers, prerequisites, spoiler safety, primary tracker, map hiding, DiscoveryService harness (load, marks, requests, help, flag off, no gating). `tests/Grimoire046` M9.8 runs under the Gameplay profile (unchanged assertions).

## 5. Overwhelm register (Bible §13; P0 safety / blocked, P1 comprehension, P2 polish)

| # | Trigger | Screen / anchor | Sev | Fix in 0.48 WP03 | Evidence |
|---|---|---|---|---|---|
| 1 | Initial spawn | Prologue forecourt (Prologue lane) | P1 | no ordinary hint during the protected tutorial; safety only (`inTutorial`) | DiscoveryService:Mark; Prologue lane |
| 2 | Tavern arrival | Tavern stations, quest board | P1 | one station hint per first use, paced (HintCooldown 8 s), tracker shows one quest | Config/Discovery.ByStation; QuestTracker |
| 3 | Large quest catalogue | Quests window, tracker, waypoint | P1 | summary first, Details for the rest, one primary + "+N more", one waypoint | QuestCopy, QuestController; tests |
| 4 | Gear and currencies | inventory / compare (Loot lane) | P1 | Gear.Upgrade, Item.* hints on first find; terms page | Config/Discovery, Terms |
| 5 | Inventory | inventory windows (Loot lane) | P2 | out of lane: only first-find hints here | Loot lane |
| 6 | Region map | full map, minimap, compass | P1 | layer switches, landmarks / Atlas known only, secret routes hidden, service directory, Way out | MapLayers, MapController; tests |
| 7 | PvP and law | crime warning, restricted zones, selling as Ghost | P0 | safety cards in every mode until read; the crime warning counts as the explanation | DiscoveryController; tests (safety) |
| 8 | Advanced systems | Ascension, Dual Lineage, mastery, collections, standing | P1 | never a card; quiet line in Full, listed only once met / "More topics"; "Don't show again" | DiscoveryRules.presentation / listed |
| 9 | Notifications | NotifyController (Ui lane) | P1 | Brief hints and banners are NoticeRules `ambient` with keys (dedup), help `info` | DiscoveryController, MapController |
| 10 | Mobile | hint card, map, knowledge | P1 | card top centre (clear of Cast / hotbar), 32 px buttons on touch, plain buttons (no key binds) | DiscoveryController |
| 11 | Return | (Recovery / Guide lanes) | P2 | states persist; nothing re-explains a read topic | DiscoveryRules.sanitize |
| 12 | Repeated failure | extraction falls / arrests | P1 | one optional help offer after 3 failures, never with Off, no purchase text | DiscoveryService:Struggle; tests |

## 6. [DEFAULT] (0.48 autonomous design)

StruggleAfter 3, HintCooldown 8 s, RequestRate 0.25 s, card 25 s (then counts as read), restricted warning 14 studs, district radius 90 studs, Way out 60 s / arrive 14 studs, directory request 2 s, GrimoireLive part flag sets (exact for both shipped profiles), quest tier mapping (§7), the 38 feature rows and 16 terms.

## 7. Bible candidates adapted / rejected

- Adapted: §12 "explain on first use" → explained when the card was shown long enough or tapped; client-only windows that already explain (crime warning, Ascension preview) mark the topic read instead of a second card.
- Adapted: relevance tiers from data: catalogue tutorial → Introductory, main / region T / district finales → Regional, side / merchant / contract / hidden / district → Optional, gather / craft / repair / restore side quests → Profession, watch / hand / Path oaths / Watch board work → Advanced.
- Adapted: "automatic progress recognition" states what already counts (stash for hand-ins); no new crediting rule (PX02-36 "only where approved").
- Rejected: environmental wayfinding art (0.5); familiar / sanctuary / Tavern-games / micro-dungeon / fishing scope (exclusions, tested).

## 8. Open seams

- GrimoireLive per-source precision for hand-picked Studio flag mixes (any part flag counts the item).
- Whole-Grimoire completion keeps the every-chapter rule; a chapter hidden in Release is not "complete".
- Quest copy is generated English from data; catalogue `recovery` maps to 5 failure texts.
- Map Service layer needs NPC models with `NpcId` (authored regions); Hollowmere legacy maps show merchants + givers only.
- Restricted layer covers HostileZone parts; secure-building trespass is explained by the crime warning.

## 9. Studio benchmark script (founder-run; not run by this lane)

1. Studio, Workspace `FeatureProfile = "Gameplay"` (Discovery048 on). Play the Tavern on PC: walk to the quest board, trigger it → one hint card top centre; "More" expands; "Got it" closes; reopen the board → no card.
2. Menu → Grimoire → Knowledge: search "waygate"; open a topic; change hints Full → Brief → Off (a quiet confirmation each time); Reset; Lessons → Replay Forecourt (Tavern only).
3. Accept two quests: tracker shows one + "+1 more"; Quests window → Details: tier, place, needs, steps, finish, failure, giver line, story; Hint shows the clue.
4. Map (`PlaceKind = "Map"`): open the map → layer list, hide Merchants, Way out (marker clears on arrival), service directory with hours; walk to a district sign → "Now entering ..." once; approach a HostileZone → safety card.
5. Denial: with Hints = Off a non-safety hint never shows, the restricted / sell-as-Ghost card still does; a secret-route Waygate is absent from the map until its clue secret is in the Atlas.
6. Touch (Device Simulator, phone): card buttons tappable, card clear of Cast / Swap and the hotbar; map Way out and toggles tappable.
7. Reduced effects / text scale: card and Knowledge page readable at the largest UI scale.
8. Release profile (no FeatureProfile): no card, no Knowledge row, map and quest window exactly as 0.47; Grimoire chapters show only Hollowmere-reachable entries (Feats, Spell Mastery, Event Records hidden).
