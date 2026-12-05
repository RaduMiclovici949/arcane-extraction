# 0.48 WP06 Loot, collections, museum, identity (lane note)

Lane: `feature/0.48-loot`. Flag **Loot048** (off in Release, on in Gameplay). Text `src/shared/Config/Strings048/Loot.luau`. Net marker `-- 0.48 Loot (WP06)`. Status rows `status/WP06.json` plus ED-0.48-02 in `status/DECISIONS.json`. Tests: `tests/Loot048.spec.luau` (24 cases).

No new flag, no Features.Version or DataVersion bump, no save-template change. `Experience.Favorites` is already in save v34 (C-OWN: FavoriteService). Remotes are only `RequestFavorite` and `FavoriteSnapshot`.

## 1. What was built

**Pure shared rules (unit-tested):**
- `Shared/Util/ItemCard`: purposes for every item kind, the basic card (identity, rarity, purpose, custody, risk, badges) and the advanced card (stats, modifiers, condition, provenance, uses, collections, duplicates, reasons). It also covers comparison, filters, irreversible-action warnings, the bulk-protection predicate and held counts. An unidentified (`u`) item gives the teaser only: the advanced card is `hidden`, comparison returns nothing and filters never match its real purpose.
- `Shared/Config/LootPresentation` + `Shared/Util/LootPresentation`:
  - container families (Safe, Tomb, Cabinet, Laboratory, Crate, Desk, Cache) for all 40 container types;
  - a per-rarity reveal profile and the find-time `plan`;
  - first discovery (from the Grimoire snapshot taken before the server records the find);
  - `ceremonies`: an Extracted run, uid now in the stash, identified, Legendary or higher.
- `Shared/Util/FavoriteRules`: favorite marks on held uids and earned `Feat:` keys; set, prune, limit.
- `Shared/Util/CollectionLog`: active collections, held vs recorded, spoiler-safe clues, next milestone, guide rows.
- `Shared/Util/MuseumRules`: verified plaques (Full / NameOnly), organization, featured items, capacity, first display, destination.

**Server:**
- `FavoriteService` (Common): owner of `Experience.Favorites`.
  - `RequestFavorite(key?, on?)` validates in order: types, rate limit, flag, data, rules.
  - Unmarking also clears the 0.46 `fav` mark. Stale uids are pruned on load. Favorites are never read by death, arrest or settlement.
- `CollectionGuideService` (Common, owns nothing): registers 20 collection rows via `AdventureGuideService:RegisterSource`. A row is eligible only while it is pinned and the collection is incomplete.
- `BulkService.safeguard`: bulk Sell / Salvage skips favorites, items with the 0.46 mark, displayed items, keepsakes / certified items and quest items. Each skip carries a reason in `q.protected`. Move is unchanged.
- `MerchantService` "Sell valuables" skips the same protected items and says how many it kept.
- `InventoryService:TakeSellableFromBag(player, skip?)`.
- **ED-0.48-02:** `Spellbook.quote` + `ShopService.priceFor`. Buying, and preset buy-missing (`PresetQuote` reprice), charges the Spellbook replacement quote.
- `DecorService`: displays carry a `Plaque048` attribute (verified, privacy-filtered). The setting `MuseumPlaques` (Full / NameOnly, flagged) redraws the plaques.
- `AscensionService.clarify`: the preview adds next-rank gains, favorites that reset and displays that come down.

**Client:**
- `ItemCardView`: shared card text, favorites, filters and the confirm dialog.
- `StashWindow`: layered card with "tap for details", a secondary filter, the favorite toggle via FavoriteService, comparison trade-offs, packed-at-risk wording and reveal replay.
- `ShopWindow`: "Known · replacement copy" / "Known · you already hold a copy" from `SpellbookSnapshot`.
- `CraftingWindow`: single Salvage goes through the confirm dialog.
- `LootRevealController`:
  - family ring, verb and opened caption;
  - rarity-scaled cards, best last, "+N more";
  - first-discovery label and caption; faster repeats; Loot All untouched;
  - bursts through `FeedbackRules` (photosensitivity gate, reduced motion = static); no full-screen flash.
- `LootCeremony` + `LootCeremonyController`: the homecoming line and the Legendary+ ceremony, shown only after the stash snapshot proves the items arrived. Continue / Skip all; replay from the stash card.
- `CollectionView`: active collections only, recorded vs held, the next milestone, clue lines, Pin (via `RequestGuide`) and no-pressure copy.
- `FurnitureView`: gallery capacity, first-display suggestion, featured favorites, plaques by region, and where a display's item lives.
- `MuseumController` (Neighborhood): the plaque billboard over each display, for owner and visitors.
- `StatSheetController`: Lineage / Path line before the stats.
- `MenuController`: readable Ascension resets, what is kept, the marks and displays affected, and rank gains.

## 2. Unflagged changes (both profiles) and why

- **ED-0.48-02 shop price / label (ShopService, ShopWindow, PresetQuote, StorageService call sites).** The replacement route has existed in Release since 0.46 (`RequestReplacementTome`). The same tome cost a different amount at the shop counter, which is the pricing defect OB-H-104.
  - The change only *lowers* the price, and only where the Spellbook itself would sell the replacement (learned, ordinary, no copy held anywhere).
  - First-learning prices are unchanged. A known spell whose copy is still held keeps the shop price, so there is no cheap-gift loophole.
  - The merchant pays at most 30 % of tome value, which is below every replacement price, so there is no buy-and-sell loop (tested).
- `InventoryService:TakeSellableFromBag` gains an optional `skip`. With nil the behaviour is identical.
- `PresetQuote.quote` gains an optional `reprice`. With nil the behaviour is identical.
- Everything else is behind Loot048. Flag off: no FavoriteSnapshot, safeguard returns the selection, no plaques, no guide rows eligible, and every view takes the 0.47 code path.

## 3. Requirement → file / test

| Rows | Where | Test (`Loot048.spec`) |
|---|---|---|
| PX02-47/48/49/55/56, PX04-03..06/10/44/55 | ItemCard, ItemCardView, StashWindow | card layering hides unknowns; purposes; custody |
| PX02-50 | ItemCard.compare, StashWindow compare popup | hides unknowns |
| PX02-51/52, PX04-28 | ItemCard.usesOf / collections / duplicates | dynamic keys |
| PX02-53, PX04-51/56 | ItemCard.warnings, ItemCardView.confirm, CraftingWindow, BulkService quote | warnings |
| PX02-54, PX03-057 | ItemCard.matches, StashWindow filter | hides unknowns |
| PX04-52 | BulkService.safeguard, MerchantService | bulk safeguards on/off |
| PX04-48 | FavoriteService, FavoriteRules | favorites cases |
| PX03-051..053/055/056, PX04-15/16/19/20 | LootPresentation, LootRevealController | plan honest; first discovery; container families |
| PX03-060, PX04-11/12/17 | LootCeremony(+Controller) | ceremony only after settlement |
| PX04-21..27/30 | CollectionLog, CollectionView, CollectionGuideService | active only; guide rows valid |
| PX04-31/33..38/40/53 | MuseumRules, FurnitureView, DecorService, MuseumController | plaques; custody no-dup |
| PX04-43, PX04-49/50 | StatSheetController, AscensionService.clarify, MenuController | (presentation; see bench) |
| ED-0.48-02 | Spellbook.quote, ShopService.priceFor, ShopWindow | shop = Spellbook for every learned spell |
| PX04-47 | none (excluded) | no familiar collection / text |

## 4. [DEFAULT] (0.48 autonomous design)

- `ItemCard.ValueWarn = 250` gold and `RarityWarn = "Epic"`: when a confirmation is asked.
- `FavoriteRules.Max = 200` marks.
- `Config/LootPresentation`:
  - reveal seconds / stagger / effect per rarity;
  - `CeremonyFrom = Legendary`, `CeremonySeconds = 5`, `ReplayFrom = Epic`, `FirstBonusSeconds = 0.8`, `MaxCards = 6`;
  - the container → family map; the family verbs / colours.
- `LootCeremonyController.WAIT_SECONDS = 20` (how long a summary waits for the stash snapshot).
- `MuseumController.READ_DISTANCE = 16` studs.
- `Settings.MuseumPlaques` default Full.
- Gallery list order: favorites, then by region.
- Copy in `Strings048/Loot.luau` (all of it is candidate copy).

## 5. Bible candidates (for the founder)

- Final rare-loot audio (the sound slots in `Config/LootPresentation` are empty), silhouettes, 3D item close-ups and gate VFX are 0.5 art.
- Lineage lore / appearance text and Path playstyle text do not exist in config. The stat sheet shows family / rarity / Path, but the requirement wants authored copy.
- Mutation families (Ancient / Astral / Ethereal / Corrupted) have no runtime system. Cards show curses only.
- Museum achievement exhibits need a display piece per achievement (new furniture = content).

## 6. Open seams

- FEEDBACK seam "LootRevealController rarity flashes need the photosensitivity gate": **closed**. Every burst goes through `FeedbackRules.allowFlash` / `flashStyle`. With reduced motion there is no pop or tween.
- Guide pin button shows only when Guide048 is on. The guide owns the pin limit and validity.
- Visitor plaques use the same attribute as the owner. A visitor never receives the stash or uid list: DecorService already sends HomeSnapshot only to the owner.
- `MenuController` Study-tome confirmation was not added (MenuController's Study row predates the card; the warning would duplicate SchoolStudy's own confirm).
- Collection exceptional-chase separation (PX04-29): certified (Provenance) items get their own badge. No separate chase list was built.

## 7. Studio benchmark script (founder-deferred; not run, no Studio in this lane)

Setup: Workspace `Feature_Loot048 = true` (and `Feature_Guide048 = true` for pins), mock profile, `StudioStartingGold = 5000`.

1. **PC, Tavern stash:**
   - Open the stash and select a gear item. The card reads `name · rarity · purpose`, then custody + risk; click it for the advanced layer.
   - Filter by "New for a collection".
   - Favorite an item, then bulk-sell a selection including it. The quote lists it as protected and the sale skips it.
2. **Unidentified:** `DebugGrantItem` `{u=true}` a `Config/Unidentified047` find. The card shows the teaser and the appraise hint; the advanced layer says nothing more; filters do not reveal it.
3. **Shop (both profiles):**
   - Learn Fireball and drop the tome. The Tavern shop row reads "Known · replacement copy" at the Spellbook price; buy it and the gold drops by exactly that amount.
   - With a copy held: "Known · you already hold a copy" at the shop price.
4. **Map:**
   - `PlaceKind = "Map"`. Search a safe, a sarcophagus and a crate; each shows its own ring colour / verb.
   - The first find of a template says "First discovery"; a repeat is shorter.
   - 7+ finds give "+N more". Loot All still works.
5. **Ceremony:**
   - Extract with a Legendary (DebugGrantItem `r`). Back home the homecoming line shows, then the ceremony; Skip all works.
   - Die with one: no ceremony.
   - Replay from the stash card.
6. **Reduced effects:** Settings → Photosensitivity safe mode + Reduced motion. Repeat step 5: no white, at most one soft flash a second, no pop.
7. **Touch** (device emulator): the stash card tap opens details; the confirm dialog buttons are reachable; the ceremony Continue works.
8. **Neighborhood:**
   - Place a Trophy Gallery display. The decor desk shows capacity, the plaque and "stays in your stash"; the billboard plaque appears up close.
   - Set Trophy plaques = NameOnly and the certificate disappears.
   - A second player visiting sees the plaque only.
9. **Collections:** Grimoire → Collections. There are no fishing rows; an unrecorded entry shows a clue; Pin, then the guide shows "Work on your collection".
10. **Ascension preview** (level 100 mock): the resets list, the favorites/displays counts, kept and rank gains.
11. **Denial:** fire `RequestFavorite` with a foreign uid, a number, and a 200-char string. Each is refused or ignored; nothing moves.
12. **Flag off:** `Feature_Loot048 = false`. The stash, reveal, collections, gallery and Ascension look exactly like v0.47; the shop still shows the ED-0.48-02 price.
