# Coordination handoff — 2026-12-02 (current)

- **Update 0.45** in progress on `integration/update-0.45` (worktree `integration-0.45`), base `main` = 0.4 final `f34e9d2`, security `f83f787` merged. Claude owns the whole assignment; Codex is unavailable. Status, register and evidence: [`docs/UPDATE_0.45.md`](../UPDATE_0.45.md).
- B1 (published travel and persistence) is still an activation gate. B2 and voice eligibility are 0.6.
- Archives: [index](ARCHIVES.md). Use the 0.3 **v1.1** zip; v1.0 is obsolete.

The 2026-11-30 handoff below is **historical** (main, G0 and A01–A24 statements there are superseded; see `DECISION_LOG.md`).

## Coordination handoff — 2026-11-30 (historical)

- Local and remote main: `46c274b13d59ca2b5e83b8541175afbf2daf0e90`, second 0.25 corrective batch. Founder reported Codex approval and merge. GitHub exact-SHA [Checks](https://github.com/RaduMiclovici949/arcane-extraction/actions/runs/46328023256/job/141551203680) passed. Checkout originally clean on `feature/update-0.25` at the same SHA, with ignored `.claude/` and `sourcemap.json`.
- **B1 BLOCKED / runtime NOT RUN here.** The exact baseline has an empty `Config/Places.ById` and no passing isolated published run was available. Founder/test owner supplies environment and exact-build evidence of real cross-place travel, durable saves, session ownership and settlement across failure/rejoin.
- **B2 NOT RUN here / unverified.** The 0.25 evidence records single-client and unit/fake coverage. No 2–3 client run evidence was available. Founder/test owner records squad, PvP/Watch, concurrent loot/extraction, disconnect and movement scenarios with server and client logs. Use [0.25 runtime procedures](../UPDATE_0.25.md#founder-instructions-the-remaining-release-tests-b1-b2).
- **0.3 G0 pending.** Finish B1/B2 and record founder acceptance. Verify service and storage ownership and the source/config crosswalk before WP1. No accepted 0.3 runtime checkpoint was identified.
- **0.4 G0 pending.** Reconcile historical Hollowmere containers, gates and quests against accepted source. The 58 planned container reservations are a subset of the 135-slot baseline. Retain valid routes and saved IDs until each binding or migration has evidence. Track the archive's G0-01 through G0-04 and WP runtime dependencies.
- **Approval evidence.** The 0.4.2 archive contains the 67 numbered decisions and the explicit F01–F07 register. A separately identified A01–A24 approval register was not found in the available handoffs or chat preview. A01–A24 remain unverified individually. Founder supplies the original register before any work that relies on those labels.
- **Design checks PASS.** 0.4.2 archive validator and its 17 original plus 12 amendment negative fixtures passed offline.

Archive directory on this machine is `C:/Users/radum/Documents/ChatGPT/arcane extraction`. Read `Arcane_Extraction_0.4.2_Claude_Code_Handoff.zip` (SHA-256 `07549bff4222b605f2aca3e4f9f04b136d41061bc4c17d569ce5f04ad1a22387`). It embeds `references/Arcane_Extraction_0.3_FINAL_HANDOFF.zip` (SHA-256 `edc97d93343239dedc6bc95442b68251ff204a80fb255131b3cfD7dfe44a6b1d`, also in the local 0.4.1 package). Start with 0.3 FINAL_DECISIONS, GAMEPLAY_CONTRACTS, IMPLEMENTATION_PLAN, QA_ACCEPTANCE and CONTENT_CATALOGUE. For 0.4 use FOUNDER_DECISIONS, INTEGRATION_CONTRACTS, FINAL_VERIFICATION, the catalog and UNRESOLVED_DEPENDENCIES. F01–F07 supersede conflicting historical design on their specific topics. Keep candidate tuning provisional.

See the [synchronized archive index](ARCHIVES.md) for all four handoffs and the [current roadmap](../../PROJECT_STATUS.md) for milestone precedence.
- **Local 0.25 checks PASS.** The pinned StyLua, Selene, Rojo, Luau LSP and Lune checks ran against the coordination checkout with no gameplay changes. Lune reported 173 passed, zero failed. This leaves B1 and B2 open.
- **Local contract checks PASS.** All four archive ZIPs passed CRC checks. Each supplied manifest passed. The 0.4.2 schema validated 1,636 records across eight catalogs. Supplemental schema accepted seven valid fixtures and rejected seven defective fixtures.
