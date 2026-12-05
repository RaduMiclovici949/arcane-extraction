# 0.48 Playtest kit (WP12: PX01-30, PX08-11..40)

This kit is for the **external / human** side of 0.48 verification. It is not a game feature: the game has no survey, interview, rating or questionnaire system, and none may be added (Bible §29, §32, §33). Everything here happens outside the game, run by a facilitator. In-game measurement is `ANALYTICS.md` (ExperienceAnalyticsService); the two are read together but never merged into one score.

Status rule: every row backed only by this kit is **EXTERNAL** until a real session is run and recorded in `docs/audits/0.48/runtime/` (or by external QA in 0.6). Nothing in this file is a measured result.

## 1. Session setup (every protocol)
- **Build:** record the exact commit, place / universe, feature profile (`Gameplay`), device, OS, input (mouse / touch / gamepad), network (normal / slow) and the date.
- **Profile:** a fresh mock profile for first-time tests (Studio mock saves never persist); for returning tests, a prepared profile and `ServerStorage.DebugReturnAway:Fire(player, seconds)` in Studio, or a real absence on a test account.
- **Roles:** one facilitator who does not help, one note-taker (can be the same person for solo founder runs). The facilitator never explains how to play unless safety requires it; any help is recorded as an assistance event with its reason.
- **Record sheet (one row per task)** (§33 observation fields): anonymous test code (`T-048-NN`, no names), persona scenario, device category, build, task, actual start / end (clock times), independent success (yes / with help / no), hesitations (count + where), assistance (what, why), stopping reason, notable moment, voluntary alternative chosen, severity (S1 blocker .. S4 cosmetic), fix, retest result.
- **Studio cross-check (optional):** set Workspace `AnalyticsDebug048 = true` to see the events the session produced in Output; compare them with the sheet. The attribute never sends anything.

## 2. Unassisted first-time protocol (PX08-31, PX01-30)
1. Consent / assent done (§9). Say only: "Play as you would at home. Think aloud if you like. I can't help with the game, but you can stop any time."
2. Start at the join screen. Observe silently up to the first independently chosen activity after the opening, or 20 minutes.
3. Do not point, hint or answer "what do I do?". Reply: "What would you try?" Help is allowed only for safety or a hard technical block (record it).
4. Time-stamp: control, first move, first accepted cast, first hit, sentry victory, bell taken, gate start, bell banked, first own choice in the hub, first expedition start, first extraction.
5. Debrief (§7) after play, away from the screen.
6. Targets to compare against (Bible §32, provisional): first spell around 30 s, first satisfying moment 45 s, first reward 135 s, extraction 3-5 min, first upgrade opportunity around 5 min. Comprehension: 90 % can state core loop / next goal / loss / recovery; 95 % tell secured from at-risk items. A small group gives a description, never a rate (§11).

## 3. Mobile protocol (PX08-35, PX01-30)
- Physical phone first (0.6 owns the device matrix); Studio Device Simulator only as a rehearsal, recorded as such.
- Same tasks as §2, touch only. Extra observations: thumb reach, accidental casts, camera drag vs cast conflicts, text size, whether the hotbar / Cast / Swap / Lock buttons are found unaided.
- Large-text / accessibility variant: Settings text scale up, reduced motion on, colour-blind palette on (`Colorblind`), captions on. Note anything unreadable or clipped.
- Slow-connection variant: Studio Network Simulator (`rbx-network-simulator`, parent session) or a throttled real network; note loading, rubber-banding and pending / settled messages.

## 4. Younger-player protocol (safeguarded) (PX08-23, PX08-34, PX01-30)
- Only with a parent / guardian present or nearby and their written consent, plus the child's spoken assent in plain words. Either may stop the session at any time, with no explanation needed.
- Sessions of 15-20 minutes at most. No recording of face or voice. Screen capture only with guardian consent, and deleted after notes are written.
- Questions in short, concrete words, read aloud. A picture card scale replaces numbers (§6, "Smileyometer"). Never ask a child to rate another child's play.
- No personal data beyond an age band (for example 8-10, 11-13). No school, location, username or contact details.
- Platform rules: Roblox Terms and community standards apply. No contact outside the session. The game's own store stays closed in onboarding (MON.10), so no purchase can come up.

## 5. Persona scenarios (PX08-33; `Registers/Persona_journeys_12.csv`)
Each scenario is a manual test sheet. Run it with a participant who matches the persona where possible. One participant may cover two scenarios to lower the burden, but each scenario needs its own record. Pass = the acceptance line is observed without help. Record the actual start, pauses, failures, the alternative they chose on their own, what they recalled afterwards and why they stopped.

| id | persona | setup | tasks (observe, don't instruct) | pass when | watch for |
|---|---|---|---|---|---|
| P01 | Younger novice RPG | fresh profile, §4 safeguards | cast, laugh at the sentry, take the bell, reach the arch, enter the hub | explains cast / loot / extract and picks a next activity unaided | term overload, an unexplained loss |
| P02 | Casual mobile | fresh profile, phone | take a short guide activity, secure the reward, leave | finishes one meaningful touch-only activity and stops safely | touch conflicts, preparation delay |
| P03 | Experienced Roblox action | fresh profile, PC | skip optional hints, duel the dummy, find a synergy, upgrade | reads a telegraph and chooses a fitting training / upgrade | slow forced tutorial, unreadable hits |
| P04 | Hardcore extraction | mid profile | prepare, compare routes, carry risky loot, escape | explains the trade-offs and the actual settlement | shallow decisions, inconsistent loss |
| P05 | Peaceful roleplayer | mid profile, Ghost | legal exploring, a profession, the home | completes an ordinary legal activity without PvP or chat | being pushed into crime / PvP |
| P06 | Collector | mid profile with finds | find, appraise, record, display | tells discovered from owned and pursues a chosen collectible | duplicate / custody confusion |
| P07 | Completionist | advanced profile | quests, regional logs, mastery | explains achievable requirements; sees no false completion | wrong denominators, impossible lists |
| P08 | Competitive | two clients | practise, an eligible duel, review | names the rules and separates input / gear / skill factors | input unfairness, gear opacity |
| P09 | Friends | two to four clients, mixed levels | meet, readiness, a joint activity, regroup | the group finds a legal shared activity, with no bypass | unequal eligibility, chat dependence |
| P10 | Repeated failure | profile after 3 losses | review, free kit, practise / work, retry | recovers without a purchase or a forced playstyle | an economic dead end |
| P11 | Month returning | `DebugReturnAway` 30 d | recap, restore the goal, refresh, adventure | resumes a valid activity unaided | forgotten controls, stale notices |
| P12 | Endgame | capped profile | choose mastery / collection, a challenge, exhibit | identifies several viable post-cap activities | artificial grind, redundant guidance |

Emotional beats to note in the opening (§29), as observed, never assumed: curiosity, amusement, confidence, excitement, tension, relief, pride, anticipation.

## 6. Enjoyment scorecard (PX08-16, 21, 22, 26)
Enjoyment is measured separately from playtime and retention. A short, voluntary, satisfying session is a positive result (PX08-17).
- **Established instruments (outside the game, optional):**
  - PXI (Player Experience Inventory; Abeele et al. 2020): functional and psychosocial consequences, including mastery, curiosity, autonomy, meaning and immersion. For adults and teens.
  - GUESS (Game User Experience Satisfaction Scale; Phan et al. 2016), its short form GUESS-18. For adults and teens.
  - For younger players, the Fun Toolkit (Read & MacFarlane), with the Smileyometer picture scale and Again-Again table.
  Use the published items unchanged and cite the version. Only then add the custom scorecard below.
- **Custom scorecard** (1-5, or Smileyometer for children; each item is one plain statement the participant rates; "not sure" is allowed):

| dimension | statement |
|---|---|
| Clarity | "I knew what I could do next." |
| Satisfaction | "Finishing that felt good." |
| Curiosity | "I wanted to see what was around the corner." |
| Mastery | "I got better at casting / escaping while I played." |
| Identity | "My wizard felt like mine." |
| Autonomy | "I chose what to do, the game didn't push me." |
| Fairness | "When I lost something, I understood why." |
| Desire to return | "I'd like to play again." |

- **Intrinsic enjoyment check (PX08-26):** run one ordinary expedition with no exceptional drop (no forced rare, no event). Was it enjoyable on its own terms? Compare its scorecard with the opening's.
- Report the median and the spread per item with n, never a single "fun score".

## 7. Non-leading debrief (PX08-25, 27, 28, 29)
Asked after play, away from the game, in this order. Never suggest an answer, never praise or defend the game, and accept "I don't know".
1. "What do you remember from what you just played?" (memorable-moment recall; record their words)
2. "What did you enjoy, if anything?"
3. "Was anything confusing? Tell me about it."
4. "What would you do next if you kept playing? Why?" (independent objective comprehension: a correct answer names a real next goal and a reason)
5. "Was there a moment you wanted to stop? What was happening?" (frustration debrief: find the real reason, then classify it as technical / unclear / intended difficulty / own choice, the same four classes as the analytics)
6. "If you lost anything, what happened to it?"
7. "Anything else you want to tell me?"

Avoid: "Did you like the …?", "Wasn't the … cool?", "Was it easy to …?", any question naming the feature you hope they noticed, and "rate how fun …" before the open questions.

## 8. Behavioural observation codes (PX08-24)
Tally per task: H hesitation (> 5 s idle with no clear goal), E exploration (voluntary detour), C confusion (verbalised or a repeated wrong attempt), R repeated failed interaction (the same refused action 3+ times; it matches the analytics `UIActionFailed Repeated`), A assistance given, Q quit / stop. Add the time and the screen / place.

## 9. Privacy and consent (PX08-30)
- Collect only what the sheet needs: test code, age band, device category, observations. No names, usernames, emails, schools, locations, faces, voices or chat logs.
- Written consent (adults) or guardian consent plus child assent (minors) before play. Explain what is noted, why, how long it is kept, and that stopping is always fine.
- Store sheets in the repo only as anonymised summaries (`docs/audits/0.48/runtime/` or external QA storage). Delete raw notes and captures after summarising, at the latest at the end of the test cycle.
- In-game analytics carry no personal data (whitelisted bounded fields, see `ANALYTICS.md`), do not infer age, and are never used to target spending (§28).

## 10. Special scenarios
- **No chat / no audio (PX08-36):** chat off and sound muted for the whole opening and one expedition. Pass = every essential step (cast, loot, extract, recovery, squad readiness) is completed from visual cues alone. Note any step that needs sound or chat.
- **Returning player (PX08-37):** four absence states: 1 day, 1 week, 1 month (`DebugReturnAway`), and a pre-0.48 profile with no `LastSeen`. Crossed with progression states: a beginner with a pending claim, a mid player with a pinned goal and an endgame player. Pass = resumes a valid activity unaided, with no stale notification and no re-grant.
- **Multiplayer (PX08-38):** solo; a squad of 2-4 with mixed levels; a public world event; social hub use (directory, trades / gifts with a mock profile); adversarial (Red vs Watch, an eligible duel). Pass per row: eligibility is understandable, no bypass, regrouping works, and nothing depends on voice. Real multi-device validation is 0.6.
- **Low population, interrupted transaction, slow connection (§33):** a solo server; disconnect during an extraction channel and during a claim (the result must be pending, then verified, never a fake success); a throttled network.

## 11. Reporting uncertainty (PX08-18, PX08-20)
- Always report n, the distribution (median, range or counts per option) and, for proportions, the Wilson 95 % interval (`AnalyticsRules.rate`). Below n = 30 the result is **descriptive only**: no population rate, no statistical power claimed. Formative groups of 5-8 per priority scenario find problems; they do not measure rates.
- Keep the developer, founder and external evidence separate. Developer playtests never prove enjoyment (§33).
- A target is revised only with measured evidence and a written justification (PX08-20), recorded as an ED / FA row.

## 12. Retention targets and comparables (PX08-11, 12, 14)
- **Controlling 0.47 provisional D1 / D7 / D30 targets: carry the controlling 0.47 values; not found in repo.** No numeric D1 / D7 / D30 target exists in `docs/` (searched: `DESIGN.md` §10 only describes the retention plan qualitatively). For reference only, Bible §32 lists earlier proposed initial / strong examples: D1 15 / 20 %, D7 4 / 7 %, D30 1.5 / 3 %. Where a source-specific target exists, that target governs; these examples do not override it.
- Use the Creator Hub retention definitions. Read a cohort only when it is mature: its window plus one day has fully passed (`AnalyticsRules.isMature`).
- Benchmark against the Creator Hub comparable-experience benchmarks where they are shown (PX08-12). Record the comparison set and the date. Never compare an immature cohort.
- Segment by device (Creator Hub platform), experience cohort (the `cohort` field) and gameplay branch, and only where every segment has adequate data (PX08-15).

## 13. Controlled experiments (PX08-19, PX08-39)
- Before the test, write down the hypothesis, the one primary metric, the guardrails, the sample size / duration, the stop rule and who decides.
- Guardrails (always on): the opening completion rate, recovery after failure, the `Technical` frustration rate, session-end `SafeStop` share, the voluntary short-session share, and no rise in purchases after a loss. Any guardrail regression stops the test.
- **Ethical rule:** a variant that raises retention through pressure, fear of missing out, loss aversion, guilt, artificial scarcity, streak punishment or purchase prompts is rejected, whatever its retention gain (Bible §28, PX08-19).
- Variants are config / flag driven, never per-user hidden odds or prices. No experiment touches monetization while A24 is open.

## 14. Manual vs assisted targeting comparison (FA-0.48-02 §9)
Run the `TARGETING.md` §7 Studio script with human players. Each participant plays the same cases twice, once in Manual mode and once in Assisted mode. The mode order is counterbalanced: half the participants start with Manual.
- **Groups:** novice (under 5 hours of action games), casual, experienced. Aim for 5 or more each for formative findings; the 0.65 tuning needs larger samples.
- **Cases (per mode):** PvE dummy, PvE camp enemy (as Ghost and as Red), a strafing enemy with Frost Bolt (leading), a squad heal, a fixture puzzle, AoE on a moving target, and a PvP duel (two clients). PC and touch (a phone for 0.6; Device Simulator as a rehearsal only).
- **Record:** hits / casts (server `SpellEnded` hit flag), time to first hit, wrong-target casts, accidental casts, cancels, perceived control ("I hit what I meant to hit", 1-5), perceived fairness in PvP (1-5), plus the open comment "Did aim help feel like it took over?".
- **Guardrails:** Assisted must not guarantee hits (strafing and leading still matter), the PvP hit-rate gap must stay below the PvE gap, and no hidden target may ever be offered.
- **Report:** per group and mode, n, median and range, and Wilson intervals for hit rates. Strength changes are 0.65 balance work, made only from this data.

## 15. Regression playtest checklist (PX08-40)
Repeat after every change that touches the opening, guide, targeting, loot, recovery, settlement or hub layout, and before each release gate:
- [ ] Fresh profile: opening → bell banked → hub, unassisted (§2 timings within the noted ranges)
- [ ] Skip the opening: lands safely in the hub, keepsake catch-up offered later (ED-0.48-05)
- [ ] First expedition: start, loot, extract with an 8 s channel, authoritative settlement, return to the Tavern
- [ ] Death and arrest: the recap explains why; recovery kit; next run possible without a purchase
- [ ] Guide: a recommendation is shown, accepting it routes there, and "not now" costs nothing
- [ ] Discovery hints: first-use hints appear once, can be dismissed and never gate anything
- [ ] Return recap after a simulated absence: shown, dismissible, claims via the owner
- [ ] Touch only (Device Simulator; a phone in 0.6): the same path as the first-time one
- [ ] No chat / no audio: the same essential path
- [ ] Targeting: Manual vs Assisted spot-check (§14 dummy case)
- [ ] `AnalyticsDebug048` on: the expected funnel events appear in order, with no unknown field
- [ ] Release profile (all 0.48 flags off): the 0.46 game is unchanged (`tests/Release047H`)
Record each run with its commit in `docs/audits/0.48/runtime/`. A previously passing scenario that now fails is a regression (S1 or S2) and blocks acceptance until it is retested.
