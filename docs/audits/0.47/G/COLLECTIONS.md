# 0.47 Chapter G, lane G-collections (G03)

Branch `feature/0.47G-collections` (base `c162884`). Status levels follow FA-0.47-03. Everything here is **IMPLEMENTED**: it has code and Lune tests. Nothing is RUNTIME_VERIFIED, because this lane did not use Studio. The script in §6 is for the parent's runtime pass.

- **Tests:** `tests/Collections047G.spec.luau` (14 cases).
- **Flag:** `Collections047`. It is new, has `default = false` and is in the Gameplay profile. `Features.Version` is unchanged.
- **Save:** no save change and no new save field. The lane uses only records other owners already keep: the Grimoire (ProgressionService), Unlocks (UnlockService), `Quests.Done`, `Research.Done` and `Receipts` (ReceiptService).

## 1. Sources

`tools/audit/collections047.py` reads three files from the bible chapter G `Data/` folder:
- `Collections_24.json`;
- `Achievements_24.json`;
- `Legendary_Journeys_4.json`.

It writes `src/shared/Config/Collections047.luau`. That file is pure data (it requires nothing):
- all ids and entry lists are copied verbatim;
- the title cosmetic ids are derived by the generator; their display names are the bible's.

`Config/Cosmetics` merges `Collections047.Titles`: 34 Title cosmetics, with no stats.

## 2. Bible records

### Collections

The 24 collections are `GDE.Collection.<R>.<Kind>`, for regions H / S / M / A and kinds Relics, BossRewards, Fish, Furniture, Secrets and Bestiary. They hold 704 authored entries. Each entry is credited by this record:

| Entry kind | Runtime record (`Util/CollectionRules`) |
|---|---|
| Item, Flex or boss reward (`GDE.Item.*`, `GDE.Flex.*`, `GDE.Boss.0xxx`, boss displays) | The save's `Grimoire[<id>]`. Discovered = picked up or owned once. Catalogued = extracted. |
| Furniture (`GDE.Furniture.*` and the special pieces) | Any one of: the Grimoire entry, the permanent unlock `Furniture_<id>`, or the finale quest in `Quests.Done` that grants the right to place it (`Util/FurnitureRules.questOf`). |
| Secret (`GDE.Secret.*`) | The Atlas entry `Place:<id>`: the secret is solved. |
| Bestiary (`GDE.Bestiary.*`) | `Enemy:<subject>` (`Config/Bestiary047.key`): observed or verified. |

**Status:**
- 683 of the 704 entries are live.
- 5 relics have a pending acquisition source: OB-G-24.
- The 16 fish entries resolve to nothing. They are blocked by FA-0.47-09 (OB-G-21).

### Achievements

The bible has 24 completion achievements, `GDE.Achievement.GDE.Collection.*`, each with the condition "collection = 100 %":
- 20 are live;
- 4 are Fish achievements, blocked by FA-0.47-09.

They are kept separate from `Config/Achievements`. The baseline is unchanged: the brief says 24, but the runtime has exactly **23** achievements. Their ids, stats, counts and titles are pinned by the test. The Feats chapter does not grow.

### Legendary journeys

There are 4: `GDE.Legendary.H` / `S` / `M` / `A`. Each has 5 steps, and every step reads an existing fact:

| Step kind | Fact |
|---|---|
| `regional_story` | `Quests.Done[GDE.Quest.Region.<R>.2]`. A quest in `Quests.Active` does not count. |
| `boss_challenge` | `Unlocks["Cosmetic_<challenge title>"]`. EncounterService grants that title only to a challenger who passed the challenge (`Util/BossRules047.challengeTitle`). A plain defeat (`Enemy:<boss>` catalogued) does not count. |
| `collection` | This lane's collection percent (the Relics collection, at 50 %). |
| `deep_expedition` | A receipt `deep:<runId>:<route's final stage receipt>`, which is paid only after an extracted run. The fact is latched once seen (`LegendStep_<journey>_<n>`), because DeepExpedition receipts are pruned after 7 days. |
| `research` | `Research.Done` contains the research id. |

All 20 step facts resolve. No journey has an OPEN step.

## 3. Rules

**Discovery, not custody.** Progress counts permanent journal records, never what you hold now:
- selling, trading, losing on death and Ascending never lower it (Ascension preserves the Grimoire, Unlocks, Quests and Research);
- holding an item you never recorded counts nothing;
- previews and client claims never write a record.

The snapshot shows a separate **held** mark beside a recorded entry. Home displays still need the item itself, under the Trophy Gallery rule in `Util/FurnitureRules`.

**Live denominator.** The percent is recorded live entries divided by live entries, rounded down. A pending entry counts automatically once its source goes live. A larger denominator never revokes anything, because the payment markers are permanent (the Grimoire M9.8 rule). The UI also shows how many authored entries can't be found yet.

**Payments.** Each reward is paid once: `ReceiptService:Claim` (kind `Collection`) plus a permanent marker unlock.

| What | Receipt key | Grants | Marker |
|---|---|---|---|
| Milestone 25 / 50 / 100 % | `coll:<collection>:<pct>` | The bible title. At 100 % also `Plaque_<collection>` (display plaque recognition, not an item). | `Collection_<collection>_<pct>` |
| Achievement | `collach:<id>` | Title and plaque (the same as the 100 % milestone; granting twice changes nothing) | `Feat047_<id>` |
| Journey | `legend:<id>` | The journey title (journal recognition). Power 0. | `Legend_<id>` |

A pruned receipt never pays again, because the marker blocks it. All rewards are titles and recognition: no item, no power.

**Privacy and legacy titles.** Titles are ordinary Title cosmetics:
- they are seen only when worn;
- the inspect card follows the existing Social privacy rules;
- nothing is announced server-wide, and the snapshot goes only to its owner;
- titles survive Ascension, because Unlocks are preserved.

## 4. Runtime

- **`RegionalCollectionService` (Common).** Evaluation is marked dirty on:
  - a Grimoire change;
  - load;
  - a run end;
  - a stat change;
  - a request.

  It also re-checks every 30 s `[DEFAULT]`, because quests, research and deep receipts change without a Grimoire event. `:Evaluate(player)` pays and `:Send(player)` sends the snapshot.
- **Remotes** (`Net`, after `RequestAppraise`):
  - `RequestCollections()`: no arguments; rate limited (2 s); refused when the flag is off or the profile is not loaded.
  - `CollectionSnapshot`: sent to the owner only.
- **Client: `Util/CollectionView`.**
  - The Grimoire tab gets a "Regional collections..." row once a snapshot exists.
  - The view has four parts: regions with their collections, each collection's entries (`[x]` recorded, `[x] held`, `[  ]` not yet, `[--]` not findable yet), the 20 achievements, and the 4 journeys with each step and its finale text.
  - It uses the menu's plain rows and tap buttons, so it works on mobile.
  - All text is in `Config/Strings` under `Collections.*` and `Ui.Collections.*`.

## 5. Decisions and seams

**[DEFAULT] (0.47 autonomous design):**
- the 30 s re-check;
- the receipt kind and the key and marker names;
- the derived title cosmetic ids;
- the live denominator;
- the regional 25 % and 50 % titles are region-specific (founder, 2026-12-04): the bible's region-less name gets its region prefixed ("Hollowmere Relics Initiate", id `TitleCollHRelicsInitiate`), so every milestone in every region pays its own title.

**Obligation rows:** OB-G-20 to OB-G-27 in `OBLIGATIONS.md`. The open ones are:
- OB-G-24: 5 relic sources;
- OB-G-26: the journey finale scenes.

**Closed by the G-seams lane** (`feature/0.47G-seams`, `tests/Seams047G.spec.luau`):
- **OB-G-27 inspect badges and Chronicle.** `CollectionRules.earnedAchievements(data)` reads the earned completion achievements from their permanent markers (`Feat047_<id>`, with the `collach:<id>` receipt time while kept). One badge rule for every reader, `Server/Util/AchievementBadges.list`: the 23 baseline achievements first, then the earned collection achievements (Collections047 flag). `AchievementService.badges` and the SocialService inspect card both use it (the card had its own copy of the baseline loop). The client inspect card names them through `Collections047.AchievementById`. `HistorySnapshot` gains `collectionAchievements`, listed by name in the Chronicle tab. The ids never overlap `Config/Achievements`, so nothing is listed twice.
- **OB-G-25 plaques at home.** `CollectionRules.displayPlaques(data)`: one plaque per owned `Plaque_<collection>` (not the blocked Fish collections) and `Trophy_Grimoire<chapter>` unlock. HouseService draws them beside the trophy wall, on the lot's side edge, through the existing trophy wall contract (`Util/Build` parts and one sign, no new art, FA-0.47-08 greybox): a `PlaqueWall` board, one tile per plaque (gold = collection, violet = Grimoire; attributes `Plaque`, `PlaqueLabel`) and a sign "PLAQUES (n)" with up to 8 names. Nothing is drawn before the first plaque. It is recognition from the unlock, never an item.

## 6. Studio script (parent)

**Setup.** In Edit mode, set these Workspace attributes:
- `Feature_Collections047 = true`;
- `Feature_Achievements = true` (Atlas recording);
- `PlaceKind = "Tavern"`, or leave it unset.

Then press Play.

1. **Snapshot.** In a Client `execute_luau`, connect `Remotes.CollectionSnapshot.OnClientEvent` and fire `Remotes.RequestCollections:FireServer()`. Expect 24 collections:
   - every Fish collection has `live = 0`;
   - `GDE.Collection.H.Relics` has `live = 38` and `authored = 40`.

   Open the Menu, then Grimoire, then "Regional collections..." and tap Open / Back. Repeat in the device emulator (touch).
2. **Milestone, paid once.** In a Server `execute_luau`, fire `ServerStorage.DebugAtlasRecord:Fire(player, "GDE.Secret.H.D01.1")` for 7 Hollowmere secrets, taken from the H.Secrets entries in `Config/Collections047`. Within about 25 s (the GrimoireService derive, then this service):
   - Notify "Hollowmere Secrets 25% recorded! Title unlocked: Hollowmere Secrets Initiate." (7 of 25 is 28 %, past the 25 % milestone);
   - the player attribute `OwnedCosmetics` contains `TitleCollHSecretsInitiate`.

   Fire the same ids again: no second Notify.
3. **100 % and achievement.** Record all 25 H secrets. Expect:
   - Notifies for 50 %, 100 % and "Achievement: Hollowmere Secrets Master!";
   - `OwnedCosmetics` contains `TitleCollSecretsCurator` and `TitleCollHSecretsMaster`;
   - the snapshot shows `paid = {25, 50, 100}` and the achievement id.

   Wear the title (Wardrobe), then inspect yourself: the title shows. Leave and rejoin the mock session: nothing is paid again.
4. **Collection vs custody.** Use a map run (`PlaceKind = "Map"`). Pick up any `GDE.Flex.*` relic, or another H.Relics entry, and extract. The collection shows it as `[x] held`. Sell it at the merchant: it shows `[x]` and the percent is unchanged.
5. **Journey facts.** Open `GDE.Legendary.H`:
   - each step turns `[x]` only when its own fact lands: finish `GDE.Quest.Region.H.2`, pass the GDE.Boss.02 challenge (`Feature_Bosses047` on, `DebugStartEncounter`, see `E/BOSSES.md`), reach 50 % of H.Relics, complete deep route H.3 and extract, finish research `GDE.Research.037`;
   - a plain boss defeat without passing the challenge leaves the boss step open;
   - after all five steps: Notify "Legendary journey complete: The Hearth That Survived!", and the title is owned.
6. **Flag off.** Set `Feature_Collections047 = false`: there is no Grimoire row, no snapshot and no payment, and recorded progress stays in the save.
7. **G seams: badges, Chronicle, plaques** (`Feature_Achievements`, `Feature_Collections047` on). After step 3:
   - inspect yourself (`RequestInspect`): the card lists "Hollowmere Secrets Master" after the baseline achievements;
   - Menu → Chronicle: the Achievements list ends with "Hollowmere Secrets Master · <date>";
   - plaques: set `PlaceKind = "Neighborhood"` and play with a house (house tier 1 or higher). Record the 25 H secrets with `ServerStorage.DebugAtlasRecord` (as in step 3; RegionalCollectionService is Common), then refresh the plot (any home action that sends the HomeSnapshot, e.g. place a furniture piece, or rejoin). Next to the trophy wall, on the lot's right edge, stands the `PlaqueWall` board with a gold tile named `Plaque:Plaque_GDE.Collection.H.Secrets` and the sign "PLAQUES (1)". A profile with no plaque has no board.
