# Coordination

## Current state (2026-12-03)
- `main` = Update 0.46, founder-accepted, tag `v0.46`. Codex has been unavailable since 0.45; Claude is the only implementation lane. The table and steps below are the 0.3 / 0.4 two-lane protocol, kept for when a second lane returns.
- **Next:** design reconciliation of the 0.47 Master Bible against `docs/BASELINE_0.46/`. No 0.47 implementation without founder authorization.
- **Engineering standards in force:** `docs/CODING.md` checklist; `tools/check.ps1` (StyLua, Selene, luau-lsp strict 0 errors, Lune tests) before every commit; one data owner per save field, new field = DataVersion bump + `Util/SaveMigrations` step + `SaveGuard.RECORDS` entry; remotes only in `Shared/Net`, validated types → range → rate → state → rules; config is data; player text in `Config/Strings` (`tests/Strings046.spec` rejects new inline literals); touch actions through `Client/Util/TouchActions`; Studio-only debug hooks; requirement status changes through the 0.46 register workflow (`docs/audits/0.46/`, `tools/audit/`); VERIFIED_RUNTIME only with recorded Studio evidence.

# 0.3 and 0.4 coordination (historical protocol)

| Branch | Write owner | Assignment |
|---|---|---|
| coordination/shared-contracts | Codex with Claude review | Shared documentation, schema and compatibility changes |
| feature/update-0.3 | Claude | Accepted 0.3 work packages, domain services, persistence, authoritative receipts, adapters |
| content/update-0.4 | Codex | 0.4 catalogs, assets, authoring, content QA and design bindings |
| integration/update-0.4 | Integration maintainer | Bring in reviewed commits, resolve integration issues with the owning lane, run cross-lane tests |
| main | Founder / maintainer | Stable source checkpoint and release authorization in worktrees/stable-main |

Claude owns runtime semantics. Codex owns content definitions. World and service owners jointly approve each crosswalk. The founder owns policy changes, milestone acceptance and production authorization.

1. Start with the status file and archive authority. Record the exact base and planned paths before a work package. Give each writer its own checkout.
2. Bring cross-lane interface changes through coordination with both owners. State affected IDs, compatibility, migration, rollback, required tests and the approving commit. Compatible additive changes can stay within v1. Breaking changes require a new major contract and an explicit dual-read or migration plan.
3. Put each handoff in the lane's commit or review record. Include owner, source and base SHAs, changed paths, contract version, migration and rollback, tests and exact results, unresolved dependencies and the next gate. Use PASS, FAIL, BLOCKED or NOT RUN for each lane. Keep the shared status file under coordination ownership.
4. Integrate an approved, exact SHA from each lane after both identify the shared contract revision. Inspect overlap before integration. Validate fresh and migrated fixtures, concurrent and retried receipts, rollback and Studio evidence. Return issues to the owning lane and record the tested combination. Main merge, push and publication require explicit authorization.

0.3 starts with G0 and 0.25 runtime acceptance, then the founder-approved first work package. 0.4 can prepare offline content and QA against these contracts. Runtime import and enablement require the accepted 0.3 source and verified G0 crosswalk. Use isolated test places and synthetic profiles.
