# H02 masterplan: Village Square, Market Street and the Market Place (village core), r5, for founder review

**Status: proposed.** Nothing is built or re-bound. Batches start only after founder approval. Gameplay binding moves at the end-of-H02 migration (GPL-03).

r5 applies the founder's masterplan decisions (contract A6, D1–D5). Requirement ids are from `../../FOUNDER_PRODUCTION_CONTRACT.md`. Method: `RECONCILIATION.md` §8 (SET-07).

`[P]` = proposal or enrichment where canon is silent (OCC-04). r4 is kept in `r4/` for comparison.

## Evidence

| What | File |
|---|---|
| Site plan on the H01v2 terrain (2-stud contours, water, streets, open spaces, plots, doors in red, underground in purple) | `village_core_siteplan.png` |
| Plan data: the single source for checks, renders and Studio massing | `village_core.plan.json` |
| Studio playtest, massing on the live H01v2 preview (review folder, not saved to the place) | `screens/mp5_studio_01_aerial.jpg`, `_02_market_from_townhall_steps.jpg`, `_03_market_from_belvedere.jpg`, `_04_square_up_market_street.jpg` |
| Blender massing on the terrain | `renders/mp_*.jpg` (2 aerials, bridge, square → Market Street, 3 market-place views, belvedere) |
| SET-05 crosswalk, 101 rows | `CROSSWALK.md` |
| Generators | `tools/hollowmere/h02/masterplan/{masterplan,siteplan,blockout,studio_blockout,crosswalk}.py` |

The massing shows footprint, height, roof form and annexes per building type. It is not the architecture: each building gets the H02 cottage-level treatment in its batch.

## 1. What changed from r4, and why (A6)

**D1: canonical function governs, not suggested dimensions.** Each building now carries a room programme: its canonical site rooms from `Buildings_280.json`, its legacy containers, and the occupant's household rooms [P]. A new automated check requires the programme to fit the usable floor area (82% of gross per storey).

**The composition was redesigned.** I used the authority to extend the street, relocate the Town Hall and expand plots:
- **A real market place on the crest.** H01v2 has a level crest at 40–41 studs (x 100–155). In r4 Market Street ran over it as a plain street. Now the street climbs from the square for about 30 studs and opens into a lens-shaped market place about 58 × 40.
- **The Weighhouse is an island market house** in the market place, the canon's "vaulted weighhouse". Its open stone arcade is the canonical public hall, and the weighing room and weigh-master's room sit above. Seen from the square, its arcade closes the view up Market Street (`screens/mp5_studio_04`).
  - At 26 × 20 it filled the market place: lanes only, no place.
  - As a market house it is 22 × 16, still fits the full canon programme (534 of 577 usable) and leaves 12–15-stud lanes on both sides and a stall area east.
- **The Under-Market Cellar is literally under the market.** U01 grew to 1,252 studs², 84% of the canon footprint (r4: 49%).
- **The Town Hall moves to the east head** of the market place on a stone podium with steps, its clock tower on the axis.
  - The three H01v2 roads east (Watchtower Hill, Old Mine, Barley Fields) share one line along z −212, which now passes through the Town Hall's site. The East Road takes them round its south side and rejoins the line at (201, −207).
  - No other H01v2 site moves.
- **The D01 sites follow their canonical adjacency chain** (`adjacency` in `Buildings_280.json`): Weighhouse (D01.1) faces the Bakery (D01.2) → Linen Loft (D01.3) → Herbal Courtyard (D01.4), along the sunny north frontage. The Coin Repair Booth (D01.5) is across the place, its lookout over the market.

**D2: homes bound to buildings at migration.** Beyond r4's bindings: Maeve Thorn and Sergeant Holt get houses on lower Market Street, between the Watch Post and the Town Hall. Holt's workplace is the Town Hall.

**D3: the Smithy gets a smith.** A forge that is always unstaffed reads as missing content, and none of the 40 canonical NPCs is a smith. Re-tasking a canonical NPC would contradict their canonical workplace. So I add one inhabitant, kept deliberately small (§3).

**D4:** Pip keeps a market-day pitch at the river steps and is at the inn otherwise.

**D5:** PER-03 is deferred to representative settlement performance validation.

## 2. Structure and checks

**Path through the core:** bridge → riverside quay (31) → upper square (33.5) → Market Street (12 wide, climbing about 1 in 8) → Market Place on the crest (40–41) → Town Hall podium → East Road. Behind the north frontage, a Back Lane (packed earth) serves the yards, woodstore, herb-court gate and roof ladders. The Oven Passage alley links the market place to the Back Lane between the Granary and the Bakery: a shortcut and an escape route.

| Street | Kind | Half-width |
|---|---|---|
| Market Street | high street, cobble | 6 |
| Mill Lane | lane, cobble | 3 |
| Back Lane | back lane, packed earth | 2.5 |
| Oven Passage | alley, cobble | 1.75 |
| East Road | road, packed earth (the H01v2 routes east) | 3.5 |

**Open spaces:** the Village Square (two levels, quay edge with steps) and the Market Place (graded to the crest).

**`masterplan.py`: ALL CHECKS PASS.** The checks:
- footprint × street;
- footprint × open space (the island must lie inside its open space);
- footprint × footprint;
- not over water;
- door approach lands on a street or an open space;
- fill limit by declared base: plinth ≤ 4, podium ≤ 6, back undercroft storey ≤ 9;
- **programme ≤ usable floor area** (new);
- underground cover ≥ 2 and away from water;
- riverbed above the sewer crown ≥ 2.

No H01v2 tree stands in a footprint, street or open space (checked against `landscape.npz`).

| Plot | Building | w × d, floors | Floor y | Base | Programme / usable | Occupant |
|---|---|---|---|---|---|---|
| P01 | Weighhouse: island market house, vaulted arcade below, timber hall above, hipped roof + lantern, balcony over the stalls | 22 × 16, 2 | 40.5 | plinth | 534 / 577 | Edda Scalehand (work) |
| P02 | Mayor's House: symmetric stone, hipped roof, walled garden | 22 × 16, 2 | 35.0 | plinth | 404 / 577 | Aldous (home) |
| P03 | Watch Post: lock-up at the bridgehead | 10 × 9, 1 | 33.5 | plinth | 66 / 74 | Maeve, Brann (work) |
| P04 | Bakery: crooked jettied shop-house + brick oven house in the yard | 16 × 18, 2 | 41.5 | plinth | 376 / 472 | Agnes (work + home), Perrin (garret) |
| P05 | Jeweler: tall narrow townhouse, external stair to the floor-1 booth, strongroom undercroft | 12 × 15, 3 | 36.0 | undercroft | 388 / 443 | Edmund Gilt (work + home) |
| P06 | Apothecary: thatched shop on a walled herb courtyard | 15 × 14, 2 | 45.5 | plinth | 331 / 344 | Old Marta (work + home) |
| P07 | Smithy: stone forge, open shelter onto the yard, smith's loft | 16 × 14, 1½ | 37.0 | plinth | 210 / 276 | Hobb Ember [P] |
| P08 | Linen Loft: three storeys, jetty, hoist gable | 15 × 18, 3 | 43.5 | plinth | 492 / 664 | Nora Threadwell (work + home) |
| P09 | Scalehand Cottage: H02 cottage type, faces the Weighhouse across the market | 17 × 12.5, 1½ | 36.0 | plinth | 147 / 261 | Edda (home) |
| P10 | Town Hall (D02): podium + steps, clock tower on the axis (placement and mass only) | 24 × 20, 2 | 39.5 | podium | D02 masterplan | Aldous, Holt (work) |
| P11 | Thorn House: small, Watch-neat | 12 × 12, 2 | 37.0 | plinth | 116 / 236 | Maeve Thorn (home) |
| P12 | Holt House: narrow townhouse | 13 × 12, 2 | 37.0 | plinth | 121 / 256 | Sergeant Holt (home) |
| P13 | Bakery Granary: blind stone walls, flour loft, hoist | 12 × 16, 2 | 37.5 | plinth | 280 / 315 | Agnes (bakery annex) |

The programme rooms per building are listed in `masterplan.py` (`programme=`). Outdoor rooms (court, yard, balcony, walled garden) are marked `ext` and not counted against floor area.

## 3. Occupant briefs (OCC-01..04, A6 D2)

**Agnes Crust, baker (H.N05) + Perrin Rye, apprentice (GDE.NPC.H.D01.2): P04 Bakery, P13 Granary.**
- **Canon:**
  - Agnes is skeptical: "Someone changed the route and forgot to change the rota."
  - Her quests: SIDE.002 The Missing Delivery, SIDE.006 Crust for the Late Shift, SIDE.013 The Cold Oven. MERCHANT.001 The Honest Merchant is bound here.
  - Perrin: "If the oven starts singing, don't harmonize"; he "wants to feed night workers without hiding the flour debt".
  - D01.2 rooms: entry, work, service gallery, storage, cooling niche, exit. Architectural direction: "a crooked bakery with floating flour".
- **Building:**
  - A visibly crooked jetty (the upper storey is rotated) facing the Weighhouse: the loaf and the scale stare at each other across the market.
  - The brick oven house in the yard carries the draft rune on its flue (SIDE.013). Perrin's garret sits over it, warm and cramped (his canon `private_rest`).
  - The cooling niche opens onto the Oven Passage, with a hatch for the night shift's bread (SIDE.006).
  - The Granary down on Market Street holds the grain floor and flour loft, with the flour debt chalked on its door [P]. It is a small, honest echo of the story's "impossible grain vault".
  - Agnes lives over the shop: a tidy parlour, the rota pinned up and crossed out [P].

**Edda Scalehand, weights inspector (GDE.NPC.H.D01.1): P01 Weighhouse (work), P09 Scalehand Cottage (home).**
- **Canon:**
  - "Her father's honest scale was blamed for a shortage; she keeps duplicate measurements."
  - D01.1 rooms: entry, public hall, work (weigh two loaves, find the oversized shadow), storage, balcony, exit.
  - Story: a hungry brass spirit steals weight from bread to feed an impossible grain vault.
  - SIDE.012 One Honest Measure is bound here.
- **Buildings:**
  - **Weighhouse:** the public scale and the noticeboard stand in the open west arcade, where anyone can watch a weighing. The work room and weigh-master's room upstairs open onto the balcony over the stalls. The stair core also hides the restricted stair down to U01.
  - **Cottage:** directly across the market from the Weighhouse, so she can see its doors from her window [P]. Small and scrupulously kept: her father's scale on the hall table, a press of duplicate ledgers.

**Edmund Gilt, jeweler (H.N06): P05 Jeweler + Coin Repair Booth.**
- **Canon:** methodical; "I keep an extra copy. The last time I trusted a single record, we lost a season." Legacy Jeweler: 3 Lockbox + JewelCase. D01.5 is on floor 1: stairs, work, lookout, storage.
- **Building:**
  - The tallest, narrowest, best-secured house in the core. An external timber stair climbs to the booth, whose lookout overhangs the market.
  - The ground falls south, so the lockboxes sit in a strongroom undercroft that is reachable only from inside [P].
  - Edmund lives on the second floor.

**Old Marta, herbalist (H.N02): P06 Apothecary + Herbal Courtyard.**
- **Canon:**
  - Wry: "Pick above the floodline. A clean leaf and a clean root are different things."
  - Quests: SIDE.001 Marta's Remedy, TUTORIAL.006 Go and Come Back, MERCHANT.002 A Better Salve.
  - D01.4 rooms: shelter, work, storage, open court.
- **Building:**
  - The highest plot on the market, its thatch the only one in the core (old, poor and stubborn [P]).
  - The walled courtyard climbs behind, with raised beds above flood height and a drying shelter. The court gate opens onto the Back Lane (canon exit).
  - She lives behind the shop.

**Nora Threadwell, tailor (H.N07): P08 Linen Loft.**
- **Canon:** wry; "People call it quiet here because nobody asks about the night shift." SIDE.014 A Hem for Rain, MERCHANT.003 Soft Thread. D01.3 rooms: archive, work, storage, hidden alcove, reading loft.
- **Building:**
  - Three storeys between the Bakery and the Apothecary: shop and archive on the ground floor, workroom on the first, the reading loft under the hoist gable.
  - The hidden alcove sits behind the linen presses.
  - Waxed cloth dries from the hoist over the market.

**Constable Maeve Thorn (H.N20) + Captain Brann: P03 Watch Post (work), P11 Thorn House (home).**
- **Canon:** skeptical market patrol: "Someone changed the route and forgot to change the rota." WATCH.002 Quiet Before Opening (record the market patrol relief points). Brann's BookEm / HotPursuit / WatchRemediation at the legacy constablePost.
- **Buildings:**
  - **Watch Post:** at the bridgehead, the one spot that sees both the bridge and the square. Rota board, cell, kit store.
  - **Thorn House:** a minute from both her post and the market. Spare, orderly, a duplicate rota on the kitchen wall [P].

**Sergeant Holt, patrol supervisor (H.N17): P12 Holt House (home).** He works at the Town Hall (D02). His house sits between his post and the Watch Post [P]; its interior is designed with D02.

**Mayor Aldous (H.N01): P02 Mayor's House (home).**
- **Canon:** methodical: "There is a public copy of the minutes. I am less certain there is a complete one." SIDE.011 The Council Copy is at the Town Hall. Legacy MayorsHouse: Wardrobe, 2 HouseChest, MayorsDesk; FishingForDinner giver.
- **Building:** the wealthiest house in the core, on the square behind its walled garden. The study holds the MayorsDesk and private copies of the minutes, filed in triplicate [P].

**Hobb Ember, smith: P07 Smithy. New inhabitant, A6 D3 [P].**
- **Why him:** none of the 40 named NPCs is a smith, and an always-unstaffed forge reads as missing content.
- **Lore and relationships:**
  - The elder brother of Lark Ember (GDE.NPC.H.D09.2, charcoal burner): he buys her charcoal, so the woods and the market are connected by trade.
  - He casts and stamps the market weights that Edda tests. That ties him into the D01 story without changing any quest: he swears the hollow-based weight of SIDE.012 is not his casting [P, dialogue only].
- **Scope:**
  - No shop, no quests, no new system: dialogue lines, a schedule, and a home loft over the forge.
  - The legacy BlacksmithRack and SupplyCrate containers stay as they are (burglary targets).
  - He shoes travellers' horses in the forge yard by the bridge road.
- **Contract change:** this would make 41 named Hollowmere NPCs (OCC-01 currently says 40). It is recorded as an A6 D3 decision, and **the founder can veto it** at review.

**Pip the Fence (H.N03):** market-day pitch at the river steps, otherwise at the H.D06 Lantern Inn (A6 D4).

## 4. Underground (UND-01, UND-03)

| Id | Space | Floor y / height | Host and access | Checks |
|---|---|---|---|---|
| U01 | Under-Market Cellar (D01.6) | 28 / 7, 1,252 studs² (84% of canon 44 × 34) | Under the market place and the Weighhouse. Canon rooms: entry (foot of the restricted stair in the Weighhouse stair core), descent, work, branch chamber, storage, retreat, exit (a bricked arch, then a stair down to the sewer). Canon access: permit or existing crime flow. Bread-shaped stalactites (canon direction) | min cover 3.0 |
| U02 | Sewers (legacy: 6 nooks incl. 2 SmugglersLockbox, 3 shafts, Giant Rats) | 12 / 6 | Hatch on the square (break-in), shaft at the Town Hall steps. Runs under Market Street and the market place, and under the river to the hidden Sewer Outfall on the west bank | riverbed 21.7 vs crown 18.0 = 3.7 |

## 5. Crosswalk (SET-05)

`CROSSWALK.md` has 101 rows, all "planned":

| Kind | Rows |
|---|---|
| Legacy container sockets | 28 |
| Legacy buildings with container types | 7 |
| 0.47 sites (D01.1–6) | 6 |
| 0.47 sockets | 25 |
| NPC bindings, incl. the D2 homes and the D3 smith | 15 |
| Quest targets | 13 |
| Fixtures | 7 |

No id is dropped or duplicated; containers move with their building. Deferred to later batches: the Library (legacy; D02/D07), the Lantern Inn (D06, Tavern stage), the D02 interior design of the Town Hall.

## 6. What the review views show (honest)

- **Studio, from the Town Hall steps** (`screens/mp5_studio_02`): a real market place. Stalls in front of the Weighhouse's east arcade and balcony, shop frontages on both sides.
- **Studio, from the square** (`screens/mp5_studio_04`): Market Street climbs to the Weighhouse arcade, which closes the view.
- **The aerial** reads as a compact market town on the bank, with roofs stepping up the slope.
- **Still batch work, not plan defects:**
  - The terrain is not regraded or paved yet, so the views show H01v2 grass and dirt traces where cobbles will be.
  - The stall awnings have no posts in the Studio massing.
  - Close-range Blender views of the market are dim on the shaded side.
  - The Studio massing (which removed the H01v2 placeholder blocks in the window) existed only during the playtest.

## 7. Open for the founder

- Visual approval of the masterplan (and of cottage v006) after inspecting the renders, per A6.
- Optional veto of the new inhabitant Hobb Ember (A6 D3, above).

No other decision is needed to continue. After approval, the next step is the settlement batches (one batch per group of plots, each at golden-sample quality), then the end-of-H02 migration.
