# FA-0.48-02 Adaptive Spell Targeting & Combat Accessibility

§0 holds the founder requirement as given (2026-12-05). It takes precedence over conflicting targeting and aiming rules in the 0.48 Bible. The design and implementation notes follow from §1, written by the Targeting lane.

## §0 Founder requirement (verbatim)

> The following is an additional mandatory founder-approved requirement for Update 0.48: Adaptive Spell Targeting & Combat Accessibility. Integrate it directly into the 0.48 execution plan during WP00 reconciliation. It takes precedence over conflicting targeting and aiming specifications in the existing Bible. Reuse the existing combat architecture wherever possible. Treat adaptive targeting as a core player-experience requirement, not an optional enhancement. Implement the complete functional architecture in 0.48, preserve combat depth, and carry final visual polish into 0.5 and numerical balancing into 0.65. No additional founder approval is required for this specification.

**Objective.** Design and implement an intuitive, Hogwarts Legacy-inspired spell targeting system adapted specifically to Arcane Extraction's multiplayer extraction combat, exploration and magical puzzles. Combat must be easy to learn but difficult to master. Reduce unnecessary mechanical aiming difficulty without eliminating positioning, prediction, dodging, spell selection, counterplay or player skill.

**1. Intelligent soft targeting.** Implement contextual automatic target selection based on: camera direction; player aiming direction; target proximity; spell range; line of sight; target eligibility; selected spell; current gameplay context. Target selection must be stable and predictable, without constantly switching between nearby targets. Players must retain the ability to manually select, switch, lock and release targets. Manual aiming must remain fully supported.

**2. Contextual target highlighting.** Implement subtle, fantastical outlines around the currently selected target:
- soft red: eligible hostile combat target;
- soft blue: eligible magical puzzle piece or environmental interaction target;
- soft green: eligible friendly target for healing or support spells;
- neutral or gold: other eligible magical interactions where appropriate.

Outlines must be elegant, readable and consistent with the approved artistic direction. Do not highlight every nearby object simultaneously. Do not reveal hidden enemies, concealed players, undiscovered secrets or objects through walls. Respect Ghost, Red, Watch, squad, PvP and spell-targeting permissions. Include accessible alternatives for players with color-vision deficiencies.

**3. Spell-aware hotbar targeting.** Selecting a spell in the hotbar must automatically adapt the targeting system to that spell's actual mechanics. Examples:
- Offensive projectile spells prioritize eligible hostile targets.
- Healing spells prioritize eligible friendly targets.
- Utility spells prioritize compatible environmental objects.
- Puzzle spells prioritize valid puzzle components.
- Self-cast spells require no external target.
- Directional spells retain directional control.
- Ground-targeted spells provide an area-placement preview.

Changing the selected spell must immediately update target eligibility and relevant visual feedback. Selecting a spell must not automatically cast it.

**4. Intelligent AoE placement.** When an eligible area-of-effect spell is selected and a valid target exists, automatically center the initial placement preview on that target. The player must be able to:
- cast using the suggested placement;
- manually reposition the impact area;
- lead moving enemies;
- place the spell between multiple enemies;
- target environmental locations without selecting an enemy;
- cancel placement.

The target-centered preview may follow the target before the cast is committed. Once committed, the impact location must follow the spell's actual approved behavior. Ordinary delayed AoE attacks must not continuously track enemies after casting. Homing, attached or tracking effects are permitted only when they are intentional properties of the individual spell. Preserve all telegraphs, casting times, dodge windows, interruption rules and environmental constraints.

**5. Combat skill and counterplay.** Target assistance must not become guaranteed damage. Preserve: projectile travel time; enemy movement and evasion; directional dodging; invulnerability frames; defensive spells and wards; line-of-sight counterplay; casting interruptions; positional advantages; mana management; spell combinations; manual predictive aiming. Skilled players should benefit from anticipating movement, deliberately choosing impact locations and exploiting openings. Do not turn PvP into a stationary exchange of automatically connecting spells.

**6. PvE, PvP and platform adaptation.** Prototype different assistance strengths for: PC mouse and keyboard; mobile touch controls; PvE combat; competitive PvP; friendly support magic; environmental magic and puzzles. PvE may support more generous targeting assistance than PvP. Mobile players must receive sufficient assistance to compete comfortably without receiving an excessive advantage. Include adjustable targeting assistance settings and a fully manual option. Determine final assistance strength through comparative playtesting rather than arbitrary assumptions.

**7. Existing spell catalogue reconciliation.** Audit every existing combat, support and utility spell. Assign each spell an appropriate targeting profile based on its approved mechanics. Do not implement one universal targeting behavior across the entire spell catalogue. Preserve spell identity, school parity, mastery effects, specialization synergies and existing combat rules. Use reusable targeting components rather than creating unnecessary per-spell implementations.

**8. Security and technical implementation.** All authoritative spell validation, range checks, damage, target eligibility and hit resolution must remain server-controlled. Client targeting assistance must never grant unauthorized hits, reveal protected entities or bypass gameplay restrictions. Handle target death, obstruction, disconnects, movement outside range, invalid targets, target switching and simultaneous combat interactions. Integrate with the existing combat architecture rather than replacing functional systems unnecessarily.

**9. Playtesting and acceptance.** Compare the existing manual aiming system against the proposed assisted targeting system. Evaluate: new-player accessibility; combat enjoyment; target selection accuracy; PvE difficulty; PvP skill expression; AoE counterplay; PC/mobile fairness; squad combat; magical puzzle readability; accidental casts and incorrect targeting; whether assistance makes combat excessively easy. Test novice, casual and experienced players. Preserve the intended extraction risk and combat intensity. If assistance trivializes encounters, adjust correction strength, targeting rules or spell-specific assistance rather than removing meaningful combat depth. Use the mandatory implementation, integration, runtime verification and independent acceptance lifecycle. Final numerical tuning belongs to 0.65, but the complete functional architecture belongs to 0.48. Do not begin implementation during the current 0.47 execution.

## §1 What was built (Targeting lane, branch `feature/0.48-targeting`)
Everything is behind `Targeting048` (off in Release = the 0.47 game; on in the Gameplay profile). No new remote, no save change, no new spell / flag.

| Piece | File | Role |
|---|---|---|
| Profiles + strengths (data) | `src/shared/Config/Targeting.luau` | 6 profiles, rules by kind / centre / mode / override, device x context strengths, PvP cap, selection and placement tuning, colours, glyph shapes |
| Rules (pure) | `src/shared/Util/TargetSelect.luau` | `resolve`, `eligible`, `hostilePlayer` / `hostileNpc`, `strength` / `aimCone` / `modeOf` / `contextOf`, `score` / `step` / `lock` / `lockOn` / `switch` / `release` / `validity`, `bend`, `newPlacement` / `place` / `clamp` / `commit` / `cancel`, `colorFor` / `glyphFor` |
| Client | `src/client/Controllers/Common/TargetingController.luau` | candidates (visible, LOS), selection, one Highlight + glyph, ground preview, inputs, sensitivity |
| Aim + cast input | `InputController.luau` | `GetRawAimPoint` / `GetAimScreenPoint`; flag on: `GetAimPoint` = `TargetingController:Assist(raw)`, area spells press = place / release = commit, `SelectSlot`, no cast while furniture placement is open |
| 0.3 touch assist | `src/client/Util/AimAssist.luau` | folded in: flag off = 0.3 snap (unchanged); flag on = `pickIndex` for tap-to-lock only |
| Cast states (pure) | `src/shared/Util/CastState.luau` + `SpellController:GetSlotFacts` + `HudController` | Casting / Cooldown / Low mana / Stopped / Not now on each slot; slots are tappable (select, never cast) |
| Settings | `Config/Settings` (block `-- 0.48 Targeting`), `SettingsRules.active`, `MenuTabs`, `SettingsService` | 8 flagged prefs; while the flag is off a flagged pref is hidden, can't be saved and never blocks a key |
| Facts for the client | `Util/TrainingDummy` (`TrainingDummy`), `Spells/Summon` (`DecoyOf`), `DuelService` (`DuelMatch` / `DuelSide`) | inert attributes, written only while the flag is on |
| Text | `Config/Strings048/Targeting.luau` | touch buttons, slot states |
| Tests | `tests/Targeting048.spec.luau` (32) | every section below |

## §2 Catalogue reconciliation (FA-0.48-02 §7)
`TargetSelect.resolve` picks the first matching rule: explicit override → ally mechanics (`allyTarget`, healing beam) → `ByMode["Kind.mode"]` → `ByCenter[kind][center]` → `ByKind[kind]`. A kind / mode without a rule returns nil (no universal default); the spec proves all 134 ids in `Config/Spells` resolve, every rule row names a real kind.mode / spell, and all six profiles are used.

| Profile | Spells | Rule source |
|---|---|---|
| Hostile (soft red) | 43: every Projectile / Status / damaging Beam (Fireball, Hex, Silence, Ember Spray, Mana Siphon ...), Police Bind (Watch rules: Red players at or below its health threshold) | Kind, Mode |
| Friendly (soft green) | 4: Regrowth, Mercy Touch, Solar Aegis (`allyTarget`), Restoring Thread (healing beam) | Ally |
| Environment (soft blue) | 10: 6 fixture spells (own fixture kind only), Knock (locked doors), Telekinesis (containers), Ice Bridge / Rootbridge (own crossing kind) | Mode |
| Ground, follows a target | 22: every Area / Zone centred on the aim (Meteor, Storm Call, Blizzard, Gravity Well ...) | Center |
| Ground only | 9: 5 walls, Mimic Trap, False Footsteps, Beacon Glyph (never pre-reveals glyphs), Mist Veil | Override |
| Self (no target) | 39: shields, self buffs, caster-centred Area / Zone, Dispel, Siren, Rewind, Recall, Phoenix | Kind, Center, Mode |
| Direction (keeps your aim) | 7: dashes, Blink, Shadow Step, Phase Door, Illusion, Owl | Kind, Mode |

Homing spells (Arcane Missile, Arcane Barrage) keep their own server-side homing (`resolved.tracks`); assistance adds nothing after the cast. Mastery choices keep working: the client resolves the base spell; ranges are re-checked by the server.

## §3 Assistance model (FA-0.48-02 §1 §5 §6, ED-0.48-11)
- Soft target = lowest score among eligible, visible candidates in range inside the acquire cone: `angle/acquire x 0.7 + distance/range x 0.3`.
- The aim point is bent only toward the target's **current** position (`TargetSelect.bend`), inside a cone, by a share of the gap. There is no lead prediction, so travel time, strafing, dodges, i-frames, wards, LOS and interrupts all still decide the hit. The share is < 1 in PvP.
- Ground spells never bend the aim. The preview may sit on the target until commit; after commit the point is frozen (`commit`), and only spells that home by design track.

| [DEFAULT] cone / bend / acquire (deg, share) | PvE | PvP (capped) | Support | Puzzle |
|---|---|---|---|---|
| Mouse | 6 / 0.6 / 12 | 3 / 0.3 / 8 | 8 / 0.8 / 14 | 10 / 1 / 16 |
| Touch | 14 / 1 / 22 | 7 / 0.5 / 14 | 16 / 1 / 24 | 18 / 1 / 26 |
| Gamepad | 12 / 0.9 / 20 | 6 / 0.45 / 12 | 14 / 1 / 22 | 16 / 1 / 24 |

- PvP cap (any device / setting): cone 7, bend 0.5, acquire 14. Lock cone (a locked target): Mouse 20, Touch 30, Gamepad 26, never above the PvP cap in PvP.
- Modes: **Assisted** (default everywhere), **Lock-on** (no soft target; lock by key / tap), **Manual** (no selection, no bending, no highlight; ground preview at the raw aim). On touch, the old 0.3 `AimAssist = false` still means Manual.
- The strength setting (0..1) scales the bend share.

## §4 Selection, look, placement, inputs
- **Stability:** a new soft target needs `switchMargin` 0.15 better and the current one held for `minDwell` 0.35 s. A locked target is never replaced by the soft logic.
- **Invalidation:** gone (despawn / disconnect), dead / concealed / ineligible, range x 1.15, out of sight longer than 0.5 s (soft) / 1.2 s (locked). Changing spell re-resolves the profile: a target the new spell can't use is dropped; a lock that stays eligible stays.
- **Candidates:** only what the client can see. Players: hostility from replicated `RunState`, squad members and duel sides. NPCs: `LegalHunt`, `Guard` tag, `TrainingDummy`. Decoys are offered exactly like their caster. Allies come from `SquadMembers`. Puzzles: `MagicFixture` (own kind, not solved; private ones only while Red), Building `Door` (locked only), `Container`, `SpellCrossing` (own kind). Never offered: `Invisible` / `Glamour` status, `Hidden` / `HiddenUntilSolved`, transparent parts, glyph anchors, treasure clues, townsfolk, a Ghost (that would be a crime). LOS is a camera raycast, so smoke clouds (SpellVision) and walls block it. Highlights are `Occluded` and the glyph is not `AlwaysOnTop`.
- **Look:** one Highlight. Soft red / green / blue / gold, or `palette.Bad / Good / Ghost / Rarity.Mythical` under a colour-blind setting. Shape glyphs: diamond hostile, cross friendly, square environment, ring other; an outer ring means locked. Both toggles are in Accessibility.
- **AoE:** the preview shows while an area spell is selected. Press = place: it centres on the target while your aim stays within max(4, radius x 0.75) studs, and aiming further away (to lead, to place between targets or on the ground) frees it for that placement. Release = commit and cast at the frozen point (clamped exactly like `Context.clampRange`). Cancel: right mouse, the lock key, the touch Cancel button, gamepad Select, changing spell, or the window losing focus.
- **Inputs:** PC: lock / release `T`, switch `R`, middle mouse lock. Gamepad: L2 lock, R3 switch, Select cancel. Touch: tap a target to lock it (a tap never casts), plus TouchActions Lock / Next / Cancel buttons, shown only when the spell has targets / a placement is open. The hotbar slots are tappable (select only).

## §5 Server, security, edge cases (FA-0.48-02 §8)
- **No target hint was added:** every targeted mechanic already resolves from the aim point on the server: `Context.allyTarget` spherecast, fixture / Knock / Telekinesis `aimHit`, homing `pickTarget`, Area `clampRange` + ground. Assistance only changes the point the player would otherwise have aimed at. `RequestCast(slot, aimPoint, seq)` and `SpellService.onRequestCast` are unchanged (the spec pins both), so validation, range, damage, eligibility and hits stay server-side.
- **Edge cases:** death / despawn / disconnect (gone), obstruction (sight grace), out of range (margin), ineligible after a state change (Red → arrested, squad join), target switching (explicit switch locks), local death (released), focus loss (placement cancelled), simultaneous casts (the server orders them; the client holds no hit state).

## §6 Requirement map
| Id | Status | Evidence |
|---|---|---|
| FA-0.48-02.1 soft targeting | IMPLEMENTED | TargetSelect.step / lock / switch / release; spec "stable selection" |
| FA-0.48-02.2 highlighting | IMPLEMENTED | TargetingController showTarget; spec "highlight look", "never through walls" |
| FA-0.48-02.3 spell-aware hotbar | IMPLEMENTED | refreshSpell on slot / Loadout; spec "profiles follow mechanics", "selecting never casts" |
| FA-0.48-02.4 AoE placement | IMPLEMENTED | TargetSelect.place / commit / cancel, InputController press-release; spec "area placement" |
| FA-0.48-02.5 skill / counterplay | IMPLEMENTED | bend without lead, PvP cap; spec "aim bends"; play feel EXTERNAL (§9) |
| FA-0.48-02.6 strengths | IMPLEMENTED | Config/Targeting.Strengths, settings; tuning 0.65 |
| FA-0.48-02.7 catalogue | IMPLEMENTED | spec "every spell has a deliberate profile" |
| FA-0.48-02.8 security | IMPLEMENTED | §5; spec "security and flag-off parity" |
| FA-0.48-02.9 playtest comparison | EXTERNAL | §7 script; novice / casual / expert human sessions |
| PX06-01 / 02 / 03 / 04 / 05 / 06 / 09 / 16 | IMPLEMENTED | see `status/WP09.json` |
| PX06-07 / 08 / 19 | IMPLEMENTED (functional) + EXTERNAL comfort | `status/WP09.json` |
| PX06-10 | EXTERNAL | device parity needs real devices (0.6) and 0.65 data |

## §7 Studio benchmark script (parent session; manual vs assisted)
Setup: Workspace `FeatureProfile = "Gameplay"` (Targeting048 on). For the flag-off parity run, also set `Feature_Targeting048 = false`. Switch modes through the real remote from a Client `execute_luau`: `Net.get("RequestSetPref"):FireServer("TargetMode", "Manual" | "Assisted" | "LockOn")`. Force spells with `ServerStorage.DebugSetLoadout:Fire(player, {ids})`. Record each case for Manual and Assisted: hits / casts (server `SpellEnded` hit flag), time to first hit, wrong-target casts, and any accidental casts.
1. **PvE dummy (Tavern):** loadout Fireball, Frost Bolt. Stand 30 studs from the training dummy and aim 4 deg off it. Expected: Assisted gives a red highlight + diamond, and the cast lands; Manual gives no highlight, and the cast misses unless aimed. Then walk behind a wall: the highlight drops after 0.5 s, and the dummy is never highlighted through the wall.
2. **PvE enemy (Map, `PlaceKind = "Map"`, `MapId = "Map1"`):** go near a LegalHunt camp enemy and a building guard. Assisted as a Ghost: only the camp enemy is offered. As Red (break in): the guard too. Townsfolk are never offered. Strafing enemy: Frost Bolt still misses without leading it.
3. **PvP duel (Tavern, two clients):** `RequestDuel`, then each client casts Fireball while strafing. Expected: PvP cap (bend <= 0.5, cone <= 7), a highlight only on the opponent, a squadmate never, and a hit rate clearly below the PvE case. In a map: Red vs Red is offered, Ghost is never, and a Vanish / Glamour target is never offered.
4. **Squad heal:** two clients in one squad, loadout Regrowth / Mercy Touch. Expected: green highlight + cross on the squadmate, the heal lands on them (server `allyTarget`), and an enemy is never green.
5. **Fixture puzzle:** loadout Lift Fixture / Kindle Lantern near a `MagicFixture`. Expected: blue + square on the right kind only (not a solved one, not a wrong-kind one); `FixtureService` accepts.
6. **AoE on a moving target:** loadout Meteor / Blizzard against a walking enemy. Expected: the preview follows while the aim is near the enemy; aiming ahead frees it (lead); release casts at the frozen point; the impact stays put (the enemy can walk out during the marker delay); right-click / Cancel = no cast, no cooldown.
7. **Touch (Device Simulator, iPhone):** repeat 1, 4 and 6. Tap the dummy to lock it (the Free button appears). Next cycles targets. Cancel shows only while placing. Camera drag never casts. Compare the touch hit rate with the mouse (touch cone wider, still PvP-capped).
8. **Colour-blind glyph:** set `Colorblind = Deuteranopia`, then Tritanopia. Expected: palette colours, and the diamond / cross / square / ring shapes still tell the kinds apart. Turn `TargetGlyphs` off, then `TargetHighlight` off: each layer disappears on its own.
9. **Cast states and sensitivity:** drain mana (Low mana), wind up Meteor and get hit (Stopped), fly a broom (Not now). `CameraSensitivity` 0.5 vs 1.5 changes mouse look; `AimSensitivity` applies only while holding a beam or placing.
10. **Flag-off parity:** `Feature_Targeting048 = false`: no highlight, preview, buttons or new settings; a touch cast snaps as in 0.47; area spells cast on press.

## §8 Handoff, seams and [DEFAULT]s
- **[DEFAULT] (0.48 autonomous design):** every number in `Config/Targeting` (strengths, PvP cap, lock cones, margin / dwell / grace, tap radius, placement break), the 12 LOS checks per scan, `CastState.InterruptShow` 1.2 s, the setting defaults (Assisted, strength 1, `T` / `R`, sensitivities 1).
- **0.5 art:** final highlight / glyph / preview art (soft outlines and Frame shapes are placeholders), AoE preview shapes for patterned strikes (rings and sectors show as a disc today).
- **0.6 devices:** real phones / tablets for tap radius, button reach and touch sensitivity (`MouseDeltaSensitivity` is mouse look only).
- **0.65 balance:** every strength number, from the §7 comparative data (novice / casual / experienced players) and the PvP hit-rate gap.
- **Bible adaptation:** FA-0.48-02 overrides PX06-02..04 / PX06-09 / PX03-003 where they conflict. "Strong mobile assistance" is kept as the touch column, but capped in PvP. No auto-dodge, auto-cast or rotation help (§24). Camera shake: no camera shake exists in the runtime (searched), so there is nothing to scale yet. ReducedMotion is honoured because assistance never moves the camera. Any future shake must read ReducedMotion (Access / Feedback lanes).
- **Unflagged changes:** `SettingsRules` live-first key ordering plus `MenuTabs` filtering. With every flag off the outcome is identical, because the old keys sort before the new ones. `AimAssist.pick` is now built on `pickIndex` (same result, existing test kept).
- **Open seams:** the Access lane (WP09) owns `Settings.Layout` and touch layout editing; the Lock / Next / Cancel TouchActions buttons join the shared bar. The Feedback lane owns cast VFX (`SpellFxController` not touched). Gamepad aim still uses the mouse position (0.6 controller foundation).
