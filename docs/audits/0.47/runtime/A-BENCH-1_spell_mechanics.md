# A-BENCH-1 — 0.47A spell mechanics, Studio run (2026-12-03)

Build: `integration/update-0.47` @ 93aacec + the two fixes below (committed with this record). Rojo-synced Studio, solo playtest.
Setup: Tavern boot, then Map (Hollowmere, `PlaceKind=Map`, `MapId=Map1`, `StudioRole=Police` so the bench may fight; Ghosts are refused offensive casts by the accepted rule). Flat test plate; anchored NPC targets (tag `Npc`, `LegalHunt`), 1000 HP. Loadouts via `ServerStorage.DebugSetLoadout`; every cast through the real `RequestCast` / `RequestChannelAim` remotes; damage to the player from real fall damage (FallDamageService). Attributes cleared afterwards.

| Mechanic family | Spells | Expected | Observed |
|---|---|---|---|
| Mark cash-in (projectile) | Coalbrand → Fireball | 15 + 25 + 9, brand removed | 49, brand gone |
| Pierce falloff | Rime Disk | 18 first / 10 second | 18 / 10 |
| Fork | Forked Javelin | 28 primary, 12 to neighbour in 9 studs, none beyond | 28 / 12 / 0 |
| Annulus pattern | Ashen Ring | only 4–8 band hit (30); centre, outer and 8.5-stud edge safe | 0 / 30 / 0 / 0 |
| Sequential rings + cap | Astral Fracture | 36 each, overlapping rings capped once; 10 studs safe; T4 wind-up | 36 / 66(30+36) / 36 / 0; wind-up 0.6 s |
| Inner/outer strike | Skybreak | +42 inner, +24 ring, outside 0 | +42 / +24 / 0 |
| Zone cap + root after ticks | Absolute Zero | 5×7 = 35, one 0.8 s root at the 3rd consecutive tick | 35; Root once at tick 3 |
| Annulus zone | Nightfall Prison | centre safe, band 4×8 = 32, outside 0 | 0 / 32 / 0 |
| Alternating lanes + first-contact root | Worldroot | lane +2.5 → 24 + root, lane −2.5 → 16, gap 0; client telegraph | 24 (root) / 16 / 0; 26 ShapeFx parts drawn |
| Rotating spokes | Inferno Crown | hub capped 40; swept wedge hit briefly | 40 / 10 |
| Cone beam, max targets, caster slow, cap | Furnace Breath | 3 nearest take 40, 4th spared, caster 50 % speed | 32.7 → **fixed** → 40/40/40, 4th 0; WalkSpeed 8 |
| Light mark through a beam | Guiding Star → Seraphic Verdict | 19 + min(50, 44 + 6) = 69; mark replicated with caster id, then spent | 69; `RadianceBy` = caster UserId, then cleared |
| Shield broken by a hit | Cinder Guard + 40-stud fall | shield breaks, 8 to enemies within 4 studs only | 8 / 8 / far 0; plates took the rest |
| Major wards don't stack | Stone Skin → Mountain Heart | second refused, message, no mana/cooldown | `ShieldActive`, "A major ward is already protecting that wizard." |
| Instant heal | Mercy Touch | +18 | 56.7 → 74.7 |
| Healing circle cap | Dawn Circle | +20 (4 × 5) | 50.1 → 70.1 |
| Healing thread, self fallback | Restoring Thread | +24 on self when no squadmate in line | 70.1 → 94.1 |
| After-hit restore + decoy | Spectral Exchange + 80-stud fall | first health-costing hit returns 12, decoy spawned | −61.9 then +12.0; decoy present |
| Twin wall with structure HP | Glacier Sentinel + Aether Darts | two segments, gap; 19 chips 35 → 16, next breaks it, third passes to target | as expected; target behind took 19 |
| Relay node | Thunder Relay → Spark ×2 | 34; next Storm hit near node bolts another enemy for 16, once | 34; +16 to B; no second trigger |
| Impact core + band | Solar Rupture | 40 within 6, 18 in 6–10, 0 at 12 | 40 / 18 / 0 |
| Dash trail | Cinder Step | dash 18 studs; trail ≤ 8 per enemy | moved 18.0; 16/16 → **fixed** → 8/8 |
| Marked crossing | Ice Bridge / Rootbridge | Rootbridge refused on an Ice crossing; Ice deck walkable 6 s then removed | `NoCrossing` + message; deck CanCollide Ice; removed and `BridgedUntil` cleared |
| Hidden glyph | Beacon Glyph | `LitUntil` set, clue text delivered | set; "A glyph glows: …" |

Fixes from this run: (1) timed beams with `tickInterval` now land their final partial tick and integrate real channel time (Furnace Breath 32.7/37.7 → 40); (2) a Cinder Step trail shares one cap and one per-second rate across its patches (16 → 8).

Not exercised here (need a second player; scheduled for the multi-client run in Chapter H): Prism Seal / Constellation Ward projectile mitigation, Hoarfrost Mantle attacker slow, Cyclone Ward haste on absorbing a spell projectile, Searing Halo retaliation, Purity Wave cleanse on a squadmate, False Footsteps noise (police make no noise by rule; needs a criminal run).
