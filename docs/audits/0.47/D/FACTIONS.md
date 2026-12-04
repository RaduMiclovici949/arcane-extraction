# 0.47 D04: faction identities (FACTIONS)

Branch `feature/0.47D-factions`. Flag **`Factions047`** (default off, in the Gameplay profile `on` list; needs `ProgressExtras`). No save-schema change, no DataVersion bump, no new remote.

## What was built

- **`Config/Factions`**: the five accepted factions (`Watch`, `HollowHand`, `Merchants`, `VeiledExchange`, `GrandExchange`), their `Extras.Reputation` keys and the 0/100/400/1000/2500/5000 thresholds are unchanged. New: `List047` (Scholars, Explorers), `Aliases` (bible id to runtime id), `Rivals` (display only), `LazyKeys`, `Gain047`, `Regional` (keys, 0/20/60/120 thresholds, gains), `Rewards047` (cosmetic titles), `resolve` / `byId` / `regionalStanding` / `regionalToNext`.
- **`server/Util/FactionCredit`** (pure): turns verified facts into credits. Each credit carries its receipt key (`fac:<fact>`), so it can only be granted once.
- **`Services/Common/FactionService`**: owns no save data. Standing goes through `ProgressExtrasService:AddReputation`, which owns `Extras.Reputation`. Once-only goes through `ReceiptService:Claim`, which owns `Receipts`. Titles go through `UnlockService:Grant`, which owns `Unlocks`.
  - **Reconcile:** credits every permanent fact the save already proves and that has no `fac:` receipt yet. It runs on profile load, after any committed source receipt (`LedgerEvents` sink), on `AchievementService:OnDiscovered`, on `FixtureService:OnUsed("RuneRead")` and on `InventoryService:OnChanged` (tome learned), plus a 60 s sweep for research that finished at home or offline. Each trigger is debounced by 1 s. Facts earned while the flag was off count once it is on.
  - **Run-scoped facts:** a deep expedition stage is credited through the `LedgerEvents` `ReceiptCommitted` event of `deep:<runId>:...` and claimed as `fac:deep:...`. The new required settlement step **`Factions`** credits `fac:run:<runId>`: regional standing for the extraction's region, plus Explorers standing for a conditional or secret route.
  - Notifies standing-ups, grants titles at thresholds and sets the Player attribute `Factions047 = true`.
- **`ProgressExtrasService:AddReputation`**: keys listed in `Factions.LazyKeys` are created on their first credit. Other unknown keys are still refused, and NaN is now refused too.
- **`ReceiptLedger`**: two new receipt families. `Faction` (budget 1000, full retention) covers permanent facts and is bounded by content (about 400 possible facts). `FactionRun` (budget 1000, 7-day retention) covers run GUID keys, like `DeepExpedition`.
- **`Config/Cosmetics`**: 8 titles: Witness of the Collegium, Collegium Archivist, Far Route Surveyor, Far Route Pathmaster, and Hero of Hollowmere / Silverport / Moonspire / the Astral Dominion.
- **UI** (`client/Util/MenuSections046`, Chronicle tab): when the server sets `Factions047`, the tab lists the 7 identities with standing and points to the next standing, rival lines (shown only) for Watch and Hollow Hand, earn hints for Scholars and Explorers, and the 4 regional standings. With the flag off, the 0.46 rows are unchanged. All new text is in `Config/Strings` (block after `Loot.PoliceDontLoot`).

## Bible ids → runtime

| Bible candidate (`Factions_5.json`) | Runtime | Decision |
|---|---|---|
| `Watch` | `Watch` (key `Watch`) | kept as is |
| `HollowHand` | `HollowHand` (key `Criminal`) | kept as is |
| `GDE.Faction.Scholars` "The Collegium of Witnesses" | **new** `Scholars` (key `Scholar`) | approved scope |
| `GDE.Faction.Merchants` "The Honest Measures Compact" | **alias** of `Merchants` (key `Merchant`) | Its role ("crafting commissions and lawful trade", eligibility "verified lawful service") is the lawful trade the Merchants' Guild already rewards. Commissions are a service, not a separate allegiance, so a distinct role is not justified. Name and display unchanged. |
| `GDE.Faction.Explorers` "The Far Route Survey" | **new** `Explorers` (key `Explorer`) | approved scope |
| (existing) `VeiledExchange`, `GrandExchange` | kept | both exchanges retained |

The result is **7 logical identities**. There is no player guild. Rivalry (Watch ↔ Hollow Hand) is shown, never enforced. GDE-H05 regional standing adds 4 independent scores (`RegionH/S/M/A` in `Extras.Reputation`).

## Earning paths (each once, receipt in brackets)

| Identity | Fact (existing source) | Points [DEFAULT] | Region |
|---|---|---|---|
| Scholars | research finished (`Research.Done`) `[fac:research:<id>]` | 25 | none |
| Scholars | spell learned / tome studied (`Spellbook.Learned`) `[fac:tome:<spell>]` | 10 | none |
| Scholars | public study collected (`Study:<spell>` receipt) `[fac:study:<spell>]` | 20 | none |
| Scholars | rune read (Chapter A fixture, `Rune_<id>` unlock) `[fac:rune:<id>]` | 15 | none |
| Scholars | Grimoire chapter milestone (`grimoire:...` receipt) `[fac:grimoire:...]` | 30 | none |
| Explorers | secret in the Atlas (legacy `Config/Secrets` or catalog secret) `[fac:atlas:<id>]` | 25 | its region +5 |
| Explorers | district recorded in the Atlas (new district visited) `[fac:atlas:<district>]` | 10 | its region +3 |
| Explorers | treasure trail completed (`trail:<id>` receipt) `[fac:trail:<id>]` | 40 | its region +5 |
| Explorers | deep stage cashed in (`deep:<run>:GDE.DeepRoute.<R>...`) `[fac:deep:...]` | 15 | R +3 |
| Explorers | extraction through a conditional / secret route (settlement) `[fac:run:<runId>]` | 20 / 30 | region +2 +3 |
| Regional | any extraction (settlement, outcome Extracted, also Watch duty) `[fac:run:<runId>]` | none | region +2 |

**Rewards (cosmetic only):** Scholars and Explorers each get a title at Trusted (400) and at Honored (2500). Each region gives a "Hero of ..." title at 120. Nothing is gated on standing. Rewards are never revoked, and no credit subtracts. The 0.46 Hollow Hand arrest penalty is unchanged and touches only `Criminal`.

## [DEFAULT] (0.47 autonomous design)
- All `Gain047` and `Regional.Gain` numbers, the regional standing names (Newcomer / Familiar / Trusted / Local Hero) and the reward thresholds and title names.
- Retroactive credit: facts recorded before the flag count once when it is first on. Spells learned before v21 (`Learned = 0`) count as learned spells.
- Runes give no regional credit, because `Config/Runes` has no region field.
- 60 s sweep and 1 s debounce.

## Open seams
- **D exploration lane:** `FactionService:CreditDistrictVisit(player, districtId)` is the seam to call after a district is recorded. A district counts once it is in `Progress.Atlas` (`AchievementService:Discover` with a catalog district id; the AuthoredWorld "Record in Atlas" prompt already does this). New secrets need no seam: `AchievementService:OnDiscovered` and the `discovery:` receipt are already subscribed.
- **D vendors / E economy:** "small discounts or sidegrade offers" at faction thresholds are not implemented. Only titles are granted. Any discount must stay optional and never be a lockout.
- **D NPC / quests lanes:** faction quests (CAT.q.13) can award through `ProgressExtrasService:AddReputation(player, "Scholar" | "Explorer" | "Region<R>", n)` inside their own receipt claim.
- **H:** Studio verification of the credit flow (below) and of the Chronicle tab layout on mobile.

## Studio test script (parent; mock saves only)
1. In Edit mode, set Workspace `FeatureProfile = "Gameplay"` (or `Feature_ProgressExtras = true`, `Feature_Factions047 = true`, `Feature_AuthoredWorld = true`), `PlaceKind = "Map"` and `MapId = "Map1"`. Press Play.
2. Client `execute_luau`: `game.Players.LocalPlayer:GetAttribute("Factions047")` returns `true`. The `Rep_Scholar` attribute is set if the mock profile has a learned spell (FrostBolt).
3. **Atlas district or secret:** from a Server `execute_luau`, find a part tagged `AtlasSite` and fire `ServerStorage.DebugPromptTrigger:Fire(part.ProximityPrompt, player)` (move the player within 10 studs first, with `MoveGuardReset`). After about 1 s, `Rep_Explorer` rises by 10 (district) or 25 (secret) and `Rep_RegionH` by 3 or 5. Fire it again: no change.
4. **Rune:** `ServerStorage.DebugSetLoadout:Fire(player, { "<RuneRead utility spell id>" })`, aim `RequestCast` at a `MagicFixture` with `Fixture = "RuneRead"`. `Rep_Scholar` rises by 15 once. A second read gives nothing.
5. **Extraction:** extract through a permanent gate. `Rep_RegionH` rises by 2 once the run settles. Then, while a conditional gate is open, extract through it: `Rep_RegionH` rises by 5 and `Rep_Explorer` by 20.
6. Open the menu Chronicle tab: 7 faction rows, rival lines under Watch and Hollow Hand, and 4 regional rows.
7. Set `Feature_Factions047 = false` and replay: the Chronicle shows the 0.46 rows and no `Rep_Scholar` / `Rep_Explorer` / `Rep_Region*` values change.
8. Remove the Workspace attributes afterwards.

## Tests
`tests/Factions047.spec.luau` (13 tests) covers lossless migration (v18 to v28 fixtures keep their scores, and crediting leaves the five untouched), the merchant alias and 7 identities, once-only credit for every fact kind through the real ReceiptService and ProgressExtrasService, deep stage and settlement credit, regional independence, titles that are never revoked, the flag-off path, rival outcomes that cost nothing, and a source scan showing that no other module reads the new standing (no lockout).
