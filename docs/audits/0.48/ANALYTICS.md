# 0.48 WP12 Analytics and verification (PX08-01..40, PX01-30)

Lane: Analytics (flag `Analytics048`, `default = false`, on in the Gameplay profile). Bible §32 (analytics plan), §33 (playtesting), §29 (personas), `Registers/Analytics_events.csv`, `Registers/Persona_journeys_12.csv`. The human side (persona sheets, protocols, scorecard, consent, experiments, regression) is `PLAYTEST_KIT.md`: it is **not** an in-game feature.

## 1. What was built
- `src/shared/Config/Analytics048.luau` (data): every event of `Analytics_events.csv` mapped to a REAL server fact, with its API (onboarding funnel / recurring funnel / custom event), funnel step, allowed fields (at most three, Roblox's custom-field limit), dedupe rule, denominator, owner hook and requirement ids; the bounded field vocabularies; the frustration classification; the elapsed buckets; the rate caps; the retention windows.
- `src/shared/Util/AnalyticsRules.luau` (pure, tested): privacy whitelist (`payload`), dedupe keys, the funnel-order check (`stepAllowed`), the rate cap (`allow`), elapsed buckets, frustration classification (`classify`), cohort (`cohort`), denominators, mature-cohort windows (`matureAt` / `isMature`) and an uncertainty helper (`rate`, Wilson 95 % interval, "descriptive only" below the minimum sample).
- `src/server/Services/Common/ExperienceAnalyticsService.luau` (Common): subscribes to owner hooks only; fire-and-forget. Every handler runs inside `pcall`; every send goes through `pcall`; nothing it does is read by gameplay. No remote: a client can never report an analytics event (§32 "instrument server verified actions").
- Owner hooks added (minimal `On*` signals, no data copies): `AdventureGuideService:OnGuideEvent`, `DiscoveryService:OnMarked`, `ReturnService:OnRecap`. Existing hooks used: `TutorialService:OnMilestone`, `RecoveryService:OnFriction`, `RaidService:OnRunStarted` / `OnRunEnded` (after the required settlement), `SpellService:OnCastAccepted`, `CombatService:OnDamaged`, `LootService:OnFound` (Map), `ContractService:OnCompleted`, `SpellbookService:OnSchoolChosen`, `ExpeditionService:LossStreak`, `DataService:OnLoaded` / `OnReleasing`.

## 2. Funnels and measures
| measure | how (events, Config/Analytics048) | req |
|---|---|---|
| First-session funnel | Onboarding API steps 1-14: JoinReady, ControlReady, FirstMove, FirstSpell, FirstHit, FirstCombatVictory, FirstLoot, GateStart, FirstExtract, OpeningEnded (Prologue / Skipped), GoalSelected, AdventureStarted, AdventureCompleted, TavernReturn. Steps may be skipped (legitimate branches: Skipped opening, Map-route tutorial, Contract / peaceful / social starts); same-scene chains are ordered (`after`: a hit needs an accepted cast, victory needs a hit). Only cohort New logs it. | PX08-02 |
| Action timing | `elapsed` (join clock, the owner's own `sinceJoin` where given) and `sinceControl` buckets; event value = clamped seconds. Completion = authoritative settlement / receipt, never an animation. | PX08-03 |
| Tutorial abandonment | `TutorialStageLeft` on release while `TutorialService:InTutorial`: last milestone / prologue stage / tutorial step. | PX08-04 |
| Post-tutorial direction | `GuideEvent` (Shown / Accepted / Dismissed / Refused, by category), `GoalSelected`, `IndependentActivityStarted` (branch, Guided vs Independent, nth expedition), `IndependentActivityCompleted`. | PX08-05 |
| Feature discovery | `FeatureUse` Encountered -> Used per feature (family field), `HintShown` Hint / Help. Client Seen / Dismiss are not counted. | PX08-06 |
| Frustration | `FrustrationClassified` Technical / Unclear / IntendedDifficulty / Choice (`AnalyticsRules.classify`). A single rule refusal is not frustration; it is Unclear only when repeated. | PX08-07 |
| Recovery | `RecoveryOffered` (failed run, reason, loss streak) -> `RecoverySucceeded` (an extraction right after counted losses). | PX08-08 |
| Interface friction | `UIActionFailed` Single / Repeated per refusal kind (Recovery Rule kinds, a stale guide Track, prologue GateLeft). | PX08-09 |
| Return | recurring funnel `Return048`: RecapShown -> RecapClaimed -> ReturnResumed (+ `ReturnDismissed`); absence tier only. | PX08-10 |
| Session end | `SessionEnd` ServerClose / SafeStop / Unknown (no guess); a short SafeStop session is positive. | PX08-17 |
| Denominators | every event carries its `denominator` (`AnalyticsRules.denominator`). | PX08-13 |
| Mature cohorts, uncertainty | `AnalyticsRules.matureAt / isMature` (window + 1 day), `rate` (Wilson 95 %, descriptive below n = 30). | PX08-14, 18 |
| Segments | Creator Hub platform; `cohort` field (New / Early / Established / Returning); branch. | PX08-15 |

Privacy (PX08-30, §32): `AnalyticsRules.payload` whitelists field keys per event and values per vocabulary, at most three fields; anything else drops the event. No user ids, names, chat, coordinates, item instances, dates, ages or free text. Funnel session ids are random GUIDs. Device: no server-verified device fact exists today, so the payload carries none; Creator Hub's own platform split is used (seam below).

Safety: the flag gates every handler; handlers and sends are `pcall`-guarded; owners `task.spawn` their hooks; a per-player cap (20 / min, 250 / session) only drops analytics. Studio: silent unless Workspace `AnalyticsDebug048 = true`, which prints `[Analytics048] <event> ...` and fills `ExperienceAnalyticsService.recent`, never sending.

## 3. Requirement map
- IMPLEMENTED (code + `tests/Analytics048.spec.luau`): PX08-01..10, 13, 14, 15, 17, 18.
- EXTERNAL (human / platform evidence; kit section in `PLAYTEST_KIT.md`): PX01-30 (§2-4), PX08-11 (§12), 12 (§12), 16 (§6), 19 (§13), 20 (§11), 21 (§6), 22 (§6), 23 (§4), 24 (§8), 25 (§7), 26 (§6), 27 (§7), 28 (§7), 29 (§7), 30 (§9), 31 (§2), 32 (§1, §15), 33 (§5), 34 (§4, §5), 35 (§3), 36 (§10), 37 (§10), 38 (§10), 39 (§13), 40 (§15). No measured result is claimed.

## 4. [DEFAULT]s (0.48 autonomous design)
Elapsed bucket edges (at the §32 targets), `MaxValueSeconds` 3600, `RepeatAfter` 3, rate caps 20 / min and 250 / session, first-move sampler (1 s x 120, 4-40 studs), `TavernReturnWindow` 30 min, `MatureBufferDays` 1, `MinSample` 30, the frustration classification table, `BranchByFamily`.

## 5. Bible candidates adapted / rejected
- `FirstMove` "client telemetry bounded": rejected as a client report (no remote may report analytics); replaced by a bounded server-side displacement sampler for cohort New only.
- `JoinReady` "client control-ready": the server's `Control` milestone (placed, control handed over) is used; loading time is Creator Hub's own.
- `TavernReturn`: a hub load with the first extraction settled, no run and no pending settlement (the cross-server "confirmed safe return").
- `HintShown` counts hints the server pushed; that the client drew it is not verifiable and is not counted.
- `RecoverySucceeded` = an extraction right after counted losses (`ExpeditionService:LossStreak`). The recovery-kit claim has no success hook and is not counted on its own.
- `version` field: dropped to stay within three custom fields; builds are compared by publish date in Creator Hub.
- `IndependentActivityCompleted`: only branches with a verified completion fact (expedition settlement, contract receipt). Peaceful / home branches have no completion hook yet (seam).

## 6. Open seams
- **Access / Ui lanes (WP09 / WP08):** if a server-known input category (touch / mouse / gamepad) is added, put a `platform` vocabulary in `Config/Analytics048.Fields` and add it to events with a free slot. Until then, use Creator Hub's platform split.
- **Social lane (WP10):** squad / duel / trade starts could feed `IndependentActivityStarted` branch `Social` through a hook on their owner; today only the `Squad.*` discovery use does.
- **Home / professions:** a "completed" hook (craft finished, harvest, restoration) would complete the peaceful branch.
- **0.6:** real devices and multiplayer for the kit's §3 / §10; Creator Hub dashboards on a published place (nothing is published in 0.48).
- **0.65:** retention / target revision from mature cohorts (kit §11-13); targeting strengths from kit §14.

## 7. Studio benchmark script (parent session)
Setup: Workspace `FeatureProfile = "Gameplay"` (Analytics048 on), `AnalyticsDebug048 = true`. Read Output for `[Analytics048]` lines. From a Server `execute_luau`, `require(ServerScriptService.Server.Services.Common.ExperienceAnalyticsService)` gives a fresh copy, so read Output, not `.recent`.
1. **Opening (Tavern, fresh mock profile):** play the prologue: cast at the sentry, win, take the bell, channel at the arch. Expected in order: JoinReady (stage Fight, cohort New), ControlReady, FirstMove (after walking 4+ studs), FirstSpell, FirstHit, FirstCombatVictory, FirstLoot (Prologue), GateStart, FirstExtract (Prologue), OpeningEnded (Prologue). Each appears once, even if you cast again.
2. **Skip variant:** fresh profile, Skip the tutorial. Expected: OpeningEnded (Skipped) and FrustrationClassified Choice / TutorialSkipped.
3. **Guide:** open the Adventure Guide, Track a card. Expected: GuideEvent Shown, then Accepted, then GoalSelected. Dismiss another card: GuideEvent Dismissed. Track a stale card: GuideEvent Refused + UIActionFailed Single (GuideStale).
4. **First expedition (`PlaceKind = "Map"`, `MapId = "Map1"`):** loot as a Ghost (FirstLoot Expedition), extract. Expected after settlement: FirstExtract (Expedition), AdventureCompleted, IndependentActivityCompleted. Loot while Red: no FirstLoot.
5. **Failure / recovery:** die in a run. Expected: FrustrationClassified IntendedDifficulty / Defeated, RecoveryOffered (streak 1). Extract the next run: RecoverySucceeded (streak 1).
6. **Interface friction:** ask Recovery readiness for a locked map three times (`RequestRecovery("Readiness", "<locked map>")`). Expected: UIActionFailed Single, then Repeated, then FrustrationClassified Unclear / AdmissionRefused.
7. **Return:** `ServerStorage.DebugReturnAway:Fire(player, 8 * 86400)`. Expected: RecapShown (tier Week). Start a run from the board: ReturnResumed (tier Week, Expedition).
8. **Session end:** leave from the hub: SessionEnd SafeStop. Leave mid-tutorial: TutorialStageLeft (the last stage) + SessionEnd Unknown.
9. **Studio silence:** set `AnalyticsDebug048 = false` and repeat step 1: no `[Analytics048]` lines (nothing is ever sent from Studio).
10. **Flag off:** `Feature_Analytics048 = false` with the debug attribute on: no lines at all; gameplay identical.
11. **Touch (Device Simulator):** repeat step 1. The same events appear; the payload carries no device field.
