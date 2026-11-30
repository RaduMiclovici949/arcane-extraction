# Shared contracts v1

[Catalog schema](content.schema.json) describes the required shared subset of the 0.4.2 authoring records. Each definition validates one record, with additional archive fields allowed. The archive validators govern catalog-level counts, links, conditions and approvals. [Runtime interface](runtime.md) defines semantic inputs and results for owners to bind during G0. It carries no Luau API, Studio mapping or persistence layout commitment.

## Stable IDs and bindings

Keep authored IDs case-sensitive within their namespace. Never recycle or derive them from display names, array position or asset names. Keep persisted runtime IDs and item instance UIDs stable across reimports and retries. Region IDs H/S/M/A, logical sites (including TAVERN and HOME), Roblox place IDs and runtime map IDs each have distinct identity. Keep aliases in an explicit versioned migration keyed by source namespace and version. Reject duplicate canonical assignments, missing references, ambiguous aliases and cycles. Test preservation of existing completion, inventory, discovery and unlocks, migration replay and rollback.

The import crosswalk records kind, authored ID, site where applicable, target runtime ID or locator, service owner, source SHA, proof and binding status. Start pending. Enable a feature only after owners verify all required links against the accepted build. Unknown, placeholder, incompatible or stale mappings block activation. Do not infer that any historical named gate maps to a proposed gate from name similarity.

| Content | Shared relationship |
|---|---|
| Quests | Activation and prerequisites gate instance issuance. Objective requirements bind exact sources and targets. Text, choices and hints display authored content. |
| NPCs | Schedule rows are world clock HH:MM, activity and logical anchor or route ID. Routes traverse validated local or adjacent waypoints. Site boundaries and shelters require explicit anchors. Dialogue quests resolve to catalog IDs. Fallback intake retains permissions and offer state without exposing restricted merchant access. |
| Items | Template ID, role, source and candidate rarity describe catalog entries. Custody, UID, price and reward binding are runtime-owned. Candidate values require calibration. |
| Map and anchors | Region districts, adjacency, sockets, access and gates are design topology. Reconcile geometry, collision, route availability, loot pool and exact runtime sockets in Studio. |
| Enemies | Role and mechanic, telegraph, counter, habitat, drop pool and reset are authored. Map combat actions and tuning to accepted owners. |
| Bosses and events | Arenas, variants, phase targets, access, qualifying action policy, exit and cleanup require validated world and server bindings. |

The 0.25 tree contains QuestService and Util/Settlement, and Config/Places has no populated place IDs. Inspect those and the actual admitted expedition, inventory, permissions and profile owners before selecting adapters. Archive snapshots and fixtures provide reconciliation evidence.

See the [supplemental v1 contracts](SUPPLEMENTAL.md) for proposed exchange and receipt shapes covering equipment, spells and abilities, buildings, loot, progression and Ascension.
