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

### Re-verification after the fix (`4da54a2`, fresh Play)
**Heal log:**
- Over the whole fight the boss "healed" only twice, and both were the intended threshold clamps: 1175 → 1190 at the 0.70 threshold and 590 → 595 at 0.35.
- No RetreatHeal ticks.

**Full solo kill, phases 1 to 3:**
- Gear grounding: exposed.
- Health stopped at 0.70 and phase 2 started.
- Bypass handles: exposed.
- Health stopped at 0.35 (595) and phase 3 started.
- Phase 3 repeated the cycle axle → exposed → axle ("The flood rises. Strike the stalled axle!", then "...is exposed: strike now!") until the boss died.
- Bench note: in phase 3 the tester must stand where the boss is not in the line of fire. The protected boss blocks projectiles aimed at the axle, which is intended: its body shields the weak point.

**Reward, no duplicate draw:**
- Exactly one "Signature reward: Reedwheel Wardcoat. Extract to keep it." notice and no jackpot notice.
- `InventorySnapshot` showed `GDE.Boss.0066` (the Reedwheel Wardcoat, a FA-0.47-06 boss piece) in the bag.

**Respawn / single instance:**
- Re-triggering the arena's `Challenge` prompt gave "Reedwheel, the Riverbound Colossus was defeated recently. It returns in 30 min." No boss spawned.

**Ritual stone:**
- `GDE.Ritual.H.D04` with no explored secret gave "The ritual needs a clue: discover a secret of this region first."

### Inherited enemies (OB-E-29)
- Live with their own bindings: H.E1 Bandit (ambusher), H.E2 ManorGuard (guardian), H.E3 BanditBrute (skirmisher), H.E4 SwampWitch (caster), H.E5 MineGolem (guardian), H.E6 GuardHound (caster), H.E8 BanditChief (guardian).
- Each carries the attributes `AuthoredEnemyId`, `BehaviorBinding`, `Family`, `Telegraph` and `Counter` from the bible.
- H.E7 (fleer) was not spawned in this run; its spawn may be night-only. It is covered by `CatalogEnemies047E`.
- H.E5 (attribute `Telegraph = "jerks an arm before a broad slam"`, `Counter = "hit the open axle after the slam"`) did not engage a passive Ghost in 15 s.
- After one Fireball (400 → 375), it cycled `Telegraph > Recover` four times.
- Each cycle sent an `EnemyTelegraph` `kind = Pattern` with 1 strike and `duration = 0.85` (the catalog's minimum tell) to the client.

### Caravans (wagon on the road network)
**Natural departures:**
- "The Market Supply Circuit caravan sets out from Market Street." and "The Lamplark Supply Circuit caravan sets out from Lantern Inn." appeared during the boss run.

**`DebugCaravan("GDE.Caravan.H.1")`:**
- The wagon departed and dwelt 60 s at its first stop (10, 25).
- Fast-forwarded with `DebugTimeOffset` +58 s into the 30 s leg.
- Its heading changed from 180° to −161° to a steady −64° (path 10,25 → 2,25 → 3,19 → 6,12 → 10,5), so it bends along the road nodes rather than one straight stop-to-stop line.

### World events and chains
- **Chain gating:** `DebugStartEvent("GDE.Event.H.Chain.1")` before its predecessors started nothing.

**GDE.Event.H.D01 "The Hunger Beneath the Scales: Anomaly"** (forced; rescue kind, 2 phases)
- Start notice: "...has begun near Market Street (Hollowmere): weigh two loaves...".
- Phase 1 (investigation):
  - A wrong `Clue` gave "Not this one. Look for the tell and try again in a moment." and no credit.
  - The right clue during the lockout gave "Take a moment before you inspect again." and no credit.
  - After the lockout the right clue gave `Contributions` = 1 and phase 2.
- Phase 2 (rescue, Required 2): `Stranded` → `SafePoint` twice gave "your part counted (2)", then (3).
- Result: `Outcome = success`, `DistrictState_H_D01 = Restored`, "Bonus reward: Apothecary Jar. Extract to keep it.", with `Val_ApothecaryJar` in the bag, and "...succeeded. The route through Market Street (Hollowmere) is restored for a while."

**GDE.Event.H.D06 "The Inn Between Midnights: Anomaly"** (restoration kind, 4 phases)
- Phases in order: rescue → restoration → escort (the cart moved 36 studs to `Destination` with the player within 12 studs) → rescue.
- Result: `Outcome = success`, `DistrictState_H_D06 = Restored`.

**Chain `GDE.Event.H.Chain.1`**
- With both predecessors succeeded, it started as "The Hunger Beneath the Scales → The Inn Between Midnights" with `Origins = success,success`, `Kind = chain` and its phase site in H.D01.
- Both rescue phases were completed: `Outcome = success`, and H.D01 and H.D06 are both `Restored`.
- Firing it again started nothing, because the predecessor successes were consumed.
- A second success of the same chain was not checked separately; it needs fresh predecessors.

### Natural hazards
**`SP.Hazard.coastal_cold`** (H.D05.1, damage class: 4 per tick, `maxExposure` 4 s, radius 4) via `DebugHazard`:
- A clearly marked patch appears with `HazardId`, `EventId = GDE.Event.H.D05` and `Phase = Active`.
- **As a Ghost**, 8 s inside: no damage, no notice. The environment rule is "Red players and the Watch, never Ghosts".
- **As a Red player** (turned Red by a real sale: "You are RED (sold to a merchant)", "Sold 5 item(s) for 176 coins"), 8 s inside:
  - One notice: "Coastal Cold! Step out of the marked patch or wait for it to pass."
  - Plate HP went 25 → 9, i.e. exactly 16 = `HazardRules.maxDamage` (4 ticks × 4), absorbed by the armour plates.
  - Then capped: no further damage inside or outside.

### Special loot: puzzle-cache relic, secret artifacts, custody (OB-E-21 / 24 / 25, FA-0.47-05 / 07)
**Socket `GDE.Socket.H.D02.06`** (SealedVault in "Aldermark Sealed Deed Cellar", `AuthoredLootAccess = restricted`):
- Searching while the site's door is closed does nothing. The player breaks in through the site's `Door` (`Open = true` after about 3 s), then searches.
- **Before the trigger secret** it gives ordinary loot only: `Val_OldMap`, `Trinket_RabbitsFoot`, `GDE.Material.0162`.

**Secret `GDE.Secret.H.D02.1` "The Eleventh Door"** (steps examine → rooftop → compartment):
- Yields its three authored items: `GDE.Flex.0025` "The Deed of the Lost Street" (SecretReward) and `GDE.Flex.0105` / `0145` "A Signature in Rain" / "The Last Public Seal" (SecretRelic).
- They go to the bag first; the overflow becomes owner-reserved drops ("...reserved for Kamikaori223").

**Puzzle cache after the secret:**
- "What The Eleventh Door taught you opens a concealed compartment here." then "You found Unidentified Epic relic!".
- **Unidentified (FA-0.47-07):** the reveal shows the rarity (Epic) and the category, not the name.
- With a full bag: "Bag full: Unidentified Epic relic is on the ground, reserved for you." Picking it up with a full bag gives "Bag full: make room to pick up Unidentified Epic relic."
- Searching again: "Empty." (the first find is once per account).

**Custody (OB-E-21):**
- The player died before extraction holding `0025` in the bag and the other two as reserved drops. The bag emptied, the reserved drops were cleared, and a new run started as a Ghost.
- Re-walking the trail gave "Recovered what The Eleventh Door hid. Extract to keep it this time."
  - `0025` and `0105` went to the bag; `0145` became a reserved drop ("Bag full: The Last Public Seal is on the ground, reserved for you").
  - `Rep_Explorer` stayed 25: no repeated Atlas credit.
- Walking the trail again while holding them: "The Eleventh Door is already recorded in your Atlas." for every step, and no further items (no duplicates).
- The puzzle-cache relic's re-yield from its socket (after a loss) is covered by `Closure047E`. It was not re-searched here because the vault was empty until refill.

### Wildlife and site counters (Hollowmere)
- `GDE.Wildlife.H.1` to `.8` are all live as models with `WildlifeId`.
- The site counter `GDE.VendorBinding.HarborSignalChalk` stands with its "Buy supplies" prompt. A purchase was not run here; it is covered by `SiteCounters047`.

### Tavern (hub): appraisal (OB-E-22, FA-0.47-07) and Witness attunement (OB-E-17)
**Setup:**
- `DebugGrantItem` gained a Studio- and mock-only fixture field `u = true`. It accepts the field only for a template that really spawns unidentified (`Identification.spawnsNow`).
- Granted: `GDE.Item.TheUnbrokenTownSeal` (u), the Reedwheel Wardcoat `GDE.Boss.0066` and `BossSeal_Reedwheel`.

**Redaction:**
- The client's `InventorySnapshot` stash copy of the relic is `id = Unidentified.Relic, r = Epic, u = true, tier = 1, slots = 1`. It carries no name, value or lore.

**Appraisal by fee:**
- `RequestAppraise(uid, false)` cost 20 gold (20 × tier; 50000 → 49980).
- `AppraisalReport` returned `id = GDE.Item.TheUnbrokenTownSeal`, the name "The Unbroken Town Seal", `rarity = Epic`, `merchantValue = 90`, `collection = Named Relics of the Fracturing`, the lore, a certificate, `tradable = false` (only after appraisal does the trade rule follow the item) and `identified = true`.
- Notices: "Identified: The Unbroken Town Seal!" and "Appraised The Unbroken Town Seal for 20 gold."
- The stash item now has its real id, with `u` cleared.

**Witness attunement:**
- `RequestGearProject("Attune", wardcoatUid)` in the Tavern cost 150 gold (tier 1; 49980 → 49830) and consumed the seal (0 left).
- The same UID now has `trait = Boss.Reedwheel.Wardcoat.Witnessed`, with the notice "Attuned: the piece is now Witnessed."
- A second attune gave "This piece is already Witnessed."

### Boss trait in play (OB-E-16 / OB-E-26 cue facts)
**Equip:**
- The Reedwheel Focus `GDE.Boss.0065` was equipped as the Wand through `RequestEquip(uid, "Wand", 1)`; `gearScore` became 2.

**Proc:**
- Casting Fireballs at the Tavern training corner, the trait "Channel Current" fired on direct hits.
- Each proc sent a `BossTraitCue` to the client: `trait = Boss.Reedwheel.Focus, phase = fire, radius = 6, duration = 3`, plus `at` / `from` / `source` / `target`.
- There were two procs in about 9 s of casting, which matches the 4 s trait cooldown.

**Who it hit:**
- The hits landed on the essential Tavern NPC Nessa Vale, who stood between the player and the dummy (1,000,000 HP, −174).
- This is baseline hub behaviour: hub NPCs absorb stray spells and never die.

**Not verified in Studio:**
- The gauge pills, the opponent-side glyph and a Wardcoat trait in a live PvP or plate-break situation. Mock saves do not carry hub gear into a Map run, and gear cannot be swapped mid-run outside RunEquip.
- These are covered by `BossGear047` (32 named trait tests through the real `Context.hit` / `CombatService`), `Telegraph047E` and `HudPrefs047E`.

## Not run in Studio (covered by Lune tests, or open)
- Wandering boss variants, boss summon via a ritual with a clue, and an inherited boss challenge title.
- Event defense / containment / traversal / purification verbs, and event failure / cleanup.
- Caravan escort success / failure and caravan stock purchase.
- Squad route marks (needs multiple clients) and field-kit tools.
- The puzzle-cache re-yield after a loss (the vault was empty until refill), and OB-E-25 offline marks (mock saves do not persist across sessions).
- Lens appraisal (the fee path was run), and the Perfect Echo jackpot (random roll).
- The S / M / A regions; only Hollowmere was benchmarked.
- B1 / B2 / A24 / voice / device gates stay gated.

## Outcome
- **One defect found and fixed:** permanent bosses mended through the rank RetreatHeal tactic. It is fixed and re-verified with a regression test.
- **Everything else matched the design:** every Studio observation agreed with the authored rules and the Lune tests.
- **Bench scaffolding used:** tester health 20000 for the solo boss fight, `MoveGuardReset` teleports, Studio flags, and the `DebugGrantItem` `u` fixture.
