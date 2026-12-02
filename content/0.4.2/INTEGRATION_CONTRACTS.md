# Corrective integration contracts

## Catalog authority

The 0.4.2 fields are design identifiers and receipt contracts. Bind them explicitly to the accepted services and world authoring before enabling a feature. Verify existing saved identities first. Quest targets, phase anchors, routes and intake desks in the registries resolve to logical sites in the package. Each world binding starts pending.

## Hollowmere legacy loot crosswalk

The embedded 0.3 final handoff and the separately archived 0.3 final handoff contain the same archive. The source layout at `source_reference/src/shared/Config/Layouts/Hollowmere.luau` has SHA-256 `fc69b80e09706520020515b75fa3643004a593388f526a7d50024ebcd8c61266`. The current Hollowmere layout preserves 135 unique `H.LegacySocket.*` IDs keyed by building origin and container-local coordinates. The map builder sets those IDs on the original containers and preserves their loot tables and building permissions.

All 58 reserved catalog slots remain ambiguous. The ranges below are inclusive and identify every unresolved target.

| District | Reserved targets | Available placement evidence |
|---|---|---|
| Market Street | `H.C1.1` through `H.C1.12` | Historical Market Street and original town buildings have several overlapping fixture types. |
| Town Hall | `H.C2.1` through `H.C2.4` | The Mayor's House is preserved and its desk has a legacy quest loot table. |
| Barley Fields | `H.C3.1` through `H.C3.14` | Historical field and farm building containers have type and coordinate evidence. |
| Reed Windmill | `H.C4.1` through `H.C4.3` | The Old Mill is preserved, including its mill container placements. |
| Lantern Inn | `H.C6.1` through `H.C6.8` | The Crooked Inn and its original room fixtures remain identifiable. |
| Oswin Chapel | `H.C7.1` through `H.C7.5` | Chapel and Crypt retain separate placements and access. |
| Bramblewood | `H.C9.1` | The witch and logging approaches are identifiable, with multiple plausible historical loot sources. |
| Blackstone Manor | `H.C10.1` through `H.C10.11` | The named manor placements have multiple rooms and stable coordinate keys. |

The authored labels describe placement roles such as “public hall 1.” They carry no source locator or earlier ID. Source names and district continuity identify candidate groups, while repeated fixture types and incompatible access categories prevent exact matching by order. Each resolution needs an approved target-to-source locator and confirmation that the source loot table, access, and quest evidence remain authoritative. Until that is available, the builder keeps the original containers and suppresses new instances for these reserves.

**Resolved in 0.45 (founder authorization 2026-12-02).** The founder authorized new canonical mappings for all 58 reserves; historical equivalence is not required. The binding lives in runtime config, `src/shared/Config/IdCrosswalk.luau` (kind `socket`, read through `Shared/Util/StableIds`), not in this archived catalog: `catalog/historical_migration.json` keeps its delivered `pendingG0` rows so the archive validators still describe the 0.4.2 hand-off. Rule: each district's theme group (Market Street shops, Mayor's House, farm buildings, Old Mill and basement, inn rooms, Chapel and Crypt, Witch's Hut, Lord's Manor), then catalog access order paired with container sensitivity. The 135 legacy containers keep their IDs, loot tables, permissions and positions; the builder only adds a `SocketAlias` attribute. Record and table: `docs/UPDATE_0.45.md`.

## Quest receipts

- Gate offers and completion on the activation record, explicit prerequisite IDs, the current server-authorized character, and the original access permissions. Use objective requirements as the machine-facing predicates. Match each target and receipt type, apply the objective constraints, and consume each receipt at most once per quest instance. Where an objective requires separate actions, count distinct target IDs. For ordered predicates, require the earlier receipt.
- Physical targets, recipe jobs, dialogue choices, and actors resolve through the binding registry and the accepted config and service owners. Placeholder or unmatched bindings refuse activation. Dynamic board offers freeze the selected event instance, site and eligible target IDs. Cross-site navigation and authorized alternate intake must preserve the same evidence and ownership rules.
- Alternatives require the specific branch authorization and target receipt and produce one shared proof. Either authorized path can satisfy the quest. Settle the completion and reward exactly once. Ordinary quest replays carry no economy reward. Repeatable claims use the issued offer ID, subject to the inherited active-contract cap and validated economy settings.
- MAIN.038 arms after MAIN.037 and Ascension I. The progression ledger records its first eligible extraction proof independently at successful expedition settlement. See F01 below. The Tavern is the offer and turn-in context. MAIN.039 requires MAIN.036, MAIN.038 and rank X.
- TUTORIAL.007 follows navigation and precedes TUTORIAL.006. Arm TUTORIAL.006 in the Tavern before departure and verify a successful Hollowmere settlement that banks legal training salvage. TUTORIAL.001 pays a single character-scoped onboarding completion grant. The dummy and practice runtime pay zero XP, mastery and items.
- Settle each secret artifact through its character-scoped claim key. Discovery and associated quests use the same key when awarding the same artifact. The first qualifying source grants the item. Subsequent sources may still grant their separate discovery, quest progression and distinct item rewards. Keep repeatable physical world loot under its own inherited spawns and ownership policies.

## NPC movement and services

Schedule rows carry clock time, activity and an anchor or route ID. A route resolves to a same-site path or to adjacent district waypoints. Site transitions use a boundary marker. NPC presence can advance logically to the neighborhood residence without teleporting the visible expedition actor. Shelters and routes are local. Danger interrupts pause routine progress and recover through the validated local graph. Intake providers act on behalf of absent NPCs with the same access and ownership policy. Restricted intake requires eligibility and must avoid exposing the rotating merchant or providing off-window stock access.

## Encounters and extraction

Event phases match the event instance, encounter, attempt and exact authored targets. Incomplete attempt state is discarded on full reset. Final phase success authorizes a single personal event award via the same contribution ledger, and any contested drop follows the inherited ownership rules. Existing durable awards survive resets and retries. Event retreat markers and permanent fallback gates must be verified in Studio.

Temporary gates use a server-authoritative live variant signal and a clear route. Check standing extraction eligibility and the approved eight-second channel and inherited interruption rules. Close the event window on event closure, reset or hazard. An in-flight, validly initiated channel follows the accepted 0.3 rule. Old Oak Shrine retains any verified inherited cadence alongside a proposed event opening. Verify this reconciliation before enabling the overlay.

## Final amendment contracts

### F01 First Return

Serialize committed settlements per character and write the immutable proof reference with the first eligible commit, or recover it from the same durable ordered ledger if a transaction is interrupted. Require successful settlement, the recorded eligible admission in H, S, M or A, and rank at admission of at least I linked to a verified reset in that character's Ascension lineage. Reject a run admitted before Ascension that settles after the reset. Persist the proof independently of bounded history, later resets and quest state. For older saves, backfill only from attributable, verifiable durable evidence in original commit order. Leave unverifiable cases for G0 reconciliation. A quest instance verifies the referenced receipt when MAIN.037 and Ascension I are satisfied. The authorized Tavern turn-in atomically completes MAIN.038 and commits its separate character-scoped reward. Replays and retries return the existing settlement.

### F02 Permanent bosses

The encounter owner records eligible, effective damage or healing and verified phase or control actions against the active attempt and bound targets. Award each qualifying character the catalog reward after terminal success using (characterId, encounterInstanceId). A failed attempt clears only that attempt's unqualified progress and grants nothing. A retry or reconnect resumes a pending grant or returns the committed receipt, with the award and receipt in one durable transaction. Retain the instance identity across wipes. A genuine new spawn uses a new encounter instance. Physical loot follows inherited ownership and crime rules.

### F03 Ordinary event participation

Use the per-event action list against the active variant, phase and exact target. Credit the authorized character that completed a listed action, or the character with a verified contribution receipt for a listed shared objective. Presence, squad membership, uncommitted attempts, unauthorized actions and actions after close confer no credit. Enforce existing objective conditions and legal or contested access. Deduplicate source receipts. Display the qualifying actions and the player's progress during the window. At close freeze the eligible set and settle once per character and event instance, including eligible disconnected players. Reconnect during the same instance restores recorded progress. After close it restores pending or committed claim status. Retry with the same key and atomically record the grant and receipt. Event bosses EV11 and EV14 retain their phase, terminal-success and encounter-scoped rules.

### F04 Eclipse

Schedule A.eclipse as an environmental variation at Far Reliquary. Publish the authoritative window ahead of time. Persist discovery of the clue via A.N19 or authorized intake and show the countdown to the next reachable opening and time remaining once open. The schedule must guarantee recurring, attainable access via the legal route, with enough time for travel and gathering at the bound node. Validate before enabling, including overlap conflicts and missed or interrupted windows. Qualify dust by the active server window at gather commit, with the window ID in the receipt. Keep committed credit after close. Cadence, maximum wait, duration and travel margin remain tuning inputs.

### F05 Board issuance

Issue three daily choices and five weekly contracts from the existing templates. Retain grand and permanent career contracts and Apprentice–Archmage difficulty. Enforce five active across all categories in every atomic acceptance, including concurrent accepts. Persist category, cycle, offer ID/version, expiry, progress and reward binding. Expire unfinished rotating instances without penalty at the cycle boundary. Accept, settle and retry through the same issued IDs and inherited per-offer claim cap. Each daily or weekly category offers one free reroll per cycle of unaccepted inventory, preserving accepted instances, progress and the category size. Persist the reroll decision, resulting offer version and charge status atomically. Reconnect restores that board state. Further rerolls use gold under the inherited rule. The embedded 50 × tier gold figure is a candidate and requires economy validation. Keep the existing event, access and paid-order bindings on rotating templates.

### Save compatibility for the 0.4 closure

`Contracts.CareerDone` is an optional map of completed template IDs. Grand and Career use the existing `Contracts.Active` entries. Grand has an expiry and Career omits it. Career progress and completion survive Ascension. Item instances gain an optional `cleansed` boolean. Its absence preserves the original curse behavior. No save version bump or profile rewrite is required for these additive fields.

### F06 and F07

Moonspire Snowline Echo is EV14 / EB.EV14.M, the approved regional Hollow King variation. It shares the existing scheduler, truce and personal claim design. Use the eight-second server-authoritative extraction channel across permanent and temporary gates. Preserve admission, interruption and in-flight resolution under the accepted expedition owner. Verify event close, hazard and disconnect cases in Studio.
