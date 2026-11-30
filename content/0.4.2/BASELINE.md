# Baseline reconciliation

The source of the 0.4 approvals is the founder message in Connect Codex Claude Code (message 5017df64-18d8-4d17-88ea-2f7f682d99af). The locked targets and ten packages come from the companion reply f779ea25-251f-4633-adea-ac846d8e3384. The earlier proposal supplies the approved named roster, neighborhood names and QoL detail.

Read [the original 0.3 handoff](references/Arcane_Extraction_0.3_FINAL_HANDOFF.zip), SHA-256 `EDC97D93343239DEDC6BC95442B68251FF204A80FB255131B3CFD7DFE44A6B1D`. The three local copies had the same hash. The 0.3 references in the table use paths relative to the archive's Arcane_Extraction_0.3 folder.

| 0.3 reference | Reuse and reconcile in 0.4 |
|---|---|
| FINAL_DECISIONS.md | Round 14 supersessions, approval limits, candidate defaults, original known blockers. 0.4 founder decision 2 supersedes the old art schedule. Balance defaults retain their provisional status. |
| specifications/GAMEPLAY_CONTRACTS.md A–C | Existing admission, eligibility, ghost/crime/Watch, inventory, Waygate, ownership and settlement rules. Integrate contextual actions with those owners. |
| specifications/GAMEPLAY_CONTRACTS.md D | Day/night, routine hooks, weather, notice boards and exactly 14 event concepts. Catalog EV IDs are local references. Map them onto accepted event IDs. Preserve championship-free event pool and Hollow King structure. |
| specifications/GAMEPLAY_CONTRACTS.md E–F | Existing housing, crafting, research, squads, permissions and Grand Exchange. Reuse proven durable transaction paths and keep exchange mutation gated until recovery is demonstrated. |
| specifications/IMPLEMENTATION_PLAN.md and QA_ACCEPTANCE.md | Nine earlier implementation packages and runtime gates. 0.4's ten packages build on this acceptance. Do not substitute new systems for missing 0.3 evidence. |
| design/specifications/CONTENT_CATALOGUE.md and design/MASTER_DESIGN.md | Vocabulary, regions, lineages, paths, spell IDs, approved NPC names and canonical faction names. |
| balance/FINAL_BALANCE_AND_ECONOMY.md and paired CSVs | Curves, repeatable balances, ledger sinks/sources, provisional gear brackets and complete balance-owned identifiers. Model results are test inputs. |
| balance/MONETIZATION_AND_LAUNCH.md | Preserve latest accepted founder policy and test with mocks. Surface conflicts if historical docs differ. No live commerce activation in this update. |
| source_reference/docs/CONTENT_T1.md and source_reference/src/shared/Config | Historical Hollowmere, housing and item IDs; old map IDs Map2 and Map3 are historical labels, not proof of persistent 0.4 mappings. Maintain canonical IDs and legacy aliases where needed. Preserve The Crooked Inn inside Lantern Inn district. |

Published repository refs observed with git ls-remote on 2026-11-29. main was `f7b3699304c23a0d47fd2f7446c7badf471c8497`. feature/update-0.25 was `46bbe940924769059a13f594f4c5e5d00cb1fa57`. No 0.3 ref appeared. The published base and archived reference are useful for structure and migration risk; the accepted 0.3 commit, test universe and actual integrated services remain unverified.

## G0 evidence and assumptions

- Record authoritative commit, approvals and current worktree status. Inventory actual Rojo mappings, Luau checks, CI, persistence schema, place IDs, teleport, events, content registry, migrations, profile ownership, achievement and access policies. Run documented local checks and fresh plus migrated multi-client smoke in a test universe. Mark missing evidence and owner.
- Produce a crosswalk for every new reference namespace. Keep existing saved item, spell, quest, map, property and collection IDs stable. Resolve ambiguous old IDs by explicit versioned mappings and migration tests. Keep the runtime region and historical place separate until verified. Catalog-only item/socket names, house lot fixtures and legacy aliases are proposed design. The district grid is topology for greybox, with coordinates, geometry, capacity and cover to verify in Studio.
- Keep old Hollowmere locations and working routes. Mark each historical container and extraction socket as retained or deliberately migrated, and account for all planned slots in 135. Preserve any extra valid route discovered in the accepted build pending founder choice on target reconciliation.
- New names, story interpretation, loot naming, starter reward bindings, timings, service desk coverage, quest replay selection, neighborhood layouts and behavior values are authored 0.4 proposals inside the approved scope. 0.3 exact tuning and reset tables remain canonical until validated. F06 approves the Moonspire Hollow King echo as the existing EV14 regional variant. Scheduling and eligibility bindings remain subject to runtime verification. The Bell Beneath Hollowmere route adds a new layer around the existing chapel/crypt puzzle.
- Open dependencies include accepted 0.3 code and branch, Roblox Studio and Rojo setup, published isolated places, auth for authorized testers, device list, live pathfinding and replication budgets, durable market, voice eligibility, housing preset support, gate and reward tuning, and commerce approval. No Studio runtime or external playtest was performed by this handoff. Escalate discrepancies that affect permanent ownership, rules, scope, paid rights or economy approval.

0.4.1 records pending per-ID work in the [historical migration registry](catalog/historical_migration.json). Track original gate and completion behavior until the accepted 0.3 source and migration fixtures establish the crosswalk. See the [dependency register](UNRESOLVED_DEPENDENCIES.md).

F01–F07 control the affected 0.4 definitions. F07 controls the standard extraction duration at eight seconds, superseding the five-second historical snapshot. Keep that snapshot intact for baseline reconciliation.
