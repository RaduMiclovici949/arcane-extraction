# 0.48 WP04: gameplay feedback (Feedback048)

Lane: Feedback (PX-WP04, PX03-001..030 and PX03-061..070). Flag `Feedback048` (off in Release, on in the Gameplay profile). Feedback is presentation only: it adds no rule, damage, crowd control, reward, invulnerability or timing change. Every cue is drawn from a fact the server already sends, or from one of the three small facts this lane adds (§3).

## 1. What was built

| Piece | File | Role |
|---|---|---|
| Feedback data | `src/shared/Config/Feedback.luau` | 7 school profiles + the Watch profile, tiers I-IV, 4 telegraph levels, enemy family / legacy guard personalities, 16 boss defeat styles (+3 event bosses), 9 event kinds + EV1-14, 2 hazard kinds, broom trails, movement / craft / station / gathering motifs, the flash cap, the 0.5 sound slots, and the candidate -> runtime id map |
| Pure rules | `src/shared/Util/FeedbackRules.luau` | spell profile, effect settings, cue strength (critical cues never reduced), flash gate, projectile outcome, telegraph level, encounter / event / hazard / boss resolution, landing approach, input-ack edges, appraisal stages, craft / research / rank transitions |
| Draw kit | `src/client/Util/FeedbackFx.luau` | placeholder parts for every motif; all decoration scales with Effect intensity; motion stops under Reduced motion; flashes go through the gate |
| Combat | `src/client/Controllers/Common/CombatFeedbackController.luau` | input acknowledgement + wind-up, school release gesture, confirmed hit, miss mark / fizzle / cover, near miss, ward absorb, dodge, approved combos, practice explanations |
| Encounters | `src/client/Controllers/Map/EncounterFeedbackController.luau` | enemy hit reactions, boss phase transitions, boss defeat, event start / stage / close, natural hazard warning / active |
| Traversal | `src/client/Controllers/Common/TraversalFeedbackController.luau` | broom mount / dismount, flight streaks + broom personality, landing approach, sprint / jump / land / dodge, extraction gate |
| Crafting | `src/client/Controllers/Common/CraftFeedbackController.luau` | gathering harvest, craft start / ready / collect (Workshop, Cauldron...), enchant / socket runes, appraisal stages, research discovery, profession rank milestones, station ambience |
| Server facts | `Services/Common/FeedbackService.luau`, `Spells/Projectile.luau`, `CombatService`, `Spells/Context.luau`, `BroomService` | see §3 |
| Owned controllers | `SpellFxController`, `BossTelegraphController`, `EnemyIntentController` | photosensitivity gate on chain / reflect / boss flashes; telegraph hierarchy + personality line |
| Settings | `Config/Settings` (block `-- 0.48 Feedback`) | `EffectIntensity` (Full / Reduced / Minimal), `PhotosensitiveSafe` |
| Text | `Config/Strings048/Feedback.luau` | every player-visible word |

## 2. Rules every cue follows
- **Facts only.** A hit flourish needs the server's `hit` result (the target was really affected). The 0.46 `hit` flag only proves a body was struck, so on its own it shows "No effect" (`FeedbackRules.outcome`). The input acknowledgement is a hollow ring that the server's `SpellCast` / `SpellFx` turns into a release; `CastRejected` turns it into a grey fizzle with the reason. It is never a confirmation (PX03-003).
- **No new mechanics.** Reactions never move a model. A dodge adds nothing. A combo shows only when `Config/Spells.combo` really applied. Boss phases come from `EncounterPhase` going up; a reset to phase 1 is not shown.
- **Settings.** `EffectIntensity` scales decorative pieces only (Full 1 / Reduced 0.5 / Minimal 0). Telegraph outlines, glyphs, captions, hazard warnings, boss phase banners and `critical` motifs are never reduced. Under `ReducedMotion` every piece stays still and pulses stop, but the information stays. There is no camera shake or FOV change anywhere (PX03-029).
- **Photosensitivity (audit).**
  - Every flash goes through `FeedbackRules.allowFlash`: at most 3 a second (WCAG 2.3.1). Safe mode allows 1 a second, never white, with transparency of at least 0.55. A refused flash is drawn as a soft mark.
  - Audited and gated with the flag on: `SpellFxController` Chain (Chain Lightning / Thunder Relay arcs) and Reflect (white ball), `BossTelegraphController` `flash` (white core), and the boss phase / defeat flashes.
  - Telegraph pulses are capped at 2 Hz and are static in safe mode.
  - Not in this lane: the `LootRevealController` rarity bursts (Loot lane WP06) still need the same gate. Recorded as an open seam.
- **Audio-independent.** Every sound slot in `Config/Feedback.Sounds` is empty (0.5). Each critical one (heavy / deadly tells, hazard warning, boss phase / defeat, landing, Waygate) has a visual cue plus a `Util/Captions` caption (shown with "Sound captions").
- **PX03-070.** No controller sends a request (`:FireServer` is absent, and a test checks this). Appraisal stages, craft / research / rank presentations are non-blocking (`Active = false`) and auto-dismiss.

## 3. Server facts added (minimal, flag-gated)
| Fact | Where | Flag off |
|---|---|---|
| `SpellEnded` 6th arg `result` = hit / blocked / surface / barrier / expire / blast / reflect | `Spells/Projectile.luau` (`p.result`) | `nil` (the 0.47 five arguments) |
| `DamageInfo.combo` (element of the approved combo that applied) | `Spells/Context.luau` -> `CombatService` type | internal field, unread |
| `CombatService:OnEvaded(cb)`: a hit ignored by i-frames | `CombatService` (hook added to the owner) | no subscriber acts |
| `FeedbackFact` { kind = combo / evade, at, element?, spellId? } to the 2 players involved, 0.2 s dedupe | `Services/Common/FeedbackService.luau` (owns nothing) | not sent |
| `BroomId` player attribute (cosmetic trail) | `BroomService:Summon` | not set |

No `Request*` remote, no save field, no new flag. `Net.luau`: one line under `-- 0.48 Feedback (WP04)`.

## 4. Requirement -> file / test
Tests: `tests/Feedback048.spec.luau` (25 cases).

| Req | Built in | Test |
|---|---|---|
| PX03-001 school identities | `Config/Feedback.Schools`, `CombatFeedbackController.release` | coverage; distinct schools |
| PX03-002 wand anticipation | `Tiers[].windup`, `acknowledge` | tiers |
| PX03-003 immediate input feedback | `ackEdges` + hollow ring, `onRejected` | ackEdges |
| PX03-004 elemental impact | `Schools[].impact` on `hit` / `Burst` | coverage, motif names |
| PX03-005 confirmed hits | `Projectile result` + `ended` | outcome |
| PX03-006 missed spells | `Schools[].miss` ground mark, fizzle | outcome |
| PX03-007 powerful spells | tier scale / ring / double | tiers |
| PX03-008 wards absorb | `ShieldHP` drop -> `Absorb` | absorbed |
| PX03-009 dodge | `OnEvaded` -> `FeedbackFact evade` | server gating |
| PX03-010 synergy | `DamageInfo.combo` -> `FeedbackFact combo` | server gating |
| PX03-011 enemy attacks | `Families[].tell` in `EnemyIntentController` | coverage (80 + guards) |
| PX03-012 enemy reactions | `Families[].reaction` on health loss | coverage |
| PX03-013 personalities | intent board line, `Personalities` | guards / strings |
| PX03-014 near misses | `nearMiss` streak + "Close call" | outcome |
| PX03-015 duel atmosphere | the same school cast / impact identity for every caster (duels included) | coverage |
| PX03-017 telegraph hierarchy | `Levels`, `tellLevel`, `cue`; extra outlines / glyphs / captions | hierarchy, critical |
| PX03-018 boss phases | `EncounterPhase` up -> banner, ring, motif | phaseUp |
| PX03-019 boss defeat | `BossDefeats` (16 + 4 event bosses) on death | coverage |
| PX03-020 practice feedback | near a `PracticeDummy`: miss advice; refusal reasons (mana, cooldown...) | strings |
| PX03-021..024, 029, 030 | `TraversalFeedbackController`, `Brooms`, `Flight`, `Movement` | landing, brooms, no camera |
| PX03-061..066, 068, 069 | `CraftFeedbackController`, `Stations`, `Gather`, `Appraisal` | craft / research / ranks / appraisal |
| PX03-070 routine actions | no request, no blocking UI | scope test |

Not built (status file): PX03-016 (DEFERRED_0.5), PX03-025 / 026 / 027 (DEFERRED_0.5), PX03-028 (OPEN), PX03-067 (OPEN, fishing retired FA-0.47-09).

## 5. Bible candidates -> runtime ids
All 288 candidate rows map to real ids; none were imported as new ids. The map is `Config/Feedback.Candidates`, and the test proves each one resolves.
- **Spells, 128** (`Spell_feedback_128.csv`). `source_key` = the `Config/Spells` id for all 126 ordinary spells and the 2 Watch-issued ones (Bind, Siren Light: the Watch profile). The 6 0.47A fixture utility spells (DetectResonance, GroundConduit, KindleLantern, LiftFixture, MendFixture, ReadRune) have no candidate row and get their school profile from their element. Candidate numbers (damage, radius, fees) were **not** imported: the runtime mechanics stand (Bible §18).
- **Encounters, 80** (`Encounter_feedback.csv`):
  - H.E1..A.E8 = `Enemies047.CatalogById` (`AuthoredEnemyId`);
  - GDE.Enemy.01..32 = `Enemies047.ById` (`EnemyType`);
  - H.B1..A.B2 and GDE.Boss.01..08 = `BossBodies047` / `EncounterId`.
  - The 4 event bosses (EB.EV11.M/A, EB.EV14.H/M) also get a defeat style.
  - The 23 legacy `Config/Guards` types get a family look (`LegacyGuards`).
- **Events, 80** (`Event_feedback_80.csv`). "EVn:R" -> `Events047.Existing.runtime` "EVn.R" (28 rows); GDE.Event.* = `Events047.ById` (52). At runtime an event is found from the `AuthoredEvents` folder's `ActivityId` + `District`.
- **Hazards, 16**: `NaturalHazards047.ById` (damage = level 3, debuff = level 2).
- **Adapted copy:** the per-row candidate prose ("rustles leaves before a dash"...) stays in the runtime config (`Enemies047.telegraph`). WP04 adds reusable family tells, reactions and personalities instead of 80 bespoke strings.
- **Rejected:** candidate per-spell `fee_gold_candidate` / acquisition contracts (Loot lane / not feedback), and candidate encounter `phases` text for inherited bosses (empty in the CSV; their runtime phases come from `AuthoredArena`).

## 6. [DEFAULT]s (0.48 autonomous design; tune in 0.5 / 0.65)
- Tier scale 1 / 1.15 / 1.3 / 1.5; wind-up 0 / 0.12 / 0.2 / 0.3 s (visual only, the cast timing is unchanged); motif counts 3 / 4 / 6 / 8.
- Telegraph levels: glyphs ! .. !!!!, outlines 1 / 1 / 2 / 3, pulse 0 / 0.8 / 1.2 / 1.6 Hz (cap 2). Captions from level 3.
- Flash cap 3/s (1/s safe), safe transparency 0.55. Near miss 6 studs. Practice radius 80 studs. Pending acknowledgement 1 s.
- Reaction gap 0.25 s. FeedbackFact dedupe 0.2 s.
- Landing ring 16 / 5 studs at a descent of 2 studs/s or more. Streaks from 18 studs/s, every 0.12 s.
- Landing puff after 0.4 s of free fall. Station ambience within 40 studs, every 2.5 s. Appraisal step 0.35 s.
- The family -> personality mapping and the EV1-14 -> event kind mapping (from the candidate objectives).

## 7. Open seams
| Seam | Owner |
|---|---|
| Final particles, meshes, trails, broom banking pose, boss defeat set pieces (replace `Config/Feedback.Motifs` pieces) | 0.5 art |
| Sound assets for every `Config/Feedback.Sounds` slot (31 slots, list below) | 0.5 audio |
| `LootRevealController` rarity flashes through `FeedbackFx.flashStyle` | Loot lane WP06 |
| Instant (non-timed) crafts at the Tavern workbench: only the server Notify; a `CraftDone` fact would let them share the craft presentation | 0.5 / Loot lane |
| PX03-016 doors / elevation / escape readability; PX03-025..027 scenic routes, aerial landmarks, cloud / fog traversal | 0.5 art + World048 (WP05) |
| PX03-028 safe flight practice: brooms fly only in map runs (`BroomService:Summon`), and no hub practice space exists; adding one is new scope | founder / 0.5 |
| Real-device performance of the motif parts (part counts on budget phones) | 0.6 |
| Pulse rates, counts, radii and the flash cap after playtests | 0.65 |
| Input acknowledgement reads `SpellController:GetCooldownRemaining` (no edit to the Targeting lane). A 0-cooldown spell would not acknowledge; none exists today | Targeting lane (an `OnCastSent` signal would be cleaner) |

**0.5 art / audio request list:**
- school cast gestures x7 (+ Watch) and impact sets x7;
- miss marks x7 (scorch decal, frost bloom, char star, rune glyph, shadow stain, ground crack, warm glow);
- tier III/IV release rings;
- telegraph outline set (4 levels);
- family tells x7 and reactions x4;
- boss defeat set pieces x20;
- event kind motifs x9; hazard warning / active x2;
- broom trails x4, mount sparkle, landing ring, speed streaks;
- movement dust / puff / afterimage;
- station ambience x9; gathering harvest x6 (chips, shards, splinters, threads, motes);
- appraisal lens reveal, research discovery pages, profession milestone ring.
- **Sounds:** one per `Feedback.Sounds` slot (School.* x8, Spell.Windup / Hit / Miss / Absorb / Dodge / Combo, Tell.Heavy / Deadly, Boss.Phase / Defeat, Hazard.Warning, Event.Stage, Broom.Mount / Wind / Land, Craft.Start / Done, Enchant.Done, Appraise.Step, Research.Done, Gather.Harvest, Profession.Rank, Waygate.Channel).

## 8. Studio benchmark script (parent session)
**Setup:** Workspace `FeatureProfile = "Gameplay"` (Feedback048 on), `PlaceKind = "Map"`, `MapId = "Map1"`; for S/M/A content, set the region's map id. Remove the attributes afterwards.

**A. Spells (PC)**
1. Server `execute_luau`: `ServerStorage.DebugSetLoadout:Fire(player, { "Fireball", "FrostBolt", "ChainLightning", "Meteor" })`.
2. Client: fire `RequestCast` at an enemy. Expect, in order:
   - a hollow ring at the hand;
   - a release gesture: embers for Fire, shards for Frost;
   - on the hit, the school impact.
   Read `SpellEnded` args with a client listener: arg 6 = `"hit"`.
3. Cast at a wall, then at the ground, then at the sky. Expect:
   - wall / ground: the school miss mark (scorch / frost disc) for about 2.5 s, with no hit flourish, no loot sparkle and no damage number;
   - sky: a fizzle. Arg 6 = `"surface"` / `"expire"`.
4. As a Ghost, hit a protected player: arg 6 = `"blocked"`, and "No effect" appears.
5. Set `Mana` to 0 and cast: the ring turns into a grey fizzle plus "Not enough mana...". No impact appears.
6. Meteor (tier IV): a bigger release with the double ring; the Burst is unchanged.
7. Chain Lightning x5 in 1 s: count the `SpellFx` Chain lines that are fully lit (transparency 0.2). At most 3 a second; the others show at 0.8.
8. Settings `PhotosensitiveSafe = true`:
   - at most 1 flash a second;
   - Mirror Shield reflect is spell-coloured, not white.

**B. Defence / combos**
1. Arcane Ward on the player, then let a guard hit you: a shell pulse and "Ward absorbed N" (`ShieldHP` drops).
2. `RequestDodge` just before a telegraphed hit lands: "Dodged" plus an afterimage, the same for the attacker if it is a player; health unchanged.
3. FrostBolt (Frost status), then Thunderbolt (combo vs Frost): "Frost combo" plus a ring. Thunderbolt on a target that is not frozen: no combo.

**C. Encounters**
1. Near H.E1 and a GDE enemy:
   - the intent board shows the personality line;
   - telegraphs show glyph `!!`, a rank-3/4 enemy shows more outlines, and the family tell motif appears;
   - hitting the enemy draws its reaction, and the model does not move.
2. Boss (GDE.Boss.01 via `DebugStartWandering` / arena): when `EncounterPhase` goes from 1 to 2, the banner "Reedwheel...: phase 2" appears with a ring. On death, the defeat style (Wheel) and the banner "is defeated". Reset the encounter: no banner.
3. `DebugStartEvent` (a GDE event and an EV event): start / stage / closed banners. `DebugHazard`:
   - Warning: amber outlines, `!!!` plus "step out", and the caption with Captions on;
   - Active: the motif.
4. Reduced effects: `EffectIntensity = "Minimal"` + `ReducedMotion = true`. Telegraph outlines, glyphs, captions, hazard rings and boss banners are all still present; decoration is gone and there is no pulsing.

**D. Traversal**
1. `RequestBroom(true)`: mount sparkle plus a ring. Steer with `DebugMoveVector`: streaks in the broom's trail style (Twig / Oak / Silverbirch / Comet).
2. Descend: the landing ring appears below about 16 studs and turns solid at about 5 studs ("Ground below").
3. Sprint (`RequestMoveMode("Sprint")`), jump, drop from height, `RequestDodge`: dust / puff / landing puff / afterimage.
4. Waygate: start an extraction channel. A ring plus motes each second, and "Waygate channel humming".

**E. Production** (Neighborhood with a house, or Tavern)
1. Start a timed Cauldron craft (`RequestCraft`): "Cauldron Hut: work started" with bubbles. Set `DebugTimeOffset` past the end: "ready to collect". `RequestCraftClaim`: "finished" plus a milestone ring.
2. `RequestEnchant` on stash armour: runes plus "<item>: new enchantment settled". Only after the InventorySnapshot changed (refused enchant = nothing).
3. `RequestAppraise`: the stage panel lists only the real fields, 0.35 s apart (all at once with Reduced motion). A second appraisal replaces the first (stale).
4. Research completion (`DebugTimeOffset`): "New knowledge: ..." banner. Profession rank-up (`ProfessionSnapshot`): "<track>: rank N reached".
5. Map gather node: harvest motif only after the server accepted the gather. A full bag (refused) shows no motif.

**F. Touch (Device Simulator, phone)**
1. Repeat A2, A5, C1 and D1. Cues are readable at phone size; the banner stays inside the safe area (`Ui.screen`); no cue blocks touch buttons.

**G. Flag-off parity**
1. Remove `FeatureProfile` and repeat A2 / C1 / D1.
   - No `FeedbackFx` folder, no `FeedbackText` GUI, the 0.47 `!!` markers.
   - `SpellEnded` has 5 args. No `BroomId` attribute.
