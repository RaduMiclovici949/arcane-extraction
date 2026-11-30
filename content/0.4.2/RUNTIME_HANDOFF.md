# 0.4 integration handoff for 0.3 WP3

Reviewed source checkpoint `ef38cd80a62a01727a7173e79c47ee7335f830b1`. Source inspection only.

## F07 extraction cases

`Config/Maps.ChannelSeconds` is eight. `ExtractionService` subscribes to damage and status interruption and checks range at runtime. No path was found from the player's own accepted spell cast to cancellation. Runtime owner: wire the authoritative accepted-cast path to the extracting player's active channel and verify whether rejected requests leave the channel unchanged. Temporary event signaling and fallback bindings remain dependent on the scheduler and world owner.

| Case | Setup | Expected committed behavior | Runtime result |
|---|---|---|---|
| F07-duration | Eligible player begins at a permanent gate | No settlement before eight server seconds; one successful extraction at completion | Pending |
| F07-damage | Eligible channel in progress; server records damage | Cancel and grant no extraction outcome | Pending |
| F07-cast | Eligible channel in progress; server accepts player's spell cast | Cancel and grant no extraction outcome | Pending |
| F07-area | Eligible channel in progress; player leaves authorized range | Cancel and grant no extraction outcome | Pending |
| F07-window | Begin during a verified temporary event window; close or obstruct it in flight | Apply accepted in-flight closure and hazard policies, using the event instance and authored gate ID | Pending |
| F07-terminal-race | Competing extraction, death and disconnect outcomes | One terminal result with durable settlement and no duplicate reward | Pending |

## WP2 and WP8 view integration

The offline selectors take filtered, authorized snapshots. Before binding, the client/runtime owners must identify the inventory metadata and revision, available menu capabilities, discovered destination records, facility authoritative state and server-clock reference, and viewer-permitted property/social records. Validate each selector with fresh and stale snapshots, mobile and keyboard input, reconnect, withdrawn access and unavailable data. The selector never commits a purchase, claim, permission or action.

## WP9 collection contract

Use `python -B -X utf8 content/0.4.2/calibration.py --observations path/to/samples.csv`. Columns are `buildSha,cohort,scenario,metric,sampleId,unit,value`. Use independent observation IDs within each build/cohort/scenario/metric group, record scenario setup and compare like-for-like cohorts. Metrics and units are declared in the script for quest XP/gold, extracted loot value, XP per hour, redeploy time and encounter clear time/damage. Separate real sessions from synthetic fixtures. Without observations the report only describes authored coverage.

## World preview

Use `python -B -X utf8 content/0.4.2/greybox_plan.py H --cell-studs 100 --road-studs 12` for example preview dimensions. JSON contains primitive centers and sizes, one footprint per district and one road per reciprocal grid edge. Dimensions are preview inputs. No absolute world placements for gates, anchors or legacy sockets are defined by the authored grid. Import into an isolated preview with an approved origin and keep Hollowmere's working routes until the historical crosswalk is accepted.
