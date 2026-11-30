# 0.4 integration handoff for 0.3 WP3

Reviewed source checkpoint `ef38cd80a62a01727a7173e79c47ee7335f830b1`. Source inspection only.

## F07 extraction cases

Eight-second extraction is in the WP3 source. Completion commit `0e159069096897a9371bab94cabb95c634faa686` wires `SpellService:OnCastAccepted` to cancel the caster's extraction. Claude reported a Studio pass for accepted cast cancellation and rejected Ghost cast leaving the channel open. This closes the source gap. Independent integrated evidence across 0.4 gates and multiplayer remains pending.

| Case | Setup | Expected committed behavior | Runtime result |
|---|---|---|---|
| F07-duration | Eligible player begins at a permanent gate | No settlement before eight server seconds; one successful extraction at completion | Pending |
| F07-damage | Eligible channel in progress; server records damage | Cancel and grant no extraction outcome | Pending |
| F07-cast | Eligible channel in progress; server accepts player's spell cast | Cancel and grant no extraction outcome | Claude reported single-client pass; integrated run pending |
| F07-area | Eligible channel in progress; player leaves authorized range | Cancel and grant no extraction outcome | Pending |
| F07-window | Begin during a verified temporary event window; close or obstruct it in flight | Apply accepted in-flight closure and hazard policies, using the event instance and authored gate ID | Pending |
| F07-terminal-race | Competing extraction, death and disconnect outcomes | One terminal result with durable settlement and no duplicate reward | Pending |

## WP2 and WP8 view integration

The offline selectors take filtered, authorized snapshots. Before binding, the client/runtime owners must identify the inventory metadata and revision, available menu capabilities, discovered destination records, facility authoritative state and server-clock reference, and viewer-permitted property/social records. Validate each selector with fresh and stale snapshots, mobile and keyboard input, reconnect, withdrawn access and unavailable data. The selector never commits a purchase, claim, permission or action.

## WP9 collection contract

Use `python -B -X utf8 content/0.4.2/calibration.py --observations path/to/samples.csv`. Columns are `buildSha,cohort,scenario,metric,sampleId,unit,value`. Use independent observation IDs within each build/cohort/scenario/metric group, record scenario setup and compare like-for-like cohorts. Metrics and units are declared in the script for quest XP/gold, extracted loot value, XP per hour, redeploy time and encounter clear time/damage. Separate real sessions from synthetic fixtures. Without observations the report only describes authored coverage.

## World preview

Use `python -B -X utf8 content/0.4.2/greybox_plan.py H --cell-studs 100 --road-studs 12` for example preview dimensions. JSON contains primitive centers and sizes, one footprint per district and one road per reciprocal grid edge. Dimensions are preview inputs. No absolute world placements for gates, anchors or legacy sockets are defined by the authored grid. Import into an isolated preview with an approved origin and keep Hollowmere's working routes until the historical crosswalk is accepted.

## WP4 schedule and world integration

Reviewed `ed9b4db` and recorded the committed WP5 checkpoint `1768c55` without changing either. The WP4 resolver selects HH:MM rows and wraps midnight. Use `python -B content/0.4.2/runtime_cases.py --schedule-fixture` for its input shape with preserved logical destinations. Lune verified 101 schedules, 808 transition thresholds and midnight boundaries against the exact WP4 resolver. The owner still needs actor identity bindings, route and anchor lookup, off-shift intake and danger recovery. A logical route ID cannot be treated as a single physical anchor. The authored eclipse clue and countdown visibility, event phase eligibility, and placement/access proof remain runtime acceptance cases.

Run `python -B content/0.4.2/runtime_cases.py` for manual test cases keyed by authored IDs. Each run must capture build SHA, actual setup and evidence. Counted coverage is 220 quests, 101 NPCs, 28 gates, eight bosses, 28 event variants and four cross-cutting cases. Tests declared by this output start as not run. F07 own-cast cancellation is implemented at the 0.3 checkpoint and still needs integrated verification.

Run `python -B content/0.4.2/placement_preview.py H` for isolated logical-world fixtures. It prepares open-entry room floor primitives and non-overlapping markers while leaving preview road corridors clear. A preview position is not a verified collision-free gameplay location. Supply hub geometry for the 21 non-expedition NPCs and validate accessibility in Studio before any placement becomes authoritative.

## Integration readiness

Run `python -B content/0.4.2/check_offline_integration.py` from the content worktree to verify cross-export IDs, providers, schedule rows, preview targets and secret disclosure. Existing Lune UI checks cover placeholder construction and local view behavior. These checks exercise offline content only.

Before importing into a combined build, obtain an accepted 0.3 SHA and exact contracts from the runtime owners. Required inputs are authorized UI and intake snapshots; verified world/route identities and the Hollowmere crosswalk; quest evidence and encounter contribution owners; durable reward and settlement verification; and B1/B2 results in isolation. Preserve unfinished storage and persistence changes in Claude's lane out of the integration baseline until Claude commits and hands them off.
