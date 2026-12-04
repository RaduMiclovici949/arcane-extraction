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

**Not built (OB-G-64).** Choosing and keeping a secondary needs a save field, and this lane makes no save change. The proposal for the parent, who owns DataVersion:
- add `Identity.Secondary = ""` (a lineage id), with a write-if-absent migration and SaveGuard;
- add `RequestSetSecondary(archiveIndex)`: hub only, rank ≥ V, a saved non-pending archive entry, a different family, free; it is refused during a run, which is the deployment lock;
- GearService adds `DualLineage.secondaryModifiers`, and the snapshot shows a combination preview.

**Paid early access (A3)** stays inactive. No product exists, and a test checks that no SKU mentions dual or secondary. It needs its own commercial authority (OB-G-66).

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
- OB-G-64: dual identity selection and storage (save field). Owner: parent / G integration.
- OB-G-65: dual admission calibration, because the EffectivePower v1 proxy undercounts off-element or utility secondaries. Owner H.
- OB-G-66: paid early access to dual identity (A3). Blocked by founder decision and commercial gating.
- **G-endgame (G04):** the post-rank-X goals ("At X offer an unfinished boss mastery, missing secret ...") belong to the G-endgame lane.
- **D seam closed:** the "cosmetic title pending" on the 12 `GDE.Quest.Path.*` quests. `Config/Quests047` keeps its seam note, because D owns that file.
