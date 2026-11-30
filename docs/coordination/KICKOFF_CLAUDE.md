# Claude 0.3 kickoff

Work in `C:/Users/radum/Documents/ChatGPT/arcane extraction/worktrees/claude-0.3` on `feature/update-0.3`. Read AGENTS, PROJECT_STATUS, KNOWN_ISSUES and TASK_OWNERSHIP. Verify your HEAD and clean status. 0.25 main is `46c274b13d59ca2b5e83b8541175afbf2daf0e90`. Inspect DataService, InventoryService, the existing quest and expedition services, settlement and Rojo mappings only as needed. Reuse those owners and preserve persisted IDs.

Read 0.3 FINAL_DECISIONS, G0 in IMPLEMENTATION_PLAN and applicable GAMEPLAY_CONTRACTS and QA_ACCEPTANCE sections. Apply only accepted rules and F01–F07 where shared semantics require them. Treat tuning and interfaces labeled proposed as provisional. Start with a G0 evidence and binding inventory, including B1/B2 gaps. Await applicable acceptance before gameplay. Then take one approved package at a time, Hollowmere first. Own runtime and its tests. Hand off shared changes to Codex with source and expected paths.

Use TOOLS for existing launchers and direct source fallback. Test targeted behavior, run the pinned checks and record isolated Studio evidence as applicable. At handoff send exact SHA, changed paths, migration and rollback, validation output and unresolved gates using HANDOFF_TEMPLATE.
