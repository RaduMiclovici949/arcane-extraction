# Vendored third-party code

| Package | Path | License | Modified? |
|---|---|---|---|
| ProfileStore (MadStudioRoblox) | `src/server/Packages/ProfileStore.luau` | `ProfileStore-LICENSE.txt` | **Yes, one minimal patch (0.25 corrective H03 round 2)** |

## ProfileStore patch (2 hunks, 9 added lines, nothing removed)
Why: when the record a session acquires (inside `UpdateAsync`, atomically) is structurally invalid, ProfileStore silently replaces it with a fresh template profile ("Invalid profile was overwritten"), wiping the player. No caller-side read can close that race, so the refusal has to happen inside the acquisition transform.

1. `UpdateAsync` transform: if the record would be overwritten **and** the caller passed `RefuseOverwrite`, call `RefuseOverwrite(record)` and `return nil`. Returning nil from an `UpdateAsync` transform cancels the write (Roblox semantics; ProfileStore's mock store does the same), so the stored record stays unchanged and no session lock is taken.
2. `StartSessionAsync`: forwards `params.RefuseOverwrite` into that transform.

Callers that don't pass `RefuseOverwrite` get ProfileStore's original behavior. Both hunks are marked `[Arcane Extraction 0.25 vendor patch]`. When updating ProfileStore, re-apply them and rerun `tests/Corrective2.spec.luau` (it runs the real ProfileStore over a fake DataStore).
