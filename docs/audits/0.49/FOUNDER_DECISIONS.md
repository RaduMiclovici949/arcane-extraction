# 0.49 founder decisions

## FA-0.49-01 (2026-12-05): CH00 escalations approved

The founder answered "approve all" to the four CH00 escalations (`CH00_BASELINE.md` §9). Each default is now the decision:

| Escalation | Decision |
|---|---|
| E-1 | 0.49 is built, played and judged in the Studio `Gameplay` profile. Release keeps 0.46 behaviour; production flag activation stays a later (0.495 or founder) decision |
| E-2 | EN03's two heist profiles are a delegated creative choice: two existing secured buildings in Hollowmere, chosen and recorded in CH01 |
| E-3 | The gardener-assistant prototype stays off until its Ascension (reset) rule is proposed and reviewed by the founder before admission |
| E-4 | The EN29 / EN30 / EN33 text stands in for the unavailable original time-management / Wizard Baron wording; the founder supplies the original only if it differs materially |

## FA-0.49-02 (2026-12-05): founder playtest, mandatory execution correction

The founder played the build for about two minutes and found it "extremely confusing, frustrating and mechanically unsatisfactory". This is a mandatory acceptance directive: 0.49 is not proposed for acceptance until a legitimate new player can do all of the following in Hollowmere without obvious defects every few seconds:
- move on foot and by broom;
- aim and cast reliably;
- understand and defeat appropriate enemies;
- discover activities and quests and understand how to do them;
- interact with buildings and containers naturally;
- enjoy loot discovery;
- understand lawful and criminal choices;
- navigate to extraction;
- return to the Tavern with understandable rewards and next steps.

**Acceptance priority:** player experience > responsive gameplay > depth > understandable interactions > technical correctness > documentation.

**Testing:**
- Use targeted tests during development; run the full suite at chapter boundaries, integration checkpoints and final acceptance.
- Do much more natural in-game play with legitimate controls.
- Debug hooks are for diagnosis only and are labelled as such in evidence.

**Fix rules:**
- Fix the shared implementation (systemic), not the one reported example.
- Do not answer confusion with more text.
- Do not delete approved depth.
- 0.5 is final art only: broken controls or unreadable play are 0.49 work.

| # | Founder finding | Chapter / lane |
|---|---|---|
| F1 | Broom flies only up and down | CH01 movement (L14) |
| F2 | Loot prompts visible through walls | CH01 interaction |
| F3 | Prompts show the item count before searching | CH01 loot (L03) |
| F4 | No container has more than 2 items; distribution and pacing | CH01 / CH04 loot |
| F5 | Spells hit the ground or grass; aiming, origin, ray filter | CH02 casting |
| F6 | Casting on cooldown shows phantom Fireballs | CH02 casting |
| F7 | Enemies heal too much; starter kit can't win | CH02 encounters |
| F8 | Quest objectives use unexplained terms and give no "how" | CH05 / CH06 quests |
| F9 | The Last Harvest deep expedition is confusing end to end | CH01 / CH05 |
| F10 | "Stop here" leaves a stopped-objective panel on screen | CH06 guide |
| F11 | Quest interface looks empty | CH05 quests |
| F12 | District permits: unexplained floating labels and purchase prompts | CH01 law / CH04 |
| F13 | Climbing through a window does nothing | CH01 entry |
| F14 | Enemy labels, indicators and instructions overlap or confuse | CH02 |
| F15 | Too much floating text; the world reads like dev markers | CH05 presentation |
| F16 | Dense grass and fog reduce readability | CH05 (functional now, not 0.5) |
| F17 | Not enough actionable guidance for unfamiliar activities | CH06 |
| F18 | NPCs stack on top of each other | CH05 NPCs |
| F19 | Enemies change state almost every second | CH02 AI |
| F20 | NPCs fall into open holes | CH05 NPCs |
