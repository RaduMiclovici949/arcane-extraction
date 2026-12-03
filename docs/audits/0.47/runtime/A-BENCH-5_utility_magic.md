# A-BENCH-5: the six utility spells on Hollowmere fixtures (GDE-G02), Studio 2026-12-04

Build: `integration/update-0.47` after merging `feature/0.47A-utility` (82d5463).

Setup:
- Hollowmere map run (`PlaceKind=Map`, `MapId=Map1`), playing as a **Ghost**, solo.
- Loadouts set with `DebugSetLoadout`.
- Every cast went through the real `RequestCast` remote.
- The cache search used `DebugPromptTrigger` (the real handler).

All 15 fixtures registered: 4 lanterns, the lift weight, 2 survey stones, the footbridge, 6 runes and the conductor. The hidden cache, the barrier and the bridge pieces are parts of those fixtures.

| Spell / fixture | Expected | Observed |
|---|---|---|
| Kindle Lantern / SwampLantern1 | light on for 30 s, shared world light | PointLight on, `LitUntil` ≈ now + 29.2 s, "The lantern burns for 30 seconds." |
| Detect Resonance / MillSurveyStone | clue glyph for the caster for 6 s, no contents shown | `FixtureClue(…, "Fixture.Clue.MillWeight", 6)`; glyph "Resonance: The millers' weight remembers its place: the stone nearest the river."; gone after 6 s |
| Lift Fixture / MillWeight | moves only between authored sockets; the solution socket reveals the cache | socket 1→2 (158→165), 2→3 (172) = solution: `Solved=true`, "A hidden cache is revealed!"; SmugglersLockboxCache visible, collidable, tagged `Container`, `public` |
| Hidden cache | searchable by a Ghost without a crime | search emptied it (2 → 0); the player stayed **Ghost** |
| Mend Fixture / MillFootbridge | 3 steps; deck appears, stubs go; then refuses | "Repair step 1 of 3", "2 of 3", "Mended! The way is open."; deck 0/collidable, stubs 1/not collidable; 4th cast "It's already whole." |
| Read Rune / MillRune | records a lore entry once; a re-read only shows the text | "Rune recorded in your lore: Rune of the Silent Wheel" + rune text; re-read: text only, no second grant |
| Ground Conduit / WitchConductor | 2 steps settle a charged conductor and drop its barrier; a quiet conductor refuses | quiet: "The conductor is quiet. Nothing to ground." (no change); charged (fresh server): "Grounded 1 of 2" → "The conductor settles. Its barrier drops." Barrier 0.3/collidable → 1/not collidable |
| Range gate | refused beyond 12 studs | 25 studs away: "Aim at a marked fixture within reach.", no effect |

Console: clean except the known Studio messages.

Not covered here: private-access fixtures (none are placed; the access rule is unit-tested in `UtilityMagic047`), and the conductor recharging on its 240–360 s real-time timer (the start-charged state was observed instead).
