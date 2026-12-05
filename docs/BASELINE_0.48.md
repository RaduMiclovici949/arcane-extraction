# Arcane Extraction 0.48: accepted baseline (for 0.49 CH00 reconciliation)

**Status:** founder-accepted 2026-12-05 (FA-0.48-04). The integration checkpoint was `b943949`, plus the final corrections in this file. It is merged into `main` and tagged **`v0.48`**. The tag is the authoritative identifier: reconcile 0.49 against `git show v0.48:<path>`.

This page says what the game is at `v0.48` and where each fact lives. It does not repeat the reports:
- the full 0.48 record is `docs/UPDATE_0.48.md`;
- the 0.46 gameplay baseline (mechanics and numbers) is `docs/BASELINE_0.46/`;
- 0.47 is `docs/UPDATE_0.47.md`.

## 1. Identifiers

| What | Value | Where |
|---|---|---|
| Accepted tag | `v0.48` (on `main`) | git |
| Previous accepted | `v0.47` (`07373bf`) | git |
| Save schema | **v35** (v34 `Settings.Layout` + `Experience`; v35 `Identity.Creation`) | `Config/Data`, `Util/SaveMigrations` |
| Feature flags | `Features.Version` **43** | `Config/Features` |
| Automated suite | Lune (count in `docs/UPDATE_0.48.md` §B); StyLua, Selene, luau-lsp strict clean | `tests/`, `tools/check.ps1` |
| Audits | `screens048`, `handoff048`, `reconcile048` clean | `tools/audit/` |

## 2. Profiles

- **Release** (what a published place would run): every 0.48 flag is off, so Release is the 0.46 game plus the founder-approved unflagged fixes:
  - the Grimoire live denominator and the replacement-tome quote (FA-0.48-03);
  - presentation-only fixes that change no rule (ED-0.48-10).
- **Gameplay** (Studio): all 15 flags on: `Prologue048`, `Guide048`, `Discovery048`, `Targeting048`, `Feedback048`, `World048`, `Loot048`, `Recovery048`, `Ui048`, `Access048`, `Social048`, `Return048`, `Analytics048`, `Entry048`, `IndoorMagic048`.
- **`Monetization` is off in both profiles.** Real Robux is disabled and mock purchases are display prices (A24 gate).

## 3. What 0.48 is (one line per system; details in the report)

| System | At v0.48 (Gameplay profile) | Source |
|---|---|---|
| Entry | Main menu (Play / Characters / Settings), then Characters (1 character, slots 2–3 unavailable), the Lineage Awakening Chamber, school selection, the protected prologue and the Tavern | `docs/audits/0.48/ENTRY.md` |
| Initial lineage | one free roll, saved before reveal, never rerolled; **approved odds** 10 / 20 / 30 / 23 / 12 / 4 / 1 % per rarity, each lineage = its rarity / 7 | `Config/Identity.InitialRollOdds` (FA-0.48-04) |
| Lineage storage | 3 starting slots; mock `ArchiveSlot` 99 per permanent slot, cap 46; at most **49** lineage slots; kept through Ascension; pending claims, never silent replacement | `Config/Identity`, `Config/Products`, `Util/IdentityRules` |
| Menu | a book of 7 destinations, at most 4 sections each | `docs/audits/0.48/UI_ARCHITECTURE.md` |
| Inventory | equipment doll, spell slots, numbers card, sized grids (bag / pouch / stash / vault / recovery), inspector with loss rules and every action | `docs/audits/0.48/INVENTORY.md` |
| Home | World › Property, recipe and research cards, professions | `docs/audits/0.48/HOME.md` |
| Handbook | Journal › How it works: Ghost / Red / Watch, currencies | `HOME.md` |
| Casting input | a press on the interface, an open modal or an entry screen never casts | `client/Util/CastGuard`, `Shared/Util/CastGuardRules` |
| Tavern magic | no live casting in the hall (server refuses before mana and cooldown; throttled keeper line); the training corner (24 studs around the dummy stand) stays a practice zone | `Shared/Util/CastZones`, `Config/CastZones048` |
| Targeting, guide, feedback, loot, recovery, world, social, return, access, analytics | as built by WP00–WP13 | lane notes in `docs/audits/0.48/` |

## 4. Founder decisions in force

- FA-0.48-01..04: `docs/audits/0.48/FOUNDER_DECISIONS.md`.
- ED-0.48-01..11 (executive, reversible): same file.
- Every `[DEFAULT]` value is a provisional development default for the 0.65 balance pass (`HANDOFFS.md` counts them per lane).

## 5. What is not validated

`docs/audits/0.48/OUTSTANDING_VALIDATION.md` owns the list:
- **0.49:** remaining functional verification, including the outdoor practice area's construction;
- **0.495:** private alpha: real players, multiplayer, teleports, persistence, platform compatibility;
- **0.5:** presentation;
- **0.6:** optimization, devices, stress, multiple saves.

Every 0.48 result is technical verification by the developer in Studio and tests. None of it is human usability validation.

## 6. Reconciliation checklist for 0.49 CH00

1. Check out `v0.48`. Confirm save v35, `Features.Version` 43, and that the Lune suite and the three 0.48 audits are clean.
2. Read `OUTSTANDING_VALIDATION.md` §0.49: those items are the inherited functional backlog.
3. Treat 0.5 presentation items as out of scope unless the 0.49 Bible says otherwise.
4. Reconcile the 0.49 Bible against the code at the tag, not against this summary. Every row above names its source file.
