# 0.47 Chapter C: ECONOMY (C03 rarity and provenance, C04 economy and vendors, C05 commercial gating)

Branch `feature/0.47C-economy`. Two new flags, both `default = false` and in the Gameplay profile `on` list:
`RareProvenance` (C03 appraiser and rare flex) and `EconomyVendors` (C04 vendor stock). The announcement privacy pref is not behind a flag, because honouring a privacy choice is not a gameplay change. No save-schema change: prefs are whitelisted keys in the existing `Settings.Prefs` map. No `Features.Version` bump; the parent bumps it at merge.

## What was built

| Bible id | Runtime | Behaviour |
|---|---|---|
| C03 forced rare drop and certificate | `LootRoll.rollJackpot` (unchanged) + `Shared/Util/Provenance` (unchanged) | Test: a forced seed draws a tier-2 Divine. `Provenance.stamp` issues one certificate from the uid and never re-issues it. Only the existing certificate number exists; no second serial authority. |
| C03 rare flex (noncombat) | `Shared/Util/RareFlex`, `RareFlexService` (Common), `NameplateController` third line | Your rarest **certified** stash item (highest rarity, then oldest certificate) shows under your name as `Holder of the {rarity} {name} (#{cert})`. It shows **only in the Tavern and the Neighborhood**. The service never sets the attribute in maps, so the line gives no combat information and does not mark anyone as a target. The `ShowRareFlex` pref turns it off, and bound items never show. Text is a fixed template with no player-typed text. |
| C03 visible conditions + appraisal | `Shared/Util/Appraisal`, `AppraisalService` (Common: Tavern + Neighborhood), `AppraiserController` (Tavern), Tavern `Appraiser` station | `RequestAppraise(uid)` → fee taken through `InventoryService:Transact` → `AppraisalReport`. The report shows rarity, condition and its value multiplier, merchant value, whether the item is tradable, the disclosed curse text and the certificate lines. Every line comes from rules the game already applies openly, and the item is never changed (a test checks this). This is a gold sink. Bound items are refused. |
| C03 mutation | **seam** (see below) | This doesn't fit without editing `LootRoll` / `ModifierRules` (items and gear agents). It is recorded as a rule proposal. |
| C03 boss pools | `Config/BossPools` (`BossPool.H/S/M/A`), server `Util/BossJackpot` | These are source interfaces for Chapter E only. `BossJackpot.bonus(poolId, eligible, rng)` makes one draw per unique eligible userId at the `Config/Jackpots` "major" rates via `LootRoll.rollJackpot`. Chapter E passes the result to `ActivityAwardService:Close(..., bonus)`, which claims it under the existing receipt key `activity:<encounter guid>` (`BossJackpot.receiptKey`). Pools carry no rates or item weights. |
| C03 candidate 1:100000 per-item weights | not imported | The source risk defaults in `Config/Jackpots` stay authoritative, and a test pins them. Aggregate calibration is 0.65. |
| C03 announcement privacy | `Settings.Prefs.AnnounceFinds` (`Name` / `Anonymous` / `Off`, default `Name`), `Util/Announce.who` | Both announcement paths read the **finder's** pref: the local find line (`LootService`) and the universe line after a committed extraction (`AnnounceService`). `Anonymous` shows "A wizard"; `Off` sends nothing. Receivers still use `Notify_Server`. |
| C04 vendor stock | `Config/Shops.Vendor047` + `listFor`, `ShopService` (`offerHere`, `takeMaterials`), `ShopWindow` (shows materials), Tavern/Home controllers | Tavern sidegrades: Firewoven Robe, Frostweave Robe, Ember Staff, Frostbite Wand and Mana Pearl, each for gold plus a few materials. These trait items were craft/loot-only until now. Each costs more than crafting it (a test compares `EconomyModel.craftCost`). Gear never sells to merchants, so there is no buy-sell loop. Material sink: Draught of Swiftness in the Tavern and the home shop for gold, 1 Glass and 1 Essence. All offers rotate under `ShopRotation` as before. With the flag off, the shop lists are exactly the 0.46 lists. |
| C04 earning routes (legal / criminal / Watch) | `Config/EarningRoutes` (data only) | This is the economy graph: every gold source and sink with its owning service. Existing routes only, plus the new appraisal sink. A test checks that every owning service file exists. The Watch routes are marked not-quiet: a bounty is a share of a **real** Red player's carry, so there are no fake criminals and no flat pay. |
| C04 quiet-server loop + replacement affordability | `Util/EconomyModel` (pure) | With one player on the server, after a death the free starter kit (cooldown 0) lets the player re-enter at once. Re-buying the unbound starter-equivalent kit at Tavern prices (Fireball tome 150 + Apprentice Robe 120 + Pouch 60 = 330 g) takes `ceil(330 / legalGoldPerRun)` runs. That is **4 runs** with only tier-1 contract gold counted: 3 daily + 5/7 weekly a day, mean reward, 6 runs a day. The [DEFAULT] target is ≤ 5. |
| C04 no parallel exchange / second currency / 0.7 market / live purchase | (none added) | The existing Market, Veiled Exchange, trades and buy orders are unchanged. |
| C05 commercial gating | test only | `Monetization` stays `default = false` and `off` in the Gameplay profile. The 46 SKUs and 12 product kinds are pinned. The new economy files contain no `MarketplaceService`, receipt callback, purchase prompt, product id or Robux. The existing source-wide scan (`Monetization03`) still passes. A24 stays pending. |

## Vendors.json candidates → runtime

All six bindings reference `GDE.Item.*` items that are **not in `Config/Items`**. They appear only as seams in `Config/AcquisitionSources` and `Config/KitTemplates` (Chapter B). Their `site_id` / `npc_id` are GDE world ids that no runtime vendor NPC uses yet. Nothing was substituted or activated, as the candidates themselves say.

| Candidate | Item | Status |
|---|---|---|
| GDE.VendorBinding.HarborSignalChalk | GDE.Item.HarborSignalChalk (22 g) | C-items seam |
| GDE.VendorBinding.BondingLacquer | GDE.Item.BondingLacquer (44 g) | C-items seam |
| GDE.VendorBinding.CargoInspectionLens | GDE.Item.CargoInspectionLens (153 g) | C-items seam |
| GDE.VendorBinding.ThermalWitnessStrip | GDE.Item.ThermalWitnessStrip (252 g) | sold since 0.47 F items (Shops.Vendor047) |
| GDE.VendorBinding.ArrivalRingCommemorativeDisc | GDE.Item.ArrivalRingCommemorativeDisc (576 g) | C-items seam |
| GDE.VendorBinding.AnchorAlignmentPlumb | GDE.Item.AnchorAlignmentPlumb (1350 g) | C-items seam |

**Update (C seams, `SEAMS.md`):** Bonding Lacquer is now a Tavern `Vendor` offer at 44 g. The disc exists but is a Valuable, so it can't be sold in a shop. The other four have no template yet.

To close: once the items agent adds these templates, put an `Offer` in `Shops.Vendor047` for each. Use the Tavern list, or a regional vendor list if Chapter D/G places the site NPCs. Use the candidate price, `kind = "MaterialSink"` or a new kind. "Atomic payment" is already `InventoryService:Transact`, and "stock available" is `ShopRotation`.

## [DEFAULT] (0.47 autonomous design)
- Appraisal fee is 10 + 5 % of the merchant value, capped at 250 g (`Appraisal.Base/Share/Max`).
- Vendor prices and materials are in `Config/Shops` (Vendor047).
- The model assumes 6 runs a day and targets a re-buy within 5 runs (`EconomyModel.RunsPerDay`, `TargetRuns`).
- `AnnounceFinds` defaults to `Name`, the 0.46 behaviour; `ShowRareFlex` defaults to on.
- Flex rank: rarity, then oldest certificate, then certificate number.
- The appraiser counter sits at Tavern `(hx-5, 2.25, -19)`, between the Quartermaster and the Watch bounty board.

## Open seams
| Seam | Owner |
|---|---|
| Six GDE vendor items are missing from the catalogue (table above) | C-items (this chapter's items agent), then the D/G site NPCs |
| Mutation: proposal for a bounded rule. On a *found* Mythical/Divine instance, at most one extra secondary modifier rolled from the existing `ModifierRules` pool. It is shown on the certificate and counts toward gear score and caps. It is never a second rarity or serial. Doing it needs `LootRoll` and `ModifierRules` changes | C items + gear agents (C02/C03), calibration 0.65 |
| Boss item pools (`BossPools.itemPool`) and wiring bosses to `BossJackpot.bonus` | E |
| Regional vendor NPCs / sites (`GDE.Site.*`, `GDE.NPC.*`) | D / G |
| Market price context in the appraisal report (median of recent sales via `TradeHistory`) | C (later) or H. Left out so the appraiser stays a pure, local gold sink |
| Estate trophy-wall display of certified items (a second flex surface) | Neighborhood (H) |
| Numeric calibration of fees, prices and the quiet-server target | 0.65 |

## Tests
`tests/Economy047.spec.luau` covers:
- forced rare drop and certificate;
- source rates pinned;
- boss pools (shape, one draw per eligible participant, receipt key);
- flex (places, pick rules);
- appraisal (fee bounds, refusals, no mutation);
- announcement privacy (rules and wiring);
- the economic source graph (owning services exist, quiet legal source, Watch not quiet, no Jackpot item sold in a shop, each has an exit);
- vendor stock (existing ids, no valuables, no duplicates, valid materials, sidegrades cost more than crafting, flag off = 0.46 lists);
- the quiet-server model;
- C05 gating.

## Studio test script (parent; mock profiles only)
Setup in Edit mode: set the Workspace attributes `Feature_RareProvenance = true` and `Feature_EconomyVendors = true` (Tavern place, the default kind). Press Play. `P` below is the player.

1. **Flex.** In a Server `execute_luau`, run `game.ServerStorage.DebugGrantItem:Fire(P, "Val_TidecallerCrown")`. Expect `P:GetAttribute("RareFlex")` = `Holder of the Divine ... (#XXXXXXXX)`, and the nameplate shows the third line. The number must equal the item's `pv.n` in the `InventorySnapshot`.
2. **Flex pref.** In a Client `execute_luau`, run `Net.get("RequestSetPref"):FireServer("ShowRareFlex", false)`. The attribute becomes nil. Set it back to `true` and the attribute returns.
3. **Appraisal.** Read the crown's uid from `InventorySnapshot` (Client) and note the gold. Fire `RequestAppraise(uid)`. Expect one `AppraisalReport` with `merchantValue`, `condition`, `tradable = true` and certificate lines. Gold must drop by exactly `report.fee`, and the item's fields must be unchanged in the next snapshot. Then try a bound starter item (claim the kit first) and expect a "Free-kit items have no value to appraise." Notify, with no gold change. With `Feature_RareProvenance` removed, expect "isn't taking items".
4. **Appraiser station.** Walk to the APPRAISER counter, or use `ServerStorage.DebugPromptTrigger` on its prompt. The window lists the stash with certified items first and the fee on each button.
5. **Vendor stock.** In the Shop window, check that the Draught of Swiftness and the five sidegrades appear while they are in stock this window, with "also Glass 1, Essence 1". Fire `RequestBuy("Draught_Swiftness")` with no materials and expect "Not enough Glass…" with no gold change. Grant a valuable with `DebugGrantItem`, salvage it through `RequestSalvage(uid)` at the workbench until Glass and Essence are at least 1, then buy again. Gold, Glass and Essence must each drop exactly once and the draught must land in the stash. With the flag off, `RequestBuy("Draught_Swiftness")` does nothing.
6. **Announcement privacy (Map).** Set `PlaceKind = "Map"` and fire `RequestSetPref("AnnounceFinds", "Anonymous")`. Find a Legendary or better item (or use an existing loot fixture) and expect the server line to start with "A wizard". With `"Off"`, expect no line. Also check that a map run shows no `RareFlex` attribute.
7. Check that Output shows no errors at boot in the Tavern, the Map and the Neighborhood.
