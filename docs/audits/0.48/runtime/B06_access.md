# B06 Accessibility (ACCESS.md §8): Studio run 2026-12-05

Setup: Gameplay profile, `PlaceKind = "Map"`, `MapId = "Map1"`, PC. Driven through the real remotes (`RequestTouchLayout`, `RequestSetPref`) and real keys.

| Step | Result |
|---|---|
| 2 `Set { Cast = { X = 0.7, Y = 0.5, S = 1.3 } }`, seq 1 | `layoutAck = { seq = 1, ok = true }`; saved layout = that one entry |
| 2 `Set { Cast = { X = NaN } }`, seq 2 | `ok = false`; layout unchanged |
| 11 `Delete`, `Set "junk"` (seq 3), a 40-entry layout (seq 4) | junk `ok = false`; nothing saved by any of them; no error in Output |
| 6 SprintMode = Toggle, tap LeftShift | `MoveMode = Sprint`, WalkSpeed 23, kept after release; second tap: walk, 16 |
| 9 EffectIntensity Minimal + ReducedMotion + PhotosensitiveSafe + Captions | all four saved; loot reveal captions shown; no full-screen flash |
| 10 Audio | `SoundService.AccessAudio`: Music, Ambience, Combat, UI SoundGroups |
| Output | clean |

Not run: 1 / 3 / 4 / 5 / 7 (touch editor, left hand, reset, flight buttons: Device Simulator), 8 (quick slots), 10 (muting UI by ear), 12 (flag off: `tests/Access048`, `tests/Release047H`).
