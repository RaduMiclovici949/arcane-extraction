# req_03 notes: 0.3 v1.1 requirement extraction

Output: `req_03.json`, 497 rows. Every `quote` was checked by script as an exact substring of its source file, after collapsing whitespace. Every `section` was checked as present in the source. Text is at most 40 words and quotes at most 25 words. Ids are unique.
Generator and validator: `gen_req03/build.py`, with the rows in `gen_req03/rows_*.py`.

## How rows were merged
- When a mechanic appears in several sources, it gets one row under the highest-precedence source, and the detail from the other sources is folded into that row's text. Precedence: A > D > M > GC > the rest.
- Some preserved ids absorbed duplicates:
  - J05 is folded into A03.
  - J06 is folded into D.R12.
  - J08 is folded into A17.
  - R03 is folded into D.J03.
  - R11 is kept under the id D.R11.
- R01 (pillars), R02 (differentiators), R15 (regression testing), R16 (milestones) and R18 (no scope expansion) are process or positioning statements, not gameplay. They have no rows.
- FDL rows only mark supersessions, plus a few rules that appear nowhere else: furniture sources, landmarks, camera, accessibility, text dialogue, and the R12 art items (scoped future-0.5).
- The 2026-12-02 founder decisions have no source text in the 0.3 archive, so they are applied inside existing rows:
  - M4.1: no Ghost timer.
  - M4.2: a completed sale to an expedition merchant turns a Ghost Red.
  - RB.5 (superseded): selling valuables in the hub.
  - M6.6: materials keep their crafting uses.
  - GC.F.1: Mythical/Divine collectibles may be listed; the all-rarity collectible market is 0.7.
  - GC.D.5 (superseded): boss respawn is 30 min, configurable per boss.
  - GC.D.9: event loot carries extraction risk.
  - GC.D.7: escort control.
  - CU.F05 / M9.14: rerolls apply to the Daily and Weekly boards only.
  - M2.1: fishing removed.
  - M4.13 / M4.14: no prison.
  - M11.6: familiars come later.
  - D.R14.11: squad crime is individual.

## Conflicts between sources
1. **Eternal Vault after Ascension.** M §3 says Eternal Vault withdrawals after prestige are "an explicit tier-progression exception". M §7, FDL R6 Q28, GC C and FB §5 say access is tier-gated until normal progression. The row follows the majority (M7.24).
2. **Essence Archive slot counting.** A19 says 2 slots per category, up to 12 per category. M §7 says "two free saved identities" in total. FB §5 says "cap 7 earned+starter, paid cap total 12". MON says "+1 … max12 including earned slots". It is unclear whether caps are per category or a total (A19, FB.32, M12.8).
3. **Ascension stat bonus.** A18 approves +1pp HP/MP and +2% XP per rank. CC says these are "illustrative; not approved" (CC.11 is marked superseded by A18).
4. **Which version gets final visuals.** These sources still say 0.4: FDL R12 header, R14 Q19 and the closing note, R9 Q2/Q47, CC ("final model production 0.4"), MON ("final assets 0.4", "No final art until 0.4"). D, CE, M and IP say 0.5. The rows follow 0.5.
5. **Chronicle levels.** CC proposes 50; A22 approves 30 (CC.13 is superseded).
6. **Business income.** CC gives 30/50/75/120/200/300 g/h. FB §4 gives 15/25/35/60/100/150 g/h plus neighborhood caps of 30/75/150/300. The names also differ: "Herbalist Garden" vs "Herb Garden" (CC.12 is superseded).
7. **Contract rerolls.** M §9 says one free reroll per cycle for all types. F05 says one per category cycle. The 2026-12-02 decision limits rerolls to the Daily and Weekly boards (M9.14 is superseded).
8. **Bloodstone Crown.** CC says it "prevents Ghost (requires careful rule review)". GC D says "illegal to pick up turns Ghost Red before claim" (GC.D.14).
9. **Boss respawn.** GC D gives a 900 s candidate. The 2026-12-02 decision sets 30 min, configurable per boss (GC.D.5 is superseded).
10. **Selling valuables in the hub.** FDL R6 Q35 ("Sell discovered equipment immediately after extraction"), RB journey ("Spend/retain: Sell…" in the hub) and FB §2 ("All ordinary tradable items can be bought/sold where eligible") conflict with the 2026-12-02 decision that ordinary extracted valuables sell only in expedition maps.
11. **Paid equipment stat rolls.** The founder's R4 instruction says "roll equipment stats with robux". R11 Q17 says earned modifiers plus guaranteed paid alternatives. IP WP6 says "No unapproved paid random reroll". MON offers a deterministic "Selected secondary modifier" (FDL.R4.X is superseded).
12. **Starting housing.** CC says "starting rental (not free cottage), Cottage price TBD" and M §8 says "rent price, lease behavior pending". A20 says the room is free with no rent, and FB prices the Cottage at 2000g.
13. **Recall Sigil.** GC A gives a 10 s channel. F07 requires 8 s at all permanent and temporary gates. Recall Sigil is a spell, not a gate, so this needs an explicit ruling (GC.A.14).
14. **Global announcement scope.** M §7 says the scope and timing are "pending". GC C sets server-local on claim and universe-wide only after committed extraction. The row follows GC.
15. **Values M left "pending" that A settles.**
    - Watch level: M §4 says "pending"; A15 sets L20.
    - Reentry cooldown: M §3 says "exact duration pending"; A14 sets 120 s.
    - Squad server capacity: M §3 says "pending"; A12 and GC set 20 players with 4 officers.
16. **Eternal Vault cap.** M §7 says "permanent paid expansions" with no cap. MON gives "+5 candidate max 50 total".
17. **Insurance consumption.** FDL R4 Q33 says per covered death. R5 Q23 and A11 say per expedition (FDL.R4.33 is superseded).
18. **Visit permissions.** M §8 lists private/friends/guild/public. GC E lists private/friends/invite/public.
19. **Spell equip during a run.** RB §5 still lists R3 Q32 (safe hubs only) against the R5 wording as open. GC A resolves it: the spellbook changes only in hubs, and looted gear can be equipped outside combat.
20. **Naming collisions.**
    - Wanted level 3 is "Outlaw", but Red status is also called "Outlaw" (M §4, GC B).
    - GC B says "no escort" for arrest, while the events have escorts (Merchant Caravan, Royal Visit, and the 2026-12-02 escort control).
    - FDL R9 says "Black Market" where the approved name is "Veiled Exchange".
    - CC lists "Commission Board", "Chamber of Origins", "Arcane Forging" and "Arcane Studies" as names still pending confirmation.
21. **XP bonus stacking.** FB caps rested (+25%), VIP (+10%) and Ascension (+20%) at a combined +55%. MON adds a +25% XP boost under the same +55% cap, so the full stack exceeds the cap. The order in which the cap applies is undefined.
22. **Bribery.** M §4 and FDL R2 Q26 approve corruption and bribery "with significant consequences". GC B says "do not enable real bribery until founder accepts".

## Referenced documents missing from the archive
- The verbatim founder approval transcript for A01–A24. The A register explicitly notes it is absent.
- The verbatim 14-round questionnaires. FDL is described as a "semantic transcription".
- The full 0.4.2 catalogue (220 quests, 101 NPCs, 630 containers, 28 gates, 14 events, 8 bosses, 20 secrets). Only `references/0.4.2/catalog/final_rules.json` and the register docs are in the archive; the content lives in the repo under `content/0.4.2/`.
- Codex's shared machine-readable runtime contracts and schemas (CU, CE), and the "repository ownership matrix" (CE).
- B1/B2 evidence, the final 0.25 SHA, CI output and the overnight worktree setup record (CE, QA, IP).
- `docs/UPDATE_0.3.md` evidence records. These are in the repo, not the archive.
- Referenced documents that are present, under different names:
  - The "art/QA file" (M §13) is `design/specifications/UPDATE_0.4_ART_AND_QA.md`.
  - The "economy spec" is FB.
  - The "lineage spec" is `balance/LINEAGE_AND_PATH_BALANCE_v0.1.md`.
  - The "research specification" is RB.
  - The v0.1 spell, lineage, path and equipment CSV/MD files and `design/archive/*`.

## Scoping I was unsure about
- **GC.B.19 (bribery escrow mechanism):** scoped future-other because the source calls it an unaccepted candidate. The corruption consequences themselves (A16, GC.B.20) are existing.
- **Voice:** proximity voice and hub-wide voice are future-0.6 (real voice eligibility). The squad channel and Watch radio (D.R14.14) and the voice fallback rules (D.CT.2) are existing, behind the flag (off).
- **A22, A23, MON.8, MON.9 (Chronicle and VIP lifecycle):** existing, as the WP9 mock lifecycle; live activation is under A24.2 (future-0.6).
- **Market buy orders and partial fills (GC.F.5, GC.F.6):** existing, because they are approved 0.3 WP6. They could belong to the 0.7 "advanced market" instead.
- **Ascension rows:** existing per the WP7 design. The 0.45 repo only previews and dry-runs Ascension, and no remote performs a real Ascension.
- **FDL.R6.35 (selling equipment after extraction):** kept as existing with the 2026-12-02 caveat. The founder's decision names valuables, not equipment.
- **Design targets scoped future-0.65 (balancing):** M1.1 and M1.2 (TTK and 3–5x targets), M4.12 (income targets), M5.22 (T1 viability), M6.4 (playtime targets), D.CT.1 (gear-score bands).
- **Lineage visuals (CC.3):** future-0.5, although CC says 0.4. This follows the roadmap correction.
- **QA.T2 (device and server performance budgets):** future-0.6. QA.T1 (no per-frame scans, bounded payloads) is existing.
- **Watch and arrest rows (GC.B.21–23, D.J07):** existing, but the B2 multi-client proof is still 0.6.
