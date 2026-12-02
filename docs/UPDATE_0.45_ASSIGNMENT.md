# Update 0.45 assignment (founder, 2026-12-02), preserved source

Verbatim-condensed copy of the founder's full 0.45 prompt so a fresh session can resume without the conversation. Requirement IDs used in `docs/UPDATE_0.45.md` refer to the section numbers here. Nothing was dropped: every bullet of the original is kept; only headings and connective prose are shortened.

## 1. Mission
Lead engineer / architect / security / QA. Deliver a secure, maintainable, genuinely playable baseline for 0.47. Engineering stabilization, not feature expansion. Correctness, security, maintainability and real gameplay over speed. Codex unavailable; Claude owns everything.

## 2. Baseline
- 0.4 final `f34e9d2` (reported 373 tests, fmt/lint/types/offline Rojo build passed). Security Phase A `f83f787` on `fix/update-0.45-security` (reported 392 tests, AE-SEC-001..006). Common base `54b4e8b`. Main = 0.4 final; old remote branches replaced by archive tags.
- Before implementation: verify checkpoints/worktrees unchanged; read AGENTS.md, CLAUDE.md, docs/DESIGN.md, PROJECT_STATUS.md, coordination docs; use latest handoffs (Codex Pre045: 02_REPOSITORY_AUDIT, 04_DOCUMENTATION_AUDIT, 05_PRE045_READINESS, 06_POST045_CONSOLIDATION_PLAN, 08_CLAUDE_PRE045_HANDOFF); establish design sources + acceptance criteria; exclusive ownership of the stabilization worktree; preserve historical checkpoints, unrelated worktrees, untracked files, local-only commits. Record missing sources and continue.
- Back up local-only `96fbd8d` with a remote archival tag after a sensitive-info check.
- Never commit error.log, account ids, credentials, junk files, unrelated workstation config.

## 3. Requirement tracking and context
- Keep this assignment as a persistent source; compact requirement register with stable IDs (requirement, status, evidence, blocker); second-pass omission check.
- Status vocabulary: existing verified / newly implemented / implemented untested / partial / verified / blocked / deferred. No silent omission, simplification or substitution.
- Compact execution checkpoint (branch+commit, current task, done/outstanding, modified files, tests+results, defects/blockers, next action), updated after each work package and before compaction. Recover from records after compaction. Targeted reads; no repeated ingestion of repo/archives/0.47 Bible. No excessive admin docs.

## 4. Documentation reconciliation
Preserve + correct + commit + integrate the CLAUDE.md / docs/DESIGN.md drafts. Reconcile: outdated startup instructions and checkpoint refs; authoritative 0.3 v1.1 incl. A01–A24; obsolete v1.0 archive refs; contract reroll (F05: Daily and Weekly only); neutral-status timer (approved "No neutral timer"); direct refs to the 58 aliases; approved 0.4 amendments; ownership/coordination instructions; STATUS.md, ARCHIVES.md, KNOWN_ISSUES.md, DECISION_LOG.md; 0.45 vs 0.47 boundaries. Don't discard doc work; don't resolve design contradictions by arbitrary gameplay changes. 0.47 Bible only for scope boundaries/compatibility.

## 5. Integration
Worktree/branch `integration/update-0.45` from `f34e9d2`; integrate `f83f787` preserving both histories, before substantial new work; no merge to main. Inspect conflicts in gameplay services, shared types/contracts, persistent data, remotes, world travel, extraction settlement, law/bounty, quest/contract progression, inventory, reward receipts, tests/fixtures. Known textual conflicts: SaveMigrations, fixtures/Saves, Characterization.spec, Corrective.spec. Manually inspect silent conflicts (Config/Data, RaidService). Preserve both branches' behavior; never drop functionality or protections; document material decisions; run initial integrated verification.

## 6. Save migration reconciliation
Two v19 histories; inspect real schemas/migrations/provenance/fixtures; v20 approved subject to validation; keep RiverDelivery migration and security migration; explicit policy for both v19 shapes (renumbering alone is not enough). Preserve v18 profiles, both v19 shapes, settled runs, bounty pairs, Contracts.CareerDone, item `cleansed`, inventory/storage ownership, permanent identity rights, quest/contract progress, entitlements, achievements/mastery. Fixtures for both v19 histories and earlier versions. Validate correctness, idempotency, interrupted-migration recovery, malformed/ambiguous handling, backward compatibility, ownership preservation, duplicate-reward protection, entitlement preservation, safe quarantine. No production resets, destructive migrations or silent loss. Revalidate Phase A: durable settlement before travel, nested save validation + quarantine, receipt integrity/duplicates, bounty-pair persistence, failure/rollback, CI workflow security. Review receipt capacity/lifecycle for long-lived profiles: duplicate protection must not become permanent progression failure; don't remove durable protections.

## 7. Outstanding 0.3 functionality
7.1 Communication: keep native proximity voice; dedicated squad comms and restricted Arcane Watch comms where supported; authoritative membership; no unauthorized listening/speaking; handle join/leave/disconnect/reconnect/role change; functional controls; Roblox moderation/privacy/eligibility. Supported APIs only (research official docs). Real eligibility + multiplayer voice validation deferred to 0.6. Unsupported parts: implement supported portions, keep gating, document.
7.2 Buyer-visible trade history: genuine completed transactions from authoritative records; items, prices, types, timestamps; integrated into market/trading UI; ownership + privacy; bounded/paginated; reuse durable records; transaction integrity; no private profile exposure; no mock data; consistent across reconnects/failures/migrations.
Review 0.3 acceptance criteria for other genuinely missing approved functionality; don't expand scope.

## 8. Outstanding 0.4 functionality
8.1 Hollowmere crosswalk: founder-authorized new canonical mappings for all 58 (historical equivalence not required). Use placements, districts, container types, loot classes, access, quest deps, runtime ids, catalogue needs. Preserve 135 containers, ids, loot behavior, persistent refs. Prevent duplicates (containers, rewards), wrong districts, broken objectives, lost refs. Document as new canonical mappings; validate; keep genuinely incompatible ones as explicit unresolved items. No repeat historical searches.
8.2 World verification vs spec: 4 regions, 4 neighborhoods, 40 districts, 101 NPCs, 220 quests, 630 sockets, 28 gates, 32 enemy types, 8 permanent bosses, 5 quest encounters, 4 event boss variants, 14 event types, 28 variants, 20 puzzles, Daily/Weekly/Grand/Career contracts, scheduled NPC services, regional loot tables + permits, functional UIs. Definitions are not proof: verify objectives, interactions, progression, consequences, reward settlement. Data-driven for breadth, gameplay for distinct mechanics. Fix confirmed defects. 30-day Grand rotation stays provisional.

## 9. Code review (risk-based; gate before 0.47)
9.1 Architecture: ownership, module boundaries, dependency direction, shared contracts, client/server separation, authoritative state, cycles, init order, lifecycle, coupling, duplicated logic, global mutable state, extensibility. Fix meaningful problems; avoid god services, duplicate authorities, uncontrolled cycles, needless frameworks, speculative refactors, broad rewrites; every refactor justified.
9.2 Security: remote validation, server authority, inventory, currency/XP, rewards, combat, movement, quest evidence, contracts, market/trade, extraction, crime/police/bounty, housing/storage, crafting/research, entitlements, lineage/Path/spells, event rewards, boss contribution, secret claims, rate limits, replay, duplicates, malformed payloads, races. Fix confirmed vulns + negative tests; never weaken security.
9.3 Reliability: disconnect/reconnect, shutdown, failed saves/teleports, duplicate transactions, partial ops, interrupted crafting/research/extraction/settlement, full inventory, profile load failures, respawns, concurrency, event shutdown, encounter wipes. Quarantine uncertain ownership.
9.4 Code quality: dead/obsolete code, duplication, dangerous assumptions, wrong types, naming, swallowed errors, leaks, unreleased connections, unmanaged tasks, unbounded collections, needless polling, repeated expensive work, fragile timing, unexplained security constants, misleading docs. Refactor only with concrete benefit.

## 10. Studio testing (authorized; no publish, no production data)
10.1 Startup/world integrity: startup, init, spawning, geometry/districts, NPC/enemy spawns, loot, gates, local region transitions, housing, UI init, error-free play.
10.2 Core loop CAST → LOOT → ESCAPE → UPGRADE: casting, mana, damage/mitigation, cooldowns, interruptions, movement/sprint/dodge, equipment bonuses, enemy combat, loot, inventory transfers, equipment loss, extraction channel, settlement, return, buying, progression; success and failure.
10.3 Combat/law: PvE, local PvP, downed, revive, finish, death, Ghost protection, crimes, wanted, police, arrest, confiscation, protected equipment, local squads, boss vulnerability/phases.
10.4 World content: tutorial/onboarding, main, side, alternate paths, Watch, Hollow Hand, merchant commissions, crafting, escort, timed gathering, legal/illegal salvage, hidden quests, all contract categories, NPC schedules/services, regional events, event bosses, permanent bosses, puzzles, temporary gates. Data-driven breadth + gameplay for critical mechanics; never claim all 220 quests manually played unless true.
10.5 Economy/inventory/progression: gold, ownership, capacity, storage/vaults, housing chests, presets, market, trading + history, crafting, research, enhancement, insurance, XP/levels, spell mastery, lineage/Path, Ascension, permanent progression, Grimoire, contracts, achievements; no duplication via death/extraction/reconnect/repeat. Existing 0.3/0.4 scope only.
10.6 Interfaces: HUD, spell controls, inventory, equipment, loot search, quest journal, contract board, district info, events, NPC services, market, trading, trade history, housing, storage, progression, Grimoire, settings: readability, clipping, interaction failures, broken transitions (placeholder visuals OK).
10.7 Preliminary performance: script time, memory, instance counts, NPC/enemy updates, event overhead, replication, UI update rate, connection cleanup; fix obvious defects; not a certification.

## 11. Defects
Reproduce, classify (P0 data loss/ownership/currency corruption/fundamental failure; P1 major gameplay failure/security vuln/severe blocker; P2 significant functional/reliability; P3 minor), root-cause, fix in scope, regression test, revalidate. No unresolved P0/P1 at acceptance. Don't disguise defects as future design.

## 12. Deferred external verification
Published travel/persistence: implement + locally validate; published verification stays an activation gate. Deferred to 0.6: external multiplayer, published concurrency, physical mobile perf, real voice eligibility/communication, device optimization, external commerce. Keep flags/gates; don't activate unverified features. Record missing evidence and affected criteria.

## 13. Execution
Order: baseline+requirements → docs → branch → integration+save → initial verification → 0.3/0.4 closure → architecture/security/reliability review → Studio → defects → final acceptance + omission audit. ≤2 concurrent subagents, only for concrete benefit; no recursive delegation. Targeted tests during work, full suites at gates. Commit coherent verified batches; push to the stabilization branch; resumable checkpoints. Continue independent work when blocked. Interrupt founder only for unauthorized irreversible design decisions, data-loss risk, external access blockers, unsupported platform capabilities affecting core requirements, unresolvable critical conflicts. Live progress messages use numbered work packages.

## 14. Final acceptance
Full suite: format, lint, types, all tests, offline Rojo build, migration + security regressions, required Studio verification, integration consistency, worktree cleanliness, commit + remote verification. Record real counts. Keep both branches' tests; never weaken/disable tests. Separate final review challenging merge resolutions, silent conflicts, migration defects, security regressions, missing functionality, duplicated authority, architectural regressions, coverage gaps, unsupported claims, open P0/P1, skipped requirements. Internal Claude review, not independent. Zero unaccounted requirements.

## 15. Definition of done
0.3 outstanding complete where platform permits; feasible 0.4 complete; 58 aliases resolved+validated (or explicit blockers); 0.4 + security integrated; saves reconciled; reviews done; vulns fixed; no open P0/P1; Studio verification done; checks pass; gates enforced; every requirement has evidence; branch committed, pushed, clean; limitations disclosed; suitable for 0.47. Otherwise report incomplete / conditionally ready.

## 16. Boundaries
No 0.47, no 0.5 art, no unapproved major systems, no progression/economy redesign, no monetization changes, no art direction change, no final assets, no publish, no real purchases, no production resets, no credentials/account ids, no edits to unrelated worktrees, no deleting history/local work, no force-push, no merge to main, no Codex dependency, no fabricated evidence.

## 17. Final handoff (one report)
1 branch + SHA; 2 integration strategy + checkpoint verification; 3 0.3 outstanding + resolution; 4 0.4 outstanding + resolution; 5 crosswalk; 6 save schema + migrations; 7 architecture findings; 8 security findings/fixes; 9 defects by severity (found/fixed/open); 10 automated results; 11 Studio scenarios + results; 12 performance; 13 requirement coverage + omission audit; 14 blockers + untested; 15 deferred gates; 16 worktree + remote verification; 17 post-acceptance main consolidation plan; 18 recommendation (ready / conditionally ready / not ready). Paths, commits, evidence; separate facts, assumptions, untested and provisional. Stop before main merge or 0.47.
