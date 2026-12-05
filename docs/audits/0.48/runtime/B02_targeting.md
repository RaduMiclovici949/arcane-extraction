# B02 Adaptive targeting (FA-0.48-02, TARGETING.md §7): Studio run 2026-12-05

Setup: Gameplay profile, Tavern, PC mouse. Real input: `user_mouse_input` clicks through SpellController -> TargetingController -> `RequestCast`; the camera held by a render-step binding; `DebugSetLoadout` {Fireball, Frost Bolt}; the server counts `RequestCast` aim points and dummy health drops.

| Check | Result |
|---|---|
| Assisted, cursor 4 deg off the Practice Yard dummy (14 studs) | red highlight + diamond glyph on the dummy (`TargetHighlight` adornee, outline (235,110,110)) |
| Assisted Fireball 4 deg / 5.5 deg | 3/3 and 3/3 hits |
| Manual | highlight off; Fireball still 3/3 (splash radius covers 1-2 studs at 14 studs: not a discriminating case) |
| Frost Bolt 5.5 deg, Manual | raw cursor point sent unchanged |
| Frost Bolt 5.5 deg, Assisted (after fix) | aim bent onto the dummy (`(-35.1, 4.0, 0.1)` toward `(-36, 5.2, 8)`), 2/2 hits |

**Defects found and fixed:**
1. **Bend cone measured from the hand, not the camera:** the selection and highlight use the camera ray, but `TargetSelect.bend` measured the cone from the cast origin. With a third-person camera the same aim is about 10.6 deg off from the hand against 5.5 deg from the camera, so a highlighted target inside the 6 deg cone got no bend (Frost Bolt: 0/3 with the highlight on). `bend` now measures the cone from `eye` (the camera) and bends along the cast path; test in `tests/Targeting048`.
2. **The quest training dummy (QuestService, 0.47) was never offered:** it had no `Npc` tag and no `TrainingDummy` attribute, so assisted aim ignored the dummy quests send players to. Now tagged like the Practice Yard dummies (Targeting048 only).

Not run here (covered by unit tests or deferred): map enemies / guards eligibility, PvP duel and squad heal (two clients), fixture puzzle, AoE placement on a moving target, touch, colour-blind palettes, flag-off parity (`tests/Targeting048`, `tests/Release047H`). The comparative hit-rate study is the EXTERNAL protocol in `PLAYTEST_KIT.md` §14 (FA-0.48-02 §9).
