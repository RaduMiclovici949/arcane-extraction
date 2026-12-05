# Update 0.48: Player Experience (implementation report)

**State:** implementation and integration are complete on `integration/update-0.48`. **Not accepted:** acceptance needs an independent review by the founder, a designated human or an evidence-based ChatGPT review (PX08-58). Claude does not certify its own work, and `main` stays `v0.47` until the founder decides.

**Sources:** the 0.48 Executive Final Master Bible (`reference-archives/bible048`); FA-0.48-01 (authorization); FA-0.48-02 (Adaptive Spell Targeting, which overrides the Bible on aiming); ED-0.48-01..11 (executive decisions). All of these are in `docs/audits/0.48/FOUNDER_DECISIONS.md`.

## 1. Evidence at a glance

| Check | Result |
|---|---|
| Full Lune suite, final tree (`tests/run --jobs 4`) | **2509 passed, 0 failed** (0.47 closed at 2095) |
| StyLua / Selene / luau-lsp strict | clean / 0 errors / 0 errors |
| `tools/audit/reconcile048.py` | clean: 540 status rows; GDE 128 active / 4 inactive; 65/65 catalogues |
| `tools/audit/screens048.py` (interface register) | clean: 138 surfaces, all 43 inherited screens mapped |
| `tools/audit/handoff048.py` | clean: 0.5 25, 0.6 12, 0.65 7, external 41, 13 benchmark scripts |
| Studio runtime | **not run**: Rojo was never connected in this session; no row is RUNTIME_VERIFIED |

**Requirement status** (520 Bible ids plus FA/ED rows, `status/*.json`):

| Status | Rows |
|---|---|
| INTEGRATED | 478 |
| EXTERNAL | 41 |
| DEFERRED_0.5 | 15 |
| EXCLUDED | 6 |

Total 540. INTEGRATED means merged, tested by its lane spec and the full suite, and not yet runtime-verified; WP13's 10 governance rows are in §6.

## 2. What 0.48 adds

Each system below is behind its own flag; all are off in Release and on in the Studio `Gameplay` profile (ED-0.48-10).

| WP | Flag | Player-facing result | Note |
|---|---|---|---|
| 00 | - | Save **v34** (`Settings.Layout`, `Experience.*`); Features.Version **41**; one notification queue (`NoticeRules`); per-lane strings | `CONTRACTS.md` |
| 01 | Prologue048 | Protected opening: wand trial, first cast and hit, intro bell (`o="intro"`), Ward lesson, Path card; two-tap skip; opt-in keepsake catch-up; lesson replay with no economy (ED-03..08) | `PROLOGUE.md` |
| 02 | Guide048 | Adventure Guide: one recommended next goal from real owner facts, pins, browse, beam (key **O**) | `GUIDE.md` |
| 03 | Discovery048 | Progressive feature exposure, struggle hints, map layers, quest tracker copy; Grimoire **live denominator** (ED-01) | `DISCOVERY.md` |
| 04 | Feedback048 | Spell, encounter, event, hazard, flight, profession and extraction feedback; effect-intensity and photosensitive-safe prefs | `FEEDBACK.md` |
| FA-02 | Targeting048 | Adaptive spell targeting: assisted / manual / hybrid, lock / next / cancel, 8 prefs; the server still decides every hit | `TARGETING.md` |
| 05 | World048 | 180 NPC line sets, world moments and reactions, roadside props; essential Tavern staff never leave service | `WORLD.md` |
| 06 | Loot048 | Rarity-scaled reveals, first-discovery cue, ownership ceremony only after a verified extraction, collection log; **replacement tome quote** (ED-02) | `LOOT.md` |
| 07 | Recovery048 | Authoritative run recap (incl. arrest confiscations), readiness check, recovery inbox paths, transaction acks | `RECOVERY.md` |
| 08 | Ui048 | Menu groups (Character / Magic / Possessions / Adventure / Progression / Home / Social / Settings), minimal HUD with an opt-in detailed HUD, one modal at a time, one foreground card, identity shown before stats | `UI.md`, `SCREENS.md` |
| 09 | Access048 | Touch layout editor (move / resize / left-handed / reset), audio groups, text size and contrast, reduced motion, reading pace, safe area, input hints, drop confirmation | `ACCESS.md` |
| 10 | Social048 | Invite limits and Quiet sessions, squad readiness, no-chat cues, regroup, assist credit, text filtering that refuses on failure, home-visit guard, player stories; no new co-op puzzles (ED-09) | `SOCIAL.md` |
| 11 | Return048 | Welcome-back card after 12 h away: pending claims first, then the restored goal, finished work and update notes; play immediately; no guilt copy | `RETURN.md` |
| 12 | Analytics048 | Server-verified funnels and events through `AnalyticsService` (no client reports, privacy whitelist, silent in Studio); external playtest kit | `ANALYTICS.md`, `PLAYTEST_KIT.md` |

**Unflagged changes** (they also change Release; both are decided fixes to inherited 0.47 defects):
- **ED-0.48-01:** the Grimoire counts only live content. Under Release it counts what Hollowmere can reach. A milestone that was paid is never paid twice.
- **ED-0.48-02:** buying a spell tome you already know charges the replacement quote shown in the shop.

Every other unflagged edit is inert: a hook with no subscriber, or an optional argument that defaults to the old behaviour. Each lane note lists its own.

## 3. Inherited issues the founder named

- **Grimoire completion:** ED-0.48-01 (WP03).
- **Replacement tome pricing:** ED-0.48-02 (WP06).
- **Onboarding decisions:** ED-0.48-03..08 (WP01), covering the protected opening, the intro bell tag, the keepsake catch-up, the wand trial, the Ward lesson with the Path card, and lesson replay.

## 4. Player-experience problems fixed at integration (beyond the Bible)

- **Arrests:** the run recap now lists the pouch items an arrest confiscated (`StorageService:OnConfiscated`).
- **Key clash:** the Guide used N, which is also the menu key; the Guide moved to **O**.
- **Colour-only rarity:** item rows name the rarity as well as colouring it.
- **Missing surfaces:** the Social button and the touch-layout editor were missing from the input registry and the screen register.
- **Overlapping cards:** after a long absence the welcome-back card and the run recap could open together. The recap is now a modal sheet, and the card waits for it to close.

## 5. Founder review (PX08-56: material items, none decided silently)

1. **Release activation:** every 0.48 flag stays off in Release until the founder decides, and no production flag was changed.
2. **ED-0.48-01 / 02** change Release behaviour (§2). Confirm, or ask for them to be flagged.
3. **Lineage NPC lines:** 8 NPCs use one generic lineage-recognition sentence (`WORLD.md` §4). Review them before Release.
4. **Exclusions:**
   - PX04-07, mutation recognition: no mutation system exists;
   - PX03-028, hub flight practice: no practice space exists. A practice space is a 0.5 candidate;
   - PX03-067, fishing feedback: fishing is retired.
5. **Wording:** about 15 strings mix "extraction point" / "Waygate" and "Police" / "Watch" (the glossary's known list, `ACCESS.md` §5). They are carried to the 0.5 copy pass.
6. **`[DEFAULT]` values:** 0.48 autonomous design values are counted per lane in `HANDOFFS.md` and carried to 0.65 tuning.

## 6. Not done here, and why

- **Studio benchmarks** (PX-G2..G9 runtime evidence) were not run, because the Rojo plugin was never connected. The 13 benchmark scripts are listed in `HANDOFFS.md`; records go in `docs/audits/0.48/runtime/`.
- **EXTERNAL rows (41):** human playtests, real devices, the all-ages review and platform policy (`PLAYTEST_KIT.md`, `ACCESS.md` §6). They are never marked passed.
- **No enjoyment, retention or launch claims** (PX08-60). The 0.47 numeric D1 / D7 / D30 targets are not in the repo; the kit says to carry the controlling 0.47 values.
- **WP13 governance rows:**
  - **PX08-51** (0.47 accepted baseline): INTEGRATED;
  - **PX08-52** (traceability): INTEGRATED;
  - **PX08-54** (content-family audit): INTEGRATED;
  - **PX08-55** (inherited design protection): INTEGRATED;
  - **PX08-56** (escalation): INTEGRATED, via §5;
  - **PX08-57** (handoffs): INTEGRATED, via `HANDOFFS.md`;
  - **PX08-59** (Bible coverage): INTEGRATED, via `BIBLE_COVERAGE.md`;
  - **PX08-60** (honest acceptance): INTEGRATED, via this section;
  - **PX08-53** (no placeholder acceptance): EXTERNAL; a reviewer must confirm it at runtime;
  - **PX08-58** (independent review): EXTERNAL.

## 7. Handoffs

`docs/audits/0.48/HANDOFFS.md` is generated from the status register and the lane notes:
- **0.5:** art, audio, icons, district signage, the remaining one-modal windows (Bulk, Social, Trade, Caravan, Trials) and display pieces;
- **0.6:** real devices, touch comfort, multiplayer, Creator Hub analytics on a published place;
- **0.65:** every `[DEFAULT]`, the targeting strengths (FA-0.48-02 §9 manual-vs-assisted protocol) and the notice / recap caps.

Every 0.47 founder-deferred runtime row stays carried and is not passed.
