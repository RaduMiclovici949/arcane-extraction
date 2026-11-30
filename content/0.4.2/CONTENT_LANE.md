# Offline content integration

The catalogue, source documentation and validators are byte-for-byte imports from the authoritative 0.4.2 archive. Archive SHA-256:

`07549bff4222b605f2aca3e4f9f04b136d41061bc4c17d569ce5f04ad1a22387`

To run the original self-tests on this checkout's data, copy this folder to a temporary workspace and add the original archive member `references/Arcane_Extraction_0.3_FINAL_HANDOFF.zip` under the same relative path. Run `python -B -X utf8 validate.py --self-test` there. The embedded archive is historical ID evidence. The standalone 0.3 v1.1 handoff governs current runtime requirements.

All IDs here are authored logical IDs. Runtime activation awaits G0. Preserve legacy saves and routes while reconciling the 58 container reservations with the full 135-slot Hollowmere baseline and verifying the historical gate and quest mappings.

The [runtime contract v1](../../docs/coordination/v1/runtime.md) defines pending F01 through F07 bindings. Claude's handoff needs the accepted runtime SHA, durable expedition and Ascension proof, encounter and event claims, eclipse scheduler, contract issuance, EV14 variant support, and Waygate timing and interruption. NPC providers, world anchors, quest evidence, and item custody also need authoritative resolvers.

## Pending binding inventory

Run `python -B -X utf8 content/0.4.2/binding_inventory.py` from the worktree for counts by quest evidence source. Use `--json` to get exact authored IDs and expected evidence fields. The report covers 259 quest predicates across 25 source types, 90 NPC service providers and 1,241 logical world anchors. These are separate namespaces with references between them.

| Priority | Required handoff |
|---|---|
| F01 / MAIN.038 | Durable, ordered expedition proof with verified admission rank and reset lineage; separate Tavern reward claim. Claude's WP1 receipt primitive is available, but the proof producer and quest consumer are pending. |
| F02 / F03 / F06 | Encounter and event owners bind exact variant, phase and target IDs to authorized contribution and committed claim receipts. |
| F04 / F05 / F07 | Bind the eclipse window and clue, board lifecycle and Waygate interruption rules through the owning services. |
| NPC service providers | Resolve public and restricted intake separately and verify authorization while the actor is off shift. |
| World anchors | Bind logical sites to accepted geometry and stable runtime IDs before enabling dependent content. |

The inventory preserves exact source tokens for coordination. Claude's WP1 LedgerEvents types are post-commit telemetry shapes and do not establish the authored quest evidence interfaces.

## Historical Hollowmere source inventory

Generate a Rojo sourcemap and run `lune run content/0.4.2/hollowmere_inventory.luau` from the content worktree. The JSON output records 135 legacy source sockets, five gates, and 12 quest IDs. Socket positions and generated names are keyed to the inspected layout, so treat ordinals and names as source locators. The layout and its loot/building registries match Claude's WP1 checkpoint `2509761`; its quest config still defines the same 12 historical IDs.

All historical gate names and quest IDs match the reservation register. Old Oak Shrine opens for 120 seconds every 360 seconds. Harbor Boat and the hidden Sewer Outfall are distinct routes with pending aliases. The register reserves 58 of 135 sockets. A one-to-one target mapping for those 58 and dispositions for the other 77 still require source-owner and geometry verification. No migration or availability changed.

## World acceptance checklist

Run `python -B -X utf8 content/0.4.2/world_qa.py --json` to list authored district, socket, neighborhood and gate targets for Studio inspection. Expected coverage is 40 districts, 630 loot sockets, 20 permanent and eight temporary gates, four neighborhoods, and 58 historical reservations. The checklist checks pool references, exact event variants, permanent fallbacks and F07 timing. Physical placement, legal reachability, event signaling and live interruptions still require runtime evidence.

## Grimoire and Atlas entries

Run `python -B -X utf8 content/0.4.2/grimoire_atlas.py` for 134 offline entries. The projection uses authored names, lore, item origins and uses, enemy habitats and counterplay, and region-checked sites. Secret entries include a pending reveal binding and omit puzzle steps, clues and rewards. Keep secret entries server-side until the discovery service authorizes disclosure. Spell and lineage records use Claude's authoritative stable IDs and need a separate integration handoff.
