# B08 World: lineage greetings (FA-0.48-03) and ambient lines: Studio run 2026-12-05

Setup: Gameplay profile, Tavern, fresh mock profile (lineage Ashborn, fire family), prologue skipped. Lines captured from the real `NpcLine` remote.

| Check | Result |
|---|---|
| Ambient lines | "[night] Bramblewick: Late crowd tonight. The fire is doing most of the talking.", "[routine] Captain Brann: The law is not a riddle. ..." |
| Family line (no Path yet), nearest NPC Professor Elowen (T.N2) | "Ashborn, of the fire family! Splendid. I have a cupboard of fire notes waiting for a fresh opinion." |
| Match line after choosing Pyromancer, nearest NPC Silas Wren (T.N5) | "Ashborn, walking the Pyromancer Path. The core will like you. Your aim is still your own problem." |

Placeholders resolve; the lines play once per NPC per session. The Cross context and per-NPC uniqueness are in `tests/World048`.

Design note (not changed): ambient lines come from the single nearest NPC only (`NpcLineService`), so in a crowded Tavern the nearest NPC's 150 s gap sets the pace. It is a [DEFAULT] pacing value for 0.65 tuning.
