# Task ownership

| Owner | Write scope |
|---|---|
| **Claude, integration/update-0.45 (current, 2026-12-02)** | **Whole 0.45 assignment (Codex unavailable): integration, saves, runtime, docs, tests. Rows below are the historical 0.3/0.4 lanes.** |
| Claude, feature/update-0.3 | Gameplay architecture, runtime systems, server/client code, persistence, combat, economy, progression, runtime adapters and tests |
| Codex, content/update-0.4 | Offline 0.4 data and content, validators, documentation, independent exact-commit review and coordination |
| Integration maintainer, integration/update-0.4 | Approved cross-lane integration, combined tests, conflict resolution with the affected owner |
| Codex with Claude review, coordination/shared-contracts | Shared schema, coordination documents, compatibility and migration plans |
| Founder | Policy changes, acceptance, production, stable main |

Codex-authored catalogs live outside runtime code until bindings pass G0. Any edit outside a lane requires an explicit handoff naming paths and expected base SHA. Reserve shared paths in the handoff before editing. Each agent writes in its own worktree.
