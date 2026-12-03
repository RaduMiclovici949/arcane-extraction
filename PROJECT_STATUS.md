# Project status

| Milestone | Scope and gate |
|---|---|
| 0.25 — Foundation and Stability | Done. B1/B2 runtime acceptance still pending (B2 moved to 0.6). |
| 0.3 — Core gameplay | Done (`feature/update-0.3` @ `54b4e8b`; G0 waived by founder). |
| 0.4 — World and content | Done; on `main` @ `f34e9d2`. |
| 0.45 — Security and engineering stabilization | Done; founder-accepted 2026-12-02, tag `v0.45` (`docs/UPDATE_0.45.md`). |
| **0.46 — Completeness audit and remediation** | **Done; founder-accepted 2026-12-03.** On `main`, tag `v0.46` (`docs/UPDATE_0.46.md`). Baseline for future design: `docs/BASELINE_0.46/`. No publication, live monetization or production flag activation. |
| 0.47 — Ascendant Age: gameplay, content, depth, progression, UX | Not started. Its Master Bible must first be reconciled against the accepted 0.46 baseline (`docs/BASELINE_0.46/`); implementation needs a separate founder authorization. |
| 0.5 — Premium art and audio | Use the 0.5 production package after 0.47. Golden sample approval precedes production. |
| 0.6 — Optimization, multiplayer, devices | Real multiplayer (B2), voice eligibility and device validation. |
| Closed Alpha | After 0.6. |
| 0.7 — Commercial, social, professions, retention, growth | Future. |
| 0.8 — Art for 0.7 | Future. |
| Beta | After 0.8. |
| 1.0 — Launch | Requires explicit release authorization. |

Founder sequence 2026-12-02 (Codex Pre045 handoff `01_PROJECT_STATE.md`); 0.46 inserted by the founder on 2026-12-02 and accepted on 2026-12-03.

## Backlog (pending scope review)

1. **Lineage Evolution through Ascension** (recorded 2026-11-30 as "0.7 — The Ascendant Age backlog", local commit `96fbd8d`, archived as tag `archive/coordination/shared-contracts-96fbd8d`). A deterministic free-to-play route to Divine lineages; mechanics and eligibility to be finalized. The "Ascendant Age" name now belongs to 0.47, so the milestone for this item is unassigned until the founder's scope review.

See [baseline and runtime evidence](docs/coordination/STATUS.md), [current issues](KNOWN_ISSUES.md) and [source archive index](docs/coordination/ARCHIVES.md).

## 0.4 content lane / WP1 offline import

- Base `0fbacaefa41ded757819febecba2a5bfd1824845`. Shared contract v1. The 0.3 v1.1 package supplies the A01-A24 register and cross-update requirements.
- Imported the [0.4.2 authored content](content/0.4.2/CONTENT_LANE.md), including schedules, dialogue, F01-F07 definitions, and historical reservations. Archive self-tests passed. Studio and runtime integration were not run.
- Latest inspected Claude checkpoint `0e02032` contains the founder-approved Pristine Taste correction. Accepted 0.3 source and B1/B2 evidence remain pending for G0.
- Next batch: enumerate unresolved bindings for quest evidence, service providers and world anchors, then reconcile legacy Hollowmere sockets against accepted source.

### 0.3 WP1 dependency update

- Claude advanced to `2509761f848f11aaba8ce0f5764181138be96780`. The handoff records a founder waiver for 0.3 G0 entry and explicitly records B1/B2 as not run. The waiver supplies no runtime acceptance evidence for importing 0.4 content.
- Runtime crosswalk v1 binds legacy Map1 to H and leaves Map2 and Map3 pending. The 0.4 catalogue keeps physical sockets and gate mappings pending. Claude's checkpoint retires FishingForDinner. 0.4.2 requests a one-time history migration to RiverDelivery. The history transfer and replay behavior remain unverified. Preserve the legacy ID and ask the runtime owner to specify the migration in the contract handoff.
- ReceiptService exposes a claim primitive. F01 durable ordered extraction proof and the F02/F03 eligibility emitters still require their service bindings. Do not treat the receipt primitive as encounter or quest integration.
- Catalogue import commit `841f3247ea2135326ea40bf8f1b1e7574c10a56e`. Archive validation and 29 negative fixtures passed, shared v1 schema checked 1,636 records across eight catalogues, and pinned checks passed with 173 tests.

### 0.4 WP1 pending binding inventory

- Base `51f7eb2dbacd1a9083c536317d91a02750400bbe`. The [binding inventory](content/0.4.2/CONTENT_LANE.md#pending-binding-inventory) validates and enumerates 259 quest evidence predicates across 25 source types, 90 providers and 1,241 world anchors. Coverage and three invalid fixtures passed. All rows remain pending. Runtime and Studio: NOT RUN.
- Claude checkpoint `2509761` supplies a claim primitive and post-commit ledger event shapes. Owners still need to provide the authorized quest evidence producers, service provider permissions and world anchor resolution before any activation. Next offline batch: reconcile the historical Hollowmere crosswalk against the available source and identify bindings still dependent on geometry.

### 0.4 WP1 Hollowmere reconciliation

- Source inventory added for 135 socket locators and loot types, five distinct gates, and 12 quest IDs. Pinned StyLua and Lune checks passed; all source gate names and quest IDs match the historical register. Studio and migration replay: NOT RUN.
- Next: verify the 58 reserved mappings and the remaining 77 dispositions against accepted world geometry. Preserve existing gate availability and quest history until that handoff.

### 0.4 WP4 offline world acceptance checklist

- Validated 40 districts, 630 sockets, 28 gates, four neighborhoods and 58 historical reservations. JSON output is reproducible. Three invalid gate cases were rejected. No Studio or runtime activation.
- Claude commit `af8842ec87b0f42f56062b9650c9ab9e3858194f` adds WP2 identity, combat and save v10. The handoff reports Tavern identity smoke testing and open combat calibration. It supplies no new world or quest binding evidence.

### 0.4 WP7 offline Grimoire and Atlas entries

- Exported 134 records from the 0.4.2 catalogues. Validated counts, secret reveal fields, and three wrong-region reference failures. No runtime or Studio testing.
- Spell and identity entries need the 0.3 registry handoff. Discovery flags, mastery, milestone and reward bindings remain pending. No shared schema or runtime source was changed.

### 0.4 WP3 and WP5 offline content implementation

- `python -B -X utf8 content/0.4.2/npc_quest_content.py --json` exports all 101 NPCs (808 schedule windows), 90 intake providers and 220 complete quests/templates in prerequisite order. It retains authored dialogue, interactions, disclosures and rewards, and indexes the quests offered by each giver. Coverage and four invalid-content fixtures passed.
- For WP3 bind world clock minute, verified route/anchor IDs, danger interruption and eligibility-preserving intake. For WP5 bind authorized receipt emitters and rewards through runtime v1. Eligibility and claims remain server-owned. Studio and live integration were not run.

### 0.4 WP4 and WP6 offline regional implementation

- `python -B -X utf8 content/0.4.2/regional_content.py --region H` exports one regional slice; omit the filter for all four. Packets include neighborhood, districts, loot placement definitions, gates, anchors, secrets and migration reservations. Coverage also includes 32 enemies, eight permanent bosses, five quest encounters and 28 variants of 14 event systems. Tests rejected duplicate-award configuration, idle credit and wrong-region quest encounters.
- WP4 needs verified geometry and historical socket dispositions. WP6 needs combat archetype mappings, phase target/encounter ownership, scheduler and authorized contribution receipts. Physical loot follows custody rules; personal claims stay separately scoped. All bindings pending. Studio: NOT RUN.

### 0.4 WP7, WP2 and WP8 offline projections

- WP7 `identity_grimoire.luau` loads the real 0.3 registries via Rojo and Lune. An isolated snapshot of `af8842ec87b0f42f56062b9650c9ab9e3858194f` verified 62 spell, 49 lineage and 12 Path IDs. For an updated projection, copy the script into the same relative location in an isolated runtime snapshot, generate its sourcemap and run it with Lune. No runtime checkout was edited. Mastery, disclosure, durable achievements and milestone rules still need the owning progression services.
- WP2/WP8 `neighborhood_directory.py` prepares authored destination and facility labels for all four safe hubs. Case-insensitive neighborhood and facility searches and empty results passed. Live navigation, property ownership, availability, visitor permission and privacy are runtime-owned.
- The NPC/quest and regional exports contain restricted and undiscovered content. These are server-side authoring inputs; runtime disclosure must come from authorized views. Studio and runtime integration were not run.

### 0.4 WP2/WP8 presentation selectors

- Lune checks passed for combined inventory search/filter and stable sorting, detached view rows, directory search, menu capability filtering, combat HUD visibility and facility countdowns. These are offline Luau components. A countdown reaching zero does not make a facility claimable.
- Client controllers need owner-approved authorized snapshots for inventory metadata, menu capabilities, discovered destinations, settings, property/visitor access, social permissions and facility state. No remotes, save fields or runtime services changed.

### 0.4 WP9 calibration, geometry preview and WP3 contract review

- Added calibration summaries for authored quest/reward, loot pool and boss phase counts, with grouped sample statistics for measured economy, progression and encounter observations. Synthetic percentile and rejection checks passed. No real balance measurements supplied.
- Validated four deterministic greybox plans against authored district adjacency; nonreciprocal roads rejected. Physical placements and Studio tests remain pending.
- [Runtime handoff](content/0.4.2/RUNTIME_HANDOFF.md) records exact snapshot expectations and F07 cases against Claude WP3 `ef38cd8`. Eight seconds confirmed from source. No own-cast cancellation path found. Integration adapters await owner-approved runtime signatures and authorization semantics.

### 0.4 functional UI placeholders

- Offline Roblox UI shell added with 11 sections, wide/touch tab layouts, inventory search projection, objective selection and HUD/touch state controls. Lune creates and checks Roblox instances in both layouts. Live view models and click paths in Studio remain untested. The mount attaches local tab buttons only and sends no runtime requests.
- WP2/WP8 dependencies remain the owner-supplied authorized snapshots, intent handlers and Studio/device verification. No visual production assets added.

### 0.4 world previews and integration fixtures

- Four deterministic placement plans passed source coverage, distinct marker positions, and room/road bounds checks. Coverage: 630 loot sockets, 28 gates, 32 enemy habitats, 80 expedition NPC work markers, and 1,038 district anchors. Hub placement and Studio accessibility are pending.
- Added keyed test scenarios for 220 quests, 101 NPCs, 28 gates, eight bosses, 28 event variants, and accessibility, progression, UI and multiplayer. Runtime: NOT RUN. Lune independently verified all 808 authored schedule transitions and midnight boundaries against the WP4 resolver in `ed9b4db`. Physical bindings and provider authorization remain pending.
- [Runtime handoff](content/0.4.2/RUNTIME_HANDOFF.md) retains the acknowledged F07 corrective item. Claude-owned source and shared contracts were not edited.

### 0.4 offline integration checkpoint

- Added reproducible cross-export checks for authored quests, NPC schedules, placement targets and secret disclosure. Runtime cases remain unexecuted.
- Updated F07 to reflect Claude's committed own-cast cancellation in `0e15906` and the reported single-client check. Independent integrated and multiplayer evidence is pending.
- [Integration readiness](content/0.4.2/RUNTIME_HANDOFF.md#integration-readiness) tracks the accepted runtime SHA, authorized views and evidence, verified physical bindings, and B1/B2. No changes to the 0.3 worktree or runtime.

### 0.4 final independent Studio preview batch

- Eight local Studio places now build from authored layouts with placeholder geometry, anchor IDs, interactive mock UI, a Studio-only developer panel and visual registration examples. Validation parsed every serialized place, compiled client/modules and checked asset classes and replacement guards. Studio walk-through and integrated runtime tests were not run.
- The [preview guide](content/0.4.2/studio_preview/README.md) records how to build/open the previews, replace visuals and run stabilization fixtures. 0.4.5 reuses authored cases; real multiplayer remains not run and deferred to 0.6. Runtime bindings, live permissions, geometry acceptance and test profile adapters remain pending.

### Independent production tooling WP1-WP7

- [Commands and limits](content/production_tools/README.md) cover asset validation, combat/economy probes, rule fixtures, benchmarks, preview security, localization and aggregate analytics.
- Validated 1,429 authored visual IDs and 1,571 text keys. Isolated runtime checkpoint `0e15906` ran six rule areas and 7,056 combat build cases. The economy probe ran two 128-account, 100-hour synthetic cohorts and re-ran the original probes. No match, economy or performance measurements were collected.
- WP1 commit `3098caa`; WP2/WP3 commit `7cd6a78`. Blender batch execution, final assets and runtime inspection remain pending. Studio, Studio MCP and Claude's worktree were untouched.

### Offline security and recovery assessment WP1-WP10

- [Security tools and risk register](content/security/README.md) pin `0e159069096897a9371bab94cabb95c634faa686`. A verified full local source bundle restored 12 refs. Seven branch SHAs matched the authorized remote.
- Existing committed suite: 310 passed. New UID conservation: eight seeds and 1,024 pure operations passed, plus 14 save fixtures and 128 receipt identifiers. Inventory: 41 request declarations bound, zero discovered RemoteFunctions, no credential-shaped matches in the pinned snapshot.
- No P0 confirmed. Two P1 source gaps remain for exact save acknowledgment and nested profile validation. Runtime, published persistence, and multiplayer scenarios remain unverified. No changes to runtime code or production workflow.
