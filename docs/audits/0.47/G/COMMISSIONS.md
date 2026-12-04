# 0.47 Chapter G, lane G-commissions: OB-F-50 and OB-F-51

Branch `feature/0.47G-commissions` (base `65dc89a`). Status FA-0.47-03: **IMPLEMENTED** (code + Lune tests). Nothing is RUNTIME_VERIFIED: Studio was not used in this lane. The Studio script is in `F/PROFESSIONS.md` ("G commissions") and repeated below.

- No save change: the lane uses Receipts, `Quests.Done` and `Professions` (v30).
- No new flag: the chip grant follows `Quests047`, the orders follow `Professions047`.
- One new remote: `RequestProfessionOrder(orderId)`. No existing remote carries an order id. `RequestMaterialSink` validates sink ids only, and `RequestProfessionSnapshot` takes no argument.

## OB-F-50: the Horizon Lock Resonator Chip

| Bible record | Runtime |
|---|---|
| `GDE.SpecialSource.GdeItemHorizonlockresonatorchip` (commission, trigger `GDE.Quest.A.D08.4`, quantity 1, once per character) | `Config/AcquisitionSources`: status `bound`, owner `G` |
| trigger quest `GDE.Quest.A.D08.4` "The Heart of Horizon Lock" | live in `Config/Quests047` (Finale, legal fixture branch "seal the threshold" or the GDE.Boss.08 branch), completed through QuestService |
| grant | `Services/Common/CommissionSourceService` + pure `Util/CommissionSources` |
| `GDE.Item.HorizonLockResonatorChip` | `Config/Items` clears `sourcePending` for every bound Commission source; Grimoire Arcana v13 (size 462) |
| `SP.Recipe.ThunderRelay`, `GDE.Research.024` / `072`, the material sink | no longer waiting: the regenerated `Config/Recipes047F` has 197 / 197 live outputs; `regen047` is clean |

**How the grant works.**
1. QuestService moves the quest to `Quests.Done` only inside its own turn-in receipt `quest047:<id>` (Kind AuthoredQuest).
2. After that receipt commits (LedgerEvents `ReceiptCommitted`), CommissionSourceService runs. It runs again when a profile loads, so a crash between the two claims cannot lose the item.
3. For each bound Commission source whose trigger quest is done and whose receipt is missing, it makes ONE `ReceiptService:Claim` `acq:<sourceId>` (Kind Acquisition). The claim creates the item and calls `InventoryService:Deliver`, which puts it in the stash, or in the recovery inbox when the stash is full.

The receipt makes the grant once per character. A pending row is never granted.

**Repeatable source (founder FA-0.47-16, OB-G-69 IMPLEMENTED).** The bible gives one chip per character, but its consumers need 14: ThunderRelay 2, research 024 6, research 072 6, plus 1 for each daily sink. Those authored quantities are unchanged. The quest chip stays once per character.

The bible acquisition text, "salvage decommissioned lock component after verified repair", is bound as the **Horizon Lock salvage commission**, `Prof047.Salvage.HorizonLock` (`Config/ProfessionOrders047.Salvage`, served by `ProfessionOrderService`, same remote). Its rules:

- **Where:** only at the `GDE.Site.A.D08.2` service desk or its keeper on duty, the bible source's own site.
- **Proof:** every `GDE.Restore.A.D08` restoration receipt (`GDE.Restore.A.D08.receipt:<uid>:<grade>`) committed this UTC week is one verified repair. A restoration costs the fee (160+ gold) plus 2× `GDE.Material.0069`, and needs an eligible damaged item.
  - Slot *n* of the week pays only once *n* repairs exist. One repair never pays twice, and nothing pays without a repair.
  - Repairs from another district or a previous week do not count.
- **Cap:** 3 chips per UTC week `[DEFAULT]`, with one receipt per weekly slot (`acqwork:<source>:<week>.<slot>`, Kind AcquisitionWork).
- **Delivery:** the chip goes through `InventoryService:Deliver` (stash, or recovery inbox if full).
- **No rank gate** (the bible names none). It gives no xp and no combat power.
- **Time to complete:** quest chip + 13 = 14 chips in 5 weeks, at 3 A.D08 restorations a week. An item restored D→W→F counts as two repairs.
- **Proof note:** stash restoration at an A-region home Workshop writes the same profile receipt (same rules, fee and UID; FA-0.47-11), so it counts as a verified A.D08 repair too.

## OB-F-51: profession rank 3 / 4 orders

`Config/ProfessionOrders047` holds the orders, with pure rules in `Shared/Util/ProfessionOrders`. The Map service `ProfessionOrderService` serves them at the existing site service desks: the `GDE.Site.<d>.2` service gallery desk, or its keeper on duty, via `ServiceDeskService:SiteInReach`. They are shown in the menu's Professions tab with a Fulfil button during an expedition, and the snapshot field `orders` marks those done this cycle.

**What an order is.**
- **Rank 3, "advanced public service":** a public order that pays for the player's own work of that track. Once per UTC day, receipt `proforder:<id>:<day>`, Kind ProfessionService.
- **Rank 4, "specialist commission":** a stricter proof. Once per UTC week, receipt `proforder:<id>:<week>`, Kind ProfessionCommission.

**The flow.** One receipt claim takes the proof items from the bag (each UID once) and pays the gold, plus the desk region's standing for a service. After the commit, a commission credits its xp through `ProfessionService:Credit`: the action key is the receipt and the daily cap applies.

**What it never does.** No item, stat or spell is ever given. It is not a crafting, research, garden or restoration station (FA-0.47-11): it builds nothing and only reads proof of work done elsewhere. The Watch is refused, like the material sinks. Ghosts and Red players may deliver.

| Track | Rank 3 service (daily) | Rank 4 commission (weekly) |
|---|---|---|
| Herbalism | Herbarium order: 3 gathered samples (gather node / work source items) · 90 gold, +1 standing | Specialist harvest: 1 Pristine gathered sample of tier 3+ · 450 gold, +60 xp |
| Alchemy | Apothecary restock: 2 Cauldron brews (a Cauldron recipe's consumable output that no shop or caravan sells) · 90 gold, +1 | Specialist brew: 1 brew of tier 3+ · 450 gold, +60 xp |
| Runecrafting | Rune-reading order: 1 runestone · 90 gold, +1 | Specialist inscription: 1 runestone of tier 3+ · 450 gold, +60 xp |
| Restoration | Public restoration order: 1 item whose own UID has a committed restoration receipt · 90 gold, +1 | Specialist restoration: 1 tier 3+ item now Fine whose W -> F restoration receipt exists · 450 gold, +60 xp |
| Archaeology | Survey briefing: a `discovery:` receipt committed today (read, nothing taken) · 90 gold, +1 | Specialist survey: 2 discoveries this week · 450 gold, +60 xp |
| Gardening | Market garden order: 3 harvested crops (Gardening047 yields) · 90 gold, +1 | Specialist cultivation: 2 crops of tier 3+ · 450 gold, +60 xp |
| Arcane Scholarship | Archive consultation: a `research:` receipt committed today · 90 gold, +1 | Specialist study: a research of house tier 3+ finished this week · 450 gold, +60 xp |

**[DEFAULT] (0.47 autonomous design).** Every value below is a default:
- the order names and proofs;
- the counts, tiers and qualities;
- gold 90 / 450, standing 1, xp 60;
- the UTC day and UTC week cycles (a week is `floor(t / 604800)`).

The bible gives only the rank reward text and `no_combat_power`.

**Known limit.** Archaeology and Arcane Scholarship proofs are discovery and research receipts. Those are finite, once per account, so their orders stop once a player has solved every secret and finished every research. Calibration is with H.

## Tests

`tests/Commissions047G.spec.luau` (17 tests, including the two "FA-0.47-16 salvage" tests: the bible source, its own desk, unchanged quantities, time to complete; one chip per verified repair, the weekly cap, slot receipts, no carry-over, no idle path):

- **OB-F-50 binding:** the source is bound to the live, completable quest, and its template and Grimoire entry are live.
- **Waiting lists:** none lists the chip any more.
- **Real-runtime grant:** with the real Quests047Runtime, ReceiptService, InventoryService and CommissionSourceService, the chip is granted once by the real quest completion and never before. A profile that finished the quest earlier gets it on load. With the flag off, nothing is granted.
- **OB-F-51 catalogue:** each built track has one service and one commission; no order exists for fishing.
- **Rewards:** bounded and tied to their own track.
- **Proofs:** every proof exists in the live game.
- **Pure rules:** rank gate, cycles, restoration receipt, research tier and cycle.
- **Real `ProfessionOrderService`:**
  - a rank 3 player can use the service; a rank 2 player cannot, and nothing is taken;
  - the service runs once per day and needs a desk in reach;
  - a rank 4 commission needs rank 4, Pristine proof, and pays once per week;
  - a receipt commission reads this week's research;
  - equipment, level and identity are untouched;
  - no station, recipe, research, garden or restoration path exists;
  - the Professions tab, strings and flag are in place.

Adjusted in other specs:
- `tests/Loot047`: a Commission trigger can be a 0.47 quest, and its grant path is `CommissionSources`. A bound owner-G commission row counts as a live source.
- `tests/Research047F`: the last pending research input became live, so the progress pin `pending > 0` became `pending >= 0`. Every pending input still needs its OPEN row.

## Studio test script (parent; not run in this lane)

**A. OB-F-50 (chip).**
1. In Edit mode, set `Feature_Quests047 = true`, `Feature_AuthoredWorld = true` (and `Bosses047` for the boss branch), `PlaceKind = "Map"`, `MapId` = the Astral Dominion map.
2. Give the mock profile the prerequisites. From a Server `execute_luau`, set `data.Quests.Done["GDE.Quest.A.D08.3"] = os.time()` on `DataService:GetData(p)`.
3. Accept `GDE.Quest.A.D08.4` at the A.D08 intake desk (`RequestQuestAccept`).
4. Seal the threshold: the Restore fixture at `GDE.Site.A.D08.6`. Use `DebugPromptTrigger` if the window does not render.
5. Turn in (`RequestQuestTurnIn`). Expect:
   - the Notify "The Heart of Horizon Lock: the Horizon Lock Resonator Chip is in your stash.";
   - one `GDE.Item.HorizonLockResonatorChip` in the stash;
   - `ReceiptService:Has(p, "acq:GDE.SpecialSource.GdeItemHorizonlockresonatorchip")`.
6. Rejoin, or call `CommissionSourceService:Settle(p)`: still exactly one chip.

**B. OB-F-51 (orders).**
1. In Edit mode, set `Feature_Professions047 = true`, `Feature_Gathering047 = true`, `Feature_AuthoredWorld = true`, `Feature_Exploration047 = true`, `PlaceKind = "Map"`, `MapId = "Map1"`. Play.
2. Set `data.Professions.Xp.Herbalism = 80` (rank 2). Carry 3 gathered samples (gather 3 nodes, or `Data.StudioStartingPacked`).
3. Stand at the `GDE.Site.H.D01.2` service desk. Open the menu, Professions: the "Rank 3 service · Herbarium order" row says "(locked)".
4. Fire `RequestProfessionOrder:FireServer("Prof047.Herbalism.Service")` from a Client `execute_luau`. Expect "Herbarium order needs Herbalism rank 3." and nothing taken.
5. Set the xp to 240 and refresh the tab. Fulfil: the 3 samples leave the bag, +90 gold, `Rep_RegionH` +1, and the row says "(done today)". A second Fulfil says "done for today". With `DebugTimeOffset = 86400` it asks for new proof.
6. Set the xp to 600 and carry a tier 3+ Pristine sample (`c = "P"`). Fulfil `Prof047.Herbalism.Commission`: +450 gold, Herbalism +60 xp, "(done this week)".
7. Walk away from the desk and Fulfil: "Walk up to the desk first."

**C. FA-0.47-16 (salvage commission).**
1. In Map, Astral Dominion, flags as in B. At the `GDE.Site.A.D08.2` desk, fire `RequestProfessionOrder:FireServer("Prof047.Salvage.HorizonLock")` with no restoration this week. Expect "Complete a verified A.D08 restoration first".
2. Restore a carried eligible item there one grade (Restore button; e.g. `GDE.Valuable.0226` at `c = "D"` + 2× `GDE.Material.0069`). Fire again: one chip goes to the stash ("1/3 this week"). Fire a third time: refused, the one repair already paid.
3. Do three repairs in total (one item D→W→F counts twice), collect 3 chips. The 4th fire says "full this week".
4. Set `DebugTimeOffset = 604800`. Fire: refused until a new repair is made.
5. At another district's desk, the order says only the Horizon Lock desk takes it.
