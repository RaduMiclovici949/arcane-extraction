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

## §1 Design and implementation (Targeting lane)
To be written by the Targeting lane. It covers architecture, the profile per spell kind and per spell, the assistance model, settings, server checks, edge cases, tests, the Studio benchmark script and the 0.5 / 0.65 handoff.
