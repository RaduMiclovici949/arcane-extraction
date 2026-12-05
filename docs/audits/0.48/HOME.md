# 0.48 founder amendment: Home lane

Branch `lane/048-home`. Scope: the housing, crafting, research and profession interface reviews, and Journal › How it works (Ghost / Red / Watch and every currency). All new UI is behind `Ui048`; with the flag off every surface is the inherited 0.47 one. No server request, remote, rule or save field changed. Text: `src/shared/Config/Strings048/Home.luau` (`Ui.Home.*`, `Ui.Handbook.*`). Tests: `tests/Home048.spec.luau`.

## Building blocks

| Module | What it is |
|---|---|
| `client/Util/CardGrid` | Responsive card grid: title, state badge, have/need chips (green met, red missing, plain info), wrapped lines, progress/time bar, the card's own action buttons. Columns from the parent width (max 2 on touch); filter chip row (`tabs`). |
| `shared/Util/RecipeCards` | Pure: a recipe or research project -> card facts (needs with have/need, gates met / not met / unknown, time, state Ready / Busy / Missing / Locked, or Done / Active / Queued / Waiting for research, with the reason key), sort, tally, filter, page. The server still decides; unknown gates (boss, quest, region, inscription) show as information. |
| `shared/Util/HomeOverview` | Pure: the path to a working home (house -> Wand Workshop -> Cauldron Hut -> Arcane Library -> Herb Garden -> facility tier 2), next step, the eleven facilities with what each unlocks and why it can't be built yet (no house, no slot, facility tier, max level). |
| `shared/Util/HandbookTopics` | Pure: the six handbook topics and sixteen currencies. Law numbers are a mirror of server `Util/LawRules` / `Util/SigilRules` (the spec compares them); every other number is read from config (`Args`). |
| `client/Util/Handbook` | `Handbook.show(topic)` opens Journal › How it works on that topic; `Handbook.button(parent, topic)` is a round "?" button. |
| `client/Util/HomeState` | The last `HomeSnapshot` / `CraftJobs` the station windows already receive, shared with the book's Home page (no second listener on those remotes). |

## Per system: before -> after

### World › Home (`HomePagesController`, `MenuPages.register("Home")`)
- Before: inherited `sections.Home`: a text list of property rows, chests and visit buttons; nothing about what a house unlocks, no next step, facilities invisible from the book.
- After: status card (house, facility tier, neighborhood, building slots) + next-step card (bar of steps done, the exact place to go, a link to Gold and materials explained); Running now (research with time left and queue, crafting job ready / time left, crops with growth bars); Facilities grid (built level / not built, what it unlocks, how to use it or why not yet, build cost); Rooms grid (Housing047); chests as cards (fill, show, buy next chest), chest and stash items paginated 12 with To stash / To chest; visits as a privacy card with one button per mode + visitable homes. Away from home it explains where the home is and what it unlocks (the client has no house fact outside the Neighborhood, gap 1).
- 11 questions: what it is = status card; why it matters = `Ui.Home.Page.Why` + tier rule; how to reach it = `HowToReach`; what I can do now = Running now + facility actions; what I need first = next-step card + facility "Not yet: ..."; where to go = `Ui.Home.Step.Where.*` / `FacilityUse.*`; how it progresses = steps bar, facility levels, next house line; what I get = `Ui.Home.Facility.*` / room lines; why it failed = blocked reasons; what next = next step; how it connects = Handbook link, research / crafting / greenhouse cards.

### Crafting stations (`client/Util/CraftingWindow`, Workshop / Cauldron / Tavern workbench)
- Before: one long scrolling list of recipe rows with a Craft button each; missing materials only in the server's refusal toast.
- After (`buildCards`, 880x580): materials chip header with Restore and "?" (Currencies); job panel (making X, ready in, Claim, Claim + start again = the same server calls); state tabs with counts (All / Ready / Busy / Missing / Locked / Tracked) and category tabs (Gear / Supplies / Materials / Furniture / Other); paged recipe cards (12) with have/need chips, gates (station level, facility tier, research, region, boss, quest, inscription), time, output count, Craft/Start + Track; side column salvage + attune cards. Requests unchanged: `RequestCraft`, `RequestCraftClaim`, `RequestTrackRecipe`, `RequestSalvage`.
- 11 questions: card title/subtitle (what), output + category (why), the station (how to reach), Ready filter (now), red chips + reason (need first / why failed), gates name the place (where), station level / facility tier gates (progress), output count (get), Tracked + job panel (next), research / boss / quest gates (connects).

### Research (`HomeController.buildLibraryCards`, Arcane Library)
- Before: a list of projects with Research buttons; queues and waiting reasons only in text.
- After (880x580): status line (researching X, time left, slots in use) ; filters All / Ready / Missing / Running / Waiting / Locked / Done with counts; paged research cards: cost chips have/need, time, what it opens (shop item, spell slots, recipe count, knowledge kind), state + reason (no library, facility tier, missing), Research / Queue -> `RequestStartResearch` (unchanged).

### Greenhouse (`GardenController`)
- Before: bed rows and a crop list as text buttons.
- After (820x560 + "?"): bed cards with growth bars and Harvest; crop cards with seed have/need, facility tier, grow time, what it gives, "Plant in Bed N" for the first free bed; no-beds card says how to get one. Requests unchanged (`RequestGarden` Plant / Harvest).

### Furniture (`HomeStationsController.buildFurnitureCards`)
- Before: a column of identical Place buttons per spot.
- After (760x520): a card per spot (Seat / Wall / Light / Floor) with what is placed, Place {name} actions for owned pieces, Clear; fallback line says where pieces come from. Requests unchanged.

### Character › Progress › Professions (`MenuPages.register("Professions")`)
- Before: inherited tab: track rows with xp numbers.
- After: intro (verified work only, xp per result, daily cap, no combat power, kept on ascension); a card per track: rank badge, xp bar, How / Where lines, current and next reward; services and commissions as cards (rank needed, needs, standing / xp chips, Fulfil only on an expedition -> `RequestProfessionOrder`); weekly salvage commission; Greenhouse summary + crop cards. Ready when `ProfessionSnapshot` arrives (`RequestProfessionSnapshot` fired once, existing remote).

### Journal › How it works (`HandbookController`, `MenuPages.register("Handbook")`)
Topics: Ghost, Red and Watch / How you become Red (heat per crime from LawRules) / Wanted level and witnesses / The Arcane Watch (joining, arrests, surrender, bounties, bribes, ranks) / How a run ends (extract, arrest, death, Ghost deaths) / Gold and other currencies. Currency cards show "You have N" live for attribute-backed ones and an Open button to the page where you spend it.

| Currency | What / where it lives | How to get it | Spend at |
|---|---|---|---|
| Gold | save `Gold`, attr `Gold` | merchants (as coins), contracts, quests, level-ups, tills, bounties, events, bosses | shops, houses, buildings, research, crafting, Path 1000 / switch 250, vault, chests, sigils, appraisals |
| Carried coins | attr `CarriedGold` | map merchants, run rewards | banked on extraction; lost on death / arrest |
| Aether Shards | balance `AetherShards` | levels 35/60/100 (5/10/15), Grimoire complete 5, Ascension 10, veteran contracts, store (mock) | lineage redemption (Common 5 ... Divine 500) |
| Lineage tickets | save `Identity.Tickets` | 2 a week (weekly contracts), levels 10/35/60/100, Ascension | lineage roll (odds shown) |
| Premium rolls (mock) | balance `LineageRolls` | store (mock) | lineage roll |
| Restoration Sigils | save `Sigils.Credits`, attr `SigilCredits` | buy with gold (30% of the covered value), rewards, store (mock) | insure a run's gear |
| Crafting materials | save `Materials` | salvage (Tavern workbench, Wand Workshop +25%) | recipes, enchanting, community hand-ins |
| Gathered / boss materials | stash items | gathering, enemies, bosses, Greenhouse, caravans | home recipes, boss forges, orders |
| Experience / level | save `XP`, attr `Level` | runs, quests, contracts, discoveries | never spent; levels gate regions, tickets |
| Rested | save `Extras.Rested.Pool` | 72 h away | bonus for 60 min |
| Path mastery | save `Identity.PathXP` | play with the Path | Path rewards |
| Spell mastery | save `Extras.Mastery` | casting in fights | mastery choices |
| Profession xp | save `Professions.Xp` | verified work | information, services, commissions, titles |
| Faction standing | save `Extras.Reputation` | Watch runs, arrests, Red / profit extracts, Veiled Exchange, trades, regions | titles only |
| Watch reputation | save `Extras.Reputation.Watch`, attr `Rep_Watch` | Watch extracts, arrests | ranks Recruit 0 ... Commander 5000; bribes cost it |
| Season | balance `SeasonXP:<season>` | contracts, runs of 5+ minutes | level rewards (premium track = pass, mock) |
| Store (mock) | save `Entitlements` | store, odds disclosed | paid gold capped 10000 / week; scored power |

Entry points: crime warning "What is Red?" (States; closes the dialog the same way as Stay a Ghost), the bounty board "?" (Wanted), the home gold panel "?" (Currencies), the crafting window "?" (Currencies), Home next-step card (Currencies), Greenhouse "?".

## For the lead (files outside this lane)

HUD hooks (one line each, behind `Ui048`):
- `RunHudController`, after the state line is created: `Handbook.button(stateLabel.Parent, "States")` (position it right of the state text).
- `TavernController`, after `Ui.goldPanel(gui, LocalPlayer)`: `Handbook.button(gui, "Currencies", 28).Position = UDim2.fromOffset(188, 64)` (the same spot as the home gold panel).
- Or make `Ui.goldPanel` itself call `Handbook.show("Currencies")` on click (Ui is lead-owned).

Interface register rows (`tools/audit/screens048.json`, `wp08` / `label` text only; ids unchanged):
- `tab:Home`: label "property, facilities, next step, running jobs, rooms, chests, visits"; wp08 "0.48 Home lane: card page (HomePagesController) under Ui048".
- `tab:Professions`: wp08 "0.48 Home lane: track cards, orders, greenhouse (HomePagesController) under Ui048".
- `tab:Handbook`: already present; owner HandbookController.
- `window:Library`, the crafting windows (Workshop, Cauldron, Tavern workbench), Garden, Furniture: wp08 append "0.48 Home lane: card grid with filters and pages under Ui048".

## Gaps (not fixed here)
1. The Tavern / Map client has no house-ownership fact (no attribute), so World › Home away from the Neighborhood shows generic guidance. A read-only `HouseTier` player attribute set by HouseService would let it show the real status everywhere.
2. Recipe gates the client cannot know (boss defeated, quest done, region extracted, inscription spell known) show as information chips; the server still refuses with its own message.
3. Save field `Law.WatchXP` has no reader: the Watch rank reads `Extras.Reputation.Watch`. The handbook documents the reputation the game actually uses.
4. `PropertySnapshot` only arrives with the `Property` flag; without it the chests / visits sections show their empty state.
5. Enchanting table window not converted to cards (lower priority; inherited window).

## Studio checks (lead)
Neighborhood place: Workspace `PlaceKind = "Neighborhood"`, `Feature_Ui048 = true` (and the Gameplay profile for 0.47 content), Play:
1. Menu › World › Home: no house -> next step "Buy a Cottage ..." with Where; buy a house, build a Wand Workshop -> the step advances, facility card shows Level 1/N.
2. Walk to the Wand Workshop: card window, tabs show counts, a recipe with missing material shows red chips + "Not yet"; Craft a Ready recipe; a timed recipe shows the job panel and Claim.
3. Arcane Library: cards, Research then Queue a second project; the Home page Running now shows both.
4. Greenhouse: plant from a crop card; bed card shows a growth bar.
5. Furniture station: Place / Clear on a spot.
6. Menu › Character › Progress › Professions: track cards with xp bars and How / Where.
7. Menu › Journal › How it works: six tabs; Currencies shows You have N gold; Open buttons navigate.
8. Map place (`PlaceKind = "Map"`): first crime warning -> "What is Red?" opens States and the crime does not happen; bounty board "?" opens Wanted.
9. Flag off: every surface above is the inherited one.
