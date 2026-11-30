# Coordination protocol

Read [ownership](TASK_OWNERSHIP.md) and use [the handoff record](HANDOFF_TEMPLATE.md). [Detailed protocol](docs/coordination/README.md).

1. Start with branch, HEAD and status. Read PROJECT_STATUS, KNOWN_ISSUES and only the relevant specification and contract sections.
2. Pick one work package and list paths, dependencies, approval and validation before editing. Preserve local edits. If a shared path or contract needs a change, hand it off to its owner before writing.
3. Run targeted tests first, then the pinned repository checks at handoff. For content, validate references and schema, compare IDs against the previous revision and run archive fixtures. Report actual exit codes. Capture unfiltered errors directly.
4. Review the exact base-to-head diff and changed callers. Use graphs and symbol lists to find source. Read the actual source and fixtures before drawing conclusions. Keep review findings scoped to affected behavior.
5. Integrate reviewed commits in the integration lane after checking migration and rollback. Require fresh and migrated data fixtures and the relevant Studio evidence. Main merge, push and publication require founder authorization.

Independent sequence: Claude gathers G0 evidence and inventories ownership while Codex validates catalog IDs, drafts offline fixtures and marks unresolved bindings. Then both verify the crosswalk against the accepted runtime. Build or import content incrementally by bound work package.
