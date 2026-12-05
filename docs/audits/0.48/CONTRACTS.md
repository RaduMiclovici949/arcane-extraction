# 0.48 WP00 shared contracts (PX08-41..50)

These are the shared rules every 0.48 lane builds on. A lane that needs to change a contract stops and reports; it does not change it silently. The Bible names responsibilities, not modules (§35), so the module names below are decisions.

## C-OWN: owners (one owner per piece of data)
| Data (save v34) | Owner | Notes |
|---|---|---|
| `Experience.Discovery[featureId]` = 1 encountered / 2 explained / 3 dismissed / 4 used; `Experience.DiscoveryMode` = Full / Brief / Off | **DiscoveryService** (Common, WP03) | Never grants anything. Safety-critical first actions explain regardless of mode (Bible §12). |
| `Experience.Guide` {Pins, Primary, Interests, Session, Dismissed, Mode} | **AdventureGuideService** (Common, WP02) | Deterministic recommendation (§30). Presentation never authorizes an action. |
| `Experience.Favorites[uid] = true` | **FavoriteService** (Common, WP06) | Marks only: never loss immunity (PX04-51). Stale uids are pruned on load. |
| `Experience.Return` {LastSeen, RecapAt} | **ReturnService** (Common, WP11) | Recap reads other owners' facts (claims, jobs, pins). It never re-grants. |
| `Settings.Layout[controlId]` = {X, Y, S} | **SettingsService** (existing; WP09 extends) | Validated by `Shared/Util/SettingsRules`. An invalid layout falls back to the default, and nothing is lost. |
| `Settings.Prefs` new keys (guide, hints, targeting, accessibility) | **SettingsService** (existing) | Add keys to `Config/Settings` only (whitelist schema; no save bump). |
| `Onboarding.Tutorial` (+ optional prologue fields) | **TutorialService** (existing; WP01) | New optional fields get a `SaveGuard.RECORDS` entry. No version bump (the 0.46 precedent). |
| Item field `o` (origin tag, e.g. `"intro"`) | **InventoryService** (existing) | Optional, presentation only. Recorded by v34. |
| Targeting state | client only (TargetingController) | Not saved, except the Prefs keys. The server is authoritative for every hit (FA-0.48-02 §8). |
| Analytics events | **ExperienceAnalyticsService** (Common, WP12) | Wraps `AnalyticsService`. Fire-and-forget; no gameplay dependency. |

Every other piece of data keeps its 0.47 owner. A 0.48 module that needs a fact calls the owner's API or subscribes to its hook (`OnSettle`, `OnSchoolChosen`, `OnEquipPreviewed`, ...). Missing hooks are added to the owner, not copied.

## C-SAVE: save v34 (done in WP00)
`DataVersion` is 34, from the `Util/SaveMigrations` step 33→34: additive and write-if-absent. The step adds `Settings.Layout` and the `Experience` block. `SaveGuard.RECORDS` validates both. The test pins are the `tests/SaveData` shape and `tests/fixtures/Saves.v34`. **Lanes do not bump DataVersion.** A lane that needs another persisted field either uses an optional lazily created field with a `SaveGuard.RECORDS` entry (no template change) or stops and reports.

## C-FLAG: feature flags
There are 13 flags, `default = false` (Release = the 0.46 game, ED-0.48-10) and on in the Gameplay profile:

| Flag | Lane |
|---|---|
| `Prologue048` | WP01 |
| `Guide048` | WP02 |
| `Discovery048` | WP03 |
| `Targeting048` | FA-0.48-02 |
| `Feedback048` | WP04 |
| `World048` | WP05 |
| `Loot048` | WP06 |
| `Recovery048` | WP07 |
| `Ui048` | WP08 |
| `Access048` | WP09 |
| `Social048` | WP10 |
| `Return048` | WP11 |
| `Analytics048` | WP12 |

Every new 0.48 remote handler checks its flag, as the `RemoteAbuse047H` rule requires. Lanes do not add flags or bump `Features.Version`; ask the parent. Fixes to existing rules that apply in both profiles are listed in the lane report as "unflagged" with their reason.

## C-NET: remotes
Each lane adds remotes only under its own marker line `-- 0.48 <Lane>` in `src/shared/Net.luau`. The client sends intent and the server sends facts. Every `Request*` handler ships in the same commit (`tests/Security.spec`), validated in the order types → NaN/range → `RateLimit` → state → rules.

## C-STR: text
All player text goes in `src/shared/Config/Strings048/<Lane>.luau` (merged into `Config/Strings`; a duplicate key is a boot error). Keys are `<Service>.*` / `Ui.<Controller>.*`. `tests/Strings046` checks both files. Copy is plain, action-first and neutral (no shame, no urgency), suitable for all ages.

## C-NOTE: notifications (PX08-46)
`Shared/Util/NoticeRules` plus `NotifyController` (behind `Ui048`). The server may send `Notify:FireClient(player, text, kind, meta)` with `meta = { priority = "critical"|"action"|"reward"|"info"|"ambient", key = dedupe/group key, ttl = seconds }`.
- Critical and action notices show at once.
- Reward, info and ambient notices queue by tier within the device budget (3 desktop, 2 touch, 1 small screen).
- The same key groups into one notice (×N).
- Expired notices are never shown late.
- Info and ambient are held for 6 s after the player takes damage.
- `NotifyController:Cancel(prefix)` drops invalidated notices.

Use `critical` only for safety, loss and law warnings. Never send a reward notice before the authoritative settlement or receipt (PX05-54).

## C-GUIDE: activity registry (WP02, §30)
`Config/Activities` (data) + `Shared/Util/GuideRules` (pure). Each activity has:
- a stable key;
- a category and tags;
- its source (a real config id);
- an eligibility predicate, evaluated server-side on a snapshot of real owner facts;
- a known destination: a public station / district / gate, never a secret;
- a duration band (nullable), a risk class and a reward category (nullable);
- prerequisites;
- solo/squad support;
- its goal-progress source;
- the next action.

Decision order, scoring and the reason enum follow Bible §30. Excluded scope (GDE-C06 / M03 / N01 / N02 / N05) is filtered before scoring. With no candidates the guide shows "Explore freely, or browse available activities"; it never shows dummy cards. Other lanes register activities by adding config rows; they never fork the guide.

## C-DISC: discovery (WP03, §12)
Feature ids live in `Config/Discovery` (data: id, trigger, primary text key, advanced text key, safety flag). States are unseen → encountered → explained / dismissed → used. `DiscoveryService:Mark(player, featureId, state)` is server-side. Owners call it when the real fact happens (first loot, first crime prompt, ...). Clients may report only `Seen` / `Dismiss` for hints actually shown. A hint never gates access (PX02-02).

## C-PROJ: read-only projections
Item cards, quest summaries, map layers, collections and the recap are projections built from owner snapshots. They never include hidden stats (unidentified `u`, undiscovered secrets, other players' private data). An async action shows pending → verified / rejected / stale; the client never invents success (PX05-53, PX06-66).

## C-TGT: targeting (FA-0.48-02)
- `Config/Targeting`: profiles per spell kind with per-spell overrides; context strengths (PC / touch × PvE / PvP / support / puzzle).
- `Shared/Util/TargetSelect`: pure scoring with hysteresis, lock and switch.
- Client `TargetingController`: candidates, LOS, highlight, AoE preview, input.
- The existing `RequestCast(slot, aimPoint, seq)` stays the intent. Assistance only chooses the aim point the player would otherwise have aimed at. Any target hint is validated server-side (eligibility, range, LOS, visibility) and only for spells whose real mechanics are targeted.
- The existing `Client/Util/AimAssist` (touch, 0.3) is folded into this, not kept in parallel.

## C-TEST / evidence (PX08-50)
- Lane specs are `tests/<Area>048.spec.luau`.
- Status per requirement is `docs/audits/0.48/status/WPxx.json` (lanes edit only their own file); `tools/audit/reconcile048.py` regenerates `RECONCILIATION_TABLES.md` and fails on a missing or unknown id.
- Statuses are OPEN → IMPLEMENTED (lane) → INTEGRATED (merged) → RUNTIME_VERIFIED (Studio record in `runtime/`) → ACCEPTED (independent reviewer only). EXCLUDED rows get no credit. EXTERNAL rows need human or real-device evidence (0.6 / external QA).
- Test economy (FA-0.47-14): targeted specs on lanes; the full suite at every integration merge that touches save, combat, security or shared infra, and on the final tree.
