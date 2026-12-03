# Decision log

- The founder roadmap in PROJECT_STATUS controls scheduling. Final visual, animation and audio production moves to 0.5 after accepted 0.4. Older archive statements about 0.4 final visuals remain historical.
- 0.3 final decisions and the approved master design govern 0.3. Candidate balance and architecture values retain provisional status.
- 0.4.2 preserves the 67 numbered founder decisions. F01–F07 supersede conflicting historical text on their specific subjects. See [runtime contract](docs/coordination/v1/runtime.md) for the implications and the archive FOUNDER_DECISIONS for the approval register.
- ~~A01–A24 are unresolved~~ (superseded): the 0.3 v1.1 zip (`95defb8e…`) contains `APPROVED_DEFAULTS_A01_A24.md`; v1.0 references are obsolete.
- ~~Main is the 0.25 code baseline~~ (superseded): main is 0.4 final `f34e9d2`.
- New decisions should record date, approving person, source, scope, affected contract/version and any superseded decision.

## 2026-12-03 — founder, Update 0.46 acceptance (scope: 0.46; supersedes "awaiting founder acceptance")
- **Accepted:** the technical closure of Update 0.46 at `c09b778`, including the documentation follow-up `a307f87` (`docs/UPDATE_0.46.md`). Merged into `main` and tagged `v0.46`.
- **Autonomous design decisions:** every decision in the UPDATE_0.46 autonomous-design log, and every value marked `[DEFAULT] (0.46 autonomous design)` / "Claude 0.46", is approved as a **provisional development default**, subject to future design reconciliation and balance calibration.
- **Still tracked, not lifted:** external gates (B1 published travel / persistence, B2 multiplayer, voice eligibility, A24 real purchases), approved deferrals and remaining limitations stay open and explicitly tracked (KNOWN_ISSUES, register `docs/audits/0.46/`).
- **Not authorized by this acceptance:** publication, live monetization, production feature-flag activation, bypassing any external verification gate.
- **Next:** 0.47 is not started. Its Master Bible must first be reconciled against the accepted baseline `docs/BASELINE_0.46/`.

## 2026-12-03 — founder, Update 0.46 decisions FD46-01..06 and delegated creative authority (scope: 0.46)
- FD46-01..06 answers are recorded in `docs/audits/0.46/README.md` (neighborhood relocation, Mythical/Divine collectibles, secret claims across Ascension, Star Shard, container leftovers vs reserved drops, functions for three NPCs).
- Claude has delegated creative authority for details the sources leave open; each use is marked in code and listed in the UPDATE_0.46 autonomous-design log.

## 2026-12-02 — founder, Update 0.45 authorization and assignment (scope: 0.45)
- Integration branch `integration/update-0.45` from `f34e9d2`, merging security `f83f787` with both histories. No main merge, publish, live purchases, production resets or 0.47 work.
- Save **v20** reconciles the two v19 histories (RiverDelivery vs SettledRuns + Law), keeping all legitimate data. Supersedes the "keep one v19" options.
- Claude assigns new canonical mappings for the 58 Hollowmere aliases; historical equivalence not required. Containers, runtime ids, loot and quest compatibility preserved. Supersedes "do not treat proposed pairings as approved".
- Squad / Watch communication and buyer-visible trade history are completed in 0.45; real voice validation is a 0.6 gate. B2 (multiplayer) is 0.6.
- F05 contract rerolls apply to the Daily and Weekly boards only; the 30-day Grand rotation stays provisional.
- Ghost status: "No neutral timer" (GC §B) is the approved rule; the built 180 s timer is a recorded conflict (KNOWN_ISSUES KI-045-01), not changed by 0.45.
- `96fbd8d` backed up as tag `archive/coordination/shared-contracts-96fbd8d`; its backlog item kept in PROJECT_STATUS pending scope review.
- Roadmap: 0.45 → 0.47 → 0.5 → 0.6 → Closed Alpha → 0.7 → 0.8 → Beta → 1.0.
