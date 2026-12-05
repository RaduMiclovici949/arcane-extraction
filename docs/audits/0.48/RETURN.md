# 0.48 WP11: Return and retention (Return lane)

Branch `feature/0.48-return`. Flag `Return048` (Release off = exactly the 0.47 behaviour; Gameplay on). Owner of `Experience.Return` {LastSeen, RecapAt} (save v34, C-OWN), plus the optional, lazily created `Experience.Return.Notes` = { [noteId] = true } (update notes already shown; one `SaveGuard.RECORDS` entry, no version bump, C-SAVE). Scope: PX07-41..60 and the WP11 half of ED-0.48-05. Bible: `Work_Packages/PX-WP11.md`, §27, §28.

## 1. What was built

| Piece | File | What it does |
|---|---|---|
| Rules (pure) | `src/shared/Util/ReturnRules.luau` | absence tier, prior play, note relevance / selection, goal restore, readiness line, veteran ways to play, entry ordering, `build` (critical + max 3 prominent + "More"), request validation, urgency audit. |
| Config (data) | `src/shared/Config/Return048.luau` | tiers, groups shown per tier, Brief groups, order, caps, client actions, facilities, motivations, banned pressure phrases. |
| Update notes (data) | `src/shared/Config/UpdateNotes048.luau` | player-facing changes with their flags and a relevance fact. |
| Service | `src/server/Services/Common/ReturnService.luau` | owner of `Experience.Return`; recap on load from owner facts; `RequestRecap`; guide row `Return.Keepsake`. |
| Client | `src/client/Controllers/Common/ReturnController.luau` | non-modal card at the top, "More" on demand, "Play" dismisses, "Summary" chip for 120 s, device controls line. |
| Text | `src/shared/Config/Strings048/Return.luau` | all player text. |
| Net | `RequestRecap`, `RecapSnapshot` under `-- 0.48 Return (WP11, ReturnService)` | |
| Setting | `Config/Settings` pref `ReturnRecap` = Full / Brief / Off (flag Return048, group Notifications) | |
| Tests | `tests/Return048.spec.luau` (28) | see §3. |

### Recap flow
1. `DataService:OnLoaded` (flag on): the session remembers the absence (`now - LastSeen`, nil if never recorded), prior play (Raids > 0, level > 1, or a finished / skipped tutorial) and the saved guide `Primary` (before this session's evaluation). `LastSeen` is stamped now (crash-safe lower bound); `DataService:OnReleasing` stamps the real session end.
2. Hubs only, after `LoadDelay` (2 s, so the owners' own load hooks ran): facts from the owners, `ReturnRules.build`, one `RecapSnapshot` (resolved text, no facts). `RecapAt` stamped; shown notes added to `Notes`.
3. No card when: absence < 12 h, a brand-new profile (its live notes are marked seen, so no backlog later), pref Off, or nothing prominent.
4. Order (Bible §27): Claim (settlement pending = critical; recovery inbox; today's login gift; keepsake) → Goal → Done (crafts per facility, research, garden, study, business till) → Status (gear readiness, rested, contracts in progress, last expedition summary link) → Update notes → Refresher → Veteran ways to play. At most 3 prominent entries + the critical one; the rest under "More".
5. Tier gates for prominence (presentation only): Day = Claim / Goal / Done; Week + Status; Month + Update / Refresher; Months / Returning (length unknown) + Veteran. Brief = Claim / Goal.

### Fact sources (read only; nothing copied or written)
| Entry | Owner |
|---|---|
| Settlement, inbox, crafts, research, garden, study, contracts, grimoireNear | `Util/GuideSources.collect` (RaidService, InventoryService's `Recovery.Inbox`, Crafting / Research saves, ProfessionService:Garden, SchoolStudyService:View, Contracts) |
| Login gift | `Util/ProgressRules.login` on `Extras.Login` (ProgressExtras flag) |
| Keepsake | `TutorialService:KeepsakeEligible` |
| Goal | `AdventureGuideService:Snapshot` (ambitions[1], primary / all / locked) |
| Business | `BusinessRules.pending` + `Relocation` / `HouseBonuses` (BusinessService's own pure rules) |
| Readiness | `QueueService:Admission` (highest admitted map) + `ExpeditionService:AdmissionMember` + `Readiness048.build` (Recovery) |
| Rested | `Extras.Rested.Pool` (ProgressExtras flag) |
| Last expedition | presence of `Experience.Recovery.Last` (Recovery048); the button fires `RequestRecovery("View")` |

Every claim button fires the owner's remote (`RequestLoginReward`, `RequestRecoveryClaim("all")`, `RequestRecap("Keepsake")` → `TutorialService:ClaimKeepsake`, `RequestRecovery("View")`, `RequestPrologue("Lessons")`); the card then asks for a fresh recap, so it never shows success the server did not report.

## 2. Engagement ethics audit (PX07-51..58)
- **Login cycle (PX07-51):** `ProgressRules.login`: index = `cycle % 7 + 1`, one claim per UTC day, missed days never reset. Already the approved pause-not-reset; no fix needed.
- **Rested XP (PX07-52):** +25 % action XP for 60 min of play after 72 h away; it drains only while online (`restedTick`) and never expires. The recap line is the first player-facing explanation and says "there is no rush".
- **Chronicle (PX07-53):** Season XP from contracts and settled expeditions (≥ 5 active min), no paid level skip (Monetization flag, mock). Unchanged.
- **Contracts (PX07-54):** expiry removes an instance with no penalty (`ContractBoard.prune`); one free reroll. The recap says skipping costs nothing.
- **Ambitions (PX07-55):** WP02 pins; the recap restores them, never as an obligation.
- **No guilt / truthful availability (PX07-56 / 58):** `Return048.BannedPhrases` scanned over every `Config/Strings` value: 0 offenders. Existing time-bound text is genuine (caravan / Veiled Exchange stock, season claim window, profession daily / weekly caps, contract cycles). Timer audit: RECOVERY.md §4.
- **Session endings (PX07-57):** recap footer (PX-COPY-28 adapted) + Guide stopPoint (WP02) + Recovery "Done for now" (WP07).

## 3. Requirement map (tests in `tests/Return048.spec.luau`)

| Id | Where | Test |
|---|---|---|
| PX07-41 | build / entries, service, card | "built only from facts", "a returning player gets one recap" |
| PX07-42 | `ReturnRules.goal`, service `goalOf` | "restores the pinned goal ..." (rules + service), "restores the previous guide primary" |
| PX07-43 | Claim group first, settlement critical | "pending claims come before ..." |
| PX07-44 | GuideSources facts + BusinessRules | "a returning player ..." (Craft.Workshop) |
| PX07-45 | Refresher entry → lesson replay / training dummy; device controls line | "absence tiers adapt" |
| PX07-46 | UpdateNotes048, `notes`, `Notes` | "update notes: live, relevant ...", "update notes show once", "brand-new profile" |
| PX07-47 | `readiness` over Readiness048 | "equipment readiness reuses ..." |
| PX07-48 | tiers + pref | "absence tiers adapt", "the preference" |
| PX07-49 | one card, no Notify, 12 h minimum, notes once | "no notice storm", "quick rejoin" |
| PX07-50 | non-modal card, Play, tutorial suppression | "Dismiss stamps RecapAt ..." |
| PX07-51..58 | §2 | "login cycle ...", "rested XP ...", "season ...", "contracts ...", "no player text pressures ..." |
| PX07-59 | `motivations` | "veteran ways to play" |
| PX07-60 | EXTERNAL | human playtest + WP12 metrics |
| ED-0.48-05 | recap Claim entry, `RequestRecap("Keepsake")`, guide row | "the keepsake is offered only when eligible and claimed once", "registers a valid keepsake row" |
| flag off | service inert | "flag off: inert" |

Statuses: 19 IMPLEMENTED, PX07-60 EXTERNAL.

## 4. `[DEFAULT]`s (0.48 autonomous design)
Absence tiers 12 h / 7 d / 30 d / 90 d (presentation only, never a gate); MaxProminent 3 (Bible §27); MaxMore 12; MaxNotes 4 per recap; LoadDelay 2 s; chip 120 s; RequestRecap rate 0.5 s; guide row base 8; pref default Full.

## 5. Unflagged / shared-file changes
- `SaveGuard.RECORDS`: `Experience.Return` record accepts optional `Notes`, plus a `mapOf(isTrue)` check (C-SAVE lazily created field; v34 unchanged).
- `Config/Settings`: pref `ReturnRecap` (hidden while Return048 is off).
- `Net`: two remotes under the Return marker. Everything that acts checks `Return048`; with it off nothing is sent or saved.
- Studio-only hook `ServerStorage.DebugReturnAway:Fire(player, seconds?)` (benchmarks).

## 6. Bible candidates adapted / rejected
- Adapted PX-COPY-24 ("Welcome back. Continue your previous goal or choose a new adventure.") as the month / returning subtitle, PX-COPY-28 as the footer.
- Adapted "months: optional guided reacquaintance" = the refresher + ways to play + update notes; no re-run tutorial (PX07-50).
- Rejected: a recap entry for the unseen expedition summary (RecoveryService already pushes it on arrival; the recap keeps an on-demand link only), reserved drops (they end with the run: `ReservedDropService` header), a login-streak counter, any "come back" reminder, a returning-player gift.

## 7. Open seams
- **WP08 Ui:** a menu entry for "Welcome-back summary" (RequestRecap "Open") beyond the 120 s chip; final card placement with the guide card and HUD on small screens (0.6 device check).
- **WP10 Social:** absent friends / recent squad mates in the recap (Bible §27 "absent friend").
- **WP12 Analytics:** recap shown / dismissed / action events; PX07-60 metrics.
- **WP07 Recovery:** its unseen-recap push on load and this card can show together after a long absence; consider deferring one (owner decision).
- **0.5** art for the card; **0.65** tuning of tiers / caps with telemetry.
- Social / build motivations name no station (Builds: GearProgression flag only).

## 8. Studio benchmark script (parent-run; not run by this lane)
1. Edit mode: Workspace `FeatureProfile = "Gameplay"` (or `Feature_Return048 = true`), no `PlaceKind` (Tavern). Play. Output clean; a fresh mock profile shows **no** card (new profile).
2. Returning profile (Studio hook; mock saves don't persist): from a Server `execute_luau`, add an item to the profile's `Recovery.Inbox`, set `Extras.Login.LastDay` two days back, then `ServerStorage.DebugReturnAway:Fire(player, 2*86400)` (nil = a veteran of unknown absence). Expected: "Welcome back", the inbox line with "Move to stash", the login gift line ("day N of 7 ... Missed days never reset the cycle") with "Claim". Click Claim: gold arrives (owner notice), the card refreshes without that line.
3. Settlement pending (a run with an unsettled record): the blue critical line comes first.
4. Goal: pin a spell in the guide Ambitions, fire the hook again: "Your goal: ... Next: ...". Pin an item whose source is off: "is not available right now: <reason>".
5. Month: `DebugReturnAway:Fire(player, 40*86400)`: update notes for live features (Guide, Targeting, Recap ...) and the refresher; "Lessons" opens the lesson list; the controls line matches PC. "Summary" after Play: the notes repeat this session only; `Experience.Return.Notes` now lists them, so a later return never shows them again. Real absence: leave, wait 12 h+ on a persisted test place, rejoin (or check `LastSeen` / `RecapAt` move on leave / show).
6. Keepsake (ED-0.48-05): a profile with a skipped tutorial and no `tutorial:FloodBell` receipt: recap line + guide alternative "Claim your first-expedition keepsake"; "Claim keepsake" → bell in the stash, the line disappears; a second `RequestRecap("Keepsake")` → "There is no keepsake to claim here right now."
7. Denial: `RequestRecap:FireServer("Grant")`, `("Open", 1)`: nothing happens. In a map (`PlaceKind = "Map"`): no card, Open does nothing.
8. Prefs: Settings → Notifications → "Welcome-back summary" Brief: only claims and the goal; Off: no card.
9. Tutorial: during the prologue / a tutorial step the card is hidden and reappears when it ends; "Play" closes it at once and the "Summary" chip re-opens it for 120 s.
10. Touch (Device Simulator, phone): 40 px buttons, the card does not cover Cast / Swap or the guide card; the controls line reads the touch text. Reduced effects: the card uses no animation.
11. Flag off (Release): no card, no chip, no pref, no guide row; `Experience.Return` unchanged.
