# A-BENCH-4: the seven 0.47A spells A-BENCH-1 didn't exercise (Studio, 2026-12-04)

Build: `integration/update-0.47` @ 5123c20 (Rojo-synced).

Setup:
- Hollowmere map run (`PlaceKind=Map`, `MapId=Map1`, `StudioRole=Police`).
- A test plate at y=600 with anchored NPC targets (tag `Npc`, `LegalHunt`, 1000 HP) and one unanchored target.
- Loadouts set with `ServerStorage.DebugSetLoadout`.
- Every cast went through the real `RequestCast` / `RequestChannelAim` / `RequestChannelStop` remotes.
- Player damage came from real falls; status and shield values were read from the replicated `Status` / `ShieldHP` attributes.

| Spell | Expected | Observed |
|---|---|---|
| Shatter Orb | 20; +15 and the Frost slow ends if your Frost slowed the target | plain 20.0; after Frost Bolt (`Status=Slow`) 35.0 and `Status` cleared |
| Eclipse Blade | 38; if your Shadow mark is on the target, it is consumed and up to 10 HP is restored | plain 38.0; after Shadow Bolt (`Status=Mark`) 38.0, mark cleared, caster 87.2 → 97.2 |
| Bark Ward | absorbs 22 for 3 s, caster moves 5 % slower | `ShieldHP=22`, WalkSpeed 16 → 15.2; after 3.4 s shield gone, 16 |
| Mountain Heart (applied) | absorbs 40 for 5 s, caster moves 15 % slower, major ward | `ShieldHP=40`, WalkSpeed 13.6; after 5.8 s gone (the major-ward refusal is in A-BENCH-1) |
| Whiteout Veil | 9-stud cloud for 4 s at the target, slows enemies inside 20 %, blocks sight | target `Status=Slow`; ray from caster to target hits `SpellObjects.WhiteoutVeil`; after 4.7 s the ray reaches the target |
| Eye of the Tempest | 4 s ring 3–9 studs around the caster, 9/s, safe eye, outward shove once | ring target 36.0 (9 × 4), eye target (2.2 studs) 0, target at 20 studs 0; loose target shoved outward 7.0 → 8.3 studs (NPC velocity path; players use the client impulse path) |
| Celestial Conductor | 2 s lance, 24/s, at most 48, caster at 40 % speed | held 2.5 s: 48.0; WalkSpeed 16 → 6.4 → 16 after release |

Console: clean apart from the known Studio messages: DataStore API off, the Assistant plugin version, and a catalog sound asset.

Not covered here: Bark Ward stacking under Mountain Heart (the recast was still on cooldown; the major-ward rule itself is in A-BENCH-1).
