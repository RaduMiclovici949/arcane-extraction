# Update 0.45: integration and stabilization

Implementation record for 0.45. Branch `integration/update-0.45` (worktree `worktrees/integration-0.45`), based on the 0.4 world checkpoint `f34e9d2` (= `main` on 2026-12-02), with `fix/update-0.45-security` merged in.

## Authorization (founder, 2026-12-02)

1. Worktree and branch `integration/update-0.45` from `f34e9d2`.
2. Integrate `f83f787` (security AE-SEC-001..006) keeping its history and behavior.
3. Save v20 reconciliation, validated against both historical v19 shapes, keeping all legitimate data.
4. Correct, commit and integrate the pre-0.45 documentation drafts; reconcile the documented discrepancies.
5. New canonical mappings for all 58 Hollowmere reserved aliases (historical equivalence not required); keep containers, runtime identities, loot behavior and quest compatibility.
6. Complete Squad/Watch communication and buyer-visible trade history in 0.45. Real voice validation stays a 0.6 gate.
7. Back up local-only `96fbd8d` with a named remote archive tag.
8. Studio testing, debugging, regression testing and local profiling.
9. Commit and push verified checkpoints.
10. **Not authorized:** merging to `main`, publishing, activating purchases, starting 0.47.

The separate "full 0.45 execution prompt" referenced in the authorization was not received; this record covers items 1–10.

## Requirement tracker

| # | Requirement | Status | Evidence |
|---|---|---|---|
| 1 | Integration worktree + branch | DONE | `integration/update-0.45` pushed |
| 2 | Security branch merged | DONE | merge `12191c0` (parents `f34e9d2`, `c05c95c`) |
| 3 | Save v20 | DONE (offline) | see "Save versions"; Lune regression tests |
| 4 | Docs drafts committed + reconciled | IN PROGRESS | draft preserved in `c05c95c` |
| 5 | 58 Hollowmere aliases | DONE (offline) | `Config/IdCrosswalk` kind `socket`; `tests/Integration045.spec.luau` |
| 6a | Squad / Watch communication | TODO | |
| 6b | Buyer-visible trade history | TODO | |
| 7 | `96fbd8d` backup | DONE | tag `archive/coordination/shared-contracts-96fbd8d` (content: 4 lines in PROJECT_STATUS.md, no secrets) |
| 8 | Studio verification | TODO | |
| 9 | Checkpoints pushed | ONGOING | |

## Save versions

Both input branches defined v19 with different meanings. Resolution:

| Version | Meaning | Origin |
|---|---|---|
| v19 | `Quests.Done.FishingForDinner` carried to `RiverDelivery` (write-if-absent) | 0.4 world line |
| v20 | `SettledRuns` (AE-SEC-001) + `Law.BountyPairs` (AE-SEC-004) | security line, was its v19 |

- The v20 step fills missing fields only and re-applies the River Delivery carry, so a save written by the pre-integration security branch (v19 with `SettledRuns`/`Law` but no River Delivery carry) reaches the same v20 as a world v19 save. Both v19 shapes only ever existed as Studio mock saves; no production profile has either.
- `SaveGuard.REQUIRED_SINCE`: `SettledRuns` and `Law` are required from v20 (a world v19 save legitimately lacks them).
- Fixtures: `Saves.ByVersion[19]` (world), `Saves.ByVersion[20]`, `Saves.securityV19()`. Tests in `tests/Security045.spec.luau` "0.45 integration: both historical v19 saves reach the same v20".
- Manually reviewed silent merges: `Config/Data.luau` (both template changes kept, `DataVersion` 20) and `RaidService` (`summary.runId` is assigned before the settlement record, so the world's `GateId` / `LegalSalvage` / `ExtractionProof` and the security `SettledRuns` evidence share one id; every run end still travels through `MapSessionService`'s positive settled-run wait).

## Hollowmere aliases

The 0.4.2 catalog reserved 58 Hollowmere sockets (`reuseBaseline`) without a source binding. 0.45 binds each to one of the 135 retained legacy containers in `Config/IdCrosswalk` (kind `socket`, status `bound`). `StableIds.socketAlias(legacyId)` and `StableIds.socketForAlias(alias)` resolve both directions; `MapBuilderService` adds a `SocketAlias` attribute to the container. Nothing else changes: the container keeps its `SocketId`, loot table, building permissions and position, and the authored overlay still skips reserved sockets (no duplicates; 77 unreserved authored sockets). No quest references a reserved alias. `ConfigCheck` fails the boot on an unknown legacy socket or an alias bound twice.

Rule: the district's theme group (as listed in `content/0.4.2/INTEGRATION_CONTRACTS.md` "Hollowmere legacy loot crosswalk"), then the catalog access order (public < permit < guarded < restricted) paired with container sensitivity, ties by legacy id.

| Alias | District | Catalog access | Legacy container | Building / type |
|---|---|---|---|---|
| `H.C1.1` | Market Street | public | `H.LegacySocket.059` | Bakery MarketCounter |
| `H.C1.2` | Market Street | public | `H.LegacySocket.060` | Bakery Cupboard |
| `H.C1.3` | Market Street | public | `H.LegacySocket.061` | Bakery GrainSack |
| `H.C1.4` | Market Street | permit or public commission | `H.LegacySocket.069` | Apothecary ApothecaryShelf |
| `H.C1.5` | Market Street | permit or public commission | `H.LegacySocket.070` | Apothecary ApothecaryShelf |
| `H.C1.6` | Market Street | permit or public commission | `H.LegacySocket.071` | Apothecary ApothecaryShelf |
| `H.C1.7` | Market Street | permit or public commission | `H.LegacySocket.073` | Blacksmith BlacksmithRack |
| `H.C1.8` | Market Street | permit or public commission | `H.LegacySocket.074` | Blacksmith BlacksmithRack |
| `H.C1.9` | Market Street | guarded | `H.LegacySocket.075` | Blacksmith BlacksmithRack |
| `H.C1.10` | Market Street | guarded | `H.LegacySocket.065` | Jeweler Lockbox |
| `H.C1.11` | Market Street | guarded | `H.LegacySocket.066` | Jeweler Lockbox |
| `H.C1.12` | Market Street | guarded | `H.LegacySocket.067` | Jeweler Lockbox |
| `H.C2.1` | Town Hall | public | `H.LegacySocket.036` | Mayor's House Wardrobe |
| `H.C2.2` | Town Hall | public | `H.LegacySocket.037` | Mayor's House HouseChest |
| `H.C2.3` | Town Hall | public | `H.LegacySocket.038` | Mayor's House HouseChest |
| `H.C2.4` | Town Hall | permit or public commission | `H.LegacySocket.039` | Mayor's House MayorsDesk |
| `H.C3.1` | Barley Fields | public | `H.LegacySocket.013` | Farmhouse 1 Cupboard |
| `H.C3.2` | Barley Fields | public | `H.LegacySocket.014` | Farmhouse 1 Wardrobe |
| `H.C3.3` | Barley Fields | public | `H.LegacySocket.015` | Farmhouse 1 HouseChest |
| `H.C3.4` | Barley Fields | permit or public commission | `H.LegacySocket.016` | Barn 1 SupplyCrate |
| `H.C3.5` | Barley Fields | permit or public commission | `H.LegacySocket.017` | Barn 1 SupplyCrate |
| `H.C3.6` | Barley Fields | permit or public commission | `H.LegacySocket.018` | Farmhouse 2 Cupboard |
| `H.C3.7` | Barley Fields | permit or public commission | `H.LegacySocket.019` | Farmhouse 2 Wardrobe |
| `H.C3.8` | Barley Fields | permit or public commission | `H.LegacySocket.020` | Farmhouse 2 HouseChest |
| `H.C3.9` | Barley Fields | guarded | `H.LegacySocket.021` | Barn 2 SupplyCrate |
| `H.C3.10` | Barley Fields | guarded | `H.LegacySocket.022` | Barn 2 SupplyCrate |
| `H.C3.11` | Barley Fields | guarded | `H.LegacySocket.023` | Farmhouse 3 Cupboard |
| `H.C3.12` | Barley Fields | guarded | `H.LegacySocket.024` | Farmhouse 3 Wardrobe |
| `H.C3.13` | Barley Fields | guarded | `H.LegacySocket.025` | Farmhouse 3 HouseChest |
| `H.C3.14` | Barley Fields | guarded | `H.LegacySocket.026` | Barn 3 SupplyCrate |
| `H.C4.1` | Reed Windmill | public | `H.LegacySocket.056` | Old Mill GrainSack |
| `H.C4.2` | Reed Windmill | public | `H.LegacySocket.057` | Old Mill GrainSack |
| `H.C4.3` | Reed Windmill | public | `H.LegacySocket.058` | Mill Basement SmugglersLockbox |
| `H.C6.1` | Lantern Inn | public | `H.LegacySocket.028` | Inn Room 1 Wardrobe |
| `H.C6.2` | Lantern Inn | public | `H.LegacySocket.029` | Inn Room 1 HouseChest |
| `H.C6.3` | Lantern Inn | public | `H.LegacySocket.030` | Inn Room 2 Wardrobe |
| `H.C6.4` | Lantern Inn | permit or public commission | `H.LegacySocket.031` | Inn Room 2 HouseChest |
| `H.C6.5` | Lantern Inn | permit or public commission | `H.LegacySocket.032` | Inn Room 3 Wardrobe |
| `H.C6.6` | Lantern Inn | permit or public commission | `H.LegacySocket.033` | Inn Room 3 HouseChest |
| `H.C6.7` | Lantern Inn | permit or public commission | `H.LegacySocket.034` | Inn Room 4 Wardrobe |
| `H.C6.8` | Lantern Inn | permit or public commission | `H.LegacySocket.035` | Inn Room 4 HouseChest |
| `H.C7.1` | Oswin Chapel | public | `H.LegacySocket.047` | Chapel OfferingBox |
| `H.C7.2` | Oswin Chapel | public | `H.LegacySocket.048` | Chapel OfferingBox |
| `H.C7.3` | Oswin Chapel | public | `H.LegacySocket.049` | Chapel ChapelReliquary |
| `H.C7.4` | Oswin Chapel | permit or public commission | `H.LegacySocket.050` | The Crypt Sarcophagus |
| `H.C7.5` | Oswin Chapel | permit or public commission | `H.LegacySocket.051` | The Crypt Sarcophagus |
| `H.C9.1` | Bramblewood | public | `H.LegacySocket.107` | Witch's Hut WitchShelf |
| `H.C10.1` | Blackstone Manor | public | `H.LegacySocket.095` | Lord's Manor Wardrobe |
| `H.C10.2` | Blackstone Manor | public | `H.LegacySocket.096` | Lord's Manor Wardrobe |
| `H.C10.3` | Blackstone Manor | public | `H.LegacySocket.097` | Lord's Manor HouseChest |
| `H.C10.4` | Blackstone Manor | permit or public commission | `H.LegacySocket.099` | Lord's Manor ManorGallery |
| `H.C10.5` | Blackstone Manor | permit or public commission | `H.LegacySocket.100` | Lord's Manor ManorGallery |
| `H.C10.6` | Blackstone Manor | permit or public commission | `H.LegacySocket.101` | Lord's Manor ManorGallery |
| `H.C10.7` | Blackstone Manor | permit or public commission | `H.LegacySocket.098` | Lord's Manor HouseChest |
| `H.C10.8` | Blackstone Manor | permit or public commission | `H.LegacySocket.102` | Lord's Manor Bookshelf |
| `H.C10.9` | Blackstone Manor | restricted | `H.LegacySocket.093` | Lord's Manor ManorStudy |
| `H.C10.10` | Blackstone Manor | restricted | `H.LegacySocket.094` | Lord's Manor ManorStudy |
| `H.C10.11` | Blackstone Manor | restricted | `H.LegacySocket.103` | Lord's Manor Bookshelf |

## Verification log

| Date | What | Result |
|---|---|---|
| 2026-12-02 | `tools/check.ps1` after merge | StyLua, Selene, luau-lsp strict, Lune 417/0 |
| 2026-12-02 | `tools/check.ps1` after aliases | Lune 421/0 |
