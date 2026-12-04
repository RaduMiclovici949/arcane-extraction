# E-BENCH-1: Chapter E benchmark (bosses, enemies, world events, closure), Studio 2026-12-04

**Build:** `integration/update-0.47` @ `6402593` and later.
- Every E lane, closure and audit merge is in.
- Lune 1436/1436.
- StyLua, Selene and luau-lsp are clean.

**Setup:**
- Studio Play on Hollowmere (`PlaceKind = "Map"`, `MapId = "Map1"`), mock saves.
- Studio-only flags: AuthoredWorld, Encounters, Bosses047, Exploration047, Enemies047, WorldEvents047, LivingWorld, Caravans047, NaturalHazards047, FieldKit047, SpecialLoot047, Unidentified047, RareProvenance, Achievements, ProgressExtras, LivingNpcs, NpcRoster047, Quests047, Factions047, GearProgression, EconomyVendors, and `CrimePolicy` (needed for a Ghost to fight legally). Every 0.47 flag still defaults off.
- Driven through the real remotes: `RequestCast` from a Client `execute_luau`; `DebugPromptTrigger`, `DebugStartEncounter` and `DebugSetLoadout` from the Server.

**Bench scaffolding (not gameplay):**
- The test character's Humanoid health is raised to 20000 for the boss run, so one tester survives a full solo fight.
- The player is moved with `MoveGuardReset`.

## Results (raw observations)

### Boot
- The map boots as Map, Ready with 116 services.
- Output has no script errors. It has no "OB-E-31 fail closed" warning either.
- `workspace.Bosses047` holds 2 arena markers (GDE.Boss.01 and GDE.Boss.02) and the 2 ritual stones (GDE.Ritual.H.D04 and H.D08).

### Boss GDE.Boss.01 Reedwheel, the Riverbound Colossus (one solo player)
**Body (OB-E-30a):**
- The boss runs on MineGolem AI with DisplayName "Reedwheel, the Riverbound Colossus" and MaxHealth 1700.
- Attributes: `BossBody = "greybox"`, `BossBodyKey = GDE.Boss.01`, `Participants = 1`.
- 6 parts, including a `Head` focal part and the signature prop `River chain`.

**Exit (OB-E-31):**
- The recovery gate has `ExitAnchor = GDE.Site.H.D04.4.exit`.
- Its sign reads "Arena exit to Reedwheel Flour Store - always open", and the lane sign reads "Public recovery lane".
- The gate points exactly towards the H.D04.4 site anchors (cos = 1.00, 313 studs).

**Phase 1 (ground):**
- The boss starts `EncounterPhase = 1`, `EncounterProtected = true`, and two lane Zones flash.
- Once the `River gear` is `Charged`, `DebugPromptTrigger` gives `EncounterProtected = false` ("...is exposed: strike now!").
- The exposure window closes again after a few seconds.

**Ghost combat:**
- A Ghost with `CrimePolicy` off cannot damage the boss (0 damage, no notice).
- With `CrimePolicy` on, Fireball casts land (25 each).

**Wipe:**
- The 100-HP tester died to the lanes and respawned at the map spawn.
- With the player away, the boss recovered to 1700 / 1700, back in phase 1.

**Phase 1 to 2:**
- The boss's health stopped at exactly 0.70 (1190 / 1700).
- Phase 2 started protected, the lanes were gone, and the `West bypass handle` and `East bypass handle` appeared.

**Phase 2 (turn):**
- Triggering both handles exposed the boss.
- Re-pulling them after each window kept the fight going.
- Phase 3 started at the 0.35 threshold, with "The flood rises. Strike the stalled axle!".

**Phase 3 (strike):**
- The `Stalled axle` weak point opens in windows (`EncounterProtected` toggles).
- Casting it down (5 s) exposed the boss.
- After the window closed, the axle was rebuilt with the same notice.

**FINDING (fixed):**
- During phase 3 the boss repeatedly mended by about 20 HP every 0.2 s for about 4 s (≈ 400 HP, ~24 % per retreat). The health log showed 537 → 859.
- Cause: the boss's guard type gets the generic Elite rank tactics, including `RetreatHeal` (and `Cover`). These undo the damage dealt during the authored exposure windows, so a solo fight barely progresses.
- Fix: `AIService:Spawn` drops `RetreatHeal` and `Cover` for a body-spawned permanent boss (only with `Bosses047`). Flank, Combo and CallAllies stay.
- Test: `BossBody047E` "Regression | E-BENCH-1: a permanent boss never mends through the rank RetreatHeal tactic".
- Re-verification is below.
