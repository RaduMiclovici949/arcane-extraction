# Content catalogs

| File | Records and integration |
|---|---|
| [regions.json](regions.json) | Four regions, adjacency grid, district interactions and anchors. 630 stable container planning IDs, 16 local pools, 20 permanent and eight temporary gates. |
| [neighborhoods.json](neighborhoods.json) | Four safe layouts with loop, services, fixture lots and acceptance walkthrough. |
| [npcs.json](npcs.json) | 80 expedition residents, 13 Tavern roles and eight neighborhood service roles. Include occupation, schedule, service redirects and dialogue. |
| [quests.json](quests.json) | 220 entries. 40 story, 80 side, 30 contract, 20 merchant, 15 Watch, 15 Hollow Hand, 12 hidden and eight tutorial. |
| [items.json](items.json) | 16 new local loot candidates and canonical catalog source IDs. |
| [enemies.json](enemies.json) | 32 variants using eight shared tactical roles. |
| [bosses.json](bosses.json) | Eight three-beat permanent encounters with exit/reset and reward references. |
| [secrets.json](secrets.json) | 20 substantial discoveries with clues, solution steps, recovery and free-route rewards. |
| [events.json](events.json) | Exact 0.3 concept roster, two regional variations each. |

Each prefix H/S/M/A represents a region namespace. TAVERN is the safe hub anchor. C, D, E, G, I, N, P, B and X are stable design identifiers. Use a separate explicit map from these to actual Luau/Studio bindings. TAVERN and HOME keys are logical anchors. Plain-language objective and event descriptions are content to bind to world instances, using the simple reusable objective types. Reward currency, XP, cadence, level/gear cutoffs beyond approved region levels and drop weights use the accepted configuration owner and calibration. Never replace historical persisted IDs with catalog-local IDs during plain import.

0.4.1 also includes [historical migration reservations](historical_migration.json), [design anchors](anchors.json), [staffed service providers](service_providers.json), and [quest encounter bindings](quest_encounters.json). Use the [integration contracts](../INTEGRATION_CONTRACTS.md) for receipt, eligibility, route and claim semantics.

[final_rules.json](final_rules.json) defines first-extraction proof, the eclipse schedule, board issuance and standard extraction timing. Personal settlement policies are on boss and ordinary event rows.
