# B12 Feedback (FEEDBACK.md §8): partial Studio run 2026-12-05

Setup: Gameplay profile, Tavern Practice Yard dummy, `DebugSetLoadout {Fireball, FrostBolt}`, casts through the real `RequestCast`.

| Check | Result |
|---|---|
| A2 Fireball at the dummy | `SpellEnded` arg 6 = "hit"; the dummy loses 22 (also in `B02_targeting.md`) |
| A3 at the floor | arg 6 = "surface" |
| A3 at the sky | arg 6 = "hit": in the Tavern that line passes through the dummy 14 studs away, so the "expire" case needs open sky (map) |
| B02 / B05 | reduced-effect captions and no full-screen flash (`B06_access.md`) |

The visual order (hand ring, release gesture, impact) was not captured: the effect instances weren't isolated by the probe. Not run: A4-A8, B-H (encounters, events, hazards, flight, professions, extraction; `tests/Feedback048`).
