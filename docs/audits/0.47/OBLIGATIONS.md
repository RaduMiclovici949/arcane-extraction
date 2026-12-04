# 0.47 cross-chapter obligations register (FA-0.47-02)

Every cross-chapter dependency, every temporary fallback that stands in for authored content, and every piece of disconnected content goes here. Seam tables in `EXECUTION_STATE.md` may point here, but they never replace a row.

**Rule:** Chapter H acceptance requires every row to be `VERIFIED`, with evidence. A row is closed only by:
- an automated test (name it); and
- where the obligation is runtime behaviour, a Studio record in `runtime/` (name it).

"Done" without evidence is not closed. Statuses: `OPEN` → `IMPLEMENTED` (code merged, tests named) → `VERIFIED` (runtime evidence recorded).

| ID | Obligation | Raised by | Owner | Verification required | Status | Evidence |
|---|---|---|---|---|---|---|
| OB-E-01 | Place the 8 authored hazard sites from `Buildings_280.json` through the D03 site framework (no `<district>.route` substitute): `GDE.Site.S.D02.1`, `GDE.Site.A.D04.1`, `GDE.Site.M.D02.1`, `GDE.Site.A.D07.1`, `GDE.Site.S.D07.1` (serves both `SP.Hazard.waterlogged` and `SP.Hazard.flood`), `GDE.Site.M.D09.1`, `GDE.Site.A.D03.1`, `GDE.Site.M.D05.1`. `Util/HazardRules` resolves only `<site>` / `<site>.entry`, and a test fails if any of the 16 contracts lacks its authored site. | E caravans lane (1e8dc79), FA-0.47-02 | E (integration pass) | Test: all 16 contract sites exist in `Config/Exploration047` and no route fallback exists. Studio: each of the 8 sites stands in its region map, and one hazard per site starts at the site through its event. | OPEN | |
| OB-F-01 | Runtime templates for the 9 caravan stock materials named in the F data (`Gather_Nodes`, `Recipes_201`, `Material_Service_Sinks`; 0058/0060/0061 also in `Research_100`, `Restoration_Profiles_40`): `GDE.Material.0058` (Caravan H.2), `0060` (M.2), `0061` (A.2), `0078` (H.1), `0120` (M.1), `0138` (H.2), `0139` (S.2), `0140` (M.2), `0141` (A.2). Then integrate them into the caravan stock: `CaravanRules` sells every bible `stock_item_ids` entry and no longer skips anything. | E caravans lane, FA-0.47-02 | F | Test: every `Caravans047` stock id resolves to an item template, and no stock id is skipped. Studio: buy one of these materials from its caravan through `RequestCaravanBuy`, and it lands in the bag. | OPEN | |
| OB-E-02 | Wire the caravan escorts (`GDE.Event.<R>.Chain.1` ↔ `CaravanService:OnDeparture` / `:OnEscortResult`), the hazards (`NaturalHazardService:StartForEvent` / `:StopForEvent` from the district events) and the wandering bosses (eligible events) to the event lifecycle. | E lanes | E (seams pass) | Tests for the wiring. Studio: one escort success and one failure (fallback supply), and a hazard starting and stopping with its event. | OPEN | |
| OB-H-01 | Audit every `OPEN` seam in `EXECUTION_STATE.md` (A–G) and every `[DEFAULT]` that stands in for authored content. Each one becomes a row here or is closed with evidence. | FA-0.47-02 | H | This register is complete, with no open row. | OPEN | |
