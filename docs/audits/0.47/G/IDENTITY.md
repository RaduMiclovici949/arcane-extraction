# 0.47 Chapter G, lane G-identity (G01)

Branch `feature/0.47G-identity` (base `7ae8a3f`). Status levels follow FA-0.47-03. Everything built here is **IMPLEMENTED**: it has code and Lune tests. Nothing is RUNTIME_VERIFIED, because this lane did not use Studio. The script in §7 is for the parent's runtime pass.

- **Tests:** `tests/Identity047G.spec.luau` (20 cases).
- **Flag:** `Identity047`. It is new, has `default = false` and is in the Gameplay profile after `TreasureTrails`. It also needs `Identities` on. `Features.Version` is unchanged.
- **Save:** no save change and no new save field. The lane uses only records other owners already keep: `Identity` (IdentityService), `Receipts` (ReceiptService), Unlocks (UnlockService), `Quests.Done`, `Research.Done` and `Ascension`. Dual identity needs a save field, so it stops at rules (§4, OB-G-64).
- **Obligation rows:** OB-G-60 to OB-G-68.

## 1. Sources

- Bible chapter G `START_HERE.md` (G01): preserve ownership, ranks, trials and the paid / mock boundaries. Add evolution, dual identity "reductions only as approved", Path journeys, and no second progression service.
- `MASTER_BIBLE.md` §3 identity contract.
- Founder design lock / ballot A1 (evolution), A2 (dual), A3 (paid early access), A6 (Ascension values).
- Founder amendment D04 and `Depth_contracts.md` D02-D06 (binary effects, the 2,058-pair matrix).
- Design register 221-260 (evolution and Dual Lineages rules).
- GDE-G06 ("Path-specific mastery journeys").
- Candidate data `Data/Lineages.json` (49) and `Data/Paths.json` (12).

## 2. Lineage and Path reconciliation

`tools/audit/identity047.py` reads the two JSON files and parses `Config/Lineages.luau` and `Config/Paths.luau`. It compares every name, family, rarity and numeric attribute: element bonus, secondary stat and value, gameplay / premium rarity odds, Path primary level 1 / level 50, and secondary at 50. **All 61 records match.** The generator refuses to write if any differs, so a number is never changed silently. The runtime ids and values stay canonical. No `[DEFAULT]` change was needed.

| Bible | Runtime | Result |
|---|---|---|
| 49 lineages (`source_key`, e.g. "Glacial Elf") | `Config/Lineages` id = the name without spaces (`GlacialElf`) | Numbers MATCH. The family label "Earth/Nature" is runtime family `Earth` (one shared element stat). |
| 12 Paths | `Config/Paths` (same ids) | Numbers MATCH. The bible attribute labels map to the runtime stat ids (`PATH_PRIMARY` / `PATH_SECONDARY` in the generator). |
| `lore_candidate`, `art_cue_candidate`, Path `use_and_acceptance` | `Config/IdentityLore047` (generated) | Text only (D02-D06: "cultural motifs, not mechanical changes"). The identity tab shows the lineage and Path lore. The art cue waits for the 0.5 visual update (FA-0.47-08). |

There is one row per record in `docs/audits/0.47/G/IDENTITY_RECONCILIATION.csv`.

**XP growth (canonical).** `Config/Progression.XpGrowthPerAscension = 0.1` is the requirement curve: each rank makes every level cost 10 % more (`Util/Levels.xpToNext`). It is **not** the A6 "+2 % XP per rank" gain bonus (`Util/Ascension.bonuses().xpBonus`, applied by `ProgressRules.bonusMultiplier`). Both stay, and a test pins them apart.

## 3. Lineage evolution (founder A1)

Rules in `server/Util/LineageEvolution`, runtime in IdentityService (no new service):

- **Same family, one step at a time, from the active lineage.** Ascension rank I / II / III / V / VII / X unlocks the family's Uncommon / Rare / Epic / Legendary / Mythical / Divine form (`Config/Identity047.Evolution.Ladder`). Each family has exactly one lineage per rarity, and a test pins the 7 chains.
- **Never automatic.** The identity tab shows a preview: the next form, the rank it needs, your rank, and the raw lineage stat change with its shared cap. `RequestLineageEvolve(targetId)` confirms it. The server recomputes the preview and refuses a stale target. It also requires the hub and the flags.
- **The prior identity is kept.** The new form is archived and swapped in, so the old one takes its archive slot. A full archive holds the form as the existing A19 pending claim. That claim survives reconnect and Ascension (Identity is preserved). Nothing is replaced silently.
- **An already-owned next form** becomes active free of charge **once**: receipt `evolve:<target>` (kind `Evolution`). It is never granted twice, and owning a form never skips a rank, because eligibility depends only on the rank and the active form.
  - A pending claim records no receipt, so its free activation stays available after the player resolves it.
  - If the player discarded an evolved form, evolving again grants it again: the earned right is kept.
- **Power.** An evolved lineage is an ordinary `Config/Lineages` entry. Its stats go through `IdentityStats` into the GearService caps and `EffectivePower` like any other lineage, and a test proves this.

Lineage tickets, shard redemption, paid / ticket rolls, Path unlock / switch and the archive are unchanged. The 0.46 tests `Identity03` and `Progression046` pass unchanged.

## 4. Dual identity (founder A2 + D04): rules only

`Shared/Util/DualLineage` holds the approved rules:
- the secondary unlocks free at Ascension V;
- it must come from a different family, so the same lineage or the same family is rejected; that leaves exactly **2,058 ordered pairs**;
- the primary applies at 100 %;
- the secondary's **numeric** effects apply × 0.5, once, as their own modifier source `race2:<id>`, before the shared caps;
- each family bonus reaches only its own element stat.

**D04 binary effects.** The registry `DualLineage.mode(stat)` reads the real `GearStats.Rules`:
- an Add or Mult stat is numeric;
- a Flag stat is **disabled**, never halved and never kept at full strength.

A test pins that all 49 runtime lineages have only numeric effects, so nothing is disabled today and no reduced binary variant was invented.

`EffectivePower.snapshot` accepts `identity.secondary`. A test checks all 2,058 pairs:
- the combined build stays inside every cap;
- the power is never lower than single;
- every Earth secondary raises it;
- the fingerprint changes.

Without a secondary, every snapshot is exactly as before.

**Built later by lane G-dual (§9).** The G01 lane stopped at rules because choosing a secondary needs a save field. Lane G-dual owns save v32 and made the secondary live: selection, storage, stats, gear score, the client picker and the mock early access. See §9.

## 5. Path journeys (GDE-G06)

`server/Util/PathJourneys` builds one optional journey per Path (`PathJourney.<Path>`) from content other chapters built. Every step reads a fact its owner records:

| # | Step | Fact |
|---|---|---|
| 1 | Walk the Path | The Path is active (`PathChosen`) or unlocked (`Identity.Paths`). |
| 2 | Research its Field Notes | `Research.Done` contains `GDE.Research.037`-`048`, the research whose unlock reveals `GDE.Quest.Path.<Path>` (F). |
| 3 | Mastery 10 | That Path's own mastery XP (active or stored). Another Path's mastery never counts. |
| 4 | Mastery 25 | The same; 25 is the Oath quest's own requirement. |
| 5 | District story finale | `Quests.Done[<the Oath's prerequisite>]` (D). |
| 6 | The Grandmaster Oath | `Quests.Done[GDE.Quest.Path.<Path>]` (D). A quest in `Quests.Active` does not count. |

**Reward.** The reward is the bible quest reward title "`<Path>` Grandmaster" (`TitlePath<Path>Grandmaster`, a stat-less Title). It closes the D seam "title reward ... (cosmetic title pending)" on the 12 Oath quests.
- It is paid once: `ReceiptService:Claim` (receipt `pathjourney:<Path>`, kind `PathJourney`) grants the title and the permanent marker `PathJourney_<Path>`. A pruned receipt never pays again.
- Ascension keeps it, because Unlocks are preserved.
- Evaluation runs:
  - on load;
  - on a Grimoire change (the Field Notes reveal and the Oath catalogue);
  - on run end (quest steps settle there);
  - on a Path level-up;
  - on `RequestIdentity`.
- The snapshot's `journeys` lists every step with done / not yet. The identity tab shows them with Show / Hide.

## 6. Ascension: interrupted reset, every rank, archived rights (benchmark)

**Before.** AscensionService applied the reset, then granted the rank rewards (shards, title, ticket) in separate calls. A failure between those calls could leave a reset without its rewards.

**Now.** The reset and its rank rewards run inside **one** `ReceiptService:Claim` (receipt `ascend:<reset lineage>`, kind `Ascension`):
- the claim never yields, so a crash can't save half of it;
- if any part fails, ReceiptService restores the whole save from its snapshot, and nothing is recorded;
- each reward keeps its own receipt (`shards:asc<n>`, `ticket:asc<n>`) or unlock, so nothing can be paid twice.

`AscensionService.PayRank` is the shared reward step. The `Ascension` flag gate ("interrupted-reset recovery test") is now covered by tests:

- **Fault injection.** A grant throws mid-reset. The save is deep-equal to before: no rank, no gold loss, no shards, no receipt.
- **Ranks I to X** through the real remote (preview token, then confirm):
  - every non-reset record is deep-equal after each reset: the Essence Archive including a pending claim, the active lineage, `Spellbook.Learned` (learned spells), titles and every earlier unlock, `Progress.Atlas` (secret claims), the Grimoire, quests and research;
  - each rank pays 10 shards, its title and one ticket exactly once;
  - rank XI is refused.
- **Forged token.** A confirm without a fresh preview token changes nothing.

## 7. Studio script (parent)

**Setup.** In Edit mode, set these Workspace attributes:
- `Feature_Identities = true`;
- `Feature_Identity047 = true`;
- `PlaceKind = "Tavern"`.

Then press Play.

1. **Snapshot.** Open Menu, then Identity. Expect:
   - the lineage lore line and the Path lore line;
   - "Lineage evolution ...": next form and needs Ascension 1 (you: 0), with stat lines;
   - "Path journeys ..." with 12 rows; tap Show on one: 6 steps, each `[  ]` or `[x]`.
2. **Evolution gated by rank.** In a Client `execute_luau`, fire `RequestLineageEvolve:FireServer("<next form id>")`. Expect Notify "... needs Ascension rank 1.", and nothing changes.
3. **Evolve.** In a Server `execute_luau`, set `DataService:GetData(player).Ascension.Rank = 1` (mock profile only), then fire `RequestIdentity`. The Evolve button appears. Tap it. Expect:
   - Notify "Your lineage evolved: ...";
   - the `Lineage` attribute is the Uncommon form;
   - the old Common is in the Essence Archive.

   Switch back for gold, then tap Evolve again: Notify "You already evolved into ...".
4. **Full archive.** With 2 saved archive entries, evolve at rank 2. Expect:
   - Notify "... waits in your Essence Archive";
   - the PENDING row appears.

   Replace a slot, then evolve again: it activates free.
5. **Journey.** On a mock profile, finish (or set, through debug saves) `GDE.Research.037`, Pyromancer mastery 25, the Oath's prerequisite and `GDE.Quest.Path.Pyromancer`. Within a moment, expect:
   - Notify "Path journey complete ... Title unlocked: Pyromancer Grandmaster";
   - `OwnedCosmetics` contains `TitlePathPyromancerGrandmaster`.

   Rejoin the mock session: nothing is paid again.
6. **Ascension.** Use `Feature_Ascension = true` and a level 100 mock profile.
   - Preview, then Confirm. Expect rank 1, title `TitleAscendant1`, +10 shards and +1 ticket.
   - The Essence Archive, learned spells and titles are unchanged.
   - The interruption itself is covered by the Lune fault-injection test (§6): Studio mock profiles don't persist between sessions.
7. **Flag off.** Set `Feature_Identity047 = false`: no evolution or journey rows, no payment, and the 0.46 identity tab is unchanged.

## 8. Decisions and seams

**[DEFAULT] (0.47 autonomous design):**
- the receipt kinds and keys (`evolve:`, `pathjourney:`, `ascend:`) and the marker `PathJourney_<Path>`;
- the journey's step order and its mastery 10 step;
- the evolution's free activation of an owned form once.

The ladder, the 50 % / Ascension V / different-family dual rules and the 2,058 pairs are the bible's approved values, not defaults.

**Seams (rows in `OBLIGATIONS.md`):**
- OB-G-63: evolution ceremony at a magical location and the visual growth by rarity (design register 235 / 236). Owner H, with art in 0.5 (FA-0.47-08).
- OB-G-64: dual identity selection and storage. **IMPLEMENTED by G-dual (§9).**
- OB-G-65: dual admission calibration. **IMPLEMENTED by G-dual (§9.4).**
- OB-G-66: paid early access to dual identity (A3). **IMPLEMENTED as a MOCK entitlement by G-dual (§9.5); going live stays gated by A24.**
- **G-endgame (G04):** the post-rank-X goals ("At X offer an unfinished boss mastery, missing secret ...") belong to the G-endgame lane.
- **D seam closed:** the "cosmetic title pending" on the 12 `GDE.Quest.Path.*` quests. `Config/Quests047` keeps its seam note, because D owns that file.

## 9. Dual lineage live (lane G-dual, save v32)

Branch `feature/0.47G-dual` (base `ed0c6d8`). Status: **IMPLEMENTED** (code + Lune tests). Nothing is RUNTIME_VERIFIED: the Studio script in §9.7 is for the parent.

- **Tests:** `tests/Dual047G.spec.luau`. Updated pins: `Identity047G` (paid early access is now "mock": exactly one mock entitlement, no real product), `Economy047` (the SKU list gains `DualEarlyAccess`), `SaveData` (shape v32), `Characterization` (v32 adds `Identity.Secondary`), `Security045` (the v19 → current identity check also expects the empty `Secondary`).
- **Flag:** `DualLineage047`. It is new, has `default = false` and is in the Gameplay profile after `TreasureTrails`. It also needs `Identities` and `Identity047`. `Features.Version` is unchanged (the parent bumps it).
- **Remote:** `RequestSetSecondary(archiveIndex: number?)`, declared after `RequestLineageEvolve`.

### Founder rules (2026-12-04), all kept

| Rule | Where |
|---|---|
| The primary lineage gives 100 % of its bonuses. | `DualLineage.modifiers` keeps `IdentityStats.modifiers(primary, path, level)` untouched. A test checks every primary value is identical with and without a secondary, for all 2058 pairs. |
| The secondary lineage gives 50 %. | `DualLineage.secondaryModifiers`: numeric effects × `Identity047.Dual.Coefficient` (0.5), once each, with source `race2:<id>`, before the shared caps. D04 binary (Flag) effects are disabled. |
| It is free at Ascension V, with premium early access. | `DualLineage.eligible(rank, earlyAccess)`. The early access is the MOCK entitlement `DualEarlyAccess` (§9.5). |
| Both lineages count toward gear score. | `EffectivePower` dual term (§9.4); the admission power reads it. |
| Selection, eligibility and persistence are server-authoritative. | IdentityService owns `Identity.Secondary`. The client sends only an archive index. |

### 9.1 Save v32

- **Field.** `Identity.Secondary` holds a lineage id, or `""` for none. The owner is IdentityService.
- **Migration.** `SaveMigrations` step 31 → 32 writes `""` only if the field is absent. Everything else in the save is kept.
- **Fixture.** `Saves.ByVersion[32]` is a rank V save with a Frost secondary.
- **SaveGuard.** `RECORDS` has an `Identity.Secondary` string rule, and the template walk also checks the type. A non-string value refuses the save, and so does a future version.
- **Unknown ids.** An unknown id, or one that is no longer valid, is a string. It is never applied (`DualLineage.active` fails closed). On load it is cleared with a notice.

### 9.2 `RequestSetSecondary(archiveIndex)`

The checks run in this order:

1. **Types:** `nil` or an integer number.
2. **Range:** 0 to 64.
3. **Rate limit:** the identity limiter.
4. **State:** the flags are on, the identity is revealed, and the player is in the hub (Tavern or Neighborhood). The player must not be in a run or travelling (the deployment and teleport lock).
5. **Rules** (`DualLineage.problem`):
   - the slot is a saved, non-pending Essence Archive entry;
   - the lineage is known;
   - it is not the active lineage;
   - it is from a different family;
   - the player has Ascension ≥ V or the mock entitlement.

`nil` or `0` clears the secondary; clearing is also hub-only. Each refusal sends a Notify from `Config/Strings` (block `-- 0.47 G dual`) and a fresh snapshot. Choosing a secondary is free.

**Re-check.** `refresh()` runs after an evolution, a lineage or Path switch (gold or mock), and an unlocked Path. The archive resolve and the load also re-check. A secondary that is no longer valid is cleared, with a notice saying why: "now your active lineage", "same family", "no longer a saved entry" or "unknown". Another lineage is never picked in its place. An evolution keeps the family, so it never invalidates a secondary from another family; a test pins that it is kept.

### 9.3 Stats

`IdentityService:GetModifiers` returns `DualLineage.modifiers(primary, activeSecondary, path, level)`. Without a secondary, this is exactly the old `IdentityStats.modifiers` list. GearService already combines these modifiers through `Util/Modifiers` with the StatCaps caps, and the CombatMath damage cap still applies per hit, so GearService itself needed no change.

The tests use the real GearService. A Divine Earth secondary gives +9 % earth damage (0.18 × 0.5). Paid HP plus rank V plus the secondary's health still clamp at the +20 % cap, and the primary's fire damage is unchanged.

### 9.4 Gear score: the EffectivePower dual term (OB-G-65)

**Formula.** Snapshots with a secondary use:

`identity = proxy(primary lineage + Path) × dualFactor`

- `dualFactor = 1 + ScoreWeight × min(share, ScoreShareCap)`.
- `share` adds up each of the secondary's × 0.5 effects as a fraction of its reference cap. The reference is the StatCaps per-stat max, or `DamageAdditiveCap` (0.50) for damage stats.
- `ScoreWeight = 0.25` and `ScoreShareCap = 1` are `[DEFAULT] (0.47 autonomous design)` values in `Config/Identity047.Dual`.

**Why a separate term.** The v1 proxy ignores utility stats (burn or slow resistance, noise, healing, mana, speed). An off-element secondary also often does not beat the best element. The separate term gives every secondary a positive, bounded and documented weight.

**Calibration** (the increase to the identity multiplier, and so to power):

| Family | Common | Uncommon | Rare | Epic | Legendary | Mythical | Divine |
|---|---|---|---|---|---|---|---|
| Fire | +2.8 % | +4.6 % | +6.8 % | +8.9 % | +11.3 % | +14.2 % | +17.0 % |
| Frost | +2.8 % | +4.6 % | +6.8 % | +8.9 % | +11.3 % | +14.2 % | +17.0 % |
| Storm | +1.6 % | +2.9 % | +4.2 % | +5.6 % | +8.0 % | +10.4 % | +12.8 % |
| Arcane | +2.0 % | +3.8 % | +5.5 % | +7.2 % | +10.5 % | +13.8 % | +17.0 % |
| Shadow | +2.1 % | +3.5 % | +5.1 % | +6.7 % | +8.6 % | +10.7 % | +12.8 % |
| Earth | +2.0 % | +3.8 % | +5.5 % | +7.2 % | +10.5 % | +13.8 % | +17.0 % |
| Light | +1.8 % | +3.0 % | +4.6 % | +6.2 % | +8.4 % | +10.9 % | +13.4 % |

The range is +1.6 % (Windborn) to +17.0 % (the Divine forms of Fire, Frost, Arcane and Earth). The hard ceiling is +25 %. The factor depends only on the secondary, because it is the same × 0.5 contribution whatever the primary is. The tests check that all 2058 pairs raise both `identity` and `power`.

**No secondary.** The snapshot is bit for bit the v1 proxy, with the same fingerprint and no `dual` field. A test compares 49 lineages × 12 Paths × 3 levels against a copy of the old formula.

**Admission.** `ExpeditionService:AdmissionMember().power` is now `EffectivePower.power(gear score, IdentityService:GetPowerIdentity())`:
- with identities off, it is exactly the gear score as before;
- with identities on, it includes the primary and the secondary;
- `Admission.squadPower` (matchmaking) reads it.

The legacy map gear-score brackets (`QueueService` with the `Admission` flag off) stay the 0.2 integer item score.

### 9.5 Premium early access (OB-G-66), MOCK only

**The product.** `Config/Products` has `DualEarlyAccess`:
- kind `Entitlement`, cap 1, no `power`;
- `displayPrice` 299 is a `[DEFAULT]` candidate.

**How it is sold.** It is bought only through the existing PurchaseService mock path (`MockPurchase`, behind the `Monetization` flag, default off). `Precheck` asks `IdentityService:CanBuyEarlyAccess`, which refuses when:
- dual is off;
- the player already owns the entitlement;
- the player is already at Ascension ≥ V (it would be free).

**What it does.** It only removes the rank V gate. A test checks that it adds no stat and no score: power is unchanged after the purchase, and the secondary is scored the same way whether it was unlocked by rank or by the entitlement.

**What does not exist.** There is no `ProcessReceipt`, no purchase prompt and no Roblox product id. `Monetization03` scans `src` and still passes. The `Identity047G` pin now allows exactly this one mock entitlement.

**Going live** is gated by A24 (founder): the paid-power, policy and security gates.

### 9.6 Client

`client/Util/IdentityView047` (the Identity tab) adds a "Secondary lineage" block:
- the rank gate, or the early-access note;
- the current secondary, with its preview rows (primary % + secondary % = combined %, with the cap) and its effective-power factor;
- a Clear button (hub only);
- one row per archive entry:
  - a blocked entry shows why;
  - an eligible entry has a Preview / Hide button. The preview is computed locally with the shared `DualLineage.preview` and `EffectivePower.dualFactor`, for display only. Below it is a "Set secondary" button (hub only).

The rows are plain menu rows with tap buttons, so they work the same on touch and PC. All text is in `Config/Strings` (block `-- 0.47 G dual`).

**Snapshot.** `IdentitySnapshot.dual` carries:
- `secondary`, `rank`, `needRank`, `earlyAccess`, `eligible` and `coefficient`;
- `candidates` (index, lineage, problem);
- `preview` (the current secondary);
- `powerFactor`.

### 9.7 Studio script (parent)

**Setup.** In Edit mode, set these Workspace attributes:
- `Feature_Identities = true`;
- `Feature_Identity047 = true`;
- `Feature_DualLineage047 = true`;
- `PlaceKind = "Tavern"`.

Then press Play. Use mock profiles only.

1. **Locked at rank 0.** Open Menu, then Identity.
   - The "Secondary lineage ... free at Ascension 5" block shows "Needs Ascension rank 5 (you: 0)".
   - In a Client `execute_luau`, run `game.ReplicatedStorage.Remotes.RequestSetSecondary:FireServer(1)` (use the real remote path from `Net`). With an archive entry, expect Notify "A secondary lineage needs Ascension rank 5 or early access." and nothing changes.
2. **Rank V, then set.** In a Server `execute_luau`, on the mock profile, set:
   - `DataService:GetData(player).Ascension.Rank = 5`;
   - `.Identity.Archive = { { Lineage = "<a lineage of another family>" }, { Lineage = "<one of the same family>" } }`.

   Then fire `RequestIdentity`. Expect:
   - row 1 has Preview; tap it to see the stat rows and "effective power x1.0xx", then tap "Set secondary";
   - Notify "... is now your secondary lineage (50% of its bonuses).";
   - row 2 shows "same family as your active lineage" with no button.

   In a Server `execute_luau`, `GearService:GetAll(player)` shows the secondary's element stat at half its lineage value, and `maxHealthPct` is never above 0.2.
3. **Run lock.** Join a map with the Map attributes from CLAUDE.md. From a Client `execute_luau`, fire `RequestSetSecondary(0)`. Expect Notify "Choose your secondary lineage in the Tavern or at home, not during a run ...", and the secondary is kept.
4. **Primary change.** Back in the Tavern, switch the active lineage (gold switch, `RequestIdentitySwitch({ lineage = 1 })`) to the secondary itself. Expect:
   - Notify "Your secondary lineage ... was cleared: it is now your active lineage. ...";
   - `dual.secondary` is nil, and no other lineage was picked.
5. **Clear.** Set it again, then tap Clear. Expect Notify "... is no longer your secondary lineage."
6. **Mock early access.** Set `Feature_Monetization = true` and Rank = 4. Then, in a Server `execute_luau`, run `ServerStorage.DebugMockPurchase:Invoke(player, "DualEarlyAccess", "studio-dual-1")`. Expect:
   - the result is "Granted";
   - the Identity tab shows "Early access (mock) is active";
   - setting a secondary now works;
   - a second invoke with a new receipt id returns "Rejected" (cap 1);
   - at Rank 5 the purchase is refused ("... already unlocks it for free").
7. **Admission power.** In a Server `execute_luau`, `ExpeditionService:AdmissionMember(player).power` rises when a secondary is set, and returns to the single value after Clear.
8. **Flag off.** Set `Feature_DualLineage047 = false`. Expect:
   - no dual block and no remote handler;
   - the saved `Identity.Secondary` is kept untouched;
   - stats and power are as single.

### 9.8 Decisions

**[DEFAULT] (0.47 autonomous design):**
- `ScoreWeight` 0.25 and `ScoreShareCap` 1 (the dual term);
- the `DualEarlyAccess` display price 299;
- the index range 0-64;
- clearing is hub-only;
- refusing the early-access purchase at rank ≥ V.

The founder values are not defaults: 100 % / 50 %, Ascension V, the different family, binary effects disabled, both lineages scored.
