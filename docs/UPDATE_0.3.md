# Update 0.3 "The Living World": implementation record

Source: `Arcane_Extraction_0.3_FINAL_HANDOFF_v1.1` (ZIP SHA-256 `95defb8e…96ca6d`), mainly FINAL_DECISIONS, APPROVED_DEFAULTS_A01_A24, CURRENT_EXECUTION_AND_COORDINATION, CROSS_UPDATE_CONTRACTS_0.4.2 and specifications/IMPLEMENTATION_PLAN. Owner: Claude, branch `feature/update-0.3`, worktree `worktrees/claude-0.3`. Shared contracts: `docs/coordination/v1` (Codex-owned; read-only here).

## G0 (entry gate): waived by the founder

- **2026-11-30, founder (in session): "skip g0 consider it done".** Recorded as a founder waiver, not as evidence.
- Baseline: 0.25 `main` = `46c274b13d59ca2b5e83b8541175afbf2daf0e90` (GitHub checks passed). 0.3 branch base `0fbacae` (coordination setup).
- **Still NOT RUN:** B1 (published test universe: travel, persistence, rejoin) and B2 (2-3 client Studio). Consequences we keep regardless of the waiver:
  - every new high-risk system ships behind a flag that defaults **off** (`Config/Features`);
  - nothing is enabled outside Studio until its own gate (tests plus the runtime evidence named on the flag) passes;
  - no production data, no publishing, no real purchases.

## Feature flags

`Config/Features` (version 1), read through `Shared/Util/FeatureFlags`.
- An unknown name is an error.
- A config entry with `retiredBy = "<Flag>"` is retired while that flag is on.
- Studio-only override: Workspace attribute `Feature_<Name>` (boolean).

| Flag | Default | Gate to turn on outside Studio |
|---|---|---|
| RetireFishing | **on** | approved removal (rollback = off) |
| RegionSilverport / RegionMoonspire / RegionAstralDominion | off | WP3 admission, published travel test, bound content |
| CrimePolicy | off | WP5 action matrix and a 2-3 client Studio run |
| Identities | off | WP2 identity tests, a Studio roll/choose run, and combat calibration sign-off |
| Admission | off | WP3 admission tests + published travel test (B1) |
| RestorationSigils | off | WP3 sigil tests + multi-client death/extract race (B2) |
| LivingWorld | off | WP4 scheduler/contribution tests + Studio event run + low-population check |
| Market | off | escrow on real profiles + crash-at-every-step test in the published test universe + security review |
| Contracts | off | WP7 contract tests + Studio accept/complete/claim run |
| Ascension | off | founder approval of the reset policy + full dry run + interrupted-reset recovery test |
| Onboarding | off | WP8 tests + fresh PC and mobile Studio run + formative playtest |
| Monetization | off | founder + beta policy/security/paid-power review; real receipts in the test universe |

## WP1: shared foundation (0.3.0)

**Scope delivered**

- **Seven rarities** (`Config/Rarity`): Mythical and Divine have a color, a reveal effect and default weight 0. The 0.25 loot odds are unchanged until calibration.
  - Rarity belongs to the item template, not the saved instance, so no save migration is needed.
  - "Epic and above" (salvage Essence) and "Legendary and above" (the server-wide announcement) now use rarity order.
- **Regions** (`Config/Regions`): H Hollowmere T1 L1 (Map1), S Silverport T2 L10, M Moonspire T3 L35, A Astral Dominion T4 L60. Only H has a map; the other three are flagged off.
- **Stable-ID crosswalk** (`Config/IdCrosswalk` v1, `Shared/Util/StableIds`), with statuses bound, pending, retired and legacyOnly. Unlisted ids keep their 0.25 identity.
  - Map1→H is **bound**.
  - Map2 and Map3 are **pending**: they are 0.2 placeholders and are not inferred from their names.
  - The FishingForDinner quest and the FishingPond building are **retired**.
  - Fish-theme items are **legacyOnly**: they still sell but can no longer be caught.
- **Startup config validator** (`Util/ConfigCheck`, run by `ConfigCheckService` Init). It checks cross-module references and value ranges: items, rarities and weights, loot extras, quests, shops, free claims, buildings, regions, flags and the crosswalk. Any problem fails Init, so the boot fails: no profiles load and players are kicked (0.25 BootGuard).
- **Crime-policy stub** (`Util/CrimePolicy` v1): the 0.25 rules expressed as data. Unknown actions, and WP5 actions that aren't built yet, are denied. Nothing calls it until the CrimePolicy flag is on (WP5).
- **Ledger and telemetry event contract** (`Util/LedgerEvents` v1): ItemCreated, ItemDestroyed, ItemMoved, GoldChanged, ReceiptCommitted and SettlementCommitted. Each event is validated and fanned out to subscribers after the change commits.
- **Receipts:** `Util/ReceiptLedger` (pure) and `ReceiptService` (owner of `Receipts`).
  - `Claim(player, key, kind, apply)` returns `committed`, `duplicate` or `rejected`.
  - `apply` runs non-yielding against a snapshot of the whole save, so an error or a yield restores everything and records nothing.
  - This is the receipt and claim primitive for quests (F01/F05), bosses (F02) and events (F03).
- **Save v9:** adds `Receipts = {}`. The v8→v9 migration step, SaveGuard `REQUIRED_SINCE` (Receipts = 9), the v9 fixture and the v9 shape are all recorded.
- **Fishing retired** (flag on):
  - FishingService and FishingController don't start, and no fishing spots or pond are built.
  - FishingForDinner isn't offered or accepted. Existing active entries and history stay, and the player can still abandon it.
  - New Fishing Ponds can't be built; existing ones stay in saves.
- **Not in WP1** (later WPs): marketplace, monetization, new maps, balance edits, final visuals.

**Migration and rollback**
- v8→v9 only adds a field.
- A 0.25 (v8) server **refuses** v9 saves as "future", so once a v9 save is written, 0.25 code must not serve it.
- Rollback means a forward fix on 0.3, or a v9-aware 0.25 hotfix that ignores `Receipts`. There is no blind downgrade.
- Fishing rollback: set `RetireFishing` off.

**Tests:** `tests/Foundation03.spec.luau`, 26 new tests:
- flags fail closed, and retirement works both ways;
- 7 rarities, and no Mythical/Divine rolls yet;
- regions and crosswalk;
- the live config validates, and 6 broken-config cases are each reported;
- ConfigCheckService fails boot;
- crime stub and ledger-event validation;
- receipt ledger: key bounds, no double record, pruning;
- ReceiptService: exactly once; rollback after a mid-apply error or a yield; rejects without running;
- save v9: migration, unknown fields and item ids preserved, v10 refused unchanged, v9 missing Receipts is malformed.

Existing tests changed only where the schema was intentionally bumped:
- the v7→current load test now expects v9;
- the characterization field history gained the v9 Receipts entry.

**Results** (pinned toolchain `-ToolDir shared-toolchain`): StyLua 0, Selene 0 errors / 0 warnings, Rojo sourcemap 0, luau-lsp 0 errors, Lune **202 passed / 0 failed**.

**Studio (run 2026-11-30, after Rojo connected):** PASS.
- Tavern: `[Server] Ready (22 services)`, profile loaded.
- Map (Map1): `Ready (37 services)`, 135 containers, **0** FishingSpot parts, profile loaded.
- No ConfigCheck problems.

**CI:** NOT RUN (not pushed).

### Service dependency changes
| Module | Depends on | Notes |
|---|---|---|
| ConfigCheckService (Common) | none (Util/ConfigCheck) | Init-only; failing Init fails the boot |
| ReceiptService (Common) | DataService | owner of `Receipts` |
| FishingService, FishingController | + FeatureFlags | inert while RetireFishing is on |
| QuestService, BuildingService, HomeController, MapBuilderService, NeighborhoodBuilderService | + FeatureFlags | retirement filtering |

### Handoff to Codex (shared contract)
- Region ids `H/S/M/A`, tier numbers and level gates match `Config/Regions`.
- Rarity strings are the 7 in `Config/Rarity.Order` (case-sensitive).
- Crosswalk v1 statuses are bound, pending, retired and legacyOnly, with namespaces map, quest, building and itemTheme.
- Receipt keys match `^[%w_%.:%-]{1,120}$`; for example `quest:<QuestId>:<instance>`, `boss:<BossId>:<encounterInstance>`, `event:<EventId>:<instance>`.
- Ledger event kinds v1 are as listed above.
- These are additive to `docs/coordination/v1`, and nothing there was edited. Proposed: Codex mirrors these enums in the v1 schema (additive, so v1 stays compatible).

## WP2: identity, combat model and equipment rules (0.3.1)

**Scope delivered** (representative slice: functional and tested, behind the `Identities` flag)
- **Catalogues** (generated from the handoff CSVs, stable ids, versioned):
  - `Config/Lineages`: 49 lineages, 7 families × 7 rarities, element bonus, secondary stat, gameplay and premium rarity odds.
  - `Config/Paths`: 12 Paths, primary and secondary, level 1–50.
  - Validated at boot by ConfigCheck:
    - one lineage per family and rarity;
    - each pool's odds sum to 100;
    - Mythical and Divine have 0 free-roll odds;
    - stats and elements exist;
    - recommended Paths exist.
- **Stat engine:**
  - 29 identity stats added to `Config/GearStats.Rules`, all additive.
  - `Config/StatCaps` holds the per-stat caps (healing 35%, speed 15%, crit 20%, HP/MP 20%, shield 25%, armor restore 10%, resist 30%, noise 45%, CDR and mana discounts 20%), plus the shared 50% additive damage cap, crit ×1.5, the 30% resistance cap and the wand tier multipliers.
  - `Util/IdentityStats` turns a lineage, Path and level into modifiers with sources `race:` and `path:`.
  - GearService combines them with gear through `Util/Modifiers`, with the caps applied.
- **Damage pipeline:** `Util/CombatMath` computes base × wand × (1 + capped additive), then expected crit, then capped resistance, with NaN, infinity and negatives guarded.
  - Live hits apply only the identity additive bonus (it is 0 with the flag off, so results are bit-identical to 0.25).
  - **Not live yet:** wand tier multipliers and crit (they change every damage number and are gated by combat calibration).
  - No global cooldown was added.
- **Live identity effects (flag on):**
  - element and damage bonus on spell hits;
  - spell healing bonus (consumables are excluded);
  - ground speed;
  - max mana %;
  - max health % (Humanoid MaxHealth, keeping the current health fraction).
  - Police runs keep 0.25 behavior (their stats are empty; issued kit is WP5).
  - Not wired yet, because their systems don't exist or belong to later WPs: noise, slow duration, burn resist and damage, shields, armor restore, trick stats and mana discounts.
- **IdentityService** (owner of save `Identity`, v10):
  - One uniformly random Common, rolled once on the server and **saved (confirmed) before it is revealed**.
  - An unconfirmed save is never revealed, so it can't be used to reroll a lineage the player has seen.
  - No reroll on reconnect.
  - The recommended Path comes from the lineage family. The free first choice uses `RequestChoosePath`, with checks in order: types, rate limit, revealed and flag, valid id, not already chosen.
  - Player attributes: Lineage, Path, PathChosen, PathLevel, PathRecommended.
  - The Path level is 1 until WP7 adds mastery XP sources.
- **Client:** `IdentityController` is a placeholder panel listing the 12 Paths with the recommended one first. It's gated on the server's `Lineage` attribute.
- **Enhancement rules** (`Util/Enhancement`, pure):
  - +1..+5, success 100/85/65/45/30%, with pity on attempt 1/3/4/5/6;
  - a failure keeps the level, and the per-item failure counter clears on success;
  - effects: wand ×(1 + 0.02·level), armor +1 HP per plate per level (A04), trinket +2% relative per level (A05).
  - No service grants enhancements until the WP6 economy exists.
- **Effective power v2 (shadow):** gear score × identity multiplier (sqrt of offense × defense), plus a versioned build fingerprint. With no identity it is exactly the 0.25 gear score.
- **Not in this slice** (carried to their owning WPs, nothing hidden): premium and gameplay lineage rolls and switching (WP9); the identity archive (A19, WP9); paid 5th/6th spell slots (WP9); gear rarity secondaries and sets (WP3/WP6 loot); mastery XP sources (WP7); presets (WP3).

**Save v10:** adds `Identity = { Lineage = "", Path = "", PathChosen = false, PathXP = 0 }`. The migration adds it empty and never rolls (rolls happen only on a live load with the flag on).
- SaveGuard requires Identity since v10; the fixture and shape are recorded.
- A v9 server refuses v10 saves as "future" (no blind downgrade).
- Rollback: turn `Identities` off. Saved identities stay and are ignored.

**Tests:** `tests/Identity03.spec.luau`, 22 new tests:
- catalogue counts and odds;
- the full **49 × 12 × levels 1/50 × 8 elements × 4 tiers** matrix (no modifier problems, caps respected, mastery never lowers a stat, a higher tier is never weaker);
- the Path formula and clamping, and unknown ids failing closed;
- the worked examples 30.36, 33.825 and 56.826, and Divine/Common = 1.122;
- caps and bad input;
- enhancement expected attempts and pity;
- effective power and fingerprint;
- IdentityService (flag off is inert; saved before reveal; an unconfirmed save is not revealed; no reroll on reconnect; uniform over the 7 Commons across 7000 rolls; the Path choice is accepted once and ignores invalid, repeated or pre-reveal requests).

Existing tests changed only for the schema bump (v7 now loads to v10; field history and shape gained v10).

**Results:** StyLua 0, Selene 0/0, Rojo 0, luau-lsp 0 errors, Lune **224 passed / 0 failed**.

**Studio** (Workspace `Feature_Identities = true`, Tavern): PASS.
- Rolled Windborn (Storm Common, +1% speed), saved and then revealed. Walk speed 16 → 16.16.
- The panel showed 12 Paths with "★ Stormcaller (recommended)".
- Choosing Wayfarer through the real `RequestChoosePath` remote set Path and PathChosen and hid the panel. Walk speed went to 16.64 (+4%: 1% + 3%).
- Two client bugs were found and fixed during this run: the panel wasn't parented to PlayerGui, and a client-side flag read happened before the Studio override was readable (the panel now gates on the server attribute).
- The flag attribute was removed afterwards.

**Combat calibration (gameplay gate, open):** the v0.1 probe already fails the T4 burst target (handoff). Human 1v1/3v3 TTK tests in Studio are **NOT RUN**, so `Identities` stays off outside Studio, and wand multipliers and crit stay unwired.

## WP3: expedition admission, ownership and settlement (0.3.2)

**Scope delivered**
- **Config/Expedition** (A11–A14, F07): extraction 8 s, 20 players and 4 police, 120 s reentry cooldown, 60 s disconnect, beginner protection (5 meaningful runs, a run counts if it lasted 60 s), storage sizes and sigil coverage (1000 gold).
- **Extraction is 8 seconds** (`Maps.ChannelSeconds = 8`, F07). This is an approved rule change and is live (not behind a flag).
- **Admission** (`Util/Admission`, pure; flag `Admission`, off). It checks:
  - the map is bound to an open region (crosswalk, Regions, flag);
  - wizard level ≥ the region's minimum;
  - every equipped item is at or below the region tier (A03);
  - the same-map reentry cooldown (A14).
  - `squadPower` returns the highest member's power.
  - QueueService uses it for every member in place of the 0.2 gear-score bracket while the flag is on.
- **ExpeditionService** (owner of `Expedition`, v11): a required settlement step, "Expedition", so it runs exactly once and atomically (0.25 H01). It counts meaningful runs (A13) and stamps LastMapId and LastSettledAt. Police runs don't count. The `Beginner` attribute is set.
- **Restoration Sigils** (A11; `Util/SigilRules` + `SigilService`, owner of `Sigils`, v11; flag `RestorationSigils`, off):
  - Arming is manual, outside a run, and needs a credit.
  - At run start the server snapshots the items the player brought.
  - The "Sigils" settlement step consumes one credit whatever the outcome.
  - On death it restores only items that are **both** in the snapshot **and** in the death's lost list, keeping their original uids, never bound items, most valuable first, up to the coverage. Items already owned again are never duplicated.
  - Nothing grants credits yet (rewards come in WP7, mock purchases in WP9).
- **Settlement records** now carry `StartedAt` and `Role`, so retried steps see the same facts as the first attempt.
- **Personal Vault is 50 slots.** The v11 migration raises smaller stashes and never shrinks a bigger one.

**Not in this slice** (recorded honestly; each needs systems or evidence that don't exist yet):
- The 60 s disconnect body, and terminal races between death, extraction and disconnect. These need 2–3 client tests (B2); today 0.25 behavior applies, where disconnecting while Red counts as a death on the next load.
- The police cap enforced in the map (WP5), and server directory and safe spawn (needs published places, B1).
- Quick slots, Soulbound Pouch, Eternal Vault, presets, and sequential reveal with loot-all (later WP3 follow-up or WP8 UX).
- Gear rarity secondaries, and downed, revive and surrender (WP5).

**Save v11:** adds `Expedition { Completed, LastMapId, LastSettledAt }` and `Sigils { Credits, Armed, RunId, Items }`, and raises StashSlots to at least 50.
- SaveGuard, fixture and shape are recorded.
- The characterization check of the historical migrations now allows StashSlots to grow, but never to shrink.
- Rollback: turn the flags off; extraction can go back to 5 s through config (with a founder decision). Saved data stays valid.

**Tests:** `tests/Expedition03.spec.luau`, 18 new tests:
- admission: open region, level, tier, reentry at 119 s vs 120 s, squad power, beginner and meaningful runs;
- F07 / A12 constants, and the vault migration both ways;
- SigilRules: only brought items that were lost, no bound items, no dropped items, value coverage, deterministic order;
- SigilService: death consumes one credit and restores the original uids; extraction consumes the credit only; a retry restores nothing more; an uncovered run is untouched; no duplicates;
- the expedition settlement step: counting, police excluded, cooldown stamp, admission facts.

**Results:** StyLua 0, Selene 0/0, luau-lsp 0 errors, Lune **243 passed / 0 failed**.

**Studio** (Tavern, `Feature_Admission` and `Feature_RestorationSigils` on): PASS.
- `Ready (25 services)`.
- Map2: "That region isn't open yet."
- Map1: admitted (then the Studio no-teleport message).
- Arming a sigil without credits: "You have no Restoration Sigils."
- `Beginner = true`.
- Flags removed afterwards.
- A sigil death run in a live map is **NOT RUN**: credits can't be granted in Studio without a debug hook. It's covered at service level.

## WP4: Living Hollowmere (0.3.3)

**Scope delivered** (flag `LivingWorld`, off)
- **World clock** (`Config/World`, `Util/WorldClock`; pure and deterministic): a 24-minute day starting at 06:00, night 20:00–06:00, and `Lighting.ClockTime`.
  - **Weather** is chosen by weight in 10–20 minute periods. It is cosmetic and informational only, and never changes damage.
  - **F04 eclipse:** a recurring window with a stable id (for receipts), a start and end time, and a countdown attribute. Cadence is 180/15/30 minutes, which is provisional.
- **Event scheduler** (`Util/EventScheduler`, pure and seeded):
  - minor events every 8–15 minutes lasting 4–6; major events every 25–45 minutes lasting 8–12;
  - at most one major at a time (a major waits for the running one to end);
  - unique instance ids, and only enabled definitions are scheduled (no fake events).
- **Event catalogue** (`Config/Events`): the 14 approved events EV01–EV14 with stable ids.
  - Hollow King is one event with regional variants `EB.EV14.H/S/M/A` (F06).
  - Only **Fairy Migration** (legal minor gathering) has a runtime and is enabled.
  - The contested major and the boss are defined but disabled: they need WP5 crime rules and an encounter runtime.
- **Contribution ledger** (`Util/Contribution`, F02/F03):
  - Only server-authorized actions count, never mere presence.
  - `close` freezes the eligible set, and late actions are refused.
  - Disconnected players stay eligible in the ledger.
  - Encounters can require terminal success.
  - The claim key `event:<instanceId>` goes through ReceiptService, so each claim is granted exactly once.
- **WorldService (Map):** drives the clock, weather and eclipse attributes and the plan.
  - Fairy Migration runtime: wisps appear; each server-checked gather by a player in a run counts, and the first valid gather wins.
  - At the end, every eligible player in the server gets the reward once (+40 run gold, secured by extracting), and the remaining wisps are cleaned up.
  - Studio hook: `ServerStorage.DebugStartEvent:Fire(eventId, seconds)`.
- **NPC schedules** (`Config/NpcSchedules`, shared contract shape HH:MM / activity / anchor, with a Pip and Marta fixture; `Util/Schedule`, which wraps midnight).
- **Secret registry** (`Config/Secrets`, a Hollowmere fixture). ConfigCheck enforces that every secret has a solution that doesn't need a specific spell.
- **ConfigCheck** also requires all 14 events, unique codes, no enabled event without a runtime, and valid rewards.

**Not in this slice:**
- Paying disconnected eligible players (needs cross-server delivery).
- Moving NPCs along their schedules: the anchors aren't bound in the map yet. This is the 0.4 crosswalk, so they fail closed and NPCs stay put.
- The contested major, boss encounters and curses: these need WP5 crime rules plus an encounter runtime, and stay disabled.
- Door/container reset changes (the 0.25 behavior is kept).
- Population scaling.

**Tests:** `tests/World03.spec.luau`, 10 new tests:
- the scheduler cadence over 60 seeds and 24 hours (gaps, durations, one major at a time, unique ids);
- determinism, and no fake events;
- the 14 events, and the F06 variants;
- contribution: authorized-only, frozen at close, late actions refused, success-only for encounters, receipt key;
- the clock: 06:00 start, loop, night;
- deterministic weather;
- the eclipse: countdown, open, stable id, next window;
- NPC schedule resolution, including wrapping past midnight.

**Results:** StyLua 0, Selene 0/0, luau-lsp 0, Lune **253 passed / 0 failed**.

**Studio** (Map1, `Feature_LivingWorld`): PASS.
- WorldTime 22:59, Lighting.ClockTime 22.98, Weather Fog, EclipseOpen false.
- Fairy Migration started with 8 wisps; one gather through the real prompt handler removed its wisp.
- At the end the player got exactly +40 run gold (0 → 40), 0 wisps were left, and ActiveEvent was cleared.
- Attributes were removed afterwards.

## WP5: criminal ecosystem and the Arcane Watch (0.3.4)

**Scope delivered** (flag `CrimePolicy`, off)
- **Central crime classifier v2** (`Util/CrimePolicy`, pure). It fails closed (unknown or unbuilt actions are denied); indirect impacts are classified as the causing actor's action. Actions covered:
  - **AttackPlayer** follows the 0.25 matrix (Ghosts protected and unable to fight; Red ↔ Red/Watch; the Watch engages only Red), and adds **no squad friendly fire** and **corrupt officers lose authority** (A16).
  - **Heal / Revive:** knowingly helping an active criminal is a crime for a Ghost (individual responsibility). The Watch never aids criminals.
  - **SearchContainer / PickUpItem:** public is legal, restricted is a crime; the Watch never loots.
  - **BreakIn and Sell** are crimes (0.2 rules).
  - **Arrest:** an officer with authority, a Red target, and the target downed or surrendered.
  - **Surrender:** not possible within 5 s of taking damage (no instant escape).
  - **ReportCrime:** allowed.
  - **Bribe:** unavailable (tuning isn't approved yet).
- **Law rules** (`Util/LawRules`, pure):
  - Wanted heat gives levels 0–5. Witnessed crimes count double and reveal only a coarse district, never a position. Witnesses need range and line of sight. Heat decays.
  - Watch qualification needs level 20 and training (A15), with a cap of 4 that includes reservations (A12).
  - Arrest confiscation: items brought in are kept; items looted during the run (including new pouch items) are confiscated. There is no prison.
  - Bounties are paid for arrests only, never kills, and a repeated officer/target pair within 24 h pays 0.
  - **One terminal outcome** for races between bleedout, revive, Phoenix, arrest and extraction: the first terminal event wins, you can't extract while downed, and Phoenix cancels one lethal hit.
- **Live with the flag on:**
  - StateService.CanAttack uses the matrix, which adds the squad friendly-fire block.
  - WantedService (Map) adds heat when a player turns Red (break-in or sale) and on kills while Red. Witnesses are Npc- and Guard-tagged NPCs with line of sight. It sets the attributes `Wanted` (0–5) and `WantedDistrict`, and decays every minute.

**Not in this slice:**
- The downed state, revive, finish and surrender flow, arrest by downing, issued police kit with a personal fallback, bounty payout, the bounty board, criminal and Watch reputation, and the in-map police cap. All of these need the combat downed state and 2–3 client verification (B2).
- **Today, with the flag on, police "arrest" is still the 0.25 rule (killing a Red player).** The new rules are specified and tested, but not wired to that flow.
- Townsfolk reactions: the 0.2 witness bubbles stay as they are.

**Tests:** `tests/Law03.spec.luau`, 14 new tests:
- the full attacker × victim state matrix, squad friendly fire, corrupt officers;
- assisting criminals;
- the Watch never aiding or looting;
- public vs restricted loot;
- arrest preconditions, surrender calm time, bribe unavailable;
- wanted levels, witnesses and decay;
- Watch qualification and cap;
- confiscation;
- bounty anti-farm;
- terminal races, including Phoenix and same-time events.

The WP1 stub test was updated where WP5 intentionally supersedes it (Red→Ghost is now refused; Arrest is built).

**Results:** StyLua 0, Selene 0/0, luau-lsp 0, Lune **267 passed / 0 failed**.

**Studio** (Map1, `Feature_CrimePolicy`): PASS. Breaking in through the real door prompt (DebugPromptTrigger) set Wanted = 1, with no district because no witness had line of sight. The flag was removed afterwards.

**Multi-client run** (Ghost/Red/Watch, squads, arrest races): **NOT RUN** (needs B2).

## WP6: housing, crafting, research and exchange (0.3.5)

**Scope delivered** (rules and protocol only; nothing new is live)
- **Cross-profile escrow protocol** (`Util/Escrow`, pure): a state machine over a durable journal. Each step changes one profile and is idempotent, keyed by trade id and step.
  - Normal path: Listed → Reserved → GoldHeld → ItemDelivered → Settled.
  - Cancel or Expire is only possible before a buyer.
  - If the buyer fails before delivery, the trade is aborted: gold is refunded and the item is relisted.
  - `replay()` finishes or compensates a trade from any journal state, and `audit()` proves each uid has exactly one owner and no gold is negative.
  - Ownership stays singular: a listed item is reserved (unusable by the seller), buyer gold is held before anything moves, and nothing is ever created.
- **Market and economy rules** (`Util/EconomyRules`, pure):
  - Trading needs level 5 plus training; 3 free listings; 24 h listings; 1% listing fee and 5% sale tax (both gold sinks).
  - Offline jobs pay once, never early, and pay nothing if the clock goes backwards.
  - Passive income is capped per collection and never negative.
  - Property: visitors may view or sit, but never store, take, edit or sell.
- **Housing data** (`Config/Housing`):
  - 4 neighborhood tiers (Willowbrook → Aetherhaven);
  - the free rented Tavern room (A20, no rent) plus 5 cosmetic properties;
  - chests of 10/20/35/50 slots.
  - The 0.25 house tiers keep working unchanged; the property migration isn't enabled.
- **Flag `Market`** (off), with an explicit gate: the escrow must run on real DataStore profiles with a crash-at-every-step test in the published test universe, plus a security review.

**Not in this slice:**
- The live market and direct trade (blocked by design until the gate passes).
- Property migration and moving physical chests.
- Facility levels, businesses, and the merchant stock rotation and ledger.
- Retuning recipes and prices: the existing 0.2 crafting, salvage and research keep working, and the economy candidates need telemetry.

**Tests:** `tests/Economy03.spec.luau`, 11 new tests:
- a full trade (item moves once, gold moves once, the fee leaves the economy);
- **a crash after each of the 5 steps, then replaying twice**, which always ends Settled or still Listed and passes the audit;
- two buyers (first claim wins, the loser keeps their gold);
- an insufficient-gold abort, relist and sale to the next buyer;
- cancel/expiry windows, no double listing, invalid price;
- the market flag being off;
- fees and limits;
- offline jobs and passive-income caps;
- property permissions and housing data.

**Results:** StyLua 0, Selene 0/0, luau-lsp 0, Lune **278 passed / 0 failed**.

**Studio:** not applicable (no runtime code changed; the escrow is not wired).

## WP7: long-term progression, contracts and Ascension (0.3.6)

**Scope delivered**
- **Contract board** (F05; `Config/Contracts`, `Util/ContractBoard`, `ContractService`, owner of `Contracts`; flag `Contracts`, off):
  - 3 daily and 5 weekly offers, deterministic per player and cycle, so reconnecting or changing server shows the same board.
  - At most 5 active across categories.
  - One free reroll per category per cycle (it changes only unaccepted offers); later rerolls cost 50 × tier gold (candidate).
  - Accepted contracts keep their own expiry, and expiring has no penalty.
  - **An accepted contract can't come back through a reroll in the same cycle.** This farming hole was found in the Studio run, fixed, and covered by a regression test.
  - Progress comes from the required settlement step "Contracts" (exactly once per run). A completed contract pays once through ReceiptService (`contract:<instance id>`), as gold plus XP.
  - Remotes: `RequestContractAccept(contractId)`, `RequestContractReroll(category)`, and `ContractSnapshot`.
- **Ascension** (`Util/Ascension`, `AscensionService`, owner of `Ascension`; flag `Ascension`, off):
  - A18 bonuses: +1 pp max HP and MP and +2% XP per rank, up to 10 ranks.
  - **Staged:** only rank I is enabled.
  - Blocked below level 100, in a run, with pending settlements, or with market listings.
  - An **exact preview** of what is lost and kept, and a **dry run on a copy** of the save.
  - The reset and preserve groups don't overlap. Identity, Grimoire, unlocks, quests, stats, receipts, settlements, sigils, paid rights, chest ownership and shards are kept.
  - **No remote can ascend a real profile:** that needs the founder's approval of the irreversible reset.
- **F01 proof:** with the flag on, a run is stamped with its rank and reset lineage at start (`Run.AscensionRank` / `AscensionLineage`, carried in settlement records). The "Ascension" settlement step records the first eligible successful extraction per rank once; a run admitted before the reset never counts after it.
- **Save v12:** `Contracts { Boards, Active, Next }` and `Ascension { Rank, Lineage, AscendedAt, Proofs }`, with SaveGuard, fixture and shape recorded.

**Not in this slice:**
- Level 1–100 XP curve changes, Path mastery XP sources, achievements and titles, the Atlas, rested XP, login cycle, leaderboards, reputation, history (the 0.25 level/XP/Grimoire keeps working).
- Squad fill, spectating and reconnect, pings and emotes, voice, and the Dueling Grounds. These need multi-client testing and the Roblox voice APIs.
- The `Kills` contract templates exist but don't get progress yet (kills aren't in the settlement facts).

**Tests:** `tests/Progression03.spec.luau`, 11 new tests:
- the board: offer counts, stability, no duplicates;
- the free then paid reroll, with accepted contracts untouched;
- the reroll farming regression;
- max 5 active, board-only accepts;
- completion only once, and expiry without penalty;
- ContractService: settlement progress pays exactly once across a retry;
- Ascension: bonuses and cap; blocked conditions and rank-I staging; the exact preview; the dry run leaves the real save untouched and the reset groups only;
- F01: first proof only, pre-reset admissions refused, no rank means no proof.

**Results:** StyLua 0, Selene 0/0, luau-lsp 0, Lune **289 passed / 0 failed**.

**Studio** (Tavern, `Feature_Contracts`): PASS after the fix.
- Board of 3 daily and 5 weekly; accept through the real remote.
- 4 paid rerolls never brought the accepted contract back, and a second accept was refused.
- Gold went down by exactly 4 × 50.
- The first run of this test found the reroll farming bug, which is now fixed.

## WP8: functional UX and onboarding (0.3.7)

**Scope delivered** (flag `Onboarding`, off)
- **Centralized, localization-ready text** (`Config/Strings`, with `en`; `Util/Text.get/format`). A missing key or value is visible rather than a crash. New 0.3 strings live here; older ones move here as they're touched.
- **Onboarding goals** (`Util/Onboarding`, pure): Identity → ChoosePath → ClaimKit → JoinMap → FirstLoot → Extract → Done.
  - Steps can complete in any order, and done stays done.
  - The identity steps are left out while Identities is off.
  - Skipping is always allowed and final.
  - **It grants nothing:** the starter kit remains the existing once-only free claim, so it can never be granted twice.
- **OnboardingService** (owner of `Onboarding`, v13). Every step is completed by a real server fact:
  - the lineage revealed or the Path chosen (IdentityService);
  - the free claim used (InventoryService);
  - a run started;
  - the "Onboarding" settlement step (items kept, or extracted).
  - It sets the `NextGoal` attribute; `RequestSkipTutorial` skips.
- **OnboardingController:** a placeholder next-goal banner with a Skip button, gated on the server attribute. It auto-hides 8 s after Done or Skipped.
- **Save v13:** `Onboarding { Done, Skipped }`. **Existing players who have played a run are migrated as Skipped**, so veterans get no tutorial banner.

**Not in this slice:**
- Main menu and loading screen, the hub navigation arrow, camera distance settings, touch aim assist, mobile layout review, accessibility settings (text scale, reduced motion, color-blind palette), inventory presets UI, Grimoire, contract and housing screens. The existing 0.25 windows keep working, and the contract board has remotes and a snapshot but no window yet.
- The formative 12–20 user test and the device performance baseline are **NOT RUN**. They need real players and devices.

**Tests:** `tests/Onboarding03.spec.luau`, 7 new tests:
- text formatting, missing key and missing value;
- every step has its text;
- out-of-order steps and done staying done;
- identity steps hidden while Identities is off, and skip being final;
- the v13 migration skips veterans and keeps newcomers;
- the settlement step completes FirstLoot and Extract, updates NextGoal, and grants nothing.

**Results:** StyLua 0, Selene 0/0, luau-lsp 0, Lune **296 passed / 0 failed**.

**Studio** (Tavern, `Feature_Onboarding` + `Feature_Identities`): PASS.
- The banner showed "Choose your Arcane Path (it's free the first time)."
- After choosing Pyromancer through the real remote it moved to JoinMap ("Head to the map board..."); the free kit had already been auto-granted to this new profile, so ClaimKit completed itself.
- `RequestSkipTutorial` set "Skipped" and showed the skip message.
- Flags removed afterwards.

## WP9: monetization infrastructure (mock) and the integrated 0.3 candidate (0.3.8–0.3.9)

**Scope delivered** (flag `Monetization`, off; **no real money anywhere**)
- **Mock catalogue** (`Config/Products`): stable SKUs with no Roblox product ids and candidate display prices for UI tests only.
  - Entitlements: 5th and 6th spell slots, vault, pouch, archive, Vitality.
  - Consumables: sigil packs, Aether Shards.
  - A paid random Lineage roll.
  - Archmage Club (30 days, A23) and Arcane Chronicle (30 days, 30 levels, A22).
- **Entitlements** (`Util/Entitlements`, pure; owner `PurchaseService`, save v14 `Entitlements`):
  - Duplicate and out-of-order receipts apply once.
  - Unknown SKUs, purchases not allowed, or paid random items restricted are rejected.
  - **Paid power caps:** 6 spell slots total and +20% max HP (A06).
  - An undeliverable purchase stays **Pending** and is delivered later, never lost.
  - Subscriptions extend from their current end.
  - History is bounded.
  - **Exact odds are disclosed** for paid random items, from the same table the roll uses, and sum to 100.
  - **No prompt** on the death or loss screen, in the tutorial, or when policy forbids purchases.
- **PurchaseService (mock):** a Studio-only `ServerStorage.DebugMockPurchase` runs the same path a real receipt will: ReceiptService `purchase:<receipt>` (exactly once) plus Util/Entitlements. Sigil packs go to their owner through `SigilService:AddCredits`, a new owner API.
  - The integration run found that PurchaseService was writing `Sigils` directly, which broke the one-owner rule and left the player's attribute stale. This is fixed.
- **Static proof that real purchases can't happen:** a test fails if any source file contains a Marketplace receipt callback or a purchase prompt.

**Tests:** `tests/Monetization03.spec.luau`, 12 new tests:
- idempotent and out-of-order receipts;
- unknown, policy-denied and random-restricted purchases;
- slot and HP caps;
- pending delivery;
- subscriptions;
- bounded history;
- odds sum to 100;
- prompt rules;
- no real purchase path, and the flag off by default;
- PurchaseService: a retried receipt grants once, and sigils go to their owner.

**Results (integrated candidate):** `tools/check.ps1 -ToolDir shared-toolchain` passed: StyLua 0, Selene 0/0, Rojo 0, luau-lsp 0, Lune **308 passed / 0 failed**.

**Studio integration run (2026-11-30, every 0.3 flag on):** PASS.
- **Tavern:** `Ready (29 services)`; lineage rolled and revealed; the onboarding goal showed; Beginner set.
- **Mock purchase:** SigilPack3 granted, the retry was a Duplicate, and a random roll with restricted policy was Rejected. SigilCredits 0 → 3 after the owner fix.
- **Map1:** `Ready (46 services)`; run started; clock and weather running; 135 containers, 0 fishing spots; no errors in the output.
- All flag and place attributes were removed afterwards, so the Workspace has no attributes left.

---

## 0.3 candidate summary (for the founder and the Codex final audit)

**Branch** `feature/update-0.3` in worktree `worktrees/claude-0.3`, base `0fbacae` (coordination setup on 0.25 main `46c274b`).

| Commit | Package |
|---|---|
| `0e02032` | Pristine Taste quest fix (founder-approved 0.2 defect) |
| `2509761` | WP1 foundation: flags, 7 rarities, regions, crosswalk, ConfigCheck, receipts, save v9 |
| `af8842e` | WP2 identity: lineages, Paths, combat math, enhancement rules, save v10 |
| `ef38cd8` | WP3 admission, expedition record, Restoration Sigils, 8 s extraction, vault 50, save v11 |
| `ed9b4db` | WP4 living Hollowmere: clock, weather, eclipse, world events, contribution claims |
| `1768c55` | WP5 crime matrix v2, wanted levels and witnesses, Watch and arrest rules |
| `d2d6c4f` | WP6 cross-profile escrow protocol, market and economy rules, housing data |
| `b40b9b6` | WP7 contract board (F05), Ascension preview and dry run, F01 proof, save v12 |
| `76978fb` | WP8 onboarding goals, localization-ready strings, save v13 |
| this commit | WP9 mock monetization, entitlements, save v14, integration run |

**Save schema:** v8 → **v14**: Receipts v9, Identity v10, Expedition + Sigils + vault 50 v11, Contracts + Ascension v12, Onboarding v13, Entitlements v14.
- Every step is additive; the only intentional value change is the vault growing to 50 and never shrinking.
- Migration fixtures exist for every version from v1 to v14. Unknown fields and ids are preserved, and newer saves are refused unchanged.
- **0.25 servers refuse any save from v9 on**, so after 0.3 writes a profile, rollback means a forward fix, not a downgrade.

**Live without a flag** (approved rule changes): extraction takes 8 s (F07); the vault is 50 slots; fishing is retired (`RetireFishing` on, which can be turned off); the config check blocks a bad boot; rarity order is used for the Epic+ and Legendary+ checks; the Pristine Taste fix.

**Everything else is behind flags that default off.** Each flag names its gate in the table above.

**Found and fixed in Studio during 0.3:**
- WP2: the Identity panel was never parented, and the client read a flag before the override was readable.
- WP7: a contract **reroll farming hole** (an accepted contract came back on a reroll).
- WP9: PurchaseService wrote `Sigils` directly, breaking the one-owner rule.

**Open gates (honest status):**
- **B1 / B2 NOT RUN** (G0 was waived by the founder). Published cross-place travel and persistence, and 2–3 client races, are still unverified. They block `Admission`, `RestorationSigils`, `CrimePolicy` (downed and arrest), `Market`, and anything multiplayer.
- **Combat calibration NOT RUN:** human TTK tests. Wand tier multipliers and crit are not wired.
- **Not built in 0.3** (recorded in each WP section): the downed, revive and surrender flow; the 60 s disconnect body; quick slots, pouch, Eternal Vault and presets UI; the contested major event and bosses; NPC movement on schedules; the live market; property migration; the level curve, achievements, Atlas, social, voice and duels; main menu, settings and accessibility; real purchases.
- **Economy and balance** are candidate values with no telemetry.

**Requested from Codex:** one comprehensive independent audit of `0fbacae..HEAD` against IMPLEMENTATION_PLAN, F01–F07 and A01–A24, prioritizing persistence (v9–v14 migrations, SaveGuard), ReceiptService and settlement atomicity, SigilService restoration, the Escrow protocol, and the absence of a real-money path. Shared-contract additions to mirror in `docs/coordination/v1` are in the WP1 handoff above, plus the receipt key prefixes `event:`, `contract:` and `purchase:`.

**Founder:** acceptance of this candidate. Main merge, tag and release are not requested, and none were done.

---

## 0.3 completion phase (2026-11-30)

Base `99c9534`, head `9951cf8` (8 commits). Save schema is now **v17**:
- Storage v15
- Progress v16
- Trades v17

Every step is additive, with fixtures and shapes recorded. `tools/check.ps1` passes: StyLua, Selene 0/0, luau-lsp 0, Lune **340 passed / 0 failed**.

During this phase the local Rojo server was stopped by the system for low memory. Studio runs after that point are **NOT RUN** until it's restarted.

Codex's 0.4.2 content lane (`content/update-0.4`) was reused, not duplicated:
- the runtime consumes its record shapes: bosses.json phases and personalSettlement, npcs.json schedule rows, dialogue, shelter and routes;
- its F07 case table is the acceptance list;
- the menu lists match its offline `qol_views` selectors, so they plug in at integration;
- catalog import and anchor binding stay in the integration lane and depend on the G0-02/G0-03 crosswalk.

New flags, all default off: `Downed`, `ExtraStorage`, `Encounters`, `LivingNpcs`, `Enhancement`, `CombatModel`, `Achievements`, `Social`, `Duels`. `Market` and `Ascension` gained runtime, and both stay off.

### Implemented and tested (automated tests + a Studio run)
| Item | Evidence |
|---|---|
| **F07 own-cast extraction cancel** | `SpellService:OnCastAccepted` fires only after a committed cast. Studio: a rejected Ghost cast left the channel; an accepted cast cancelled it ("you cast a spell"). |
| **Downed / bleedout** (`DownedService`) | Studio: a lethal fall downed the player at 1 HP; Revive and Arrest prompts appeared; crawl speed 16 → 4; casting refused; bled out after 30 s → Died. |
| **Arrest outcome** (`RaidService:Arrest`) | Lune on the real RaidService: brought items kept, loot and coins confiscated, a single terminal outcome, Red-only. |
| **Eternal Vault and presets** (`StorageService`) | Studio: the bound item was refused; a preset save, unequip and apply re-equipped the same uid. **Bug found and fixed:** already-equipped items were listed as missing (regression test added). |
| **Item location audit** | Lune: the ledger audit flags a uid that is in both the stash and the Eternal Vault; Trades.Escrow is audited too. |

### Implemented, awaiting runtime testing (Lune tests pass; Studio or multi-client NOT RUN)
| Item | What's still needed |
|---|---|
| Revive, finish, surrender, arrest by an officer, bounty | a second player (B2) |
| Soulbound Pouch, quick slots, pouch confiscation on arrest | a Studio run; arrest needs B2 |
| Boss encounter runtime (`EncounterService`, H.B1 bound in the bosses.json shape): phases, damage contribution, wipe = new attempt with the same instance, one `boss:` claim | a Studio run (hook `DebugStartEncounter`); real arenas need the crosswalk; contribution needs B2 |
| Goblin Invasion "Hunt" (EV10 major event) | a Studio event run |
| Scheduled NPC movement, shelter, talk (`NpcService`, `Util/NpcRoutine`) | bound "Anchor" parts (crosswalk, WP3-01) and a Studio walk run |
| Enhancement service (+1..+5, pity, cost in gold and Essence), set bonuses, trinket and armor enhancement effects | a Studio enhance run; the economy owner's sign-off on costs |
| Path mastery XP (settlement step; level = 1 + XP/100, max 50) | a Studio run |
| Achievements and Atlas (`AchievementService`), title unlocks | a Studio run |
| Ascension request flow (Preview token → Confirm) | Confirm needs the `Ascension` flag (founder approval) |
| Pings (squad-only, range-checked), emotes, inspect card (public facts only) | 2–3 clients |
| Dueling Grounds (consent, ends at 1 HP, no rewards) | 2 clients |
| Main menu (contracts, storage and presets, enhance, Ascension, reduced-motion setting) | a Studio click-through, PC and mobile |
| Direct trades (`TradeLedger` + `TradeService`; atomic trade record, per-profile once-only steps, audited escrow) | a published test universe with real DataStore crash tests (the `Market` flag stays off) |
| Wand tier × enhancement multiplier and real crits (`CombatModel`) | combat calibration (human TTK) and founder approval |

### Not implemented
- **60 s disconnect vulnerability.** It needs DataService to keep a departing player's session (and a vulnerable body) for 60 s. That's a persistence change that can only be verified with multiple clients and the published universe; today the 0.25 rule applies (disconnecting while Red counts as a death).
- **Global cross-server marketplace** (listings, search, buy orders). Only same-server direct trade is built.
- **Remaining spell implementations:** the 62 spells already run. The v0.1 spell-balance values are not applied; that needs calibration.
- **Gear rarity secondaries on drops.**
- **Remaining progression systems:** rested XP, login cycle, leaderboards (which need production ordered stores), reputation, run history.
- **Social and housing extras:** voice channels beyond Roblox's native voice, squad fill and spectate, house visits, physical chests.
- **Remaining interfaces:** the Grimoire and Atlas window, and touch aim assist.

### Blocked by founder-side requirements
- **B1 / B2:** the published test universe and the 2–3 client runs. They gate Downed, Social, Duels, ExtraStorage arrest, Encounters, the Market, Admission and Sigils.
- **Crosswalk G0-02 / G0-03:** Hollowmere anchors and arenas for NPC movement, bosses, and the import of Codex's 101 NPCs and 8 bosses.
- **Founder approvals:**
  - the Ascension reset on real profiles;
  - the housing migration (the plan is built and tested; `Util/HousingMigration`);
  - combat calibration and the combat-model damage change;
  - economy prices (enhancement and trade tax);
  - voice (game settings and eligibility);
  - real-money purchases (stay disabled).
- **No publishing** and no production-universe access.

---

## 0.3 final implementation (2026-11-30, founder authorization)

Save schema **v18** (Extras and Property; the approved housing migration is applied by the v17→v18 step, and the 0.25 House is kept for rollback).

`check.ps1`: all pass, **355** tests.

Studio: **NOT RUN** for this batch. The local Rojo server was stopped by the system for low memory.

**Added:**
- 60 s disconnect body and reconnect (`DisconnectService`, a durable death marker).
- A cross-server market: listings, a per-template search index, 24 h expiry, 1% fee and 5% tax, purchase from any server, and the seller settling on their next load (TradeLedger records).
- Rarity secondaries on found gear (`GearRarity`).
- The v0.1 balance for all 62 spells (`Config/SpellBalance`, applied with `CombatModel`).
- Spell mastery, rested XP, daily login rewards, reputation and expedition history (`ProgressExtrasService`).
- Leaderboards (OrderedDataStore live, in-memory in Studio).
- Opt-in squad auto-fill and squad-only spectating.
- Property, physical chests (audited item locations) and house visits (`PropertyService`).
- Journal (Grimoire, Atlas, achievements, history), Home and mock Shop menu tabs.
- Touch aim assist and native voice eligibility (`VoiceService`, Roblox voice only).
- Ascension XP and HP/MP bonuses; gold-funded broom unlocks and chest contents reset on Ascension.
- Paid slot, vault and Vitality entitlements take effect (6 spell slots max).
- The Hollow King boss event (EV14 → `EncounterService`).
- A Studio-only mock shop with odds shown.

**New flags (default off):** ProgressExtras, Leaderboards, Property, GearRarity, AutoFill, DisconnectBody, Voice. `Market`, `CombatModel`, `Ascension` and `Monetization` stay off until their gates pass.

**Deferred to 0.45 (founder decision):** the two P1 security findings, not changed here:
1. Travel accepts a save without positive durable evidence that this specific run settled (`MapSessionService.settledIn`).
2. Nested save records aren't validated by SaveGuard.

**Resolved in 0.45 Phase A** (branch `fix/update-0.45-security`, Codex `content/security/RISK_REGISTER.md` AE-SEC-001..006): travel needs the run id in the saved `SettledRuns` (save v19); SaveGuard validates nested records (`SaveGuard.RECORDS`); receipt families have budgets and a hard cap, and claims no longer deep-copy receipts; repeat-bounty history lives in the officer's save (`Law.BountyPairs`); a rolled-back mock purchase reports `Rejected`; CI is `contents: read` with checkout pinned to a commit SHA. Tests: `tests/Security045.spec.luau`, plus additions to `Corrective.spec` and `Corrective2.spec`.

**Outstanding external verification:**
- Studio runs of everything since the Rojo stop.
- B1, the published test universe: real DataStore and OrderedDataStore for the market, trade, disconnect marker and leaderboards, plus travel.
- 0.6 (deferred by the founder): real 2–20 player sessions, multiplayer combat calibration, voice eligibility, devices.
- Codex integration: anchors and arenas (G0-02/03), and import of the 0.4 catalogs.
