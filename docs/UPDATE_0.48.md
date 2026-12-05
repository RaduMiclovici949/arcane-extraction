# Update 0.48: Player Experience (founder acceptance report)

**State: ACCEPTED and closed (FA-0.48-04, 2026-12-05).**
- The founder approved checkpoint `b943949` subject to final corrections and decisions. They are implemented and verified (§B).
- `integration/update-0.48` is merged into `main` and tagged **`v0.48`**.
- Accepted baseline for 0.49 CH00: `docs/BASELINE_0.48.md`. Outstanding validation, by version: `docs/audits/0.48/OUTSTANDING_VALIDATION.md`.
- Not done, as instructed: no public publishing, no real purchases, 0.49 not started.

§A (the amendment) and §0 (the reassessment) are the earlier rounds that §B completes.

**Sources:**
- the 0.48 Executive Final Master Bible (`reference-archives/bible048`);
- FA-0.48-01 (authorization);
- FA-0.48-02 (Adaptive Spell Targeting, which overrides the Bible on aiming);
- FA-0.48-03 (the founder's answers to the first report);
- ED-0.48-01..11 (executive decisions).

All of these are in `docs/audits/0.48/FOUNDER_DECISIONS.md`.

## B. Final acceptance (FA-0.48-04)

### B.1 Decisions applied

| Decision | In the build | Test |
|---|---|---|
| OQ-ENTRY-01: initial awakening odds 10 / 20 / 30 / 23 / 12 / 4 / 1 %, approved for private alpha | `Config/Identity.InitialRollOdds` (values unchanged; `[DEFAULT]` removed). The chamber now says "approved private-alpha chances, may be adjusted on balance evidence". Free roll, exact disclosure, save-before-reveal and anti-reroll are unchanged. | `tests/FinalAcceptance048`, `tests/Entry048` |
| OQ-ENTRY-02: 3 starting slots, 99 per permanent slot, capacity up to every lineage, kept through Ascension | `ArchiveMax` 12 → 48 (1 active + 48 = **49** lineage slots); mock `ArchiveSlot` cap 10 → 46 (3 + 46 = 49); `Entitlements` is not an Ascension reset group; pending claims and ownership unchanged; `Monetization` off everywhere | `tests/FinalAcceptance048`, `tests/Progression046` |

### B.2 Corrections

1. **Menu input isolation.** `InputController` asks `client/Util/CastGuard` before it starts any cast (mouse, R2, extra key, touch Cast button). It refuses when:
   - a modal surface is open (the book, a station window, a sheet);
   - an entry screen is up (main menu, Characters, Awakening, school);
   - the press landed on a button, text box or solid panel.

   The decision is pure (`Shared/Util/CastGuardRules`). With the mouse locked to the centre (shift lock), only the modal rule applies.
2. **No live spellcasting inside the Tavern** (flag `IndoorMagic048`, Gameplay profile):
   - The generated hall carries an invisible `NoCastZone` volume; a hand-built tavern tags its own.
   - `SpellService` refuses in `readyToCast`, before any mana or cooldown, with reason `Indoors`. The Tavern keeper says "Take your magic outside, wizard. The training corner is the only place for spells in here.", at most once per 12 s.
   - The client applies the same rule (`Shared/Util/CastZones`), so no orb is ever predicted.
   - The training corner stays a practice zone (24 studs around the dummy stand), keeping the tutorial's Attack step, the Ward lesson and the wand trial. The prologue scene, maps and the Neighborhood are unaffected.
   - **Outdoor practice boundary:** the Tavern place has no exterior. Its functional construction is recorded for 0.49 and its environment for 0.5.
3. **Found while verifying:**
   - A world click behind the **main menu** cast a spell; entry screens now block casts.
   - The **lesson board** could be drawn tangled with the book. It is now a modal sheet: one closes the other, it keeps keyboard selection of its own buttons, and its four buttons fit.

### B.3 Evidence

- **Studio:** `docs/audits/0.48/runtime/B16_final_acceptance.md`, with screenshots 32–34. Real mouse clicks were counted at the server:
  - **0** requests from the main menu, the lesson board, the book (on it and beside it), the hotbar tile and the hall;
  - **1** accepted cast at the training corner.

  Raw `RequestCast` from the hall gave "Indoors" ×3 and one keeper line, mana unchanged, and no cooldown left behind.
- **Automated:** see §B.4.

### B.4 Final automated checks (integration checkpoint before the merge)

- **Lune full suite (`--jobs 3`): 2631 / 2631 passed** (119 spec files). The new `tests/FinalAcceptance048` has 17 cases.
- StyLua clean; Selene 0 errors (the 14 inherited warnings); luau-lsp strict 0 errors.
- Audits clean:
  - `screens048`: 149 surfaces;
  - `handoff048`: 0.5 25, 0.6 12, 0.65 7, external 41, benchmarks 13;
  - `reconcile048`: 540 status rows, catalogues 65/65.
- Save v35; `Features.Version` 43.
- **Critical regressions: none found.**

### B.5 Scope accepted and handoffs

- **Accepted:** §0 (reassessment and interface redesign), §A (entry, inventory, handbook, home), §B (final decisions and corrections). All of it is behind 0.48 flags in the Gameplay profile; Release stays the 0.46 game (ED-0.48-10, FA-0.48-03).
- **Handoffs:** `docs/audits/0.48/OUTSTANDING_VALIDATION.md`:
  - 0.49: functional verification incl. Greenhouse, furniture, housing storage, visits and the outdoor practice area;
  - 0.495: private alpha, real players, multiplayer, teleports, persistent saves, entry continuity, platform compatibility;
  - 0.5: presentation, with full creative authority;
  - 0.6: optimization, devices, stress, multiple saves.

  The detailed rows are in `docs/audits/0.48/HANDOFFS.md`.

## A. Amendment result (acceptance withheld + Character Creation, Entry Experience & Inventory Amendment)

Built on branch `redesign/048-amendment` (lead + three parallel lanes: Entry, Inventory, Home), merged into `integration/update-0.48`. Lane notes: `docs/audits/0.48/ENTRY.md`, `INVENTORY.md`, `HOME.md`. Studio journeys: `docs/audits/0.48/runtime/B15_reassessment_journeys.md`. Screenshots: `docs/audits/0.48/screens/after/11`–`31`.

**Technical verification only.** Every row below was run by Claude in Studio on PC (1846×932), on a mock save, with the `Gameplay` profile. Human usability, touch and phones, gamepad and multiplayer have not been validated (§A.8).

### A.1 Withheld items (first founder block)

| Founder item | Result | Evidence |
|---|---|---|
| Tutorial dialogue vs menu keyboard input ("correct now") | **Fixed.** While the book is open, the tutorial and prologue cards give up keyboard selection (`Modal.yieldSelection`), and the book is a selection group with closed edges. A second bug was found and fixed: after any redraw, selection pointed at a destroyed rail button, because the multi-byte "›" sat inside a Lua pattern class. | B15 §1; `tests/Ui048` keyboard test |
| Housing, crafting, research, profession interface reviews | **Done.** World › Property: status, next step, running jobs, facility grid with costs and lock reasons, rooms, chests and visits. The Workshop / Cauldron windows are filterable recipe cards with have / need chips. The Library uses research cards; the Greenhouse uses bed and crop cards; furniture uses spot cards; Professions uses track cards. Station windows are now opaque. | screenshots 28–31; `HOME.md`; `tests/Home048` |
| Ghost / Red / Watch and every currency, in context | **Done.** Journal › How it works has six topics: the three states, how you become Red, wanted level and witnesses, the Arcane Watch, how a run ends, and currencies. Each currency card gives its purpose, how to earn it, what it is for, whether it can be lost, a live "You have", and an Open button. Contextual "?" entry points: the run HUD state, the Tavern gold, the crime warning ("What is Red?", which does not commit the crime), the bounty board, the home gold, crafting and the Greenhouse. The law numbers are checked against server rules in `tests/Home048`. | screenshots 24–25 |
| Re-test spellcasting, expedition, extraction, inventory journeys | **Done.** Real-click casting hit a legal-hunt enemy (95 → 81). Searches filled the bag 4/8 → 7/8. A Waygate extraction showed the recap. Inventory equip and pack were run, and the map inventory shows the Ghost card, carried items and the actions available on a run. | B15 §2–§3; screenshots 11–12, 17–19 |

### A.2 Entry experience (§1–§5)

- **Main menu** (Tavern, `Entry048` flag): Play / Characters / Settings on the left and a placeholder showcase (circling Tavern camera). Settings opens the book and returns. Cinematics are 0.5.
- **Characters:** one real character with a turnable avatar, Lineage, school, Path, level and a progress summary. Slots 2–3 are marked unavailable. There is no multi-save, deletion or slot purchase (0.6). No persistence was restructured: save **v35** only adds `Identity.Creation` (Awaken / School / Done). Existing profiles migrate to Done and are never re-rolled.
- **Lineage Awakening Chamber:**
  - a free initial roll over every rarity, Divine included;
  - the roll is **saved before it is revealed**; pressing Awaken only reveals it;
  - repeated Awaken presses, "Reroll", numbers and named lineages are all ignored (Studio: Skykin stayed Skykin), and reconnecting, Back or restarting show the same sealed result (`tests/Entry048`, 25 cases);
  - odds are shown exactly as rarity cards, each rarity's total plus each lineage's share (1 in 700 per Divine lineage);
  - all 49 lineages can be browsed with a rarity filter, with placeholder 3D models (turn, closer / farther).
- **School selection:** the 7 schools in a grid. Hover, tap or keyboard / gamepad focus previews the school's identity, playstyle, characteristics and representative spells in a reusable demonstration area. Preview and confirm are separate (Choose, then "Yes, choose … for good"). The school is stated to be distinct from the Arcane Path. The chosen school spell lands on hotbar slot 1.
- **Flow verified:** main menu → Characters → chamber → Awaken → school → protected prologue → Tavern (screenshots 20–23, 27).
- **Post-tutorial lineage acquisition:**
  - a Tavern "Lineage services" altar opens Character › Lineage, showing your 3 lineage slots (active + 2 archive), small lineage models, the storage card and the store link;
  - tickets, mock premium rolls, guaranteed mock purchases, Shard redemption and pending claims (nothing replaced silently) are unchanged from B14, which verified them;
  - real Robux stays disabled (screenshot 26).

### A.3 Inventory and equipment (§7)

Items › Inventory (key **I**, the dock's Items button):
- **Status card:** at home, Ghost, Red or Watch, plus the armed-sigil line.
- **Equipment doll:** Wand / Armor / Trinket / Bag around a turnable avatar, with the 6 spell slots (filled, empty or locked, each with its reason).
- **Numbers card:** gear score (with what it means), health, armor, mana, bag and spell slots, plus the full stat sheet.
- **Grids** with sizes (2-slot items span two cells): bag (packed or carried), Soulbound Pouch, stash, Eternal Vault, recovery inbox. A coloured strip shows what death or arrest would do; corner marks show unidentified, cursed, enhanced and favourite.
- **Inspector, opened under the item you select:**
  - rarity, condition, tier and purpose;
  - its location, and "If you fall / If arrested";
  - traits and restrictions;
  - a comparison with what you wear, plus the server's full comparison;
  - actions: equip / take off / pack / unpack / use / pouch / vault / drop (two taps, map only) / favourite.
- No new equipment category was invented.
- **Spells › Spellbook:** hotbar tiles, learned spells, tomes to study, replacement tomes, and spells not yet learned grouped by source; mastery stays on its tab.
- **Studio:** equipping changed the doll and gear score 0 → 1, and packing moved a coat into the bag (4/8 → 5/8) (screenshots 17–19).

### A.4 Page composition (§8)

Pages reworked from text lists into structured layouts:
- **Enhance:** item cards with the effect now and next, chance, guarantee and cost.
- **Progress:** standing bars and record cards.
- **Grimoire:** chapter cards with progress and the next reward.
- **People & places:** region chips and a 2-column grid, opening on the Tavern's 13 people instead of a 101-row list.
- **Social:** player cards first, privacy last.
- **Market:** a how-to header.
- **Odds:** shown as cards.
- **Inventory:** 100×56 cells with whole-word names, visible free cells, one spare row in big stores, and a numbers card instead of 11 px lines.
- **Book:** the panel is opaque, there is no blank band where a destination has no tabs, and titles don't repeat.

### A.5 Defects found and fixed during verification

1. **Load-time snapshots went to the wrong listener.** `CraftFeedbackController` (0.48 WP04) sorted first and took the load-time Inventory / Home / Profession snapshots: Roblox gives queued events to the first listener only. Symptom: no Inventory tab and an empty Enhance page until the inventory changed. It now starts after every owner; `tests/Ui048` guards this, and the guard immediately caught the new HomePagesController.
2. **The `I` key threw.** It called `GuiService:GetFocusedTextBox` (that method is on UserInputService).
3. **The Spells › Mastery tab never went live.** Its snapshot was sent before the menu listened; it is now requested at start.
4. **A research reason showed a district id** (`H.D03`); it now shows the district's name.

### A.6 Founder questions (answered by FA-0.48-04, see §B.1)

- **OQ-ENTRY-01, initial-roll probabilities.** `[DEFAULT]` = the existing premium distribution (10 / 20 / 30 / 23 / 12 / 4 / 1 %), shown exactly in the chamber with "may change before release".
- **OQ-ENTRY-02, lineage storage expansion price.** `[DEFAULT]` = the existing mock `ArchiveSlot` at 99 (cap 10); real Robux stays disabled.

Both are in `docs/audits/0.48/FOUNDER_DECISIONS.md`.

### A.7 Automated checks (final)

- StyLua clean.
- Selene: 0 errors.
- luau-lsp strict: 0 errors.
- Lune: **2615 / 2615**.
- Audits clean: `screens048` (149 surfaces), `handoff048`, `reconcile048` (540 rows, catalogues 65/65).
- `Features.Version` 42; save v35.

### A.8 Still owed (not self-certified)

- Human usability validation: the external playtest kit is unchanged.
- Touch and phone layouts in the Device Simulator and on devices; gamepad.
- Multiplayer: a squad in the inventory journey, two clients.
- Skipping the menu after a teleport (Neighborhood → Tavern), which only a published place can show.
- **Studio caveat:** the MCP mouse stopped reaching the game mid-session (the plugin asks for a Studio restart), so later buttons were driven by keyboard selection plus Enter, which fires the same handlers. Mouse hover previews still need a person with a mouse.

## 0. Revised result: player-experience reassessment and interface redesign

Directive: "0.48 Mandatory Player Experience Reassessment & Interface Redesign". Architecture: `docs/audits/0.48/UI_ARCHITECTURE.md`. Per-system reassessment against the 11 questions: `docs/audits/0.48/COMPREHENSION.md`. Screenshots: `docs/audits/0.48/screens/before/` and `screens/after/`.

### 0.1 Deficiencies found (before)

| Where | Deficiency | Screenshot |
|---|---|---|
| Menu | 8 groups and 22 tabs in two horizontal strips that clipped ("Progres…"), and a stray selected-tab button | `before/02`, `before/03` |
| Menu | opened on Settings: the first page a new player saw | `before/02` |
| Identity | one 109-row page: lineage, archive, tickets, Shards, evolution, dual, Paths and journeys in identical rows | `before/05` |
| Contracts | raw template ids ("W.Kills.60: 3/?", "D.ExtractItems.3") | `before/04` |
| Store / notices | raw SKUs and doubled full stops ("Can't buy LineageRare: … first..", "Mock purchase Shards100: Granted") | B14 |
| Path chooser | floating selection outline, blank band, clipped rows, raw stat ids | `before/00` |
| Ambitions / Bestiary | percentage-only steps ("Catalogue 25% of this chapter"), no how, where or reward | B14 |
| Spellbook | "0 spells learned" beside two spells on the hotbar, with no explanation | `after/07` caption |
| Vault & presets | unexplained terms (Soulbound Pouch, Eternal Vault, kits) and a column of identical buttons, some unlabelled | `after/08` caption |
| Atlas | recorded-site counts only; no answer to "where can I go" | `after/10` caption |
| Leaks elsewhere | furniture sources (`GDE.Pool.H.D02.Work`, `GDE.Recipe.113`), Watch quarters (`NorthWest`), spell and trial ids in notices, the onboarding goal id ("ChoosePath"), a raw user id on leaderboards | §0.5 |
| HUD | the wider Menu button covered the Emotes button | `after/01` |

### 0.2 Redesigned architecture

Organised by player intention, not by service:
- **The book.** Seven destinations on a vertical rail: Journal, Character, Spells, Items, World, Social, Settings.
  - Each has at most four sections on one row, under a where-am-I title (`Journal › Goals`) with Back and Close.
  - The first open lands on Journal › Goals; after that it opens where you left it.
- **Pages are cards.**
  - `Util/MenuKit` provides headings, explained cards with progress bars and actions, empty states that say what to do, and `go` rows.
  - `Util/Nav.open(destination, section)` is the one way into the book from anywhere: the Guide, ambitions, the dock, and cross-links between pages.
- **HUD.** It keeps health, mana, hotbar, gold and the Guide line.
  - A new dock (Journal · Character · Items · Spells, above Menu) gives one-tap access.
  - The dock steps back for 6 s after you are hurt and while a station or NPC window is open.
- **Display helpers.** `StatNames`, `DisplayNames`, `ContractText`, `QuestText` and `IdentityPreview` all fall back to words, never to the id.
- **Release unchanged.** Everything sits behind `Ui048`; flag off = the inherited 0.46 menu (`tests/Release047H`, `tests/Ui048`).

### 0.3 Navigation, before and after

| Player intention | Before | After |
|---|---|---|
| What should I do next? | Guide key or HUD card; menu opened on Settings | menu lands on **Journal › Goals**: recommendation, ambitions, pin an ambition |
| Who am I, what does it give me? | Character › Identity (109 rows) | **Character › Overview** (identity card, what it gives, records) |
| Lineages | same 109-row page | **Character › Lineage** (pending preview first, active, archive, every way to get one) |
| Paths | same page | **Character › Paths** |
| Ascension, Professions, Chronicle | 3 tabs in 2 groups | **Character › Progress** (one page, headed parts) |
| My spells | Magic › Spellbook (one count line) | **Spells › Spellbook** (hotbar, learned, study, replacements, how to get more) |
| My items | Possessions › Vault & presets | **Items › Vault & presets** (explained cards) |
| Quests and contracts | Adventure › Quests / Contracts (text rows, ids) | **Journal › Quests / Contracts** (cards) |
| Where can I go? | Adventure › Atlas (counts) | **World › Atlas** (regions, gear tier, level, how to travel) |
| Grimoire, Directory, Home | split across Magic / Adventure / Home | **World** |

### 0.4 Corrections in this pass

1. **The book:** rail, at most 4 sections, where-am-I title, landing on Goals, Back, no clipping. Keyboard / gamepad selection now survives a page redraw (it pointed at a destroyed button before; checked in Studio).
2. **Character:** split into Overview, Lineage, Paths and Progress, and written as explained cards.
3. **Pending lineage preview (founder item):** identity, rarity, family, lore, what it gives, a signed comparison with the active lineage, what each replace choice would lose, and Replace / Discard buttons (Studio: `after/04`).
4. **Guaranteed lineage purchases (founder item), mock only:**
   - 7 products, `LineageCommon` … `LineageDivine`, at 49 / 79 / 129 / 249 / 449 / 799 / 1499 R$;
   - the store lists every lineage of that rarity with its benefits;
   - the purchase is refused if the rarity is wrong, the lineage is already owned, a claim is pending, or you are not in the hub.

   Studio: Cinderfolk and Infernal archived; Emberkin pending; a Divine purchase refused while the claim is pending. Purchases are also refused during the tutorial, with a readable reason.
5. **Premium roll price:** corrected to 49 R$ (`LineageRoll`).
6. **Stale Aether Shard balance:** the identity snapshot is re-sent after a granted mock purchase. Studio: `Shards100` showed 100 at once.
7. **Journal › Goals:** the Guide's recommendation and the ambitions as cards. Show me the way closes the book so the beam is visible, and the page redraws when the Guide changes.
8. **Ambitions, Guide and Bestiary are actionable** (guidance lane):
   - every ambition card carries how, counts, a progress bar, the next step, where, the next entries, the reward and Open / Show the way;
   - percentage-only steps are gone ("Catalogue 5 of 17 entries (25%): 250 gold");
   - the Bestiary explains discover versus catalogue and names the next creatures by habitat;
   - spoiler rules: unseen secrets are counted, never named, and bosses are suggested only once seen.
9. **Quests and Contracts:**
   - **Quests** are cards with the objective, progress, giver and place, the reward and a pin.
   - **Contracts** are cards with the objective, place, reward, difficulty and progress bar, and the reroll and capacity rules.
   - Authored contract offers now carry their player text and reward kind; before, they were blank / "No reward".
10. **Spells › Spellbook:** where hotbar spells come from, what learning keeps, every route to a spell, and a link to pin one.
11. **Items › Vault & presets:** what the pouch, vault and presets do and their rules. "Buy missing" and "Refill" now say which preset they serve.
12. **World › Atlas:** the regions, their gear tier and the level they open at, and how to start an expedition.
13. **HUD:**
    - the contextual dock;
    - Emotes moved clear of the wider Menu button;
    - card buttons got their own face and outline (they blended into the card);
    - an unsupported glyph (rendered as "▯") was replaced.

### 0.5 Terminology and identifier fixes (language lane)

New helpers: `Shared/Util/DisplayNames` and `ContractText`, plus `Config/Strings048/Language`. The regression test `tests/Language048` covers:
- (a) no string contains an id-shaped token;
- (b) every content id resolves to a readable name that is not id-shaped;
- (c) client and server scans for ids interpolated into labels or notices. Its allowlist is now empty.

| Before | After |
|---|---|
| "W.Kills.60: 3/?" | "Scourge of the wilds" · "Defeat 60 enemies on expeditions" · "600 gold · 400 XP" |
| "D.ExtractItems.3 complete!" | "Small haul complete!" |
| "Can't buy LineageRare: … first.." | "Can't buy Chosen Rare lineage: finish or skip the tutorial first." |
| "Mock purchase Shards100: Granted" | "Mock purchase, 100 Aether Shards: granted." |
| "district loot (GDE.Pool.H.D02.Work)" | "loot found in Hollowmere, district 2" |
| "crafted (recipe GDE.Recipe.113)" | "crafted at your home Workshop" |
| "NorthWest" (Watch bounty) | "north-west quarter" |
| "Spell mastery: FrostBolt …" / "SpellTrial: 12.34 s." | "Frost Bolt" / "Spell trial: 12.34 s." |
| "Suggested next goal: ChoosePath" | removed under Ui048 (Goals owns it); flag-off shows the goal's sentence |
| "user 123456 - 500" (leaderboard) | "a player on another server - 500" |
| "healBonus +12%" | "Spell healing +12%" (B14) |
| store row "LineageRoll (Random) - 149 (mock)" | "Lineage roll · 49 Robux (mock)" |

### 0.6 Lineage system against the approved design (update of §4a)

These rows of the §4a table changed:
- **Guaranteed purchase of a chosen lineage, by rarity:** now **implemented as a mock** (§0.4 item 4).
- **Premium roll price 49 R$:** now **corrected**.
- **Preview before replacing:** now **implemented** (§0.4 item 3).
- **Stale Shards after a mock purchase:** **fixed**.

Unchanged:
- real Robux purchases stay **not built, by rule** (A24);
- the PolicyService eligibility check is a fixed "allowed" mock until real purchases.

`tests/StatNames048` covers the prices, the grant through IdentityService (non-yielding, inside the claim), the snapshot refresh and the readable preview.

### 0.7 Replacement tome transaction (founder item), Studio

| Step | Result |
|---|---|
| Ground Conduit, never learned | listed at 150, first purchase charged 150 |
| Study the tome | spell learned, copy consumed |
| Known, no copy held | replacement quote 25 |
| Known, a copy held | full price 150 |
| Tavern shop window | the same quote as `SpellbookSnapshot` |

### 0.8 Connected Studio journeys (PC, Rojo-synced, mock save, `Gameplay` profile)

From a fresh character, using ordinary interactions (dock and rail buttons, tabs, card actions):
1. **Hub:** HUD with the dock during the opening lesson (`after/01`).
2. **Journal:** Goals, then pin Earth Spike from "Pin an ambition", which gives an actionable card (`after/02`); then Quests (`after/05`) and Contracts (`after/06`).
3. **Character:** Overview (`after/03`) → Lineage, empty state → mock purchases → pending preview, live redraw (`after/04`).
4. **Spells › Spellbook** (`after/07`) → "Change equipment" → Items › Vault & presets (`after/08`). This cross-link works.
5. **Items › Store:** guaranteed lineage rows (`after/09`).
6. **World › Atlas:** regions (`after/10`).
7. **Refusals:** purchases during the tutorial are refused with a readable reason.
8. **Selection:** keyboard selection survives a redraw (a rail rebuilt by a snapshot keeps the selection on the new button).

Earlier in 0.48, B01–B14 covered:
- spellcasting (B01, B02);
- expedition, extraction and recovery (B05, B07);
- learning (B14).

They were not re-run on the redesigned menu.

**Not verified in Studio:**
- touch layout and narrow screens (the rail narrows below 760 px; this was not driven);
- gamepad;
- a second resolution;
- two-client social.

**Test-tool limitation:** after any real or simulated mouse input, Roblox leaves keyboard selection mode, so a programmatic Enter no longer activates the selected button. Keyboard activation is therefore verified only where no mouse input came first.

**Finding:** the tutorial dialogue also takes Enter to advance its lines, which competes with keyboard menu use. Recorded for the 0.5 input pass; not changed.

### 0.9 What still needs humans, devices and multiplayer

Technical verification is not usability validation. Owed:
- a **moderated first-session playtest** with players new to the game (`PLAYTEST_KIT.md`), against `COMPREHENSION.md`;
- **real phones and tablets**: touch targets, the dock on small screens, the narrow rail, safe areas (0.6);
- **gamepad and keyboard-only** navigation (0.6);
- **two or more clients**: squads, trades, visits (0.6);
- the systems still marked **Open / Partial** in `COMPREHENSION.md`:
  - housing, crafting, research and professions pages;
  - Ghost / Red / Watch explainer;
  - a currency explainer;
  - mastery and ladder pages.

### 0.10 Authority and handoff to 0.5

**The 0.5 visual team keeps full creative authority to redesign layouts, the HUD, navigation, composition and presentation.** 0.48 is a functional foundation, not an immutable template.

What 0.5 must preserve:
- the gameplay semantics;
- the accessibility outcomes (readable names, no ids, captions, one modal, touch parity);
- the capabilities every page exposes;
- the usability outcomes tested here.

The contracts that make a redesign cheap are `Util/Nav`, `Util/MenuKit`, `Config/MenuGroups048` and the display helpers. Broken usability was fixed now, not deferred to 0.5.

## 1. Evidence at a glance

| Check | Result |
|---|---|
| Full Lune suite, final tree (`tests/run --jobs 3`) | **2545 tests** after the reassessment: 2544 passed on the full run; the 1 failure (a `tests/Ui048` check matching a line the selection fix changed) was fixed and the spec re-run green (40/40). Before the reassessment: 2518 |
| StyLua / Selene / luau-lsp strict | clean / 0 errors / 0 errors |
| `tools/audit/reconcile048.py` | clean: 540 status rows; GDE 128 active / 4 inactive; 65/65 catalogues |
| `tools/audit/screens048.py` (interface register) | clean: 143 surfaces (5 new book sections), all 43 inherited screens mapped |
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

## 8. Decision

**Accepted by FA-0.48-04 (2026-12-05)**, subject to the §B corrections, which are done. `integration/update-0.48` is merged into `main` and tagged `v0.48`. Nothing is published, and no production flag or profile changed.
