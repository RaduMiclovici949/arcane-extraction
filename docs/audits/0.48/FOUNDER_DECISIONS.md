# 0.48 founder decisions (FA-0.48-*) and executive decisions (ED-0.48-*)

FA rows quote what the founder decided. ED rows are decisions Claude made with the executive creative and implementation authority granted by FA-0.48-01. Each ED row is reversible by the founder, and each lists the evidence that would change it.

## Founder decisions

### FA-0.48-01: 0.48 authorized (2026-12-05)
"Begin Arcane Extraction Update 0.48 using the attached Executive Final Master Bible." The founder message:
- authorizes 0.48 on the accepted `v0.47` checkpoint (`main` = `07373bf`);
- asks for WP00 reconciliation against the actual 0.47 implementation, then development straight away;
- names the inherited player-experience issues to resolve: Grimoire completion, replacement tome pricing and the outstanding onboarding decisions;
- grants "full executive creative and implementation authority", including fixing player-experience problems the Bible does not list;
- approves parallel agents, isolated worktrees, targeted tests and the optimized Lune workflow, and asks for no redundant audits, no unnecessary full-suite runs and no repeated approval requests;
- requires that all approved gameplay, version boundaries and deferred validation obligations stay as they are, and that 0.47 is not reopened;
- asks Claude to work autonomously through implementation, integration and the final acceptance report, escalating only significant design decisions or genuine blockers.

Bible: `Arcane_Extraction_048_Master_Bible_EXECUTIVE_FINAL` (2026-12-03), archived at `<shared>/reference-archives/bible048/`. The entry gate `PX-G0` is met: the accepted integrated 0.47 SHA, the closure report `docs/UPDATE_0.47.md` and this authorization. Parallel Claude sub-agents are Claude Code, not a second coding agent: the Bible's "no other coding agent" rule targets an external agent such as Codex.

### FA-0.48-02: Adaptive Spell Targeting & Combat Accessibility (2026-12-05, mandatory)
Founder text, summarized; the full text is kept in `TARGETING.md` §0. It is integrated into WP00 and **takes precedence over conflicting targeting and aiming rules in the Bible** (PX06-02..04, PX06-09, PX03-003). It is a core player-experience requirement. The complete functional architecture is due in 0.48, final visual polish in 0.5 and numerical tuning in 0.65. No further founder approval is needed.
1. Intelligent soft targeting chooses from camera direction, aim direction, proximity, spell range, line of sight, eligibility, the selected spell and the context. It is stable, with no flicker between nearby targets. Players can select, switch, lock and release targets manually, and manual aiming stays fully supported.
2. Contextual highlight of the selected target only:
   - soft red: hostile;
   - soft blue: puzzle or environment;
   - soft green: friendly support;
   - gold or neutral: other magic.
   It never reveals hidden enemies, concealed players, undiscovered secrets or objects through walls. It respects Ghost / Red / Watch / squad / PvP permissions, and it has a colour-independent alternative.
3. Spell-aware hotbar. Selecting a spell retargets to that spell's real mechanics:
   - hostile projectile;
   - friendly heal;
   - utility or puzzle object;
   - self (no target);
   - directional (keeps direction);
   - ground (placement preview).
   Selecting never casts.
4. AoE placement. The preview is centred on the valid target and may follow it until the cast is committed. The player can move it by hand, lead a target, place between enemies, place on the environment or cancel. Once committed it follows the spell's real behaviour: no tracking unless the spell itself tracks. Telegraphs, cast times, dodge windows and interruptions stay as they are.
5. Skill and counterplay stay: travel time, evasion, dodges and i-frames, wards, line of sight, interrupts, positioning, mana, combos and predictive aim. Assistance never guarantees damage, and PvP must not become a stationary exchange.
6. Assistance strength depends on context: PC, touch, PvE, PvP, support and puzzle. PvE may be more generous than PvP. Settings are adjustable and include a fully manual option. Final strength comes from comparative playtesting (0.65).
7. Catalogue reconciliation: every combat, support and utility spell gets a targeting profile from its approved mechanics, built from reusable components. There is no universal behaviour and no per-spell code.
8. Security: the server stays authoritative for validation, range, damage, eligibility and hits. The client never gains unauthorized hits or reveals protected entities. Edge cases to handle: death, obstruction, disconnect, out of range, invalid target, switching and simultaneous interactions.
9. Playtest comparison of manual vs assisted aiming across the evaluation list, with novice, casual and experienced players, through the full implementation → integration → runtime → independent acceptance lifecycle.

## Executive decisions (inherited items named by FA-0.48-01)

| id | item | decision | WP / lane | reversal evidence |
|---|---|---|---|---|
| ED-0.48-01 | OB-H-168 Grimoire completion in Release | **The Grimoire counts only live content.** An entry whose every acquisition source is gated off under the current flags is neither listed nor counted. Chapter percentages and the 25/50/75/100 % milestones use the live denominator. Rewards already claimed stay (receipts). When a flag turns on, its entries join the denominator. A milestone already paid is never paid again, and an unpaid one is judged on the new denominator. | WP03 (Discovery lane) | Founder prefers fixed denominators. |
| ED-0.48-02 | OB-H-104 learned spell sold at full shop price | **Buying a spell you already know from any shop is a replacement copy.** The shop row is labelled "Known · replacement copy" and charges the same quote as the Spellbook replacement (`RequestReplacementTome`), through the same server quote, so the two can never differ. The first-learning price is unchanged. | WP06 (Loot lane) | Founder wants full price kept. |
| ED-0.48-03 | OB-H-16 protected Hollowmere opening | **Build it** as the Bible's WP01 specifies (FE01–FE09): H.D02 Town Hall forecourt, Oak Wand, H.E2 Holt's Training Sentry with the pennant tell, the lit salvage recess with the physical Flood Bell, "Carried · bring to the arch", the full 8 s Town Hall Arch channel, and the muted-mode equivalents. It consumes none of the five protected admissions (decision 507). Final art and audio are 0.5. | WP01 (Prologue lane) | - |
| ED-0.48-04 | OB-H-17 mark the intro bell instance | Item instance field `o = "intro"` (optional string, origin tag). It is shown on the item card as "First expedition keepsake". Save v34 records the field. Older bells come from the receipt: the first `H.I1` owned when `tutorial:FloodBell` is present is not retro-tagged (no guessing). | WP01 | - |
| ED-0.48-05 | OB-H-18 keepsake catch-up | **Yes, opt-in.** A profile with no `tutorial:FloodBell` receipt whose tutorial was finished or skipped can claim the keepsake once from the Tavern counter. It uses the same receipt, so a profile gets at most one bell. Nothing is pushed: the offer appears in the Adventure Guide alternatives / recap, never as a modal. | WP01 + WP11 | - |
| ED-0.48-06 | OB-H-19 enhanced-wand trial | **Build** a same-target practice trial at the training dummy: a temporary non-saleable Oak Wand and Oak Wand +1 loaner pair, real damage numbers from the server's combat math against the dummy, and a readout comparing the two. Loaners are removed when you leave the lane or the session; zero economy. | WP01 | - |
| ED-0.48-07 | OB-H-20 Ward lesson + Path recommendation | **Build both as optional tutorial steps.** The Ward lesson grants the bound introductory Arcane Ward through the existing free claim rules, then a harmless pulse is caught by the shield. A Path recommendation card follows the existing IdentityService facts and one free override. Neither blocks the tutorial ("Got it" countdown like the 0.47 steps). | WP01 | - |
| ED-0.48-08 | OB-H-21 tutorial replay | **Build lesson replay** (PX02-07) from the Grimoire "Lessons" section and the training corner. Each lesson runs with loaner props and pays nothing: no receipts, no items, no XP. Entry inventory is restored, and leaving cancels the lesson. | WP01 + WP03 | - |
| ED-0.48-09 | OB-H-35 co-op puzzles | **Still no new puzzle content**, as the Bible's executive rebase requires (GDE-M03; "do not replace games with a new feature"). PX07-17 applies to existing fixture puzzles and cooperative quests: role cues without voice, plus solo alternatives. | WP10 | Founder supplies authored co-op puzzles. |
| ED-0.48-10 | Release profile for 0.48 systems | Every 0.48 system ships behind its own flag: `default = false` in Release, on in the Gameplay profile. This is the 0.47 precedent: Release stays the 0.46 game until runtime gates pass. Pure presentation fixes to existing screens may apply in both profiles when they change no rule. | all | Founder chooses to enable 0.48 in Release. |
| ED-0.48-11 | Targeting defaults | `[DEFAULT]` strengths, to be tuned in 0.65 by the comparative playtest: Assisted is the default mode on every device. The PvP cap is lower than PvE. Touch gets a wider acquisition cone than mouse. Manual mode turns all assistance off. Values live in `Config/Targeting`. | Targeting lane | 0.65 playtest data. |

## Founder review answers

### FA-0.48-03 (2026-12-05)
The founder's answers to `docs/UPDATE_0.48.md` §5:
1. **Release flags:** every 0.48 flag stays disabled in Release (ED-0.48-10 confirmed).
2. **ED-0.48-01 and ED-0.48-02 approved in both profiles:** the Grimoire live denominator and the replacement tome quote stay unflagged.
3. **All three exclusions approved:** PX03-028, PX03-067 and PX04-07. The hub flight-practice space stays a 0.5 candidate (`HANDOFFS.md`).
4. **Lineage greetings:** replace the eight generic greetings with NPC-specific personalities and contextual reactions. Done in `tools/audit/world048.py`: each reviewed NPC has its own Family / Match / Cross lines, chosen by whether a Path is chosen and whether its element matches the lineage family; tested in `tests/World048`.
5. **Studio benchmarks:** restart Rojo after a memory check and run the 13 benchmarks. Priority order: protected opening, adaptive targeting, Adventure Guide, unified UI, loot reveals, accessibility.
6. **Defects:** correct genuine implementation defects only. No scope expansion and no extra optional audit phases.
7. **Acceptance report:** present the founder acceptance report before merging into `main` and tagging `v0.48`.

### FA-0.48-04: final founder acceptance (2026-12-05)
"The revised 0.48 implementation at checkpoint `b943949` is founder-approved, subject to the following final corrections and decisions." Do not reopen the reassessment or add unrelated functionality.

**Decisions:**
1. **OQ-ENTRY-01, initial lineage awakening: approved** for private-alpha testing, and may be reconsidered on actual balance evidence. Odds: Common 10 %, Uncommon 20 %, Rare 30 %, Epic 23 %, Legendary 12 %, Mythical 4 %, Divine 1 %. Kept as they were: the genuinely free initial awakening, the exact per-outcome disclosure, authoritative persistence before reveal, and protection against repeated free rolls. In `Config/Identity.InitialRollOdds` (unchanged values; the `[DEFAULT]` marker is removed).
2. **OQ-ENTRY-02, lineage storage: approved.**
   - 3 starting lineage slots (1 active + 2 Essence Archive).
   - 99 Robux per additional **permanent** slot.
   - Maximum capacity raised so a player can own every unique lineage: 49 lineage slots in all (`Config/Identity.ArchiveMax` 12 → 48; `Config/Products` `ArchiveSlot` cap 10 → 46, so 3 + 46 = 49).
   - Purchased capacity survives Ascension: `Entitlements` is not an Ascension reset group (`tests/FinalAcceptance048`).
   - No silent destruction or replacement of owned lineages; pending claims and ownership rules unchanged.
   - Real Robux transactions stay disabled (`Monetization` off in every profile; mock purchases only).

**Final functional corrections:**
- **Menu input isolation:** clicking, selecting, inspecting or managing spells in the inventory, the Spellbook or any other interface never casts.
- **Tavern spellcasting:** the Tavern interior is a non-casting social space.
  - Casting there is refused by authoritative server validation, with no mana or cooldown spent.
  - The Tavern keeper gives brief feedback ("Take your magic outside, wizard."), without dialogue spam.
  - The outdoor-practice boundary is established; if no exterior practice area exists, its functional construction goes to 0.49 and its environment to 0.5.
  - Protected tutorial and training interactions are preserved.

**Version boundaries:**
- **0.5 keeps full creative authority** over:
  - interface layout and navigation;
  - contextual presentation and text reduction;
  - HUD composition;
  - inventory and equipment presentation, including where the expedition bag sits;
  - main menu, character selection and awakening cinematics;
  - school demonstrations;
  - character models, animations, environments, effects and audio;
  - replacing artificial ambient magic with believable environmental behaviour;
  - removing placeholder labels, development descriptions and unneeded floating text.
- **0.6:** multiple independent character saves.

**Outstanding validation** (recorded, not claimed): see `OUTSTANDING_VALIDATION.md`.

**Closure:** if the final corrections pass with no critical regression, Claude is authorized to commit and push the final integration checkpoint, merge `integration/update-0.48` into `main`, tag `v0.48`, and push `main` and the tag. "This constitutes explicit founder acceptance of 0.48 under the conditions above." Not authorized: public publishing, real purchases, starting 0.49.

Implementation and evidence: `docs/UPDATE_0.48.md` §B, `runtime/B16_final_acceptance.md`.

## Escalations
None open. The founder is asked only about material scope, core-system removal, identity change or new monetization categories (FA-0.48-01).

## Open questions (founder amendment, Entry lane): both answered by FA-0.48-04
| Id | Question | Default in the build | Where |
|---|---|---|---|
| OQ-ENTRY-01 | **Initial-roll probabilities: pending founder approval.** The free initial roll of the Lineage Awakening Chamber can produce every rarity, Divine included. No approved table exists. | `[DEFAULT]` = the existing premium-roll distribution: Common 10 %, Uncommon 20 %, Rare 30 %, Epic 23 %, Legendary 12 %, Mythical 4 %, Divine 1 % per rarity; each lineage = its rarity's share / 7 (Divine lineage 1 in 700). Shown exactly in the chamber. **Answered (FA-0.48-04 §1): approved for private alpha.** | `Config/Identity.InitialRollOdds`, `docs/audits/0.48/ENTRY.md` |
| OQ-ENTRY-02 | **Lineage storage expansion price: pending founder approval.** A new character has 3 lineage slots (active + 2 Essence Archive slots). More capacity is the existing mock product. | The existing mock `ArchiveSlot` entitlement, display price 99 (cap 10); real Robux stays disabled. **Answered (FA-0.48-04 §2): 99 per permanent slot, 49 lineage slots at most, kept through Ascension.** | `Config/Products`, `docs/audits/0.48/ENTRY.md` |
