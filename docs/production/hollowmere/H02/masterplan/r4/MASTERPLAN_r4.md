# H02 masterplan: Village Square + Market Street (village core), r4, for founder review

Status: **proposed**. Nothing is built or re-bound. Batches start only after founder approval. Gameplay binding moves at the end-of-H02 migration (GPL-03). Requirement ids are from `../../FOUNDER_PRODUCTION_CONTRACT.md` (SET-*, ARC-*, OCC-*, UND-*). The method is `RECONCILIATION.md` §8 (SET-07): inventory → streets → plots → assignment → checks → evidence → review.

`[P]` = proposal or enrichment where canon is silent (OCC-04). Everything else is cited.

## Evidence

| What | File |
|---|---|
| Site plan on H01v2 terrain (2-stud contours, water, plan streets, square, plots, doors, underground outlines in purple) | `village_core_siteplan.png` |
| Plan data (single source for every check and render) | `village_core.plan.json` |
| Blender massing on the terrain: 2 aerial + 4 street-level views | `renders/mp_*.jpg` |
| Studio playtest, massing on the live H01v2 preview (review folder, not saved to the place) | `screens/mp_studio_01_aerial.jpg`, `_02_square_to_market.jpg`, `_03_market_street_up.jpg` |
| SET-05 crosswalk, 98 rows | `CROSSWALK.md` |
| Generators | `tools/hollowmere/h02/masterplan/{masterplan,siteplan,blockout,studio_blockout,crosswalk}.py` |

Regenerate: `python -I -X utf8 tools/hollowmere/h02/masterplan/masterplan.py <out>` prints the checks. `siteplan.py <png> 20 -255 160 -150 <plan.json>` draws the plan. `blockout.py` (Blender, headless) renders the views.

Massing communicates footprint, height, roof form and annexes per typology. It is not the architecture. Each building gets the H02 cottage treatment in its batch.

## 1. Structure

- **The square is the hinge between the bridge and the high street.** The Village Bridge (H01v2, kept) lands on a riverside quay at 31. The square rises in two levels: a lower quay at 31 and an upper square at 33.5, divided by the quay edge (steps, the river-steps corner). Market Street leaves the upper square's north-east corner.
- **Market Street climbs gently east** from 33 to 41 studs over about 64 studs (1 in 8, walkable). It is 14 studs wide, cobbled, on a slight bend.
- **The Town Hall closes the view.** Its Clock Stair tower (D02) stands on the axis (`screens/mp_studio_03`). The street reads as an enclosed medieval high street with jettied upper floors.
- **Burgage plots** (narrow fronts, deep yards) line the north side: Bakery, Jeweler, Apothecary. On a bend, their axes are blended 60% toward north so the plots run parallel instead of fanning.
- **The south side** is workshops and houses: the Smithy's forge yard faces the square, then the Linen Loft and Scalehand Cottage.
- **The Weighhouse** (D01.1) stands at the square's north edge as a civic building. Its open stone arcade faces the square and holds the noticeboard and public scale. The Under-Market Cellar (D01.6) lies beneath it.
- **The Mayor's House** faces the square from the south, behind a walled garden. The Watch Post lock-up stands at the bridgehead.

| Street | Kind | Half-width | Notes |
|---|---|---|---|
| Market Street | high street, cobble | 7 | square → Town Hall forecourt |
| Mill Lane | lane, cobble | 3 | square → Mill Footbridge (H01v2) |
| Back Lane | back lane, packed earth | 2.5 | service access to the north-side yards (bakery woodstore, herb courtyard); roof-ladder route [P] |
| Bakery Passage | alley, cobble | 1.75 | between Bakery and Jeweler, Market Street ↔ Back Lane; the shortcut and escape route a burglary needs (SET-02 "meaningful alleys") |

The H01v2 road traces through this area are superseded by these streets. The site plan shows them as thin lines only.

## 2. Plots and checks

All checks pass (`masterplan.py`: **ALL CHECKS PASS**):
- footprint × street (half-width + 0.25);
- footprint × footprint (0.75 sampling);
- not over water;
- door approach: 3 studs out lands on a street or the square;
- fill/cut flagged above 4 studs;
- underground cover ≥ 2, no water above except the sewer;
- riverbed above the sewer crown ≥ 2.

| Plot | Building (typology, ARC-02) | Size w×d, floors | Floor y | Fill / cut | Hosts |
|---|---|---|---|---|---|
| P01 | Weighhouse: civic hall over an open arcade | 18×17, 2 | 37.0 | 1.7 / 0.1 | D01.1 Market Weighhouse; noticeboard + public scale; stair to U01 |
| P02 | Mayor's House: wealthy symmetric stone house, walled garden | 22×16, 2 | 35.0 | 2.2 / 0.5 | legacy MayorsHouse; Aldous residence [P] |
| P03 | Watch Post: squat stone lock-up | 9×8, 1 | 33.5 | 1.2 / 1.4 | legacy constablePost; Maeve, Brann |
| P04 | Bakery: crooked jettied shop-house + brick oven house | 13×16, 2 | 37.5 | 0.5 / 0.3 | D01.2 Market Bread Oven + legacy Bakery |
| P05 | Jeweler: tall narrow townhouse, external stair to a first-floor booth | 12×15, 3 | 39.5 | 1.4 / 1.6 | D01.5 Market Coin Repair Booth (canon floor 1) + legacy Jeweler |
| P06 | Apothecary: thatched shop + walled herb courtyard | 12×12, 2 | 41.5 | 0.9 / 0.6 | D01.4 Market Herbal Courtyard + legacy Apothecary |
| P07 | Smithy: low stone workshop, open forge shelter on the yard | 16×14, 1 | 37.0 | 1.0 / 0.1 | legacy Blacksmith |
| P08 | Linen Loft: three-storey jettied house, hoist gable | 15×16, 3 | 37.0 | 1.1 / 0.6 | D01.3 Market Linen Loft + legacy Tailor |
| P09 | Scalehand Cottage: H02 cottage typology, varied | 17×12.5, 1½ | 40.5 | 3.7 / 0.4 | Edda's `private_rest` [P] |
| P10 | Town Hall (D02, placement only; built in its own district batch) | 26×20, 2 | 41.0 | 1.3 / 4.6 | H.G2 Town Hall Arch channel; sewer shaft |

**Footprint versus canon.** The 0.47 site designs give *suggested* footprints that are larger than these buildings. Measured as gross floor area (all storeys plus annexes or courts):

| Site | Canon footprint | This plan |
|---|---|---|
| Weighhouse | 36×28 | 61% |
| Bread Oven | 28×24 | 70% |
| Linen Loft | 32×30 | 75% |
| Herbal Courtyard | 32×26 | 49% |
| Coin Repair Booth | 18×24 | 125% |
| Under-Market Cellar | 44×34 | 49% |

A single-storey 36×28 hall would not fit Market Street's frontage next to the four other D01 sites. **Decision D1** below.

## 3. Occupant briefs (OCC-01..04)

Each brief: canon (source), then what the building must say. `H.N*` = `content/0.4.2/catalog/npcs.json`; `GDE.NPC.*` = bible `NPCs_180.json`; quests = `catalog/quests.json`; sites = `Buildings_280.json`.

**Agnes Crust, baker (H.N05) + Perrin Rye, apprentice (GDE.NPC.H.D01.2) → P04 Bakery.**
- **Canon:**
  - Agnes is skeptical: "My shift as baker usually ends after the last inspection"; "Someone changed the route and forgot to change the rota."
  - Her quests: SIDE.002 The Missing Delivery (flour sack under the ferry steps), SIDE.006 Crust for the Late Shift (bread for the night watch), SIDE.013 The Cold Oven (repair the draft rune). MERCHANT.001 The Honest Merchant is bound here.
  - Perrin: "If the oven starts singing, don't harmonize"; he "wants to feed night workers without hiding the flour debt".
  - Site D01.2 rooms: entry, work, service gallery, storage, cooling niche, exit. Architectural direction "a crooked bakery with floating flour".
- **Building:**
  - A crooked, leaning jetty (the upper floor is rotated 1.7° in the massing).
  - A brick oven house in the yard with a tall flue; the draft rune sits on the flue (SIDE.013).
  - A cooling niche to the passage, and a side hatch where night-shift bread is handed out (SIDE.006).
  - The flour debt is chalked on a slate by the counter.
  - Agnes lives upstairs [P] (catalog home is the generic `H.HOME`, decision D2). Perrin sleeps in the garret over the oven house [P] (his canon `private_rest`).
  - Woodstore on the Back Lane.

**Edda Scalehand, weights inspector (GDE.NPC.H.D01.1) → P01 Weighhouse (work), P09 Scalehand Cottage (home).**
- **Canon:**
  - "Her father's honest scale was blamed for a shortage; she keeps duplicate measurements."
  - "Put a loaf on that scale and watch which shadow gets heavier."
  - D01.1 rooms: entry, public hall, work (weigh two loaves, find the oversized shadow), storage, balcony, exit.
  - Story: a hungry brass spirit steals weight from bread to feed an impossible grain vault.
  - SIDE.012 One Honest Measure (the market weight with a hollow base) is bound here.
- **Buildings:**
  - **Weighhouse:** the public scale under the arcade, where anyone can watch. The first-floor hall has the balcony over the square. A stair from storage leads down to U01.
  - **Cottage:** small, scrupulously kept. Her father's old scale stands on the parlour table. Shelves of duplicate ledgers [P]. A modest wealth tier [P].

**Edmund Gilt, jeweler (H.N06) → P05 Jeweler + Coin Repair Booth.**
- **Canon:** methodical; "I keep an extra copy. The last time I trusted a single record, we lost a season." No quests. Legacy Jeweler: 3 Lockbox + JewelCase. D01.5 is on floor 1 (stairs, work, lookout).
- **Building:**
  - The tallest, narrowest and best-secured house on the street, with barred ground-floor windows.
  - An external timber stair up to the first-floor repair booth, which overhangs the street as a lookout.
  - Living quarters on the second floor [P].
  - The lockboxes sit in a strongroom behind the counter. The duplicate ledgers echo Edda's habit [P]: they are allies.

**Old Marta, herbalist (H.N02) → P06 Apothecary + Herbal Courtyard.**
- **Canon:**
  - Wry: "Pick above the floodline. A clean leaf and a clean root are different things."
  - Quests: SIDE.001 Marta's Remedy, TUTORIAL.006 Go and Come Back, MERCHANT.002 A Better Salve.
  - Legacy Apothecary: 3 ApothecaryShelf + MarketCounter. D01.4 rooms: shelter, work, storage, open court.
- **Building:**
  - A thatched shop, the only thatch on the street (old, poor, stubborn [P]).
  - A walled herb courtyard behind it, with raised beds above flood height and a drying shed.
  - Floodline marks are scratched on the courtyard wall.
  - She lives behind the shop [P].
- **Note:** CONTENT_T1 lists her legacy giver spot at the witch's hut. The catalog puts her work in D01, so the Apothecary is her workplace and the hut stays the Swamp Witch's [P].

**Nora Threadwell, tailor (H.N07) → P08 Linen Loft.**
- **Canon:** wry; "People call it quiet here because nobody asks about the night shift." SIDE.014 A Hem for Rain and MERCHANT.003 Soft Thread. Legacy Tailor: MarketCounter + 2 Wardrobe. D01.3 rooms: entry, archive, work, storage, hidden alcove, reading loft.
- **Building:**
  - Three storeys: shop on the ground floor, workroom on the first, the reading loft with a hoist gable to the street above.
  - The canonical hidden alcove sits behind the linen presses.
  - Bolts of waxed cloth hang to dry from the hoist.
  - She lives on the first floor [P].

**Constable Maeve Thorn (H.N20) + Captain Brann (legacy giver) → P03 Watch Post.**
- **Canon:**
  - Maeve is skeptical; market patrol: "Someone changed the route and forgot to change the rota."
  - SIDE.012 lists her. WATCH.002 Quiet Before Opening (record the market patrol relief points).
  - Brann gives BookEm, HotPursuit and WatchRemediation at the legacy constablePost.
- **Building:**
  - A squat stone lock-up at the bridgehead, the one place that sees both the bridge and the square.
  - A rota board by the door; the relief points are marked around the square (WATCH.002).
  - A cell, a desk and a weapon rack.
  - Not a residence: Maeve's home is outside this core [P].

**Mayor Aldous (H.N01) → P02 Mayor's House (residence) [P].**
- **Canon:**
  - Methodical: "There is a public copy of the minutes. I am less certain there is a complete one."
  - Work: H.D02 Town Hall. SIDE.011 The Council Copy is at D02.
  - Legacy MayorsHouse: Wardrobe, 2 HouseChest, MayorsDesk; giver for FishingForDinner.
- **Building:**
  - The wealthiest house in the core: symmetrical stone, hipped slate roof, two chimneys, a walled garden.
  - A private study with the MayorsDesk and copies of the minutes. Ledgers are filed in triplicate [P].

**Smithy (P07): no canonical smith in Hollowmere.**
- The legacy Blacksmith building, with 3 BlacksmithRack + SupplyCrate, has no named occupant in the 40-NPC set.
- Proposal: an unstaffed but working forge, built and furnished. Its containers stay. The occupant waits for founder canon. **Decision D3.**

**Pip the Fence (H.N03).**
- Legacy merchant and giver "on the square". Catalog work is at the H.D06 Lantern Inn.
- Proposal: he keeps a pitch on the river-steps corner of the square on market days and works the inn otherwise [P]. **Decision D4.**

## 4. Underground (UND-01, UND-03)

| Id | Space | Floor y / height | Host and access | Checks |
|---|---|---|---|---|
| U01 | Under-Market Cellar (D01.6) | 22 / 7 | Under P01 and the square's north edge. Restricted stair from the Weighhouse storage (canon access: permit or existing crime flow). Bricked arch to the sewer. Bread-shaped stalactites (canon direction) | min. cover 5.6 studs, no water above |
| U02 | Sewers (legacy: 6 nooks incl. 2 SmugglersLockbox, 3 shafts, Giant Rats) | 12 / 6 | Hatch on the square (the break-in entry), shaft at the Town Hall forecourt. Runs under the river to the hidden Sewer Outfall on the west bank (channel `H.LegacyGate.SewerOutfall`) | riverbed 21.7 vs crown 18.0 = 3.7 clearance |

Terrain is solid to −40 (UND-03), so both spaces are physically inside the ground.

## 5. Crosswalk (SET-05)

`CROSSWALK.md` maps 98 stable ids, every row "planned":

| Kind | Rows |
|---|---|
| Legacy container sockets (`H.LegacySocket.*`) | 28 |
| Legacy buildings with container types | 7 |
| 0.47 sites (D01.1–6) | 6 |
| 0.47 sockets | 25 |
| NPC bindings | 12 |
| Quest targets (SIDE.001/012/013/014, TUTORIAL.006, WATCH.002, MERCHANT.001–003, GDE.Quest.H.D01.1–4) | 13 |
| Fixtures (well, noticeBoard, constablePost, H.G2, Sewer Outfall, rats, roof ladders) | 7 |

No id is dropped or duplicated. Containers keep their ids and move with their building.

Not in this core (later district batches):
- Library (legacy): D02/D07 batch.
- Lantern Inn: D06, the Tavern stage.
- The other Hollowmere districts.

## 6. What the review views show (honest)

- **The Studio aerial** shows the core as a compact cluster on the bank, with the bridge landing in the square.
- **Market Street at eye level** (`screens/mp_studio_03`) reads as an enclosed, climbing high street with the Town Hall closing the view. This is the intended character.
- **Not yet done** (batch work, not plan defects):
  - **Terrain:** the Studio terrain is not regraded yet, so it shows H01v2's dirt traces and grass where the square and street will be paved.
  - **Weighhouse arcade:** its floor sits about 3.5 studs above the upper square. It needs steps across the frontage (batch P01).
  - **Trees:** one H01v2 tree stands inside a footprint, P01 at (59.9, −232). It must be cleared locally (SET-04). No tree is on a plan street or the square (checked against `landscape.npz`).
  - **Well:** the Studio massing draws only the well's plinth and roof (the posts are Blender only).

## 7. Decisions needed

| # | Decision | Recommendation |
|---|---|---|
| D1 | Canonical *suggested* footprints are larger than the plan (49–75% of canon floor area, Jeweler 125%) | Keep compact multi-storey buildings with their yards and courts. Treat the canon number as the site area. Alternative: lengthen Market Street eastward, which pushes the Town Hall back and adds about 40 studs of climb |
| D2 | Catalog homes point at the generic `H.HOME` | Bind homes to these buildings (Agnes, Edmund, Nora and Marta above or behind their shops; Edda at P09; Aldous at P02) at the H02 migration |
| D3 | The Smithy has no canonical smith | Unstaffed working forge until the founder adds an occupant |
| D4 | Pip's legacy spot is on the square, his catalog work is at the inn | Market-day pitch at the river steps, otherwise at the inn |
