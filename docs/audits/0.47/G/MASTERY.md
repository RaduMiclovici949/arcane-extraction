# 0.47 G02: spell mastery choices (lane G-mastery)

Branch `feature/0.47G-mastery`. Bible source: G02 `Spell_Mastery_256_Choices.json` (128 records, 256 choices). Generator: `tools/audit/mastery047.py` writes `src/shared/Config/Mastery047.luau` and the fixture `tests/fixtures/Mastery047G.json`. Spec: `tests/Mastery047G.spec.luau`. Flag: `SpellMastery047` (default off; on in the Gameplay profile). Obligations: OB-G-01 .. OB-G-19 in `../OBLIGATIONS.md`.

Values Claude chose are marked `[DEFAULT] (0.47 autonomous design)` and listed in the last section.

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
- single-use spells;
- blocking walls;
- inert zones;
- self buffs with no heal, cleanse or retaliate.

These count only under a real threat: the caster took damage from someone else (not a fall), or hit a valid target, within `ThreatSeconds` = 8 s `[DEFAULT]`.

The result: casting into empty air, self-casting with no threat, and practice dummies earn nothing.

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

| Group | Records | Choices | Live | Blocked |
|---|---|---|---|---|
| GDE records (site trial), ordinary | 60 | 120 | 109 | 11 |
| SP records (region trial) | 66 | 132 | 90 | 42 |
| Ordinary total | 126 | 252 | **199** | **53** |
| Watch-issued (Bind, Siren Light) | 2 | 4 | 0 (not ordinary) | n/a |

**Blocked choices** (each has a reason from `resolve`, shown in the menu; spec "every ordinary choice is applied to its spell or blocked with a reason"):

| Choices | Reason | Row |
|---|---|---|
| 36 SP "Swift Inscription" choices (`windup_pct`). Spells: CinderGuard, CinderStep, Coalbrand, ScorchingRay, FurnaceBreath, SearingHalo, HoarfrostMantle, IceBridge, RimeDisk, Slipstream, Thunderclap, WindShear, CycloneWard, CelestialConductor, AetherDart, PrismSeal, UmbralScreen, DuskNeedle, FalseFootsteps, GraspingShade, SpectralExchange, BarkWard, StoneShard, MountainHeart, LanternWard, MercyTouch, Sunlance, BeaconGlyph, DawnCircle, GuidingStar, PrismaticRay, PurityWave, RestoringThread, SolarAegis, ConstellationWard, SeraphicVerdict (all `.A`). | The spell has no live wind-up (instant kind or tier 1-2). A mana increase alone would be a stand-in. | OB-G-11 |
| 6 `cast_range_pct` choices: EyeOfTheTempest.B, PrismSeal.B, SeismicFault.B, DawnCircle.B, AuroraCovenant.B, ConstellationWard.B. | The spell is self-centred and has no cast range. | OB-G-12 |
| PhoenixRebirth.A/B, RecallSigil.A/B (`mana_cost_pct`) | The spell costs no mana. | OB-G-13 |
| Overcharge.A/B (`discount_pp`) | Overcharge grants free casts; it has no discount. | OB-G-14 |
| NightEyes.A/B (`scan_radius_pct`) | Night Eyes has no scan radius. | OB-G-14 |
| Rewind.B (`heal_cap_flat`) | Rewind's heal has no cap. | OB-G-14 |
| Ignite.B (`healing_reduction_pp`) | Burn's healing reduction is a fixed status rule. | OB-G-14 |
| FireBomb.B (`warning_seconds_add`) | Fire Bomb has no warning delay. | OB-G-14 |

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
- The spell reaches `unlock.minimum_rank`. That is rank 5 (Master, 7500 XP) for every record except PhoenixRebirth and RecallSigil (OB-G-15).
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

The bible has two records with an empty school: `GDE.Mastery.Bind` and `GDE.Mastery.SirenLight`. Checked against the real spell list, these are the two Watch-issued Police spells (`source = "Issued"`). EXECUTION_STATE counts 126 ordinary + 6 utility + 2 issued.

The brief excludes them from the 252 ordinary choices. They are kept in the config as `watch = true` with their 4 choices recorded, and they are refused with the reason `Watch`. Whether the Watch gets its own mastery choices is an open question for the founder (OB-G-16).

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

## Open seams (owned rows)

| Row | Seam |
|---|---|
| OB-G-11 | 36 wind-up choices blocked (founder: give those spells a cast commitment, or replace the choice). |
| OB-G-12 | 6 cast-range choices blocked. |
| OB-G-13 | 4 no-mana choices blocked. |
| OB-G-14 | Overcharge / NightEyes / Rewind / Ignite / FireBomb gaps. |
| OB-G-15 | PhoenixRebirth / RecallSigil rank gate. |
| OB-G-16 | Watch mastery. |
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
