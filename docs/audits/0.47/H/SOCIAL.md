# 0.47 H02: squad, social and duels (lane H-social)

Branch `feature/0.47H-social` (base `e0a76e6`). Flag `Social047` (default off; on in the Gameplay profile). The cups also need `Duels`. No save change.

Founder rules in force: no ranked PvP, minigames, guilds, Social Capital or permanent companions; every core progression step keeps a solo alternative; real multi-client stays gated (0.6).

## What was built

| Bible id | Runtime | Behaviour |
|---|---|---|
| `GDE.Duel.Training` Equal Focus Cup | `TournamentService`, `Util/TournamentRules`, `Config/Social047.Cups` | A cup is a mutual challenge through DuelService's consent: challenge, then the other side challenges back with the same cup. DuelService:CanChallenge does the grounds, range, quiet-zone, privacy and block checks. Each bout is a DuelService 1v1 (`Begin(a, b, onEnd)`), with a knockout at 1 HP and everyone healed. Normalized practice gear applies to every bout: `GearService:SetNormalized` (gear, identity, Ascension and paid stats count for nothing, wand multiplier 1, max health 100), BossGear traits off, mastery choices off (`SpellService` resolveSpell), loadout override Fireball + Frost Bolt, 0 plates and full mana. All of it is restored when the match ends. A match is best of three. |
| `GDE.Duel.Bracket` Bracket Masters | same | Both gear scores must sit inside one `Config/Maps` bracket, checked before every bout. Results come only from a server knockout; a timeout or a duelist leaving voids the match. |
| Recognition | ReceiptService kind `Tournament` | One title per cup, paid once (`cup:<cupId>`). Each won match against a new account adds `cupwin:<cupId>:<opponent>`. Equal Focus needs 1 distinct win; Bracket Masters needs 3 `[DEFAULT]`. A repeated pair never counts twice, and nothing counts on a private (VIP) server. |
| `GDE.Exhibit.Property` | `ExhibitionService` (Neighborhood), `Util/ExhibitionRules`, `ShowcaseStore.open` | The owner opts in per session (`RequestExhibition("Open")`). Listing needs a house, Friends or Public visits, and at least one Trophy Gallery display. A row has only the user id, display name, neighborhood id, visit mode and display template ids: no UID, position, server or text. A viewer sees a row only if the owner's visit rule lets them in, neither player has blocked the other, the viewer hasn't hidden it, and fewer than 3 accounts have reported it. Visit goes through `PropertyService:Visit` (the one visit rule). Report takes a fixed code (Offensive, Misleading, Spam). The service moves no item. |
| `GDE.Community.H/S/M/A` | `CommunityRestorationService`, `Util/CommunityRules`, `Util/CommunityStore` | **What counts:** a committed `Restoration` receipt (home Workshop or district service desk restorations), an ExplorationService survey point, or an authored `survey.record` step. Each counts once per character, in the region of the place where it happens. At most 5 count per character per weekly cycle `[DEFAULT]`.<br>**Goal:** max(3, 3 x contributors), up to 20 `[DEFAULT: 3 per contributor]`. The cycle closes once the goal is reached.<br>**Reward:** contributors only, once per cycle (`comm:<R>:<week>`, kind `Community`): region standing +5 (`Extras.Reputation.Region<R>`) and one roll of the linked `GDE.Event.<R>.Chain.3` reward pool, which is the ordinary event work reward (`Util/EventReward047`), delivered to the stash or recovery inbox.<br>**Store:** the aggregate is a MemoryStore sorted map changed only with UpdateAsync. Studio uses an in-memory store. Live failures fail closed: nothing is counted and nothing is paid. |
| Co-op puzzles | none | The bible has no authored co-op puzzle (OB-H-35 OPEN). The three tavern games (`GDE.Tavern.RunePairs`, `.LanternGrid`, `.WitnessRiddle`) are AUTHORIZED_NA standalone minigames and are not built. |

Client: Menu → Social tab, `Util/SocialView047` (display + intent only). It shows cup rows for wizards within 30 studs, the exhibition list with List / Unlist, Visit, Hide and Report (with a reason), and the community progress per region.

Remotes:
- `RequestTournament(cupId, userId)`
- `RequestExhibition(action, userId?, reason?)` → `ExhibitionList`
- `RequestCommunity047("Status")` → `CommunityStatus047`

Receipt families `Tournament` (500) and `Community` (200) are in `Util/ReceiptLedger`. The titles `TitleEqualFocusVictor` and `TitleBracketMaster` are merged into `Config/Cosmetics`.

## [DEFAULT] decisions (0.47 autonomous design)
- The bible's "three best-of-three bouts" is read as one match of up to three bouts, first to two knockouts.
- Recognition is a title per cup. Bracket Masters needs 3 distinct opponents; Equal Focus needs 1.
- Only a knockout is an authoritative result. A timeout or leaving voids the match, so a walk-away can never be farmed.
- The exhibition opt-in lasts one session (no save field). Listings refresh every 30 s (entry TTL 120 s), and 3 distinct reporters within 24 h hide a listing.
- The community cycle is a UTC week, with 3 required receipts per contributor. The goal is checked on load, after each counted contribution and every 60 s.

## Seams
- `ExhibitionService` does not build cross-server visit travel to a listing on another server. That travel is gated (B1).
- `OB-H-36`: multi-client and published-MemoryStore proof are gated (0.6).

## Studio script (parent; single client unless noted)
1. **Setup.** Set Workspace attributes `FeatureProfile = "Gameplay"` (or `Feature_Social047 = true`, `Feature_Duels = true`). Press Play in the Tavern.
2. **Cups.**
   - **Single client:** from a Client `execute_luau`, fire `RequestTournament` with an unknown cup or yourself as the target. Expect nothing.
   - **Two clients (local server, multi-client gate):** A fires `RequestTournament("GDE.Duel.Training", B.UserId)`, then B fires the same with A's id. Expect "bout 1" and `CupId` / `CupScore` attributes. While normalized, expect `MaxMana` = 100, `Loadout` = Fireball / Frost Bolt, and humanoid MaxHealth = 100.
   - Knock B out twice. Expect A to get `Cosmetic_TitleEqualFocusVictor`, everyone's gear to come back (`MaxMana` restored), no item or gold change, and a second match between the same pair to pay nothing.
   - Bracket Masters with gear scores 1 and 60 is refused ("same map bracket").
3. **Exhibition (Neighborhood).**
   - Set `PlaceKind = "Neighborhood"`. Use `StudioStartingGold`, buy a house, place a Trophy Gallery display (Decor), and set visits to Friends.
   - Fire `RequestExhibition("Open")`. Expect "listed".
   - Fire `RequestExhibition("List")`. The `ExhibitionList` you receive omits your own row, and `listed` is true.
   - Set visits to Private and Open again. Expect the "Open your visits" refusal.
   - A second client seeing and entering the gallery needs multi-client.
4. **Community.**
   - Set `PlaceKind = "Map"` and `MapId = "Map1"`. Finish three survey points (Exploration047 sites) or three home restorations (Neighborhood).
   - Expect a "your work counted (n/5)" notice each time.
   - After the third, expect "Hollowmere Public Restoration complete" and `Rep_RegionH` +5. One work-pool item lands in the stash or recovery inbox.
   - `RequestCommunity047("Status")` shows 3/3. A further contribution is refused as closed (no notice), and nothing is paid twice.
5. Remove the Workspace attributes.
