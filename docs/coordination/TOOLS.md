# Existing tool setup

The launcher adds the local shared toolchain, existing tool directories and agent kickoff for this session. Claude keeps its existing Serena registration. The Codex launcher registers read-only Serena for this session with the Codex context when the existing Serena and Luau executables are available. Direct source exploration remains available to both.

- **Graphify 0.9.123:** Run `graphify update . --no-cluster` from an isolated copy of the current source after changing branches or source. Keep generated graphs outside Git. Query with `graphify explain "QuestService" --graph <path-to-graph.json>`; re-open the exact file and lines before relying on a result. The 0.25 probe indexed 164 Luau files, yielding 947 nodes and 1,780 edges. It reported parser issues in 127 files and three files without symbols, so coverage is partial.
- **Serena 2.1.0:** The shared project selects Luau in read-only mode. The existing pinned Luau LSP 1.70.1 is available from the shared toolchain. The health check indexed 164 Luau files and passed symbol overview, definition search and reference lookup on a local source copy. Start in the lane root. Scope symbol queries to relevant directories and verify definitions against the direct source. Use `rg` and direct file reads if the service or symbol lookup fails.
- **RTK 1.2.1:** Use explicit `rtk git status` or `rtk rg` for routine scans. The synthetic `rtk test` failure retained its error and exit code 7. `rtk bypass` retained both stdout and stderr and the same exit code. Use the original command directly for all failures, diagnostics and security logs. No global output hooks are required by this project.

## Validation from a worktree

```powershell
$root = 'C:/Users/radum/Documents/ChatGPT/arcane extraction'
python -B -X utf8 tools/check-contracts.py "$root/reference-archives"
$env:TEMP = "$root/shared-toolchain"
powershell -NoProfile -ExecutionPolicy Bypass -File tools/check.ps1 -ToolDir "$root/shared-toolchain"
```

Use a dedicated PowerShell session for the temporary-directory setting. The shared toolchain contains existing pinned executable copies and checksum-verified type definitions. Preserve exact versions. For archive changes also run `python -B -X utf8 validate.py --self-test` from an extracted 0.4.2 copy. Use the approved test environment for Studio evidence.
