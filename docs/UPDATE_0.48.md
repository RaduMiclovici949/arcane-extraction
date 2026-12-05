# Update 0.48: Player Experience (founder acceptance report)

**State:** implementation, integration and the Studio benchmark pass are complete on `integration/update-0.48`. **Not accepted:** acceptance is the founder's decision, or an independent evidence-based review's (PX08-58). Claude does not certify its own work. `main` stays `v0.47`. Merging and tagging `v0.48` wait for the founder's answer to this report.

**Sources:**
- the 0.48 Executive Final Master Bible (`reference-archives/bible048`);
- FA-0.48-01 (authorization);
- FA-0.48-02 (Adaptive Spell Targeting, which overrides the Bible on aiming);
- FA-0.48-03 (the founder's answers to the first report);
- ED-0.48-01..11 (executive decisions).

All of these are in `docs/audits/0.48/FOUNDER_DECISIONS.md`.

## 1. Evidence at a glance

| Check | Result |
|---|---|
| Full Lune suite, final tree (`tests/run --jobs 2`) | **2518 tests**: 2517 passed on the full run; the 1 failure (my stat-name table named the retired `ghostTime` stat) was fixed and its specs re-run green (0.47 closed at 2095) |
| StyLua / Selene / luau-lsp strict | clean / 0 errors / 0 errors |
| `tools/audit/reconcile048.py` | clean: 540 status rows; GDE 128 active / 4 inactive; 65/65 catalogues |
| `tools/audit/screens048.py` (interface register) | clean: 138 surfaces, all 43 inherited screens mapped |
| `tools/audit/handoff048.py` | clean: 0.5 25, 0.6 12, 0.65 7, external 41, 13 benchmark scripts |
| Studio benchmarks (PC, Rojo-synced, mock saves) | **12 of 13 run**: 8 in depth (the 6 founder priorities plus recovery and world), 4 partial; social not runnable (needs two clients). Records in `docs/audits/0.48/runtime/B01..B13` |
| Defects found in Studio | **8 fixed and re-run green** (§4); final corrections 9-12 (§4a); 1 inherited item recorded, not changed |

**Requirement status** (520 Bible ids plus FA / ED rows, `status/*.json`):

| Status | Rows |
|---|---|
| INTEGRATED | 447 |
| RUNTIME_VERIFIED | 31 |
| EXTERNAL | 41 |
| DEFERRED_0.5 | 15 |
| EXCLUDED | 6 |

Total 540. Meanings:
- **RUNTIME_VERIFIED:** the row was exercised directly in a recorded Studio run. Its evidence names the record.
- **INTEGRATED:** merged and tested by its lane spec and the full suite, but not exercised in Studio.

## 2. Founder decisions applied (FA-0.48-03)

1. **Release flags:** all 13 `*048` flags stay off in Release, and no production flag was touched. The Studio `Gameplay` profile turns them on.
2. **ED-0.48-01 and ED-0.48-02 approved in both profiles:**
   - the Grimoire counts only live content;
   - re-buying a known tome charges the replacement quote.

   Both stay unflagged.
3. **Exclusions approved:** PX03-028, PX03-067 and PX04-07. The hub flight-practice space stays a 0.5 candidate in `HANDOFFS.md`.
4. **Lineage greetings:** the 8 generic lines are replaced. Each reviewed NPC speaks in its own voice about its own trade, with three contexts:
   - **Family:** no Path chosen yet;
   - **Match:** the Path's element is the lineage family;
   - **Cross:** a different Path.

   No line describes a lineage's people, and the player's lineage name is filled in. Heard in Studio:
   - Professor Elowen: "Ashborn, of the fire family! Splendid. I have a cupboard of fire notes waiting for a fresh opinion.";
   - Silas Wren, after Pyromancer: "Ashborn, walking the Pyromancer Path. The core will like you. Your aim is still your own problem."

   Per-NPC uniqueness and the Cross context are tested in `tests/World048`.
5. **Rojo** was restarted after a memory check. The benchmarks are in §3.

## 3. Studio benchmarks

| # | Bench | Depth | Result |
|---|---|---|---|
| B01 | Protected opening | full PC run | pass after 3 fixes: fight, Inspect / Take, arch cancel + 8 s channel, one intro bell, Ward lesson, then Path, wand trial, keepsake refused, replay pays nothing |
| B02 | Adaptive targeting | PvE mouse | pass after 2 fixes. Real clicks 4-5.5 deg off target: Assisted Frost Bolt bends and hits; Manual sends the raw point and misses; the highlight and glyph show only in Assisted |
| B03 | Adventure Guide | steps 2-4, 6, 8 | pass after 1 fix: primary + 3 alternatives, beam to the station clears on arrival, locked-goal denial with the owner's reason, Something else / Not now, Hidden mode |
| B04 | Unified UI | steps 1, 2, 8 | pass after 1 fix: menu groups, Back history, X; a station window closes when the menu opens; the stat sheet shows identity before numbers |
| B05 | Loot reveals | shop, search, reduced effects | pass: "Known · you already hold a copy" at the charged price; reveal card "First discovery · COMMON · Fine · 15g · Carried: bring it home to keep it"; reduced-effect captions |
| B06 | Accessibility | remotes + PC | pass: touch-layout save ack, NaN / junk / 40-entry refusals, sprint toggle, the four audio groups, reduced effects with captions and no flash |
| B07 | Recovery | extraction recap | pass after 1 fix: "Extracted", the full "Brought home" list, the choices |
| B08 | World | lineage + ambient | pass (§2.4) |
| B09 | Return | steps 1, 2, 6, 7 | pass: no card for a new profile; welcome back after 2 days with no guilt copy; the keepsake is claimable once; grant / open requests do nothing |
| B10 | Analytics | opening, Guide, return | pass: the funnel events in order, no personal data |
| B11 | Discovery | partial | the quest-board hint fires and is marked explained once; its on-screen form was not captured |
| B12 | Feedback | partial | spell outcomes hit / surface are correct; the visual order was not captured |
| B13 | Social | not run | needs two Studio clients, which the MCP connection cannot drive; carried to the 0.6 multiplayer pass |

**Not covered in Studio:**
- touch and Device Simulator passes, which are carried to 0.6 real devices;
- the extraction ceremony, which needs the real Tavern teleport;
- flag-off parity, which is covered by `tests/Release047H` and every lane spec.

**Test-tool note:** the MCP mouse tool's clicks reach the 3D world but never GUI buttons. Buttons were pressed through keyboard UI navigation (select, then Enter), which exercises the same handlers.

## 4. Defects fixed during the benchmarks

1. **Opening (B01):** the loading screen waited for a Continue click during the protected opening. It now closes by itself.
2. **Opening (B01):** the 0.47 Path chooser opened over the Keep and Ward cards. It now waits for the Ward step.
3. **Opening (B01):** the prologue banner went blank between lines. It now shows the stage goal.
4. **Targeting (B02):** the aim-bend cone was measured from the hand, while the selection uses the camera. A highlighted target inside the cone could get no bend at all (Frost Bolt 0/3). The cone is now measured from the camera (`TargetSelect.bend` `eye`).
5. **Targeting (B02):** the quest training dummy was never offered to assisted aim. It is now tagged like the Practice Yard dummies (Targeting048 only).
6. **Guide (B03):** in Hidden mode, the Guide key also silently flipped the card's open state. After switching back to Full, the card stayed shut or not depending on how often it was pressed. Now Hidden only opens Browse.
7. **UI (B04):** the free Path card was outside the one-modal rule. The menu, a station window or the recap opened on top of it, and both showed at once. It now steps aside while a modal is open and returns after.
8. **Recovery (B07):** the same Path card stayed behind the run recap whenever a tutorial card held the foreground. New `Modal.onChanged` signal.

**Recorded, not changed (no scope expansion):**
- ambient NPC lines come from the single nearest NPC, so in a crowded Tavern that NPC's 150 s gap sets the pace. This is a `[DEFAULT]` for 0.65 tuning.

## 4a. Final corrections (founder conditional acceptance, 2026-12-05)

Record: `docs/audits/0.48/runtime/B14_final_corrections.md`. Test: `tests/StatNames048`.

9. **Path chooser, floating selection outline:** Roblox's default selection image is drawn over a scrolling list, not clipped by it, so a selected row scrolled out of view left its outline floating above the panel. Buttons in every `Ui.list` and both menu tab strips now draw their own selection stroke, clipped with the row (`Ui.clipSelection`, Ui048).
10. **Path chooser, blank band and clipped rows:** the list now starts right under the lineage text, and rows grow to fit their text.
11. **Raw stat identifiers:** one readable-name table (`Shared/Util/StatNames`) for the Path chooser, stat sheet, identity tab, equip preview and Grimoire feat pages. Every stat key and achievement counter has a name; an unknown future key reads as words, never as the key.
12. **Lineage roll odds:** the store listed premium odds per rarity only. It now lists every one of the 49 outcomes with its exact share, and the identity tab shows the ticket-roll odds next to the Roll button (A08, M12.3).

### Lineage acquisition against the approved design

Sources: A07-A09, A19 and `MONETIZATION_AND_LAUNCH.md` (0.3 v1.1), plus D.J02 and M5.B2.

| Approved rule | State | Evidence |
|---|---|---|
| First lineage: uniformly random among the 7 Commons, once per profile, saved before reveal, no reroll on reconnect | **Implemented** | `IdentityService` load path; `tests/Identity03`; B14 |
| Free rolls use earned-only tickets (weekly contracts max 2, levels 10/35/60/100, Ascension); odds 45/30/16/7/2, never Mythical / Divine | **Implemented** | `IdentityRules.rollLineage`; `tests/Progression046`; B14 refusal with 0 tickets |
| Premium random roll: odds 10/20/30/23/12/4/1, split evenly across the 7 families, every outcome shown before buying | **Implemented as a mock**; odds display fixed here | `LineageRoll` mock product, roll and archive in B14 |
| Premium roll eligibility (PolicyService) | **Rule implemented, live check missing**: the refusal path exists and is tested, but the policy facts are a fixed "allowed" mock until real purchases (A24) | `Entitlements.fulfil` refusal, `PurchaseService` `DEFAULT_POLICY` |
| Earned Aether Shards redeem a chosen lineage, incl. Mythical / Divine (5 to 500 Shards) | **Implemented** | B14: Solarborn for 250; Divine refused below 500 |
| Essence Archive: 2 slots, up to 12; a full archive holds a pending claim, nothing replaced silently | **Implemented** | B14: pending Emberkin, replace by choice |
| Switch active lineage in the hub for a small fee | **Implemented** (250 gold, or the mock 19 R$ `IdentitySwitch`) | B14 switch |
| Guaranteed purchase of a chosen lineage for Robux, 49/79/129/249/449/799/1499 by rarity | **Missing**: no product exists, not even as a mock. Today the only deterministic route is Shards, and the only Robux route to Shards is the mock `Shards100` pack | `Config/Products` |
| Premium roll price 49 R$ | **Differs**: the mock says 149 (set in 0.3 WP9, never revisited; prices are provisional) | `Config/Products` |
| "Preview before replacing" on a pending claim | **Partial**: the archive shows the pending lineage's name and rarity, but its stat line appears only after it is saved | identity tab |
| Real Robux purchases, receipts, live products | **Not built, by rule** (A24): every purchase above is a Studio mock; no purchase prompt or receipt callback exists in `src` | `tests/Monetization03` |

Guaranteed purchases, the 49 R$ price and the pending-claim preview are listed for your decision, not changed: adding a product is new monetization scope.

## 5. What 0.48 adds

Each system is behind its own flag: off in Release, on in `Gameplay` (ED-0.48-10).

| WP | Flag | Player-facing result |
|---|---|---|
| 00 | - | Save **v34** (`Settings.Layout`, `Experience.*`); Features.Version **41**; one notification queue; per-lane strings |
| 01 | Prologue048 | Protected opening: wand trial, first cast and hit, intro bell, Ward lesson, Path card; two-tap skip; opt-in keepsake catch-up; lesson replay with no economy |
| 02 | Guide048 | Adventure Guide: one recommended next goal from real facts, alternatives, pins, browse, beam (key **O**) |
| 03 | Discovery048 | Progressive feature exposure, struggle hints, map layers, quest tracker copy; Grimoire live denominator (ED-01) |
| 04 | Feedback048 | Spell, encounter, event, hazard, flight, profession and extraction feedback; effect-intensity and photosensitive-safe prefs |
| FA-02 | Targeting048 | Adaptive spell targeting: assisted / manual / hybrid, lock / next / cancel; the server still decides every hit |
| 05 | World048 | 180 NPC line sets, NPC-specific lineage greetings, world moments, roadside props; essential Tavern staff stay in service |
| 06 | Loot048 | Rarity-scaled reveals, first-discovery cue, ownership ceremony after a verified extraction, collection log; replacement tome quote (ED-02) |
| 07 | Recovery048 | Authoritative run recap (incl. arrest confiscations), readiness check, recovery paths, transaction acks |
| 08 | Ui048 | Menu groups, minimal HUD, one modal at a time, one foreground card, identity before stats |
| 09 | Access048 | Touch layout editor, audio groups, text size and contrast, reduced motion, reading pace, safe area, input hints, drop confirmation |
| 10 | Social048 | Invite limits, squad readiness, no-chat cues, regroup, assist credit, filtered text, home-visit guard |
| 11 | Return048 | Welcome-back card after 12 h away: claims first, then the goal and update notes; no guilt copy |
| 12 | Analytics048 | Server-verified funnels and events (privacy whitelist, silent in Studio); external playtest kit |

## 6. Not done here, and why

- **EXTERNAL rows (41):** human playtests, real devices, the all-ages review and platform policy (`PLAYTEST_KIT.md`, `ACCESS.md` §6). They are never marked passed. This includes the FA-0.48-02 §9 manual-versus-assisted hit-rate study.
- **No enjoyment, retention or launch claims** (PX08-60).
- **Governance rows:** PX08-53 (no placeholder acceptance) and PX08-58 (independent review) stay EXTERNAL.
- **Inherited carry:** every 0.47 founder-deferred runtime row stays carried and is not passed.

## 7. Handoffs

`docs/audits/0.48/HANDOFFS.md` is generated from the register and the lane notes:
- **0.5:** art, audio, icons, signage, the remaining one-modal windows (Bulk, Social, Trade, Caravan, Trials), display pieces, the flight-practice candidate and the copy pass (wording list plus stat-sheet names);
- **0.6:** real devices, touch comfort, multiplayer (incl. the Social bench), Creator Hub analytics on a published place;
- **0.65:** every `[DEFAULT]`, the targeting strengths and the notice / recap / NPC-line pacing caps.

## 8. Decision requested

1. **Accept 0.48** as recorded here, or name what must change first.
2. **On acceptance:** merge `integration/update-0.48` into `main` and tag `v0.48`. Nothing is published, and no production flag or profile changes.
