# 0.48 WP02 Adventure Guide and personal goals (Guide lane)

Flag `Guide048` (Release off, Gameplay on). Owner of `Experience.Guide` (save v34, C-OWN). Bible: `Work_Packages/PX-WP02.md`, §11, §20, §30. Contracts: C-GUIDE, C-PROJ, C-NOTE.

## 1. What was built

| Piece | File | What it does |
|---|---|---|
| Activity registry (data) | `src/shared/Config/Activities.luau` | One row per activity family, bound to a real owner fact (see §3). Public destinations only, a whitelist of stations / menus. |
| Decision rules (pure) | `src/shared/Util/GuideRules.luau` | Excluded scope filtered first, then eligibility, scoring and the §30 decision order. Also the primary stability rule, at most 3 alternatives from distinct categories, the reason enum, prefs sanitising and request validation. |
| Ambitions (pure) | `src/shared/Util/GuideGoals.luau` | Pinned spell / item / room / collection goals: a milestone breakdown and a legitimate, spoiler-safe acquisition roadmap; the catalogue of previews. |
| Owner fact adapters | `src/server/Util/GuideSources.luau` | Reads real owner APIs into a flat fact table. `RegisterSource` adds more. |
| Service | `src/server/Services/Common/AdventureGuideService.luau` | Owner of `Experience.Guide`. Event-driven re-evaluation (owner hooks plus one timer to the next known boundary; no polling). `RequestGuide`, `GuideSnapshot`, `GuideCatalog`, `:Invalidate`, `:RegisterSource`. |
| Client | `src/client/Controllers/Common/GuideController.luau` | Compact card, Browse all, Ambitions, Prefs, "Show me the way" beam to a known station in this place. |
| Text | `src/shared/Config/Strings048/Guide.luau` | Every player string (`Guide.*`, `Ui.GuideController.*`). |
| Tests | `tests/Guide048.spec.luau` | Every §30 test case plus excluded scope, determinism and flag-off. |

Owner read APIs added (unflagged, read-only, existing behaviour byte-identical; see §6): `Util/Admission.verdict` (text + kind; `check` wraps it), `QueueService:Admission` / `:PoliceAdmission` (the board's own refusal text + kind; `joinAsPolice` now shares `policeBlocked`, same messages), `SchoolStudyService:View`, `QuestService:GuideSummary` / `:OnChanged` (deferred callbacks after the existing snapshot send).

## 2. Decision (Bible §30) and how a card is made

1. `GuideRules.candidates`: rows with an excluded scope (GDE-C06, M03, N01, N02, N05) or category (MicroDungeon, Minigame, Familiar, Sanctuary) and invalid rows are dropped **before** anything is scored. `validate` also rejects any destination that is not a whitelisted public station / menu (`Activities.GuideStations`, `GuideMenus`) or that carries `secret`.
2. `check`: release flags (`flags`), place, each `when` condition against owner facts (`reasonFact` / `detailFact` carry the owner's own reason and text), and for `squad = "Either"` rows every squad member's facts (reason `Squad` with the member's text).
3. `decide` order: (1) unresolved settlement = status, no activity; (2) a valid Track / pin; (3) protected intro (tutorial); (4) eligible recovery not dismissed (loss streak >= 2 = `LossStreak` reason); (5) existing primary / objective under way (stable until completion, refresh or invalidation); (6) highest score, tie = stable key. Score = row base + interest 30 + milestone 20 + session-duration 15 + chain 10 + together 10 - recently dismissed 15. Alternatives: up to 3, distinct categories, never the primary's category, never padded.
4. Card text is resolved server-side from `Strings048/Guide` (action, destination, place, duration band, risk, reward category, reason "why", requirements). The client never receives facts, scores or dismissals.
5. Re-evaluation is event-driven: owner hooks (run start / end, school chosen, inventory, quests, contracts, Grimoire, identity, onboarding skip, Level / TutorialStep / SquadMembers attributes) call `:Invalidate`; one timer per player to the next known boundary (`nextChange`, capped 6 h). No polling loop.

## 3. Activity rows and their sources

| Row(s) | Fact source |
|---|---|
| Intro.Continue | TutorialService:InTutorial |
| School.Starter / Study / Collect | SpellbookService:GetStarter, SchoolStudyService:View (SpellLearning047) |
| Recovery.StarterKit / Inbox | InventoryService:GetEquipped vs Config/Player.FreeClaims, Recovery.Inbox |
| Expedition.Hollowmere / Silverport / Moonspire / Astral | QueueService:Admission (owner text + kind; Closed regions are never listed, not even locked) |
| Quest.Continue / Board, Quest047.Continue | QuestService:GuideSummary (offerable + remediation rules stay in QuestService) |
| Contract.Continue / Board | `Contracts` save + Config/Contracts.MaxActive (Contracts flag) |
| Tavern.CraftCollect, Home.Craft*, Home.Research*, Home.Garden* | Crafting / Research saves, ProfessionService:Garden (Professions047) |
| Home.Visit, Community.Restore | House.Tier (Community.Restore needs Social047) |
| Artisan.Gather, Trail.Hunt | Hollowmere admission + Professions047 / Gathering047, TreasureTrails |
| Watch.Patrol | QueueService:PoliceAdmission, HubBountyService:Rows |
| Grimoire.Chapter | GrimoireRules.progress (chapter within 10 % of a milestone) |

Other lanes add rows and facts with `AdventureGuideService:RegisterSource(name, { facts, rows })`; rows pass the same `validate`, so excluded or secret rows can't get in.

## 4. Requirement map

| Id | Where | Test (`tests/Guide048.spec.luau`) |
|---|---|---|
| PX01-19 | GuideRules.decide, GuideSources | "decision order", "is deterministic" |
| PX01-20 | decide alternatives; Browse all window | "ordinary Hollowmere ... alternatives distinct" |
| PX01-21 | AdventureGuideService card(); controller card | "sends a read model" |
| PX01-22 / PX02-19 | Activities.Interests (Combat, Collection, Exploration, Housing, Artisan, Social, Peaceful), score | "interests, session length and a peaceful preference" |
| PX01-23 | Prefs Mode Full / Minimal / Hidden, Dismiss, card "Less" | "Track / Pin / Dismiss / Prefs" |
| PX01-24 | controller showWay (whitelisted station in this place, clears on arrival / 120 s / new primary) | "secret destinations are rejected" |
| PX01-27 / PX02-20..23, 26 | GuideGoals (Spell / Item / Room / Collection), Ambitions window, catalogue | "personal ambitions" block, "duplicate acceptance", "expired pin" |
| PX01-28 / PX02-25 | stopPoint (safe extraction within 15 min, ambition done) | rules only; 15-minute viability is EXTERNAL |
| PX02-09 | check (flags, place, owner verdicts, squad) | "not enough gear", "no candidates", "stale availability" |
| PX02-10 | Session Quick / Long bands | "interests, session length ..." |
| PX02-11 | Primary saved in Experience.Guide, sanitize on load | "save reload" |
| PX02-12 | Picks enum -> Guide.Reason.* | "decision order" |
| PX02-13 | Recovery step + LossStreak | "decision order", "dismissed recovery" |
| PX02-14 / 15 | refresh sets aside the primary; stable otherwise | "primary stays stable" |
| PX02-16 | Track / pin before ranking | "decision order" |
| PX02-17 | no streaks, no daily lists, dismiss has no cost | design (no timer-based obligation exists) |
| PX02-18 | squad = "Either" rows, members' facts, Together reason | "squad eligibility" |
| PX02-24 | celebrate(): reward notice on goal / step completion (NoticeRules meta) | service code; Studio bench |

## 5. [DEFAULT]s (0.48 autonomous design unless noted)

- Score weights 30 / 20 / 15 / 10 / 10 / -15: Bible §30 initial values; tuning 0.65.
- Row `base` weights (Activities): small tie-shaping values (recovery 15-20, study collect 25, starter 30, expeditions 10-13).
- Dismiss window 24 h; stopping point 15 min after a safe extraction; loss streak 2; Grimoire "near" 10 %; max pins 5; alternatives 3.
- Service: catalogue 200 previews per kind, timer cap 6 h, 1 s minimum gap between hook-driven evaluations, RequestGuide rate 0.4 s.
- Client: beam lasts at most 120 s, arrival radius 12 studs; toggle key O (integration: N is the menu key, UI.md seam 1).

## 6. Unflagged changes

Only read APIs on owners (Admission.verdict, QueueService:Admission / :PoliceAdmission, SchoolStudyService:View, QuestService:GuideSummary / :OnChanged). They return what the owner already computes; refusal texts are unchanged (`tests/Security`, `Release047H`, full suite pass). Everything that acts (remotes, snapshots, save writes, the client card) checks `Guide048`. With the flag off `Experience.Guide` is never touched (test "flag off: inert").

## 7. Bible candidates adapted / rejected

- Adapted: "compass destination cues" = a beam + marker to a known station in the current place only; Menu destinations show their label (no beam); other places show "travel there first". No permanent trail.
- Adapted: "ordinary history" = loss streak, recent safe extraction and dismissals only. No profiling, nothing persisted beyond `Experience.Guide`.
- Adapted: "friend-compatible" = current squad members (SquadService) with their own facts; friend lists stay with WP10.
- Rejected: suggesting micro-dungeons, minigames, familiars, sanctuary (excluded scope); daily checklists or streak rewards (PX02-17); teleport-to-activity buttons; any locked teaser for a region that is not live.

## 8. Open seams

- WP03 (Grimoire live denominator): `Grimoire.Chapter` uses GrimoireRules.progress today; switch to WP03's denominator when it lands.
- WP07 (recovery statuses), WP10 (community restoration store, friends), WP11 (return recap): add rows / facts through `RegisterSource`; no guide edit needed.
- 0.5 art for the card and the beam; 0.6 real-device touch check; 0.65 scoring tuning with telemetry.
- Map place: only `Intro.Continue` is listed (the run HUD has the floor); in-run guidance is out of scope.

## 9. Studio benchmark script (founder-run; not run by this lane)

1. Edit mode: Workspace `FeatureProfile = "Gameplay"` (or `Feature_Guide048 = true`), no `PlaceKind` (Tavern). Play.
2. Fresh mock profile: the card shows the tutorial (Intro) or the free starter kit; Skip the tutorial: the card changes within a second, no polling.
3. Equip the kit: the primary becomes Hollowmere with "Map Board"; press "Show me the way": a beam to the Map Board; walk to it: the beam clears.
4. Denial: from a Client `execute_luau`, `RequestGuide:FireServer("Track", "Expedition.Silverport")`: a notice with the owner's level text; nothing changes.
5. Equip a tier 2 item (`DebugGrantItem`): Hollowmere leaves the card; Browse all shows it under "Not yet" with the gear text.
6. "Something else": a different primary, nothing abandoned. "Not now": the card moves on; it returns after 24 h (`DebugTimeOffset`).
7. Ambitions: pin a spell and an item from the catalogue; highlight one; reset the character and fire `RequestGuide("View")`: pins and primary are kept (mock saves don't persist between Studio sessions; reload sanitising is covered by the "save reload" test).
8. Prefs: Quick sessions -> the short quest board ranks first; Peaceful -> no combat primary; Hidden -> no card, N still opens Browse.
9. Squad: two clients, one with tier 2 gear: the expedition is not suggested to either; both see the Squad reason.
10. Map: `PlaceKind = "Map"`, `MapId = "Map1"`: no card, no toggle. Return to the Tavern after a safe extraction: the stopping-point line shows for 15 min.
11. Touch: Device Simulator (phone): the Guide touch button toggles the card; buttons are 40 px; nothing covers the Cast button.
12. Reduced effects: the beam is a thin, semi-transparent navigation cue and does not read the reduced-effects setting yet (seam, 0.5 art); record how it looks with reduced effects on.
13. Flag off (Release profile): no card, no button, no snapshot; Output clean.
