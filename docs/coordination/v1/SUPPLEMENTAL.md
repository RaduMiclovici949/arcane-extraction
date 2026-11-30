# Supplemental v1 contracts

[Supplemental schema](supplemental.schema.json) defines proposed interchange records and server receipt envelopes. Select a definition explicitly. Use the unchanged content schema for the 0.4.2 archive catalogs. These shapes confer no gameplay approval, runtime API or persistence layout.

| Definition | Source and integration boundary |
|---|---|
| catalogRef, binding | Type references by namespace. Require verified runtime ID, source SHA and evidence to activate. Pending records carry authored IDs only. |
| equipment | Config/Items/Types, Items/Gear and GearStats establish template kind, tier and optional plates, bag slots and trait. Instance UID, stat evaluation and custody belong to runtime. |
| spell, abilityBinding | Config/Spells/Types and the 0.3 spell CSV supply IDs and concepts. Baseline fields describe spell inputs. Proposed balance uses source-specific records. Resolve ability handlers and statuses explicitly. |
| buildingPlacement | Config/MapBuildings distinguishes building type from placed building, its Door or Lever, and container sockets. Map placements to authored logical anchors. |
| lootPool | Config/LootTables and LootRoll own baseline rarity, tier, theme, extras and empty chance. Simple nonnegative weighted item pools are a proposed content projection. Accepted runtime selects algorithm, legal access and settlement. |
| progressionLevel, ascensionPolicy | Config/Progression and ProgressionService are the XP baseline. 0.3 FINAL_BALANCE_AND_ECONOMY and FINAL_DECISIONS supply proposed tuning and reset policy. Record explicit preserve/reset groups with no overlap and tested migration. Existing paid rights and approved durable data survive their applicable reset. |
| authorizedReceipt, questReceipt, contributionReceipt, settlementReceipt | Semantics in runtime.md govern ownership, exact targets, attempt or instance, deduplication and commit. Bind to existing receipt and recovery owners before enabling. |

Baseline Settlement.run sequences protected steps and reports failures. It supplies no independent proof of a durable multi-service transaction. Verify the actual calling path and its persistence before binding a receipt or award. Cross-record rules such as typed reference resolution, strictly increasing progression levels, reset/preserve disjointness and receipt uniqueness remain validator or runtime obligations.
