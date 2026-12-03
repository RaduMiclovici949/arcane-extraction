# Arcane Extraction 0.46: Final Gameplay Baseline and Design Delta

**Status:** founder-accepted 2026-12-03 (`main`, tag `v0.46`). This folder describes what the game **actually does** at 0.46: mechanics, numbers, persistence, flags, architecture and limits. It also records what changed since 0.45. It is written so that a designer can reconcile the 0.47, 0.48 and 0.49 Master Bibles against the real game without reading the repository.

**How to read the numbers.** Every number comes from a config or rule file, and that path is given next to it. Values marked **provisional (autonomous design)** were chosen by Claude under the founder's delegated creative authority. They are approved as **provisional development defaults** and are open to reconciliation and to the 0.65 balance pass. Everything else traces to an approved source (0.3 v1.1, 0.4.2 F01–F07, 0.45, founder decisions). Chapters 01 and 02 are generated from the accepted register and the real config (`tools/audit/baseline.py`, `tools/audit/defaults.luau`), so they match the code at `v0.46`.

| Part | Contents |
|---|---|
| this file | scope, delta summary, persistence, feature flags, architecture, cross-system dependencies, autonomous decisions index, limitations and gates, reconciliation checklist |
| [01-requirements-by-system.md](01-requirements-by-system.md) | every one of the 984 audited requirements, grouped into 15 systems (combat, enemies, NPCs, world, law, quests, items, inventory, economy, housing, progression, social, interface, persistence, other), with final status and how the game implements it (module, config, numbers, verification); rows built or corrected in 0.46 are marked |
| [02-config-defaults.md](02-config-defaults.md) | every scalar default the game runs with, from 61 config modules, marked **0.46** (added or changed) and **Provisional** (holds autonomous-design defaults) |
| [`docs/UPDATE_0.46.md`](../UPDATE_0.46.md) | the acceptance report: requirement accounting, coverage per area, defects, evidence, the full autonomous-design log |
| [`docs/audits/0.46/`](../audits/0.46/README.md) | the machine-readable register (984 requirements with status and evidence) and the entity tables |

## 1. Scope and sources

- **Starting point:** 0.45 (`v0.45`, `657fba4`, save v20). **Accepted point:** 0.46 closure `c09b778` (documentation `a307f87`), merged into `main` as `v0.46`, save **v27**.
- **Governing sources:**
  - 0.3 FINAL HANDOFF v1.1 (A01–A24, final decisions, master design, gameplay contracts, balance, monetization, journey);
  - 0.4.2 (67 founder decisions, F01–F07, integration contracts, world and systems, QOL, content catalogs);
  - 0.45 records;
  - founder decisions QA46-01, QA02 and FD46-01..06;
  - the delegated creative authority (2026-12-03).

  Hashes are in [`docs/audits/0.46/SOURCES.md`](../audits/0.46/SOURCES.md).
- **Register at acceptance** (984 atomic requirements, one final status each):

  | Status | Rows |
  |---|---|
  | Runtime (Studio) | 119 |
  | Automated | 500 |
  | Static | 267 |
  | Gated | 8 |
  | Deferred | 56 |
  | Not applicable | 34 |
  | Partial / missing / incorrect / disconnected | 0 |

  All 212 gaps found by the audit are corrected.
- **Content counts:** 220 quests, 101 NPCs, 384 items, 32 enemy types, 8 bosses + 9 event variants, 28 event variants, 20 secrets, 62 spells, 36 recipes, 4 regions, 4 neighborhoods.

## 2. Design delta at a glance (0.45 → 0.46)

New player-facing systems:

| Area | What 0.46 added or changed |
|---|---|
| Combat | wind-ups and heavy-hit interrupts; crowd-control diminishing returns; heal over time; sprint / crouch / dodge; wand strike when out of mana; stat sheet; damage numbers; spells allowed while flying; spell knowledge (learned tomes, A10) and replacement tomes; spell mastery ranks by XP |
| Enemies | shared state machine Idle → Chase → Telegraph → Attack → Leash with visible intent badges and ground telegraphs; ranks Minion / Soldier / Veteran / Elite add tactics; hazard zones and combos; night enemies; individual respawn; bosses scale by group size; Mythical / Divine draws from bosses (FD46-02) |
| NPCs | route networks + pathfinding; simulation only near players; danger responses (shelter / flee, observe / report, investigate); noise; more dialogue; FD46-06 duties (investigator cases, gate guard, duel instructor) |
| World | 20-minute day and a weather set; Waygate camping rules; safe arrival; destructible doors and windows; multi-stage treasure hunts; district shown in event announcements; universe-wide find announcements |
| Law | crime consent (first crime of each kind is confirmed); legal hunting of wild creatures as a Ghost; individual crime; marked hostile-camp boundaries; lootable remains; corrupt-officer path; 3 s surrender hold; Watch admission at level 20, Watch ranks with an issued kit and Watch XP; hub bounty board (districts only); arrest bounty |
| Quests | journal + scene replay; prerequisite chains; optional hints and waypoints; quest pins; squad co-op credit (43 quests); Ascension trials 1–10; rule: post-Prologue story recover quests have a legal and a criminal branch (FD42.20); item inspection shows "Needed by / Reward of" |
| Items | Mythical / Divine collectibles with risk-based rates (FD46-02) and permanent provenance certificates; disclosed curses (Hollow Heart); Star Shard (FD46-04); owner-reserved overflow drops (QA46-01); container refresh; tier-up gear; theme-aware regional tier shift (no empty containers) |
| Inventory | vault expansions to 300; recovery inbox (rewards never lost); bulk sell / salvage / move with versioned quotes; View All Storage; compare + undo; favorites / locks; in-run equip; drops + ground bag; named presets + buy-missing; consumable refill; context menu and drag-and-drop |
| Economy | gold-bought Restoration Sigils; shop rotation; shards (grants + redemption); Veiled Exchange; two-sided trades, gifts, buy orders, saved searches, price context, scam warnings, trade privacy, purchase history; mock monetization set (flag off, never real) |
| Housing | neighborhood relocation through the property clerk (FD46-01, resolves KI-045-08); house themes; free furniture placement (move / rotate / undo); furniture from crafting and loot; timed crafting; research queues; businesses (replace the Alchemy Lab); showcase, property directory, visiting; Community Hall (noticeboard, collect-all, jobs, regional facilities); Practice Yard + a Tavern training dummy |
| Progression | corrected XP rules (level gold, rested XP, records, mastery); Path unlocks; Essence Archive, lineage tickets, identity switching; Ascension ranks I–X; 24 achievements + wearable titles; five factions; leaderboards; Grimoire (9 chapters, entry states, milestone rewards); four new cosmetic slots |
| Social | squads of 3; loot requests; team duels 2v2 / 3v3; trials; recent / nearby players; privacy and blocking; emotes; inspect |
| Interface | saved settings (text scale, colour-blind, captions, camera, notifications, HUD toggles); key remaps; gamepad; touch layout + mobile touch bar; map / minimap / compass / markers; deploy preview; unstuck; menu tabs (Quests / Grimoire / Atlas / Chronicle); death recap + XP debrief; staged 14-step tutorial; all player text in `Config/Strings` |

## 3. Persistence (save schema)

Each version is one `Util/SaveMigrations` step. Every step is idempotent and write-if-absent: no legitimate data is lost, and future versions are refused by `SaveGuard`. The template is `src/shared/Config/Data.luau`; nested shapes are validated by `SaveGuard.RECORDS`.

| Version | Added or changed | Owner |
|---|---|---|
| v21 | `Spellbook.Learned`: every tome held outside a run is learned (A10) | SpellbookService |
| v22 | `Conduct`: first-crime confirmations (GC B.1) | CrimeConsentService |
| v23 | `Extras.Records` + lifetime totals; `Settings.Prefs`; `Recovery.Inbox`; `Social.Recent`; `Identity.Paths` / `Archive` / `Tickets`; `Law.WatchXP`. Spell mastery becomes XP (old cast counts × 10); the rested XP pool becomes rested seconds (old pool restarts at 0) | ProgressionService, SettingsService, InventoryService, SocialService, IdentityService, WatchRankService |
| v24 | gold-bought Sigil coverage, buy orders, gift counter, saved market searches, social privacy (default = everyone) | SigilService, BuyOrderService, DirectTradeService, TradeService, SocialService |
| v25 | achievement counters in `Stats`; Veiled / Grand Exchange reputation; achievement titles become wearable cosmetics | AchievementService, ProgressionService, UnlockService |
| v26 | `House.Theme`, `House.Decor`, `Research.Queue`, `Crafting` jobs + tracked recipes, `Businesses`, `Estate`. An Alchemy Lab converts free to the Potion Distillery business at the same tier (FB.25) | DecorService, ResearchService, CraftingService, BusinessService, EstateService |
| v27 | `Cosmetics` slots WandSkin, CastEffect, ImpactEffect, ExtractEffect (empty) | UnlockService |
| (no bump) | `Onboarding.Tutorial` (optional record, created for new players); Mythical / Divine item instances carry `pv` (provenance certificate) | TutorialService, InventoryService |

## 4. Feature flags

Release defaults did not change in 0.46: a published server still runs the 0.45 configuration. The **gameplay profile** (`Config/Features.Profiles.Gameplay`, Studio `FeatureProfile = "Gameplay"`) is the intended configuration. Turning any flag on outside Studio needs that flag's gate plus founder authorization.

| Flag | Since | Release default | Gameplay profile | Gate / reason off |
|---|---|---|---|---|
| `Achievements` | 0.3.9 | off | on | achievement tests + Studio run |
| `Admission` | 0.3.2 | off | on | WP3 admission tests + published travel test (B1) |
| `Ascension` | 0.3.6 | off | on | founder approval of the reset policy + full dry run + interrupted-reset recovery test |
| `AuthoredWorld` | 0.4 | off | on | isolated Studio runtime bindings and B1 published travel |
| `AutoFill` | 0.3.10 | off | on | Studio fill run (deferred multiplayer verification: 0.6) |
| `CombatModel` | 0.3.9 | off | on | combat calibration: human 1v1/3v3 TTK in Studio + founder approval of the damage change |
| `Contracts` | 0.3.6 | off | on | WP7 contract tests + Studio accept/complete/claim run |
| `CrimePolicy` | 0.3.0 | off | on | WP5 action matrix + 2-3 client Studio run |
| `DisconnectBody` | 0.3.10 | off | on | B1 published universe (real DataStore marker + reconnect) |
| `Downed` | 0.3.9 | off | on | 2-3 client Studio run (revive, finish, arrest, bleedout races) + B2 |
| `Duels` | 0.3.9 | off | on | 2-client Studio duel run (consent, no death, no rewards) |
| `Encounters` | 0.3.9 | off | on | encounter tests + Studio boss run + bound arena anchors (crosswalk G0-02) + multi-client contribution run |
| `Enhancement` | 0.3.9 | off | on | enhancement tests + Studio enhance run + economy sign-off on costs |
| `ExtraStorage` | 0.3.9 | off | on | storage tests + Studio move run + load-time ledger audit clean on migrated profiles |
| `GearRarity` | 0.3.10 | off | on | rarity tests + Studio loot run + economy sign-off |
| `HollowmereAdditionalGates` | 0.4 | off | on | verify the three new gate routes and completed extraction in the isolated test universe |
| `Identities` | 0.3.1 | off | on | WP2 identity tests + Studio roll/choose run + combat calibration sign-off |
| `Leaderboards` | 0.3.10 | off | on | published test universe run (B1: real ordered stores) |
| `LivingNpcs` | 0.3.9 | off | on | NpcRoutine tests + Studio walk run on bound anchors + server budget check (WP3-01) |
| `LivingWorld` | 0.3.3 | off | on | WP4 scheduler/contribution tests + Studio event run + low-population check |
| `Market` | 0.3.5 | off | on | escrow on real DataStore profiles + crash-at-every-step test in the published test universe + security review |
| `Monetization` | 0.3.8 | off | **off** | real-money products are a release gate (A24); mock purchases are a separate Studio check |
| `Onboarding` | 0.3.7 | off | on | WP8 tests + fresh PC and mobile Studio run + formative playtest |
| `ProgressExtras` | 0.3.10 | off | on | progression tests + Studio run |
| `Property` | 0.3.10 | off | on | property tests + Studio Neighborhood run + migrated-profile ledger audit |
| `RegionAstralDominion` | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| `RegionMoonspire` | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| `RegionSilverport` | 0.3.0 | off | on | WP3 admission + published travel test + bound content |
| `RestorationSigils` | 0.3.2 | off | on | WP3 sigil tests + multi-client death/extract race run (B2) |
| `RetireFishing` | 0.3.0 | on | on | founder decision (approved) |
| `Social` | 0.3.9 | off | on | 2-3 client Studio run (squad-only pings, inspect privacy) |
| `SquadComms` | 0.45.0 | off | on | Studio channel run + 2-3 client membership test (multiplayer: 0.6) |
| `Voice` | 0.3.10 | off | **off** | native voice eligibility needs real eligible accounts (0.6) |
| `VoiceChannels` | 0.45.0 | off | **off** | custom voice wiring needs real eligible accounts (0.6) |

Flag couplings:
- `Onboarding` (tutorial) assumes `CrimePolicy`.
- Region flags assume B1.
- `Monetization` assumes A24 (mock purchases only until then).
- `Voice` and `VoiceChannels` assume real eligible accounts (0.6).

## 5. Architecture changes

The rules are unchanged: one owner per save field; remotes only in `Shared/Net`, validated types → range → rate → state → rules; config is data; `--!strict`; one module per feature. 0.46 added 153 source modules (services, controllers, utils, configs). The full list with owners is in `CLAUDE.md` § "Update 0.46 record"; the save fields each one owns are in section 3.

New engineering standards (`docs/CODING.md` checklist):
- **Strings:** player text lives in `Config/Strings` (851 keys at 0.46) and is read through `Util/Text`. A source scan test rejects new inline literals.
- **Touch:** touch actions go through `Client/Util/TouchActions`.
- **Register:** requirement status changes go through the register workflow.
- **Provisional values:** invented values are marked `[DEFAULT] (<version> autonomous design)`.
- **Tests:** 808 Lune tests (461 at 0.45), including permanent completeness tests. They fail if a catalog row loses its runtime binding, a flag leaves the gameplay profile, a container pool goes empty, a migration step is skipped, or a string key is missing.
- **Studio-only debug hooks:** `DebugPromptTrigger`, `DebugSetLoadout`, `DebugInventoryRefresh`, `DebugTreasureMap`, `DebugMockPurchase`, `DebugStartEncounter`, `DebugStartEvent`.

## 6. Cross-system dependencies a redesign must respect

| If you change… | …you also affect |
|---|---|
| Ghost / Red rules (StateService, CrimePolicy, CrimeConsent) | legal hunting, looting rights (`CanLoot`), selling (a Ghost sale turns Red), tutorial Loot / Crime steps, story quest branches (FD42.20), Watch arrest, bounty board, extraction rewards (Red extraction reputation) |
| Item rarity / Mythical / Divine | jackpot rates per source (`Config/Jackpots`), provenance certificates, universe announcements, gear score / admission, Grimoire Artifacts chapter, market valuation |
| Bag / stash capacity | recovery inbox routing (`InventoryService:Deliver`), owner-reserved drops (QA46-01), vault expansion prices (`VaultRules`), bulk quotes, presets buy-missing |
| XP sources and level curve | level gold, rested XP, Path mastery, Ascension XP growth, Watch admission (level 20), relocation level gates, business unlock levels, tutorial pacing |
| Ascension | resets (items, recovery inbox, property back to Willowbrook) vs. what survives (secret claims FD46-03, cosmetics, titles, Grimoire markers); trials; rank rewards; open trades block Ascension |
| Region tiers | container tier shift, admission, relocation tiers, Community Hall facility tier = max(house tier, neighborhood tier) |
| Housing businesses / crafting / research | offline accrual caps, Builder collect-all, the jobs overview, crafting recipes using regional materials and Star Shards |
| Enemy behavior config | tutorial Attack step, legal hunting, contract kill counts, boss participant scaling, night spawns |
| Strings / UI text | `Config/Strings` keys and `{placeholders}`; tests compare some English text |

## 7. Autonomous design decisions (approved as provisional defaults)

The full table with file locations is in [`docs/UPDATE_0.46.md` § Autonomous-design log](../UPDATE_0.46.md#autonomous-design-log). The topics:
- relocation prices and gates;
- Mythical / Divine rates;
- Star Shard use;
- FD46-06 NPC functions;
- provenance format;
- the story-branch rule;
- treasure hunt stages;
- vault expansion prices;
- enemy behavior numbers;
- NPC simulation, routes and noise;
- hub bounty expiry;
- the Watch kit;
- the housing set (themes, furniture, businesses, Community Hall, research queues);
- the progression set (achievements, factions, identity shard costs, leaderboards, trials, Grimoire);
- cosmetic slots;
- arrival, camping and destructible values;
- the announcement cooldown;
- expedition, squad and trial limits;
- small talk, dialogue and loading text;
- the tutorial step set and timings.

In code, each one is marked `[DEFAULT] (0.46 autonomous design)` or "Claude 0.46"; `grep` finds them.

## 8. Limitations, gates and deferrals still tracked

- **External gates:**
  - B1, published travel / persistence: regions after Hollowmere are off for release until it passes.
  - B2, real multi-client play (0.6).
  - Voice eligibility (0.6).
  - A24, real purchases (all products are mock).
  - MemoryStore features have only run on their Studio fallback.
- **Register:** 8 gated rows ([UPDATE_0.46 §26](../UPDATE_0.46.md#26-external-limitations)) and 56 deferred rows assigned to 0.47 CD, 0.5 ENV, 0.6, 0.65 BF and 0.7 SA ([§27](../UPDATE_0.46.md#27-deferred-requirements)).
- **Known limits** (KNOWN_ISSUES):
  - the tutorial needs `CrimePolicy`;
  - rule-helper reason strings are not yet centralized;
  - provenance and the tutorial store lock are covered by automated tests only;
  - mobile was checked in the emulator only;
  - art is greybox;
  - boss respawn is a per-server timer (KI-045-07);
  - Ghost Lantern / Nightshade "ghost time" traits have no effect (KI-045-01 follow-up for 0.47).

## 9. Reconciliation checklist for the 0.47 / 0.48 / 0.49 Master Bibles

For each future rule, decide one of: **keep the 0.46 behavior**, **replace it** (founder decision; supersedes a provisional default), or **extend it** (additive). Check in particular:

1. **Provisional defaults.** Every number in section 7 is open. A bible value that differs is a replacement, not a conflict.
2. **Save schema.** Anything that changes the meaning of a v21–v27 field needs a migration that keeps existing data. New fields start at v28.
3. **Crime model.** 0.46 enforces crime consent, legal hunting and the story-branch rule. A bible that assumes automatic crime, or Ghost looting without `CrimePolicy`, conflicts.
4. **Mythical / Divine.** The eight collectibles exist with rates and certificates. New ones must fit `Config/Jackpots` sources and the provenance rules.
5. **Neighborhood progression.** Relocation exists (FD46-01). A bible that adds a different move mechanic must say what happens to relocated players.
6. **Ascension.** Ranks I–X, trials and what resets are implemented. Changes must state the effect on players already ranked.
7. **Businesses** replaced the Alchemy Lab (FB.25). Production buildings in a bible map onto businesses.
8. **Tutorial and onboarding.** There are 14 steps with a Ghost-or-Red decision. New early-game content must slot into `Config/Tutorial` or replace it.
9. **Monetization.** Products exist only as mock SKUs behind `Monetization`. Any real product still needs A24 and PolicyService rules.
10. **Ghost-time traits** (KI-045-01) and the 0.47 CD01–CD15 items in the founder register are already assigned to 0.47.
11. Use [01](01-requirements-by-system.md) to find the current rule for a topic (search the requirement id or keyword) and [02](02-config-defaults.md) for its numbers. A bible rule with no matching requirement is new scope; one that contradicts a VERIFIED row is a change that needs a founder decision.
