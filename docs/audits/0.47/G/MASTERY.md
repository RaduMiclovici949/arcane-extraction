# 0.47 G02: spell mastery choices (lane G-mastery)

Branch `feature/0.47G-mastery`. Bible source: G02 `Spell_Mastery_256_Choices.json` (128 records, 256 choices). Generator: `tools/audit/mastery047.py` writes `src/shared/Config/Mastery047.luau` and the fixture `tests/fixtures/Mastery047G.json`. Spec: `tests/Mastery047G.spec.luau`. Flag: `SpellMastery047` (default off; on in the Gameplay profile). Obligations: OB-G-01 .. OB-G-19 in `../OBLIGATIONS.md`.

Values Claude chose are marked `[DEFAULT] (0.47 autonomous design)` and listed in the last section.

**Lane G-mastery-fix (branch `feature/0.47G-masteryfix`, founder FA-0.47-13).** The 53 ordinary choices that were blocked (OB-G-11..14), the Watch choice Bind.A and the unreachable rank gates (OB-G-15) are re-designed against each spell's implemented behaviour; the Watch choices become equippable for police runs (OB-G-16). Result: **0 blocked**. See "FA-0.47-13 adaptations" and the generated per-choice table at the end. Spec: `tests/MasteryAdapt047G.spec.luau` (+ the FA-0.47-13 block of `tests/Mastery047G.spec.luau`).

## What stays as it is (0.46 mastery)

- Six ranks at 0 / 250 / 1000 / 3000 / 7500 / 15000 XP.
- 10 XP per use. The rolling caps are 120 per spell and 400 shared, over a 900 s window.
- Rested XP: 72 h away, 3600 s active, +25 %.
- The mock mastery boost and club add the same extra as before.
- There are no alternate XP units and no reset.
- `Extras.Mastery` keeps its XP exactly; the v31 step never touches it.

All of this lives in `Config/Progression03` + `Util/ProgressRules`, which are unchanged. The spec pins it in "anti-farm rules unchanged".

## Meaningful use (with the flag on)

With the flag on, an accepted cast alone earns nothing (`ProgressExtrasService` OnCastAccepted returns). With the flag off, the 0.46 path runs unchanged.

XP comes from `SpellService:OnMeaningfulUse(player, spellId, kind, at)`. Every meaningful use passes the same 0.46 filters: it must happen in a run, and it never counts near training targets.

**Effect facts.** These come from the real handlers:

| Fact | Where it is reported | Rule |
|---|---|---|
| `hit` | `Spells/Context.hit` | Dealt damage > 0. |
| `control` | `Spells/Context.hit` | No damage, but statuses, knockback or interrupt landed on a living, affectable target. |
| `control` | Zone | Pull. |
| `control` | Police | Siren. |
| `control` | Movement | Shadow step. |
| `heal` | `Context.healed` (Self / Zone / Beam / Reactive / Area Regen) | Real missing health was restored. |
| `heal` | Self | A cleanse that removed something. |
| `shield` | Shield | Absorbed damage from someone else (not a fall). |
| `shield` | Projectile | A reflect. |
| `shield` | Reactive | The ward. |
| Utility facts | Utility | Knock success, a Telekinesis search, a Dispel that removed something hostile, Crossing, Illuminate, Fixture. |

**Credit ledger.** `server/Util/MasteryUse` (pure) holds it:
- `open` runs before the handler, and `cancel` runs when the handler refuses.
- `credit` is given once per accepted cast, within `UseWindowSeconds` = 20 s `[DEFAULT]`.

**Threat-class spells** (`MasteryUse.useClass`) have no target of their own:
- Blink, Phase Door and Rewind teleports;
- plain dashes;
- Decoy and Owl summons, and the Decoy utility;
- blocking walls;
- inert zones;
- self buffs with no heal, cleanse or retaliate.

These count only under a real threat: the caster took damage from someone else (not a fall), or hit a valid target, within `ThreatSeconds` = 8 s `[DEFAULT]`.

The result: casting into empty air, self-casting with no threat, and practice dummies earn nothing.

**Single-event spells (FA-0.47-13, OB-G-15 / OB-G-16)** report themselves; the cast alone never counts (`MasteryUse.useClass` = effect):

| Spell | Meaningful use | Where |
|---|---|---|
| Phoenix Rebirth | The rebirth saved you from a hostile lethal hit (someone else's or an enemy's, not your own, not a fall), in a run. It opens its own credit (`ctx.triggered`). | `Spells/SingleUse` death preventer |
| Recall Sigil | The recall was **started under a real threat** (`ctx.underThreat`: hostile damage taken or a valid hit in the last 8 s) **and completed**. | `Spells/SingleUse` recall `finish` |
| Bind (Watch) | A completed arrest of a real Red player. | `Spells/Police` bind `finish` |

Each counts as `useWeight` = 12 uses `[DEFAULT]` = 120 XP, exactly the 0.46 per-spell window cap, through the same `ProgressRules.masteryGain` (new optional `weight`). Caps, ranks and per-use XP are unchanged; a second save in the same 15-minute window adds nothing.

## Choices: records to runtime

`Shared/Util/MasteryRules` is pure and shared.
- `resolve(choiceId)` returns either the modifiers it applied to the real spell, or the reason the choice is blocked.
- `effective(spell, choiceId, combatModel)` returns a frozen deep copy of the spell with the changes applied. The base definition is never changed.
- A choice with any modifier that has no live counterpart is **blocked entirely**, per the bible's "block and report". It is never partly applied.
- `superseded_modifiers` are kept in the config and never applied.

**Pipeline.** `SpellService` takes the slot's spell and passes it through `SetMasteryResolver`, which `ProgressExtrasService` sets. From then on the effective definition runs through the same path as every other cast:
- Mana and cooldown: `MasteryRules.costMultiplier(gear, scale, stat)` = max(StatCaps floor 0.70, gear × scale). Mastery never goes past the gear floor.
- Wind-up: `CombatRules.windUp`. It is scaled only where a live wind-up exists (tier 3-4 non-instant).
- Damage: `Context.hit` applies `damageScale` (every hit) and `directScale` (direct hits). Both apply before marks, gear and the CombatMath caps.
- Scalars are clamped to [0.5, 1.5]. Percent modifiers are bounded by ±25 %; the spec checks every record.

The client (`SpellController`) builds the same effective definition from the caster's `MasteryEquip` attribute. It uses it for prediction and visuals only.

| Group | Records | Choices | Live (bible as authored) | Adapted (FA-0.47-13) | Blocked |
|---|---|---|---|---|---|
| GDE records (site trial), ordinary | 60 | 120 | 109 | 11 | 0 |
| SP records (region trial) | 66 | 132 | 90 | 42 | 0 |
| Ordinary total | 126 | 252 | **199** | **53** | **0** |
| Watch-issued (Bind, Siren Light) | 2 | 4 | 3 | 1 (Bind.A) | 0 |
| **All bible choices** | 128 | **256** | **202** | **54** | **0** |

`MasteryRules.accounting(choiceId)` gives each choice's class; the spec checks every fixture choice is exactly one class and none is blocked.

**Formerly blocked choices** (G-mastery): 36 `windup_pct` "Swift Inscription" choices on spells with no live wind-up (OB-G-11), 6 `cast_range_pct` choices on self-centred spells (OB-G-12), PhoenixRebirth.A/B and RecallSigil.A/B on no-mana spells (OB-G-13), Overcharge.A/B, NightEyes.A/B, Rewind.B, Ignite.B, FireBomb.B (OB-G-14). All 53 are now adapted; see the next section.

**Modifier keys mapped** (49 keys; `MasteryRules.Modifiers`):

| Bible key | What it changes on the spell |
|---|---|
| `mana_cost_pct`, `mana_per_second_pct` | `manaScale` |
| `cooldown_pct` | `cooldownScale` |
| `windup_pct` | `windUpScale` |
| `windup_seconds_add` | `windUpAdd` (live wind-up only) |
| `hit_damage_pct`, `damage_pct`, `first_hit_damage_pct` | `directScale` / `damageScale` |
| `damage_per_second_pct` | `damageScale` |
| `duration_pct` | `duration` |
| `range_pct` | `range`, else Teleport `distance`, else Utility `castRange` |
| `cast_range_pct` | `castRange` |
| `projectile_speed_pct` | `speed` |
| `radius_pct`, `zone_radius_pct`, `blast_radius_pct` | Radius / impact radius |
| `travel_pct`, `distance_pct`, `pull_distance_pct` | `distance` |
| `cone_width_pct` | `coneAngle` |
| `spread_pct` | Pellet spread |
| `warning_seconds_add` | `delay` (a shorter warning must stay ≥ max(0.5 s, 80 % of base)) |
| `shield_pct`, `temporary_armor_pct` | `absorb` |
| `total_heal_pct` | Heal |
| `revive_hp_flat` | `reviveHealth` |
| `root_duration_pct`, `slow_duration_pct`, `mark_duration_pct`, `reveal_duration_pct` | That status's duration |
| `wall_length_pct` | `length` |
| `knockback_pct` | `knockback` |
| `time_saved_seconds_add` | `timeSaved` |
| `history_seconds_add` | Rewind history |
| `channel_seconds_add` | `channelSeconds` |
| `window_seconds_add` | The spell's window |
| `vulnerability_pp` | Vulnerability |
| `heal_fraction_pp` | Heal fraction / lifesteal |
| `combo_bonus_pp` | `combo.multiplier` |
| `jump_range_pct` | `chain.range` |
| `homing_strength_pct` | `homing` |
| `steal_rate_pct` | `manaSteal` |
| `pull_strength_pct` | `pull` |
| `leash_pct` | Leash |
| `max_mana_saved_unchanged` | Nothing: it is an assertion, not a change. |

## FA-0.47-13 adaptations (lane G-mastery-fix)

Founder decision FA-0.47-13: re-design incompatible choices against each spell's real behaviour, with a real trade-off, school identity and spell individuality; not a blanket cooldown conversion. Everything here is `[DEFAULT] (0.47 autonomous design, FA-0.47-13)`.

**Records.** The adaptation table lives in the generator (`tools/audit/mastery047.py` `ADAPT` / `RECORD_ADAPT`), so `regen047.py` reproduces it. Each adapted choice keeps the bible id and name and carries `adapted = { from = <bible modifiers>, reason, cost }` plus its new `modifiers`. An adapted record (OB-G-15/16) carries `adapted = { minRank, count, reason }` (the bible gate) plus the new `minRank`, `count` and `useWeight`.

**Rules every adaptation follows.**
- It changes a field the spell really has and its handler reads (or, for Ignite.B / Rewind.B, a field built into the existing handler). The spec checks each applied target is read in `src/server/Spells/*`, `SpellService`, `StatusService` or (Night Eyes' glow) `StatusEffectsController`.
- It is a sidegrade: at least one value gets better and one worse (spec "every adapted choice makes something better and something worse").
- Same pipeline and caps: mana / cooldown through `costMultiplier` (StatCaps floor 0.70), damage through `Context.hit`, scalars clamped [0.5, 1.5], percent steps ≤ 25 %, pp steps ≤ 5, counts +1 at most. Per-target caps, wake caps, explicit warnings (`delay`, pattern `at`) and beam tick intervals are never changed.
- No new damage path: only existing fields (onBreak damage, wake dps, consumeMark bonus, damage scales) move.
- Variety: per school the adaptations use several mechanisms; cooldown cuts are at most 20 % of all adaptations (6 of 54: Aether Dart and Stone Shard, the rapid-fire tier-1 spells; Ice Bridge, False Footsteps and Night Eyes A, whose only other parameter is their reach / time; Overcharge B, which pays with a longer regen pause).

**OB-G-11 Swift Inscription ("earlier release at higher mana cost").** No wind-up exists, so "earlier release" is expressed through each spell's own timing or delivery:

| Mechanism | Choices (school) | Trade-off |
|---|---|---|
| The break effect releases sooner / stronger | CinderGuard (Fire: burst +25 %), HoarfrostMantle (Frost: break slow +25 %), UmbralScreen (Shadow: decoy +25 %), CycloneWard (Storm: haste +25 %) | thinner or shorter shield |
| Snap guard (harder, shorter) | BarkWard (Earth), LanternWard (Light) | lasts 25 % less |
| Lighter brace | MountainHeart (Earth: Braced slow -25 %) | absorbs 15 % less |
| Ward reshaped | PrismSeal (Arcane: share +5 pp), ConstellationWard A (Light: interval -25 %) | ward lasts 25 % less |
| Ally reach | SolarAegis (mana +15 %), MercyTouch (heal -10 %), PurityWave (mana +15 %) (Light) | as listed |
| Faster flight | Thunderclap (Storm; its B is the cooldown) | mana +15 % |
| Snap-shot hit radius +20 % | Coalbrand (Fire: brand -25 %), RimeDisk (Frost: mana +15 %), WindShear (Storm: knockback -20 %), Sunlance (Light: range -15 %), GraspingShade (Shadow: damage -15 %) | as listed |
| Mark play | DuskNeedle (Shadow: mark bonus +25 %, mana +15 %), GuidingStar (Light: Radiance +25 %, damage -15 %) | as listed |
| Front-loaded channel / zone | ScorchingRay (Fire: dps +20 %), RestoringThread (Light: heal +20 %), DawnCircle A (Light: heal +20 %) | 25 % shorter, total ≈ -10 % |
| Move / turn while channeling | FurnaceBreath (Fire), PrismaticRay (Light): Focus slow lighter; CelestialConductor (Storm): turn rate +25 %; SeraphicVerdict (Light): width +25 % | mana per second +15 % |
| Faster pulses / bigger restore | SearingHalo (Fire: retaliation cooldown -25 %), SpectralExchange (Shadow: restore +25 %), Slipstream (Storm: +3 pp speed) | window 20-25 % shorter |
| Ember trail tempo | CinderStep (Fire: dps +25 %, same cap) | trail 25 % shorter; mana +15 % |
| Wider glyph ring | BeaconGlyph (Light) | lit 25 % less |
| Cadence | AetherDart (Arcane: mana +15 %), StoneShard (Earth: damage -10 %), IceBridge (Frost: bridge -25 %), FalseFootsteps (Shadow: lure -25 %) | as listed |

**OB-G-12 Extended Reach on self-centred spells.** EyeOfTheTempest.B: entry push +20 % (the gale throws intruders further); PrismSeal.B: seal duration +20 %; SeismicFault.B: radius and fault-line length +10 %; DawnCircle.B: radius +10 %; AuroraCovenant.B: one more squadmate, radius -10 %; ConstellationWard.B: one more star, each star -5 pp. All keep the bible's mana +15 %.

**OB-G-13 no-mana spells.**
- PhoenixRebirth.A Quiet Ash: revive 5 HP lower; you rise Invisible for 2 s (breaks on cast or hit as usual).
- PhoenixRebirth.B Bright Return: revive 5 HP higher; you are Revealed (glow through walls) for 4 s.
- RecallSigil.A Quiet Circle: channel +0.5 s; the channel holds through one heavy hit (hard control and interrupts still break it). `Channel.graceHits` in SpellService.
- RecallSigil.B Swift Circle: channel -1.5 s (the bible's -0.25 s is negligible on a 10 s channel); you are Revealed while channeling.
Phoenix now runs its owner's equipped definition (`ctx.resolve` in `SingleUse.start`).

**OB-G-14.**
- Overcharge.A Patient Charge: regen pause -25 %, cooldown +20 %. Overcharge.B Quick Charge: cooldown -15 %, regen pause +25 %, free casts unchanged (the bible's "max mana saved unchanged").
- NightEyes.A Wide Scan: duration -20 %, cooldown -20 % (more frequent sweeps; the glow already has no range limit). NightEyes.B Long Scan: duration +25 %, but containers glow only within 100 studs (`scanRadius`, drawn by `StatusEffectsController`).
- Rewind.B Deep Return: built as authored: history +0.5 s and the heal back is 5 HP smaller (`rewindHealCut`, `Spells/Movement`).
- Ignite.B Scorch Mark: built as authored: Burn's healing reduction is now per application (`StatusApply.healTaken` → `StatusService` entry; default stays `Config/Statuses` 0.5), so this Burn lets 45 % of healing through; duration -20 %.
- FireBomb.B Broad Fuse: blast +25 %, damage -10 %; the "warning" is the visible lob: speed -10 % and gravity -19 % keep the same arc (speed² / gravity unchanged) and the bomb stays in the air ~11 % longer.

**OB-G-15 rank gates.** Phoenix Rebirth and Recall Sigil: gate rank 2 (bible 5), `useWeight` 12: three real saves / escapes in separate windows reach it, two do not; spam inside one window is capped. Bind (Watch): gate rank 3, `useWeight` 12 (about 9 arrests), trial count 1 (bible 3: three arrests at one site in one run is effectively impossible). Never a free or idle path: every predicate needs a real hostile event in a run.

**New modifier keys** (`MasteryRules.Modifiers`): `break_damage_pct`, `break_slow_duration_pct`, `break_decoy_duration_pct` (onBreak), `wake_dps_pct`, `wake_duration_pct`, `retaliate_cooldown_pct`, `absorb_haste_duration_pct`, `ward_share_pp`, `ward_count_add`, `ward_interval_pct`, `restore_pct`, `mark_bonus_pct` (consumeMark), `brand_duration_pct` (mark statuses), `channel_duration_pct` (maxDuration), `caster_speed_pct` (≤ 1), `turn_rate_pct`, `beam_width_pct`, `entry_push_pct`, `regen_pause_pct`, `gravity_pct`, `haste_pp`, `brace_slow_pct`, `ally_count_add`, `glow_range_studs`, `rebirth_hidden_seconds_add`, `rebirth_revealed_seconds_add`, `channel_grace_hits_add`, `channel_reveal_flag`, and the now-built `healing_reduction_pp`, `heal_cap_flat`.

## The 12 behavioral variants (all live, behind the flag)

Each variant is real handler behaviour in `src/server/Spells/*`. The behaviour is driven by optional SpellDef fields (`Config/Spells/Types`) that only an effective definition carries, so base spells are unchanged with the flag off. The spec "the 12 behavioral variants are bounded" checks each one.

| Choice | Behaviour | Handler | Bounds |
|---|---|---|---|
| Fireball.A Ember Wake | Direct hit ×0.75. On the first valid hit, a 2 s, r3 ember patch spawns. | Projectile `land` (`wakeOn = "Hit"`) | Patch cap = 25 % of base; direct + patch ≤ base. |
| FlameWall.A Cinder Gate | Two segments with a 3-stud gap; total length 85 %. | Wall frames (`twin`) | One touch tick per target per tick across both segments. |
| FrostBolt.A Splinter Frost | Direct ×0.8. A terrain impact leaves a 2 s, r3 slow patch. | Projectile (`wakeOn = "Terrain"`) | Slow only; no damage, no hard CC. |
| IceWall.A Twin Ramparts | Two pieces with a 3-stud gap; total length 80 %. | Wall (`twin`) | Total length ≤ base. |
| ChainLightning.A Storm Relay | Final jump reach ×1.2, damage ×0.75. | Projectile chain (`finalRange` / `finalScale`) | Nearest unhit target only; never an ally. |
| ArcaneMissile.A Orbit Break | Launched 30° off its heading (alternating sides) and curved back by its own homing. Homing ×0.8, speed ×0.85. | Projectile (`curve`) | Only with a target the normal homing cone already found. |
| MistVeil.A Moving Mist | Drifts along the cast direction at 2 studs/s, at most 10 studs; radius ×0.8. | Zone (`drift`) | Vision blocking unchanged. |
| EarthSpike.A Fault Line | Three line spikes at delay, +0.3 s and +0.6 s; damage ×0.9. | Area pattern (`SpellPatterns`) | `perTargetCap` = one spike. |
| ThornBarrier.A Bramble Arch | Four segments on an r8 arc with an open center; total length 80 %. | Wall (`arch`) | Same duration and collision. |
| RadiantBeam.A Prism Sweep | Sweeps ±20° around your manual aim every 2 s; damage per second ×0.8. | Beam (`sweep`; the replicated ChannelAim follows the sweep) | Walls still stop it. |
| Sanctuary.A Pilgrim Light | Drifts at 2 studs/s, at most 8 studs; radius ×0.8, duration ×0.85. | Zone (`drift`) | Projectile blocking unchanged. |
| GravityWell.A Orbit Well | Targets are pulled onto an orbit at half the radius instead of the center; pull ×0.75. | Zone (`orbit`, tangential pull + correction) | Pull reports `control`. |

Protected actors: every variant damages and statuses through `Context.hit` and the existing target filters. The crime rules (`StateService:CanAttack`), protected NPCs and allies apply unchanged, so a Ghost gets no new way to hurt anyone.

## Unlock, equip, save

**Unlock.** A choice unlocks when both of these hold:
- The spell reaches its gate rank: the bible `unlock.minimum_rank`, rank 5 (Master, 7500 XP), for every record except the single-event spells re-gated by FA-0.47-13 (Phoenix Rebirth and Recall Sigil rank 2, Bind rank 3; OB-G-15).
- The spell has a **verified trial**: a server-verified meaningful use from real casting. It is not a minigame and not an arena. The trial predicates are `[DEFAULT]`, because the bible wording is narrative:
  - **GDE records (60 ordinary + the 2 Watch records):** `count` meaningful uses during one run, landing inside the record's authored site footprint (`Config/Exploration047.SiteById`; half the larger side + `SiteMargin` 10 studs `[DEFAULT]`). The run must be in the site's region, and it needs `Exploration047` + `AuthoredWorld`. `count` comes from the number word in the trial text (1-3).
  - **SP records (66):** one meaningful use in a run in the record's `eligible_region`.
  - Completion is the permanent unlock `MasteryTrial_<spellId>` (UnlockService). It needs no new save field and cannot be pruned. Progress resets each run (`RaidService:OnRunStarted`).

**Equip.** The remote is `RequestMasteryChoice(spellId, choiceId | "")`, validated in this order:
1. Types.
2. Lengths, known spell, and the choice belongs to that spell.
3. Rate limit 0.5 s `[DEFAULT]`.
4. Save present.
5. `MasteryRules.canEquip` / `canClear`: flag → known → not Watch → live → safe preparation → rank → trial.

Rules:
- Safe preparation means a hub place (Tavern / Neighborhood) and not in a run. There is no in-run respec.
- There is at most one choice per spell: `Extras.MasteryChoice[spellId]`.
- `""` clears back to the base spell. The base spell is always available.

`MasterySnapshot { enabled, safe, xp, trials, equipped }` goes to the owner on load and after each change. The `MasteryEquip` attribute holds the sorted, encoded choice ids.

**Save v31.** `Extras.MasteryChoice = {}`. Its pieces:
- `Util/SaveMigrations` step 30→31: write-if-absent; XP is untouched.
- `SaveGuard.RECORDS`: `Extras.MasteryChoice` is a map of strings.
- Fixture `Saves.v31`.
- Tests: Characterization (ADDED + DATA_HOLDERS), SaveData SHAPES[31], and the Mastery047G "v31 save step" tests.

## Watch spells and the empty-school records

The bible has two records with an empty school: `GDE.Mastery.Bind` and `GDE.Mastery.SirenLight`. Checked against the real spell list, these are the two Watch-issued Police spells (`source = "Issued"`). EXECUTION_STATE counts 126 ordinary + 6 utility + 2 issued. They stay outside the 252 ordinary choices (`watch = true`).

**OB-G-16 decision (FA-0.47-13): their 4 choices are equippable for police runs only.**
- Equip: the same `RequestMasteryChoice` at safe preparation (hub, not in a run: the police loadout flow starts from the Tavern map board), the same rank + trial gates, plus `watchServed`: lifetime Watch reputation > 0 (`Extras.Reputation.Watch`). Otherwise the reason is `Watch`.
- Run: `ProgressExtrasService` resolves a Watch choice only while `RaidService:IsPolice(player)`; on any other run the base spell is used. The Police handler already refuses non-police casters, so a non-police player can never use them.
- XP: Siren Light reports `control` per revealed Red player (as before); Bind now reports `control` when an arrest completes. Bind's gate is re-set (OB-G-15 table above).
- Bind.A Patient Bind was blocked (Bind costs no mana): now range -15 %, channel -0.3 s. Bind.B and Siren Light A/B were already live.

## Client

- The menu has a **Mastery** tab (`MenuTabs.mastery`, MenuController, snapshot `MasterySnapshot`). For each spell you have used, it lists:
  - rank, XP and the rank that unlocks the choices;
  - the trial text and count, or "trial complete";
  - both choices, with what they change (from the bible keys) or why they are blocked;
  - an **Equip** button (only at safe preparation, with rank and trial met), and a **Base** button.
- Rows and buttons are the standard `Ui.button` rows, so they work on touch.
- Every text is in `Config/Strings` under `-- 0.47 G mastery`.
- `SpellController` predicts and draws with the caster's effective definition.

## [DEFAULT] (0.47 autonomous design)

- **Use and threat windows:** use window 20 s; threat window 8 s.
- **Validator bounds:** ±25 % for percent modifiers; scalar clamp [0.5, 1.5]. A shortened warning stays ≥ max(0.5 s, 80 % of base).
- **Trial predicates:**
  - site footprint + 10 studs;
  - region-wide for SP records;
  - count from the trial's number word;
  - per-run progress;
  - stored as a permanent unlock.
- **Equip rules:** safe preparation = hub and not in a run; equip rate limit 0.5 s.
- **Variant numbers** (where the bible gives only the shape):
  - patch sizes and times (2 s, r3; Splinter slow 0.75 for 1 s);
  - wall gaps (3 studs) and arch (r8, ±24° / ±48°);
  - Orbit Break curve 30°;
  - drift speeds and maxima (2 studs/s; 10 / 8 studs);
  - Fault Line timings (+0.3 s / +0.6 s), offsets and line size (3 × 4);
  - Prism Sweep ±20° / 2 s;
  - Orbit Well orbit at half the radius.
- **Modifier mapping:** `temporary_armor_pct` = Stone Skin's `absorb`.
- **Which spells are threat-class** (see Meaningful use).
- **FA-0.47-13:** every adaptation in `tools/audit/mastery047.py` `ADAPT` (numbers in the per-choice table); single-event `useWeight` 12, gates Phoenix / Recall rank 2, Bind rank 3 and trial count 1; Recall's threat = `ThreatSeconds` before the channel starts; Phoenix's hostile hit = not your own, not a fall; Watch service = Watch reputation > 0; Night Eyes Long Scan glow range 100 studs; Burn healTaken floor 0.3.

## Open seams (owned rows)

| Row | Seam |
|---|---|
| OB-G-11..16 | IMPLEMENTED by lane G-mastery-fix (FA-0.47-13); Studio check in the script below (steps 7-10). |
| OB-G-17 | `art_variation` (rank-6 masterwork look: `artName` is recorded, nothing is drawn). |
| OB-G-18 | GDE site trials need the D03 sites standing in Studio. |
| OB-G-19 | Studio verification. |

## Studio script (parent session; mock saves only)

1. **Tavern: gates.**
   - Edit mode: Workspace `Feature_SpellMastery047 = true`. Play.
   - Server `execute_luau`: `game.ServerStorage.DebugMastery:Fire(game.Players:GetPlayers()[1], "Fireball", 7600, false)`.
   - Client `execute_luau`: `require(game.ReplicatedStorage.Shared.Net).get("RequestMasteryChoice"):FireServer("Fireball", "GDE.Mastery.Fireball.B")`. Expect Notify "Complete this spell's mastery trial first." and `LocalPlayer:GetAttribute("MasteryEquip") == ""`.
   - Server: `DebugMastery:Fire(p, "Fireball", 7600, true)`. Re-send the client request (wait > 0.5 s). Expect `MasteryEquip == "GDE.Mastery.Fireball.B"`.
   - Open Menu → Mastery: it shows the equipped choice and the Base button.
   - Fire `("Fireball", "")`. Expect `MasteryEquip == ""`.
2. **Map: meaningful XP.**
   - Edit mode: `PlaceKind = "Map"`, `MapId = "Map1"`, the same flag. Play.
   - Server: `ServerStorage.DebugSetLoadout:Fire(p, { "Fireball" })`.
   - Client: listen on `Net.get("MasterySnapshot").OnClientEvent`, then fire `RequestMasterySnapshot` and read `xp.Fireball`.
   - Cast into the sky (`RequestCast` slot 1, aim far above): xp is unchanged.
   - Cast at a guard (move the player near a post, using `MoveGuardReset`): xp +10.
3. **Map: no in-run respec.** Fire `RequestMasteryChoice("Fireball", "")`. Expect Notify "Choose mastery at the Tavern or your home...".
4. **Map: variant.**
   - Server: `DebugMastery:Fire(p, "Fireball", 7600, true, "GDE.Mastery.Fireball.A")`.
   - Hit a guard: one ember patch appears at the hit, and its damage is ≤ 25 % of a hit.
   - Hit the ground: no patch.
   - Optional: `"GDE.Mastery.RadiantBeam.A"` with `{ "RadiantBeam" }`: the beam sweeps.
5. **Map: region trial.**
   - Server: `DebugMastery:Fire(p, "AetherDart", 7500, false)` and `DebugSetLoadout:Fire(p, { "AetherDart" })`.
   - Hit a guard in Hollowmere. Expect Notify "Mastery trial complete: Aether Dart..." and a snapshot with `trials.AetherDart == true`.
6. Remove the Workspace attributes afterwards. Record the run in `docs/audits/0.47/runtime/`.

**FA-0.47-13 adapted choices** (Map, `Feature_SpellMastery047 = true`; `p` = the player; `DebugMastery` writes a live choice directly):

7. **Cinder Guard Flashpoint (OB-G-11).** Server: `DebugMastery:Fire(p, "CinderGuard", 7600, true, "SP.Mastery.CinderGuard.A")`, `DebugSetLoadout:Fire(p, { "CinderGuard" })`. Cast it (client `RequestCast` slot 1), stand next to a guard post and let a guard break it: the shield breaks after about 14 damage (base 18) and the cinder burst hits the guard for about 10 (base 8). XP +10 (`shield` use).
8. **Eye of the Tempest Extended Reach (OB-G-12).** `DebugMastery:Fire(p, "EyeOfTheTempest", 7600, true, "SP.Mastery.EyeOfTheTempest.B")`, loadout `{ "EyeOfTheTempest" }`, cast next to a guard: the guard is thrown out with the stronger entry push (25 → 30 studs/s); mana spent is 15 % higher (read `p:GetAttribute("Mana")` before and after).
9. **Recall Quiet Circle + gate (OB-G-13 / OB-G-15).** `DebugMastery:Fire(p, "RecallSigil", 0, true, "GDE.Mastery.RecallSigil.A")`; equip a real Recall Sigil tome in a spell slot before the run (`Data.StudioStartingPacked` or the Tavern stash: `DebugSetLoadout` alone has no tome to burn, so the recall would not complete). Get hit by a guard, step away, cast Recall within 8 s: the channel bar shows 10.5 s; let the guard hit you once more: the channel continues (one grace hit); complete it: Notify shows the extraction and, on a fresh profile, `Extras.Mastery.RecallSigil` = 120 (read `MasterySnapshot.xp`). A recall started with no recent threat earns 0.
10. **Watch Patient Bind (OB-G-16).** Tavern: `DebugMastery:Fire(p, "Bind", 1000, true)`; Server: set `data.Extras.Reputation.Watch` via `ProgressExtrasService:AddReputation(p, "Watch", 10)` (or play one police run); client `RequestMasteryChoice("Bind", "GDE.Mastery.Bind.A")` → `MasteryEquip` contains it. Without Watch reputation the Notify is "Watch mastery choices are for those who have served the Watch...". Map with `StudioRole = "Police"`: Bind a low-health Red player: the channel is 2.7 s (base 3 s) and the reach 6.8 studs; on a normal (non-police) run Bind cannot be cast at all.

<!-- mastery047:choices:start (generated by tools/audit/mastery047.py) -->

Totals: Watch adapted: 1, Watch live: 3, adapted: 53, live: 199; blocked: 0.

| Choice | School | Name | Ends as | Runs (modifiers / variant) | Bible modifiers if adapted |
|---|---|---|---|---|---|
| `GDE.Mastery.Fireball.A` | Fire | Ember Wake | live | (none) + variant |  |
| `GDE.Mastery.Fireball.B` | Fire | Far Ember | live | projectile_speed_pct -15, range_pct +20 |  |
| `GDE.Mastery.EmberSpray.A` | Fire | Long Tongue | live | cone_width_pct -20, range_pct +20 |  |
| `GDE.Mastery.EmberSpray.B` | Fire | Banked Flame | live | damage_per_second_pct -12, mana_per_second_pct -15 |  |
| `GDE.Mastery.FlameWall.A` | Fire | Cinder Gate | live | (none) + variant |  |
| `GDE.Mastery.FlameWall.B` | Fire | Banked Wall | live | damage_per_second_pct -20, duration_pct +25 |  |
| `GDE.Mastery.FireBomb.A` | Fire | Tight Charge | live | blast_radius_pct -20, hit_damage_pct +10 |  |
| `GDE.Mastery.FireBomb.B` | Fire | Broad Fuse | adapted | blast_radius_pct +25, gravity_pct -19, hit_damage_pct -10, projectile_speed_pct -10 | blast_radius_pct +25, hit_damage_pct -10, warning_seconds_add +0.35 |
| `GDE.Mastery.Ignite.A` | Fire | Slow Coal | live | damage_per_second_pct -20, duration_pct +20 |  |
| `GDE.Mastery.Ignite.B` | Fire | Scorch Mark | adapted | duration_pct -20, healing_reduction_pp +5 | duration_pct -20, healing_reduction_pp +5 |
| `GDE.Mastery.Meteor.A` | Fire | Falling Needle | live | blast_radius_pct -25, warning_seconds_add -0.2 |  |
| `GDE.Mastery.Meteor.B` | Fire | Wide Crater | live | blast_radius_pct +20, hit_damage_pct -10, warning_seconds_add +0.4 |  |
| `GDE.Mastery.PhoenixRebirth.A` | Fire | Quiet Ash | adapted | rebirth_hidden_seconds_add +2, revive_hp_flat -5 | mana_cost_pct -15, revive_hp_flat -5 |
| `GDE.Mastery.PhoenixRebirth.B` | Fire | Bright Return | adapted | rebirth_revealed_seconds_add +4, revive_hp_flat +5 | mana_cost_pct +20, revive_hp_flat +5 |
| `GDE.Mastery.FrostBolt.A` | Frost | Splinter Frost | live | (none) + variant |  |
| `GDE.Mastery.FrostBolt.B` | Frost | Clinging Rime | live | hit_damage_pct -15, slow_duration_pct +20 |  |
| `GDE.Mastery.IceShards.A` | Frost | Close Fan | live | cone_width_pct +20, range_pct -15 |  |
| `GDE.Mastery.IceShards.B` | Frost | Narrow Fan | live | cone_width_pct -25, range_pct +20 |  |
| `GDE.Mastery.FrostNova.A` | Frost | Broad Circle | live | radius_pct +20, root_duration_pct -20 |  |
| `GDE.Mastery.FrostNova.B` | Frost | Tight Circle | live | mana_cost_pct -15, radius_pct -20 |  |
| `GDE.Mastery.GlacialWard.A` | Frost | Dense Ward | live | duration_pct -20, shield_pct +15 |  |
| `GDE.Mastery.GlacialWard.B` | Frost | Long Ward | live | duration_pct +25, shield_pct -15 |  |
| `GDE.Mastery.IceWall.A` | Frost | Twin Ramparts | live | (none) + variant |  |
| `GDE.Mastery.IceWall.B` | Frost | Broad Barrier | live | duration_pct -20, wall_length_pct +20 |  |
| `GDE.Mastery.FrozenTomb.A` | Frost | Quick Thaw | live | cooldown_pct -10, duration_pct -15 |  |
| `GDE.Mastery.FrozenTomb.B` | Frost | Deep Freeze | live | cooldown_pct +20, duration_pct +10 |  |
| `GDE.Mastery.Blizzard.A` | Frost | Wide Drift | live | damage_per_second_pct -15, radius_pct +20 |  |
| `GDE.Mastery.Blizzard.B` | Frost | Dense Drift | live | damage_per_second_pct +12, radius_pct -20 |  |
| `GDE.Mastery.PermafrostLance.A` | Frost | Long Lance | live | range_pct +20, windup_seconds_add +0.2 |  |
| `GDE.Mastery.PermafrostLance.B` | Frost | Frost Hunter | live | combo_bonus_pp +5, hit_damage_pct -10 |  |
| `GDE.Mastery.Spark.A` | Storm | Signal Spark | live | hit_damage_pct -20, range_pct +20 |  |
| `GDE.Mastery.Spark.B` | Storm | Quick Spark | live | mana_cost_pct +10, projectile_speed_pct +20 |  |
| `GDE.Mastery.Gust.A` | Storm | Wide Gust | live | cone_width_pct +25, knockback_pct -20 |  |
| `GDE.Mastery.Gust.B` | Storm | Focused Gust | live | cone_width_pct -25, knockback_pct +15 |  |
| `GDE.Mastery.LightningDash.A` | Storm | Short Circuit | live | cooldown_pct -10, travel_pct -20 |  |
| `GDE.Mastery.LightningDash.B` | Storm | Long Circuit | live | hit_damage_pct -15, travel_pct +15 |  |
| `GDE.Mastery.StaticField.A` | Storm | Wide Static | live | duration_pct -20, radius_pct +20 |  |
| `GDE.Mastery.StaticField.B` | Storm | Dense Static | live | damage_pct +10, radius_pct -20 |  |
| `GDE.Mastery.Thunderbolt.A` | Storm | Far Thunder | live | range_pct +15, windup_seconds_add +0.2 |  |
| `GDE.Mastery.Thunderbolt.B` | Storm | Fast Thunder | live | hit_damage_pct -12, windup_seconds_add -0.1 |  |
| `GDE.Mastery.ChainLightning.A` | Storm | Storm Relay | live | (none) + variant |  |
| `GDE.Mastery.ChainLightning.B` | Storm | Focused Chain | live | first_hit_damage_pct +10, jump_range_pct -20 |  |
| `GDE.Mastery.Overcharge.A` | Storm | Patient Charge | adapted | cooldown_pct +20, regen_pause_pct -25 | discount_pp -5, duration_pct +20 |
| `GDE.Mastery.Overcharge.B` | Storm | Quick Charge | adapted | cooldown_pct -15, max_mana_saved_unchanged +1, regen_pause_pct +25 | discount_pp +5, duration_pct -20, max_mana_saved_unchanged +1 |
| `GDE.Mastery.StormCall.A` | Storm | Wide Storm | live | warning_seconds_add +0.3, zone_radius_pct +20 |  |
| `GDE.Mastery.StormCall.B` | Storm | Tight Storm | live | hit_damage_pct +10, zone_radius_pct -20 |  |
| `GDE.Mastery.ArcaneWard.A` | Arcane | Dense Circle | live | duration_pct -20, shield_pct +15 |  |
| `GDE.Mastery.ArcaneWard.B` | Arcane | Patient Circle | live | duration_pct +25, shield_pct -15 |  |
| `GDE.Mastery.Knock.A` | Arcane | Careful Knock | live | mana_cost_pct -15, time_saved_seconds_add -0.4 |  |
| `GDE.Mastery.Knock.B` | Arcane | Swift Knock | live | mana_cost_pct +20, time_saved_seconds_add +0.4 |  |
| `GDE.Mastery.ArcaneMissile.A` | Arcane | Orbit Break | live | (none) + variant |  |
| `GDE.Mastery.ArcaneMissile.B` | Arcane | Curved Needle | live | homing_strength_pct +15, range_pct -20 |  |
| `GDE.Mastery.Blink.A` | Arcane | Short Step | live | mana_cost_pct -15, travel_pct -20 |  |
| `GDE.Mastery.Blink.B` | Arcane | Long Step | live | cooldown_pct +20, travel_pct +15 |  |
| `GDE.Mastery.Dispel.A` | Arcane | Broad Sweep | live | cooldown_pct +15, radius_pct +20 |  |
| `GDE.Mastery.Dispel.B` | Arcane | Careful Sweep | live | mana_cost_pct -15, radius_pct -15 |  |
| `GDE.Mastery.ManaSiphon.A` | Arcane | Long Thread | live | range_pct +15, steal_rate_pct -15 |  |
| `GDE.Mastery.ManaSiphon.B` | Arcane | Dense Thread | live | damage_per_second_pct +15, range_pct -20 |  |
| `GDE.Mastery.Telekinesis.A` | Arcane | Long Hand | live | pull_distance_pct -20, range_pct +15 |  |
| `GDE.Mastery.Telekinesis.B` | Arcane | Firm Hand | live | pull_distance_pct +15, range_pct -15 |  |
| `GDE.Mastery.ArcaneBarrage.A` | Arcane | Tight Cluster | live | mana_cost_pct +10, spread_pct -20 |  |
| `GDE.Mastery.ArcaneBarrage.B` | Arcane | Wide Cluster | live | hit_damage_pct -10, spread_pct +20 |  |
| `GDE.Mastery.Rewind.A` | Arcane | Shallow Return | live | cooldown_pct -10, history_seconds_add -0.5 |  |
| `GDE.Mastery.Rewind.B` | Arcane | Deep Return | adapted | heal_cap_flat -5, history_seconds_add +0.5 | heal_cap_flat -5, history_seconds_add +0.5 |
| `GDE.Mastery.RecallSigil.A` | Arcane | Quiet Circle | adapted | channel_grace_hits_add +1, channel_seconds_add +0.5 | channel_seconds_add +0.5, mana_cost_pct -15 |
| `GDE.Mastery.RecallSigil.B` | Arcane | Swift Circle | adapted | channel_reveal_flag +1, channel_seconds_add -1.5 | channel_seconds_add -0.25, mana_cost_pct +20 |
| `GDE.Mastery.NightEyes.A` | Shadow | Wide Scan | adapted | cooldown_pct -20, duration_pct -20 | duration_pct -20, scan_radius_pct +20 |
| `GDE.Mastery.NightEyes.B` | Shadow | Long Scan | adapted | duration_pct +25, glow_range_studs +100 | duration_pct +25, scan_radius_pct -15 |
| `GDE.Mastery.ShadowBolt.A` | Shadow | Long Mark | live | hit_damage_pct -10, mark_duration_pct +20 |  |
| `GDE.Mastery.ShadowBolt.B` | Shadow | Hard Mark | live | hit_damage_pct +10, mark_duration_pct -20 |  |
| `GDE.Mastery.MistVeil.A` | Shadow | Moving Mist | live | (none) + variant |  |
| `GDE.Mastery.MistVeil.B` | Shadow | Lingering Mist | live | duration_pct +20, radius_pct -15 |  |
| `GDE.Mastery.CurseOfFrailty.A` | Shadow | Lingering Curse | live | duration_pct +20, vulnerability_pp -3 |  |
| `GDE.Mastery.CurseOfFrailty.B` | Shadow | Sharp Curse | live | duration_pct -20, vulnerability_pp +2 |  |
| `GDE.Mastery.SoulLeech.A` | Shadow | Gentle Leech | live | heal_fraction_pp +10, hit_damage_pct -15 |  |
| `GDE.Mastery.SoulLeech.B` | Shadow | Hard Leech | live | heal_fraction_pp -15, hit_damage_pct +10 |  |
| `GDE.Mastery.Vanish.A` | Shadow | Patient Shade | live | cooldown_pct +20, duration_pct +15 |  |
| `GDE.Mastery.Vanish.B` | Shadow | Quick Shade | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.Hex.A` | Shadow | Far Hex | live | duration_pct -15, range_pct +15 |  |
| `GDE.Mastery.Hex.B` | Shadow | Short Hex | live | mana_cost_pct -15, range_pct -20 |  |
| `GDE.Mastery.ShadowStep.A` | Shadow | Near Step | live | cooldown_pct -10, travel_pct -20 |  |
| `GDE.Mastery.ShadowStep.B` | Shadow | Far Step | live | mana_cost_pct +20, travel_pct +15 |  |
| `GDE.Mastery.EarthSpike.A` | Earth | Fault Line | live | (none) + variant |  |
| `GDE.Mastery.EarthSpike.B` | Earth | Sharp Spike | live | hit_damage_pct +10, radius_pct -20, warning_seconds_add +0.2 |  |
| `GDE.Mastery.StoneSkin.A` | Earth | Dense Skin | live | duration_pct -20, temporary_armor_pct +15 |  |
| `GDE.Mastery.StoneSkin.B` | Earth | Patient Skin | live | duration_pct +25, temporary_armor_pct -15 |  |
| `GDE.Mastery.Entangle.A` | Earth | Long Roots | live | range_pct +15, root_duration_pct -20 |  |
| `GDE.Mastery.Entangle.B` | Earth | Tight Roots | live | mana_cost_pct -15, range_pct -20 |  |
| `GDE.Mastery.Regrowth.A` | Earth | Quick Leaves | live | duration_pct -20, total_heal_pct -10 |  |
| `GDE.Mastery.Regrowth.B` | Earth | Slow Leaves | live | duration_pct +25, total_heal_pct +10 |  |
| `GDE.Mastery.ThornBarrier.A` | Earth | Bramble Arch | live | (none) + variant |  |
| `GDE.Mastery.ThornBarrier.B` | Earth | Dense Hedge | live | damage_per_second_pct +12, wall_length_pct -20 |  |
| `GDE.Mastery.Quake.A` | Earth | Wide Tremor | live | hit_damage_pct -15, radius_pct +20 |  |
| `GDE.Mastery.Quake.B` | Earth | Focused Tremor | live | hit_damage_pct +10, radius_pct -20 |  |
| `GDE.Mastery.WildGrowth.A` | Earth | Wide Grove | live | radius_pct +20, total_heal_pct -15 |  |
| `GDE.Mastery.WildGrowth.B` | Earth | Dense Grove | live | radius_pct -20, total_heal_pct +10 |  |
| `GDE.Mastery.RadiantBeam.A` | Light | Prism Sweep | live | (none) + variant |  |
| `GDE.Mastery.RadiantBeam.B` | Light | Bright Ray | live | damage_per_second_pct +10, range_pct -20 |  |
| `GDE.Mastery.Sanctuary.A` | Light | Pilgrim Light | live | (none) + variant |  |
| `GDE.Mastery.Sanctuary.B` | Light | Long Refuge | live | duration_pct +20, radius_pct -15 |  |
| `GDE.Mastery.Illusion.A` | Arcane | Long Echo | live | cooldown_pct +20, duration_pct +25 |  |
| `GDE.Mastery.Illusion.B` | Arcane | Cheap Echo | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.Glamour.A` | Shadow | Long Mask | live | cooldown_pct +20, duration_pct +15 |  |
| `GDE.Mastery.Glamour.B` | Shadow | Quick Mask | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.FeatherFall.A` | Storm | Long Feather | live | cooldown_pct +20, duration_pct +25 |  |
| `GDE.Mastery.FeatherFall.B` | Storm | Light Feather | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.MirrorShield.A` | Arcane | Patient Mirror | live | mana_cost_pct +20, window_seconds_add +0.2 |  |
| `GDE.Mastery.MirrorShield.B` | Arcane | Quick Mirror | live | mana_cost_pct -15, window_seconds_add -0.2 |  |
| `GDE.Mastery.Silence.A` | Shadow | Far Hush | live | duration_pct -15, range_pct +15 |  |
| `GDE.Mastery.Silence.B` | Shadow | Near Hush | live | mana_cost_pct -15, range_pct -20 |  |
| `GDE.Mastery.GravityWell.A` | Arcane | Orbit Well | live | (none) + variant |  |
| `GDE.Mastery.GravityWell.B` | Arcane | Deep Well | live | pull_strength_pct +15, radius_pct -20 |  |
| `GDE.Mastery.CatForm.A` | Earth | Long Prowl | live | cooldown_pct +20, duration_pct +20 |  |
| `GDE.Mastery.CatForm.B` | Earth | Quick Prowl | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.OwlFamiliar.A` | Earth | Far Scout | live | duration_pct -20, leash_pct +15 |  |
| `GDE.Mastery.OwlFamiliar.B` | Earth | Patient Scout | live | duration_pct +20, leash_pct -15 |  |
| `GDE.Mastery.MimicTrap.A` | Arcane | Patient Mimic | live | duration_pct +20, hit_damage_pct -15 |  |
| `GDE.Mastery.MimicTrap.B` | Arcane | Tight Mimic | live | duration_pct -20, mana_cost_pct -15 |  |
| `GDE.Mastery.PhaseDoor.A` | Arcane | Careful Phase | live | mana_cost_pct -15, range_pct -15 |  |
| `GDE.Mastery.PhaseDoor.B` | Arcane | Far Phase | live | cooldown_pct +20, range_pct +15 |  |
| `GDE.Mastery.Bind.A` | Watch | Patient Bind | adapted | channel_seconds_add -0.3, range_pct -15 | mana_cost_pct -15, range_pct -15 |
| `GDE.Mastery.Bind.B` | Watch | Far Bind | live | cooldown_pct +20, range_pct +15 |  |
| `GDE.Mastery.SirenLight.A` | Watch | Wide Signal | live | radius_pct +20, reveal_duration_pct -20 |  |
| `GDE.Mastery.SirenLight.B` | Watch | Long Signal | live | radius_pct -15, reveal_duration_pct +20 |  |
| `SP.Mastery.CinderGuard.A` | Fire | Cinder Guard — Swift Inscription | adapted | break_damage_pct +25, shield_pct -20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.CinderGuard.B` | Fire | Cinder Guard — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.CinderStep.A` | Fire | Cinder Step — Swift Inscription | adapted | mana_cost_pct +15, wake_dps_pct +25, wake_duration_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.CinderStep.B` | Fire | Cinder Step — Extended Reach | live | distance_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.Coalbrand.A` | Fire | Coalbrand — Swift Inscription | adapted | brand_duration_pct -25, radius_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.Coalbrand.B` | Fire | Coalbrand — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.ScorchingRay.A` | Fire | Scorching Ray — Swift Inscription | adapted | channel_duration_pct -25, damage_per_second_pct +20, mana_per_second_pct +15 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.ScorchingRay.B` | Fire | Scorching Ray — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |
| `SP.Mastery.AshenRing.A` | Fire | Ashen Ring — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.AshenRing.B` | Fire | Ashen Ring — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.Cinderfall.A` | Fire | Cinderfall — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.Cinderfall.B` | Fire | Cinderfall — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.FurnaceBreath.A` | Fire | Furnace Breath — Swift Inscription | adapted | caster_speed_pct +20, mana_per_second_pct +15 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.FurnaceBreath.B` | Fire | Furnace Breath — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |
| `SP.Mastery.SearingHalo.A` | Fire | Searing Halo — Swift Inscription | adapted | duration_pct -20, retaliate_cooldown_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.SearingHalo.B` | Fire | Searing Halo — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.InfernoCrown.A` | Fire | Inferno Crown — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.InfernoCrown.B` | Fire | Inferno Crown — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.PhoenixArc.A` | Fire | Phoenix Arc — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.PhoenixArc.B` | Fire | Phoenix Arc — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.SolarRupture.A` | Fire | Solar Rupture — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.SolarRupture.B` | Fire | Solar Rupture — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.HoarfrostMantle.A` | Frost | Hoarfrost Mantle — Swift Inscription | adapted | break_slow_duration_pct +25, duration_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.HoarfrostMantle.B` | Frost | Hoarfrost Mantle — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.IceBridge.A` | Frost | Ice Bridge — Swift Inscription | adapted | cooldown_pct -20, duration_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.IceBridge.B` | Frost | Ice Bridge — Extended Reach | live | mana_cost_pct +15, range_pct +10 |  |
| `SP.Mastery.RimeDisk.A` | Frost | Rime Disk — Swift Inscription | adapted | mana_cost_pct +15, radius_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.RimeDisk.B` | Frost | Rime Disk — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.IcicleRain.A` | Frost | Icicle Rain — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.IcicleRain.B` | Frost | Icicle Rain — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.ShatterOrb.A` | Frost | Shatter Orb — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.ShatterOrb.B` | Frost | Shatter Orb — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.WhiteoutVeil.A` | Frost | Whiteout Veil — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.WhiteoutVeil.B` | Frost | Whiteout Veil — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.AbsoluteZero.A` | Frost | Absolute Zero — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.AbsoluteZero.B` | Frost | Absolute Zero — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.CometOfWinter.A` | Frost | Comet of Winter — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.CometOfWinter.B` | Frost | Comet of Winter — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.GlacierBloom.A` | Frost | Glacier Bloom — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.GlacierBloom.B` | Frost | Glacier Bloom — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.GlacierSentinel.A` | Frost | Glacier Sentinel — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.GlacierSentinel.B` | Frost | Glacier Sentinel — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.Slipstream.A` | Storm | Slipstream — Swift Inscription | adapted | duration_pct -25, haste_pp +3 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.Slipstream.B` | Storm | Slipstream — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.Thunderclap.A` | Storm | Thunderclap — Swift Inscription | adapted | mana_cost_pct +15, projectile_speed_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.Thunderclap.B` | Storm | Thunderclap — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.WindShear.A` | Storm | Wind Shear — Swift Inscription | adapted | knockback_pct -20, radius_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.WindShear.B` | Storm | Wind Shear — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.CycloneWard.A` | Storm | Cyclone Ward — Swift Inscription | adapted | absorb_haste_duration_pct +25, shield_pct -15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.CycloneWard.B` | Storm | Cyclone Ward — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.ForkedJavelin.A` | Storm | Forked Javelin — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.ForkedJavelin.B` | Storm | Forked Javelin — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.CelestialConductor.A` | Storm | Celestial Conductor — Swift Inscription | adapted | mana_per_second_pct +15, turn_rate_pct +25 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.CelestialConductor.B` | Storm | Celestial Conductor — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |
| `SP.Mastery.EyeOfTheTempest.A` | Storm | Eye of the Tempest — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.EyeOfTheTempest.B` | Storm | Eye of the Tempest — Extended Reach | adapted | entry_push_pct +20, mana_cost_pct +15 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.Skybreak.A` | Storm | Skybreak — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.Skybreak.B` | Storm | Skybreak — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.ThunderRelay.A` | Storm | Thunder Relay — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.ThunderRelay.B` | Storm | Thunder Relay — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.AetherDart.A` | Arcane | Aether Dart — Swift Inscription | adapted | cooldown_pct -15, mana_cost_pct +15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.AetherDart.B` | Arcane | Aether Dart — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.PrismSeal.A` | Arcane | Prism Seal — Swift Inscription | adapted | duration_pct -25, ward_share_pp +5 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.PrismSeal.B` | Arcane | Prism Seal — Extended Reach | adapted | duration_pct +20, mana_cost_pct +15 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.AstralFracture.A` | Arcane | Astral Fracture — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.AstralFracture.B` | Arcane | Astral Fracture — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.UmbralScreen.A` | Shadow | Umbral Screen — Swift Inscription | adapted | break_decoy_duration_pct +25, shield_pct -15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.UmbralScreen.B` | Shadow | Umbral Screen — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.DuskNeedle.A` | Shadow | Dusk Needle — Swift Inscription | adapted | mana_cost_pct +15, mark_bonus_pct +25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.DuskNeedle.B` | Shadow | Dusk Needle — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.FalseFootsteps.A` | Shadow | False Footsteps — Swift Inscription | adapted | cooldown_pct -20, duration_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.FalseFootsteps.B` | Shadow | False Footsteps — Extended Reach | live | mana_cost_pct +15, range_pct +10 |  |
| `SP.Mastery.GraspingShade.A` | Shadow | Grasping Shade — Swift Inscription | adapted | hit_damage_pct -15, radius_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.GraspingShade.B` | Shadow | Grasping Shade — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.EclipseBlade.A` | Shadow | Eclipse Blade — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.EclipseBlade.B` | Shadow | Eclipse Blade — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.MoonlessScythe.A` | Shadow | Moonless Scythe — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.MoonlessScythe.B` | Shadow | Moonless Scythe — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.NightfallPrison.A` | Shadow | Nightfall Prison — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.NightfallPrison.B` | Shadow | Nightfall Prison — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.SpectralExchange.A` | Shadow | Spectral Exchange — Swift Inscription | adapted | duration_pct -20, restore_pct +25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.SpectralExchange.B` | Shadow | Spectral Exchange — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.BarkWard.A` | Earth | Bark Ward — Swift Inscription | adapted | duration_pct -25, shield_pct +15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.BarkWard.B` | Earth | Bark Ward — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.StoneShard.A` | Earth | Stone Shard — Swift Inscription | adapted | cooldown_pct -15, hit_damage_pct -10 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.StoneShard.B` | Earth | Stone Shard — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.BoulderRoll.A` | Earth | Boulder Roll — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.BoulderRoll.B` | Earth | Boulder Roll — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.LivingBastion.A` | Earth | Living Bastion — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.LivingBastion.B` | Earth | Living Bastion — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.Rootbridge.A` | Earth | Rootbridge — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.Rootbridge.B` | Earth | Rootbridge — Extended Reach | live | mana_cost_pct +15, range_pct +10 |  |
| `SP.Mastery.MountainHeart.A` | Earth | Mountain Heart — Swift Inscription | adapted | brace_slow_pct -25, shield_pct -15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.MountainHeart.B` | Earth | Mountain Heart — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.SeismicFault.A` | Earth | Seismic Fault — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.SeismicFault.B` | Earth | Seismic Fault — Extended Reach | adapted | mana_cost_pct +15, radius_pct +10 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.TitansHand.A` | Earth | Titan's Hand — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.TitansHand.B` | Earth | Titan's Hand — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.Worldroot.A` | Earth | Worldroot — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.Worldroot.B` | Earth | Worldroot — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.LanternWard.A` | Light | Lantern Ward — Swift Inscription | adapted | duration_pct -25, shield_pct +15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.LanternWard.B` | Light | Lantern Ward — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.MercyTouch.A` | Light | Mercy Touch — Swift Inscription | adapted | cast_range_pct +20, total_heal_pct -10 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.MercyTouch.B` | Light | Mercy Touch — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.Sunlance.A` | Light | Sunlance — Swift Inscription | adapted | radius_pct +20, range_pct -15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.Sunlance.B` | Light | Sunlance — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.BeaconGlyph.A` | Light | Beacon Glyph — Swift Inscription | adapted | duration_pct -25, radius_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.BeaconGlyph.B` | Light | Beacon Glyph — Extended Reach | live | mana_cost_pct +15, range_pct +10 |  |
| `SP.Mastery.DawnCircle.A` | Light | Dawn Circle — Swift Inscription | adapted | duration_pct -25, total_heal_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.DawnCircle.B` | Light | Dawn Circle — Extended Reach | adapted | mana_cost_pct +15, radius_pct +10 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.GuidingStar.A` | Light | Guiding Star — Swift Inscription | adapted | brand_duration_pct +25, hit_damage_pct -15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.GuidingStar.B` | Light | Guiding Star — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.PrismaticRay.A` | Light | Prismatic Ray — Swift Inscription | adapted | caster_speed_pct +20, mana_per_second_pct +15 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.PrismaticRay.B` | Light | Prismatic Ray — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |
| `SP.Mastery.PurityWave.A` | Light | Purity Wave — Swift Inscription | adapted | mana_cost_pct +15, range_pct +20 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.PurityWave.B` | Light | Purity Wave — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.JudgmentRing.A` | Light | Judgment Ring — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.JudgmentRing.B` | Light | Judgment Ring — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.RadiantSpear.A` | Light | Radiant Spear — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.RadiantSpear.B` | Light | Radiant Spear — True Flight | live | mana_cost_pct +10, projectile_speed_pct +15 |  |
| `SP.Mastery.RestoringThread.A` | Light | Restoring Thread — Swift Inscription | adapted | channel_duration_pct -25, total_heal_pct +20 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.RestoringThread.B` | Light | Restoring Thread — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |
| `SP.Mastery.SolarAegis.A` | Light | Solar Aegis — Swift Inscription | adapted | cast_range_pct +20, mana_cost_pct +15 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.SolarAegis.B` | Light | Solar Aegis — Measured Rhythm | live | cooldown_pct -10, mana_cost_pct +15 |  |
| `SP.Mastery.AuroraCovenant.A` | Light | Aurora Covenant — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.AuroraCovenant.B` | Light | Aurora Covenant — Extended Reach | adapted | ally_count_add +1, mana_cost_pct +15, radius_pct -10 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.ConstellationWard.A` | Light | Constellation Ward — Swift Inscription | adapted | duration_pct -25, ward_interval_pct -25 | mana_cost_pct +15, windup_pct -15 |
| `SP.Mastery.ConstellationWard.B` | Light | Constellation Ward — Extended Reach | adapted | mana_cost_pct +15, ward_count_add +1, ward_share_pp -5 | cast_range_pct +10, mana_cost_pct +15 |
| `SP.Mastery.Daybreak.A` | Light | Daybreak — Swift Inscription | live | mana_cost_pct +15, windup_pct -15 |  |
| `SP.Mastery.Daybreak.B` | Light | Daybreak — Extended Reach | live | cast_range_pct +10, mana_cost_pct +15 |  |
| `SP.Mastery.SeraphicVerdict.A` | Light | Seraphic Verdict — Swift Inscription | adapted | beam_width_pct +25, mana_per_second_pct +15 | mana_per_second_pct +15, windup_pct -15 |
| `SP.Mastery.SeraphicVerdict.B` | Light | Seraphic Verdict — Long Channel | live | mana_per_second_pct +15, range_pct +10 |  |

<!-- mastery047:choices:end -->
