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

## Execution checkpoint

- Branch `integration/update-0.45`; last pushed commit: see `git log -1`. Full assignment: `docs/UPDATE_0.45_ASSIGNMENT.md`.
- Current work package: 0.45 closure (founder, 2026-12-02): 0.45 closure complete (WP01-WP08); awaiting founder acceptance. No main merge, no 0.47.
- Next action: WP02-WP04 code, then WP05 Studio per location.
- Known defects open: see "Defects" below.

## Requirement register

Status: VERIFIED (evidence) · DONE-OFFLINE (implemented, automated tests only) · UNTESTED (implemented, no test) · PARTIAL · TODO · BLOCKED · DEFERRED.

| ID | Requirement (assignment §) | Status | Evidence / blocker |
|---|---|---|---|
| R2.1 | Checkpoints + worktrees verified unchanged (§2) | VERIFIED | readiness report 2026-12-02; f34e9d2 / f83f787 / 54b4e8b confirmed |
| R2.2 | Read governing docs + handoffs (§2) | VERIFIED | Codex Pre045 00/01/02/04/05/06/08/11 read |
| R2.3 | Exclusive worktree ownership (§2) | VERIFIED | new worktree `integration-0.45`; no other lane active (Codex unavailable) |
| R2.4 | Preserve history, other worktrees, untracked, local-only (§2) | VERIFIED | no edits outside integration-0.45 except committing my own draft on the security branch (c05c95c) |
| R2.5 | Back up 96fbd8d (§2) | VERIFIED | tag `archive/coordination/shared-contracts-96fbd8d` on origin; content = 4 lines of PROJECT_STATUS.md |
| R2.6 | Never commit error.log / ids / junk (§2) | ONGOING | `git status` checked before each commit |
| R3.1 | Assignment preserved + register + checkpoint (§3) | DONE | this file, `UPDATE_0.45_ASSIGNMENT.md` |
| R4.1 | Docs drafts preserved, corrected, committed, integrated (§4) | VERIFIED | draft c05c95c merged; corrected in the WP2 commit |
| R4.2 | Startup instructions / checkpoint refs (§4) | DONE | CLAUDE.md Start here (integration branch current, main = f34e9d2), AGENTS.md, STATUS.md, README |
| R4.3 | 0.3 v1.1 incl. A01–A24; v1.0 refs obsolete (§4) | DONE | SHA re-verified `95defb8e…`; ARCHIVES, DESIGN §0, KNOWN_ISSUES, DECISION_LOG |
| R4.4 | F05 reroll scope Daily/Weekly (§4) | DONE | DESIGN §0, Config/Contracts comment, ARCHITECTURE; code already enforces (`ContractService` onReroll) |
| R4.5 | "No neutral timer" (§4) | DONE | GC §B line 22 cited; DESIGN §0 conflict 2, KNOWN_ISSUES KI-045-01; Studio confirmed built 180 s timer (`GhostEndsAt`) |
| R4.6 | 58 alias references (§4) | DONE | CLAUDE.md, KNOWN_ISSUES, DECISION_LOG, INTEGRATION_CONTRACTS note; archive JSON left `pendingG0` by design |
| R4.7 | 0.4 amendments, ownership, STATUS/ARCHIVES/KNOWN_ISSUES/DECISION_LOG, 0.45/0.47 boundary (§4) | DONE | PROJECT_STATUS roadmap (0.45 → 0.47 → … → 1.0) + 96fbd8d backlog; DECISION_LOG 2026-12-02 entry |
| R5.1 | Branch from f34e9d2, merge f83f787, both histories (§5) | VERIFIED | merge 12191c0 |
| R5.2 | Conflict + silent-merge review (§5) | VERIFIED | see "Save versions"; RaidService/Data reviewed |
| R5.3 | Initial integrated verification (§5) | VERIFIED | check.ps1 417/0 after merge |
| R6.1 | v20 policy for both v19 shapes (§6) | DONE-OFFLINE | Security045 spec "both historical v19 saves" |
| R6.2 | Preserve CareerDone, cleansed, entitlements, identity, progress (§6) | VERIFIED (offline) | Security045 "every kind of earned data survives": exact subtree equality across v19 -> v20 |
| R6.3 | Interrupted migration, malformed/ambiguous, quarantine (§6) | VERIFIED (offline) | `SaveMigrations.runAtomic` + DataService refuse/quarantine/kick on failure (D4); ambiguous + damaged v19 tests |
| R6.4 | Revalidate Phase A protections (§6) | VERIFIED (offline + Studio single place) | Security045 / Corrective2 pass; Studio extraction settled and restarted cleanly; real cross-place travel = B1 |
| R6.5 | Receipt capacity / lifecycle (§6) | VERIFIED (offline) | D5 fixed: per-family retention + budgets; 1-year simulations never refuse |
| R7.1 | Squad + Watch communication (§7.1) | DONE-OFFLINE | `CommsService`, `Util/CommsRules`, `Config/Comms`, `CommsController`; flags `SquadComms`, `VoiceChannels` (off); Integration045 comms tests; Studio TODO; real voice = 0.6 |
| R7.2 | Buyer-visible trade history (§7.2) | VERIFIED (single client) | Studio: list → search → `MarketHistory`; two-player sale = 0.6 multi-client |
| R7.3 | Other missing 0.3 acceptance items (§7) | DONE | 0.3 Not-implemented list: all built in 0.3 final except voice channels + trade history (now 0.45); 0.3 final's unrun Studio batch covered by the all-flags runs |
| R8.1 | 58 Hollowmere aliases (§8.1) | VERIFIED | Studio: 58 unique `SocketAlias` in both world modes, no duplicates |
| R8.2 | World content counts + functional verification (§8.2) | PARTIAL | counts test (Integration045); Studio: authored overlay, 9 events incl. EV14 boss, quest encounter, both H bosses; per-quest play not claimed |
| R9.1 | Architecture review (§9.1) | DONE | new modules follow owner/Loader/Net rules; see §9 review |
| R9.2 | Security review (§9.2) | DONE | 0.45 code + independent 0.4 handler review; D8 (P1) fixed |
| R9.3 | Reliability review (§9.3) | DONE | D4, D6, D7, D9, D10 fixed |
| R9.4 | Code quality review (§9.4) | DONE | strict types, StyLua, Selene clean; D12 nil guards; duplicate DataService comment removed |
| R10.1–R10.7 | Studio: startup, core loop, combat/law, world, economy, UI, performance (§10) | PARTIAL | startup all places (defaults + all flags), core loop extraction, world events/bosses/encounter, market, UI construction, performance sample; multi-client PvP/arrest/trade = 0.6 |
| R11 | Defects processed P0–P3 (§11) | DONE | D1, D3-D12 fixed (D2 id unused); 0 open P0/P1; design questions KI-045-01, 02, 05, 06, 07 |
| R12 | External gates preserved (§12) | DONE | SquadComms, VoiceChannels default off; no flag default changed; B1, 0.6 gates documented |
| R14 | Final acceptance suite + review (§14) | DONE | see Final handoff report |
| R17 | Final handoff report (§17) | DONE | this file, end |
| C-F01 | Closure WP01 F01: no Ghost timer | VERIFIED | timer loop, `GhostEndsAt`, `Maps.GhostTimeLimit`, `GetGhostSecondsLeft` removed; Integration045 F01 test; Studio: no `GhostEndsAt`, Ghost kept |
| C-F02 | Closure WP01 F02: criminal commerce | VERIFIED | `ItemRules.tradeBlockReason` (template kind + rarity) in `TradeLedger.list` (market + direct offers); `MerchantService` Map-only; tests; Studio: sale -> Red, banked 120 on extraction; empty-bag sale stays Ghost; Tavern listing of a valuable refused (fee refunded), equipment listed; salvage -> 3 Essence + 3 Metal |
| C-F03 | Closure WP02 F03: per-boss respawn | VERIFIED | `Encounters.RespawnSecondsByBoss` (8 bosses, 1800 s) + `EncounterRules.respawnSeconds`, `Clock.now()` (Studio fast-forward), ConfigCheck; tests: wipe never locks / succeed once / new key per spawn / check order. Studio (30 flags): H.B1 kill -> 3 immediate challenges refused, refused at +29 min, at +31 min two triggers -> exactly 1 instance. Concurrency: StartAtArena checks live + respawn before a non-yielding spawn. Limitation: timer per server, in memory (server hop / restart) -> KI-045-07 |
| C-F04 | Closure WP03 F04: event loot at risk | VERIFIED | audit: events EV* item (`awards:Close` -> ActivityAwardService), event / quest / arena boss items (same), event gold + boss gold (`AddCarriedGold`, already at risk), event pickups / EV4 products (`CreateIntoBag`, at risk), secrets (once-per-account discovery, stash, kept), quest turn-in (quest reward, kept). ActivityAwardService now uses `CreateIntoBag` of the contributing run only; full bag -> pending + retry; ended run -> forfeit, evidence once. Tests (AuthoredWorld): wiped attempt / once / bag full waits / ended run forfeits / no AddToStash in world reward paths. Studio: H.B1 Flood Bell -> bag ("Extract to keep it"), stash 0; extraction -> stash 1; death -> bag item lost |
| C-F05 | Closure WP04 F05: escort control | VERIFIED (single client) | pure `Util/EscortControl` (claim / update), `Config/Events.Escort` {ControlRange 12, AreaRadius 60, InactiveSeconds 12} + ConfigCheck; escort loop no longer rewinds a released cart. Tests: eligibility + one driver, release on left / ineligible / away with hand-over to a ready player, inactivity threshold, deterministic reassignment, wiring. Studio EV02 H: cart moved 39 studs with the driver, held (no rewind) after 14 s away, auto-reassigned on return, released on leaving the area; notices shown. Two-client hand-over: automated only (0.6) |
| C-WP05 | Closure WP05: Studio per location (9) + screenshots | VERIFIED (single client) | see "Closure Studio evidence"; 9/9 locations; checksums equal (files=268 total=1150390396); attributes restored (only `Feature_ExtraStorage`) |
| C-WP06 | Closure WP06: coverage + regional performance | VERIFIED | see "Closure coverage and performance" |
| C-WP07 | Closure WP07: regression + review | VERIFIED | see "Closure review" |
| C-WP08 | Closure WP08: checkpoint + report | VERIFIED | "Closure report" below; CI green per commit |

## Defects

| ID | Sev | Defect | Status |
|---|---|---|---|
| D4 | P1 | A migration step that errors left a half-migrated save in the live session (autosaved, player without a loaded profile) | fixed: `SaveMigrations.runAtomic` (copy, commit on success); DataService refuses + quarantines + kicks, data unchanged |
| D5 | P2 | Receipt budgets vs 90-day retention: an active player (Minor event every 8-15 min) would have event rewards refused after ~2 months; `AuthoredQuest` (220 permanent + contract instances) fell back to the 500 default | fixed: `ReceiptLedger.RetentionByKind` 7 days for instance-scoped families (Event, Boss, Encounter, WorldEvent, Login), budgets for AuthoredQuest 1500 / Encounter / WorldEvent 1000; permanent facts keep 90 days + their second guard (Quests.Done, ItemClaims) |
| D6 | P2 | `CommsService` reconcile: an error inside a pass left `running = true`, so channels never updated again on that server | fixed: each pass in `pcall`, warns |
| D7 | P3 | `TradeService` accept: a trade-history error would skip buyer/seller delivery after a committed trade (store calls are already guarded; defensive) | fixed: history in `pcall` |
| D8 | P1 | Permanent bosses (non-quest, non-event) restarted on any in-run player's Challenge; each genuine spawn pays a new F02 reward, so a squad could farm regional items at will | fixed: `Config/Encounters.PermanentRespawnSeconds` [DEFAULT 1800] after a kill on this server (`EncounterRules.respawnReady`); Studio: kill then immediate re-challenge refused |
| D9 | P2 | `PendingActivities` never expired: an activity whose server died before settling was polled (`GetAsync`) every 60 s forever and grew the save | fixed: dropped after 7 days (= instance receipt retention) |
| D10 | P3 | `Util/Prompts`: one `PlayerRemoving` connection per prompt, never disconnected (authored content creates prompts continually) | fixed: disconnected on `Destroying` |
| D11 | P3 | Secret puzzle: a rejected discovery grant set `revealed = true`, which alone opens hidden-quest intake | fixed: keeps only the previously saved reveal |
| D12 | P3 | `QuestService` kill hook / `ActivityAwardService.Track` crash for a saved authored quest id missing from the catalog | fixed: nil guards |
| D13 | P1 (closure regression) | Moonspire and the Astral Dominion had no NPC whose role buys valuables; once F02 removed the market route, T3 / T4 loot had no gold outlet | fixed: `conservator`, `cataloguer` (M) and `curator`, `record keeper` (A) buy valuables (scheduled, daytime like every regional buyer); test: every region has >= 2 buyers |
| D3 | P3 | Buying your own market listing said "no longer available or not enough gold" | fixed (`TradeLedger.accept` names the reason) |
| D1 | P2 | `SocialService` ping uses `SquadService:GetMembers` (Tavern-only squads), so map pings never reach squad mates | fixed (`SocialService.pingRecipients`) |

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

## Communication design (R7.1)

- Supported Roblox APIs only: TextChatService `TextChannel` (`AddUserAsync`, server `ShouldDeliverCallback`) and the audio API (`AudioDeviceInput` per voice-enabled player, `AudioDeviceOutput.Player` = the one listener, `Wire`). Docs checked 2026-12-02 (create.roblox.com engine reference).
- Membership is server-derived: Map squads from saved `Run.SquadId`, Tavern squads from SquadService, Watch from `StateService:IsPolice`. Recomputed on join/leave, run start/end and the `RunState` / `SquadMembers` / `VoiceEligible` attributes. A player is in at most one channel (officers queue solo).
- Text: Roblox filters, permissions, blocks and reports apply. Quick messages are presets (no user text); pings have a closed kind list and the existing range check.
- Voice: only voice-eligible players with a Roblox `AudioDeviceInput` are wired; non-members have no wire, so they can't listen. Native proximity voice is untouched. Mutes and the client's Roblox block list cut links both ways; a listener can switch a channel's voice off.
- Limitation: whether Roblox applies age-group / communication-group rules to custom audio wiring is not documented on the class pages read; `VoiceChannels` stays off until the 0.6 test with real eligible accounts verifies it. Studio has no voice, so only membership and wiring logic can be tested before then.

## Studio evidence (2026-12-02, Rojo serving this worktree, checksums equal: files=267 total=745136389)

| Run | Flags | Result |
|---|---|---|
| Tavern | defaults | `[Server] Ready (41 services)`, no script errors; profile loads, loadout set |
| Tavern | Market, SquadComms, Social, ProgressExtras; `StudioStartingLevel=10` | buy Bag_Pouch (60 g) -> list at 777 (fee 8 g) -> search returns 1 own listing; `MarketHistory` sent after list and search (`listings=1 cheapest=777`, no sales); self-buy refused (D3); malformed search / quick message / settings / NaN ping produce no error output |
| Map1 | world flags off | `Ready (61 services)`; 135 containers, 58 `SocketAlias` attributes, all unique; H.C2.4 -> H.LegacySocket.039 MayorsDesk; player Ghost in run |
| Map1 | AuthoredWorld, LivingWorld, Encounters, LivingNpcs, Contracts, HollowmereAdditionalGates, Downed, CrimePolicy | `Ready (61 services)`; Container 212 (= 135 + 77 canonical H, aliases not duplicated), Channel 9, DistrictPermitDesk 10, AtlasSite 10, EncounterArena 2, Npc 70, AuthoredQuestPrompt 82, EnemySpawn 16, Guard 46 |

Only console noise: the Studio DataStore warning (mock store, expected) and `rbxassetid://203785492 ... Asset type does not match` (not referenced in src/ or content/; from the place or a built-in; P3 external, no action).
Squad / Watch channels need two players in one server (MinMembers = 2); single-client Studio can't form one, so membership is proven by the Lune tests and multi-client runs stay a 0.6 gate.
Studio test hook added: Workspace `StudioStartingLevel` (mock profiles only, like `StudioStartingGold`).

### §9 review (2026-12-02)

- 0.45 code (comms, trade history, aliases, migrations, receipts): handlers follow types -> range -> rate limit -> state -> rules; D6, D7 fixed.
- 0.4 world code (Authored* utils, Encounter/World/Activity/Quest/Contract services): independent read-only review of every client-triggered path (4 quest remotes, 2 contract remotes, ~15 prompt sites). D8-D12 confirmed by reading and fixed. Handlers confirmed fine: quest accept/abandon/turn-in/snapshot, contract accept/reroll (Daily/Weekly only), wisp gather, field-event fixtures, arena buttons, quest-encounter Challenge, authored quest prompts, secret controls, NPC services (server prices, two-step veiled stock, `Transact`), Talk; every system inert with its flag off.
- Open design questions (not changed): escort events use one shared "moving" flag, so one player can stall an escort (KI-045-05); authored world-event rewards go to the stash, so a Ghost with one legal action gets a risk-free regional item per event (KI-045-06).

### Studio, all flags (31 default-off flags on except Voice / VoiceChannels; `StudioStartingLevel = 25`)

| Place | Result |
|---|---|
| Tavern | `Ready (41 services)`, no errors; Identity, Onboarding, Menu, Comms, Quests, Squad, Spectate UIs built; quest / contract snapshots served |
| Neighborhood | `Ready (46 services)`, no errors |
| Map1 | `Ready (61 services)`, no errors; H.B2 spawn -> kill -> immediate re-challenge refused (D8) |
| Map1 performance (§10.7) | 4 events live, 101 humanoids, 4227 workspace instances: server heartbeat 60 Hz (avg 16.67 ms, worst 20.9 ms over 10 s); client 60 fps (worst 21.5 ms over 8 s). Studio shares one process, so its 2.1 GB memory figure is not a per-server number; real device profiling is 0.6 |

## Closure Studio evidence (0.45 closure WP05, 2026-12-02)

All runs: Rojo serving this worktree, 30 default-off flags on (not Voice / VoiceChannels / Monetization), mock profile only (`StudioStartingLevel` 25 / 40 / 70), Studio-only hooks (`DebugPromptTrigger`, `DebugStartEvent`, `DebugSetLoadout`, `MoveGuardReset`). Boss stage puzzles were bypassed by clearing `EncounterProtected` from the test script (stages were verified in the earlier H runs); the kill, settlement and reward ran through the real code. Console every run: only the mock DataStore warning, asset 203785492 (external) and Studio's Assistant-plugin notice. B1 (published universe) not run.

| Location | Startup (identity, services, spawn, content) | Gameplay / housing scenarios |
|---|---|---|
| Tavern | Ready (41); 34 stations, 13 NPCs, 1 quest giver; 14 UIs | spawn, Path offer, quest prompt |
| Willowbrook (H.HOME) | Ready (46); root Willowbrook, 25 NPCs, 41 stations (16 kinds), 8 plots | house bought (Cottage), chest bought, item into chest and back, invalid chest refused, travel to Tavern (Studio message), NPC talk |
| Silvergrove (S.HOME) | Ready (46); own root, S NPCs, S.HOME anchors | same as Willowbrook |
| Mooncrest (M.HOME) | Ready (46); M.HOME anchors, own NPCs | same |
| Aetherhaven (A.HOME) | Ready (46); A.HOME anchors, own NPCs | same |
| Hollowmere (Map1, H) | Ready (61); 10 districts, 9 gates (7 + 2 legacy aliases), 212 containers, 2 arenas, 10 Atlas sites, 16 enemy spawns | walk 19 studs; permit H.D08 (15 g); talk Cedric Barley; quest intake (11 offers); break-in -> Red; loot; EV01 in H.D09; H.B1 Bellkeeper killed -> Flood Bell in bag; sold 4 items (154 carried); H.G1 extraction 8 s -> +154 banked |
| Silverport (S) | Ready (61); 10 districts, 7 gates, 150 containers, 2 arenas, 8 enemy spawns | walk; permit S.D02 (30 g); talk Elsin Reef; quest intake; break-in; loot; EV05 in S.D07; S.B1 Bell Diver -> Tideglass in bag; sold 5 (185) to Brin Ledger; extraction interrupted by damage (correct), retried -> +185 |
| Moonspire (M) | Ready (61); 10 districts, 7 gates, 165 containers, 2 arenas | walk; permit M.D02 (45 g); talk Pella Page; quest intake; break-in; loot; EV11 in M.D08; M.B1 Errata Choir -> Frost Ink in bag; sale to Kora Margin (cataloguer, D13) at 09:18: Ghost -> Red, 120 carried |
| Astral Dominion (A) | Ready (61); 10 districts, 7 gates, 180 containers, 2 arenas | walk; permit A.D07 (60 g); talk Orla Plane (08:14; no NPC out at night by schedule); quest intake (11); break-in; loot; EV12 in A.D08; A.B1 Crown's Proxy -> Aether Filament in bag; sold to Cyr Seal (record keeper, D13) 80; A.G1 extraction -> +80 |

Screenshots (not committed): `C:/Users/radum/Documents/ChatGPT/arcane extraction/evidence/0.45/` with `Tavern/01_spawn.png`, `Neighborhood_<Name>/01_spawn_home.png` + `02_npc_service.png` (4 neighborhoods), `Region_<X>_<Name>/01_spawn.png`, `02_npc_interaction.png`, `03_boss_hostile.png`, `04_extraction_gate.png` (4 regions): 21 files.

Findings: D13 (fixed), KI-045-08 (neighborhood tiers 2-4 have no player route). Scheduled buyers work daytime only in every region (by design; Hollowmere also has 2 always-on merchants).

## Closure coverage and performance (0.45 closure WP06)

| Content | Catalog | Runtime binding (Studio) |
|---|---|---|
| Regions / neighborhoods | 4 / 4 | 4 maps + 4 neighborhood configs boot (above) |
| Districts | 40 | 10 per region (`DistrictId` sections, 10 permit desks each) |
| NPCs | 101 (T 13, 22 per region) | Tavern 13; regional NPCs spawn by schedule (16 out in A at 08:14, 1 in M at 22:20); neighborhoods 25 each incl. 3 dummies |
| Quests | 220 | 11 offers at a field intake in each region; catalog test (Integration045) |
| Sockets | 630 records incl. aliases | Hollowmere aliases test (58 alias attributes, not counted as physical) |
| Gates | 28 | 7 per region (+ 2 legacy Hollowmere aliases) |
| Enemies / bosses | 32 / 8 | 8 spawns per region (16 in H incl. legacy); 2 arenas per region, B1 killed in each |
| Quest encounters / event boss variants | 5 / 4 | QuestEncounterSite 1-2 per region; EV14 variants verified earlier (H) |
| Events / variants | 14 / 28 | one event per region started here (EV01, EV05, EV11, EV12), 9 earlier in H |
| Secrets | 20 | 10 Atlas sites per region; puzzle runtime test (20) |

Performance (Studio, one process, one client, 30 flags, one event live; not a production scalability claim):

| Region | Server heartbeat (10 s) | Worst frame | Instances (before / during / after event) | Non-player humanoids | Lua heap |
|---|---|---|---|---|---|
| Hollowmere | 60.1 Hz, 16.67 ms | 21.6 ms | 4079 / 4086 / 4078 | 91 | 868 MB |
| Silverport | 60.1 Hz, 16.67 ms | 21.0 ms | 2364 / 2374 / 2352 | 54 | 878 MB |
| Moonspire | 60.0 Hz, 16.66 ms | 21.1 ms | 2115 (event live) | 34 | 937 MB |
| Astral Dominion | 60.0 Hz, 16.66 ms | 19.1 ms | 2248 (event live) | 40 | 900 MB |

Client: 60 fps (worst 22.1 ms) in Moonspire with Studio in the foreground; a background Studio window throttles to ~15 fps, so other client readings are not game measurements. Memory figures are the whole Studio process (client + server + editor). Event cleanup: the event folder and its instances are gone after the window closes (H, S); `Util/Prompts` disconnects per-prompt connections on Destroying (D10).

## Closure review (0.45 closure WP07, 2026-12-02)

Suite: StyLua, Selene, luau-lsp strict (0 errors), Lune 461 passed / 0 failed (444 before the closure, none removed: one test moved onto a shared harness with its assertions kept), offline `rojo build` (895 KB), Studio 9 locations, checksums equal. Save schema unchanged (v20; the pending-activity `run` field is an optional field in a dynamic record, SaveGuard accepts extra fields).

Review of the closure changes (F01-F05, D13):
- Security / client authority: every new rule is server-side (`ItemRules.tradeBlockReason` on the template, `TradeLedger.list`, `MerchantService` place check, `EscortControl` fed server observations, respawn timer server memory). The client list filter is display only.
- Reward duplication: event / encounter items claim through `ReceiptService:Claim` (`activity:<guid>`, all-or-nothing, item created first); a full bag fails the claim without spending the receipt; repeat loads are `duplicate`. Boss receipts are per spawn instance (`boss:<id>:<job>:<counter>`).
- Receipt pruning vs replay: activity / boss / event receipts are pruned after 7 days, but replay needs the same key: a pending activity is removed in the same claim that writes the receipt and expires after 7 days (D9); boss and event keys embed a server-unique instance id that never recurs. Pruning can't re-open them.
- Ownership loss: an item is forfeited only when its run ended before settlement (designed, notified); a full bag waits instead of dropping. Found and fixed in review: the pending claim kept the FIRST contributing run, so a player who died and contributed again in a new run lost the item (now the latest run; test added).
- Unbounded state / connections: `bagFullNoticed` cleared on PlayerRemoving; escort state lives in the event closure; no new connections outside instance lifetimes; event instances cleaned (WP06).
- Flags: F01 / F02 / D13 apply with any flags (core loop); F03 / F04 / F05 run only where `Encounters` / `AuthoredWorld` already gate them.
- Duplicated logic / abstractions: one trade rule (`ItemRules`), one escort rule (`EscortControl`, pure), one respawn lookup (`EncounterRules.respawnSeconds`).
- Note: market listings created before F02 are not re-checked on purchase; `Market` is off everywhere, so none exist. Re-check at accept if the market is enabled with old data.
- `ghostTime` trait stat is now unused (Ghost Lantern / Nightshade) -> 0.47 retune (KI-045-01).

Defects: D1-D13 all fixed (D13 P1 closure regression; rest as listed). Open P0 / P1: none. Open known issues: KI-045-03 (voice, external), KI-045-04 (multi-client, 0.6), KI-045-08 (neighborhood tiers, founder). Omission audit against WP01-WP08: every closure row C-F01..C-WP08 has evidence; deferred external checks listed in the final report.

## Final handoff report (2026-12-02)

1. **Branch:** `integration/update-0.45`, pushed; head = the commit that adds this report (parent `bf9d131`). Worktree `worktrees/integration-0.45`.
2. **Integration:** branched from `f34e9d2` (0.4 final = main); merged security `f83f787` (+ docs draft `c05c95c`) as `12191c0`, both histories kept. Textual conflicts (SaveMigrations, fixtures, Characterization, Corrective) and silent ones (Config/Data, RaidService run ids / settlement) reviewed by hand. Checkpoints re-verified unchanged at start.
3. **0.3 outstanding:** squad channel + Watch Radio (text, presets, typed pings, audio-API voice; flags off) and buyer-visible trade history: built. Rest of the 0.3 list was built in 0.3 final; its unrun Studio batch is now covered by the all-flags runs.
4. **0.4 outstanding:** 58 Hollowmere aliases bound; world breadth counts tested; 0.4 handler review found and fixed D8-D12.
5. **Crosswalk:** `Config/IdCrosswalk` v3, 58 `socket` entries bound one-to-one to existing `H.LegacySocket.*` (founder-authorized new canonical mapping; no historical equivalence claimed), `SocketByAlias`, `StableIds.socketAlias`, ConfigCheck validation, `SocketAlias` attribute; Studio: 58 unique, no duplicate containers.
6. **Saves:** v20 (`SettledRuns`, `Law.BountyPairs`, RiverDelivery carry); both v19 shapes and v1-v18 reach the same v20; earned data kept exactly; migration is atomic (D4); damaged saves refused + quarantined; receipts: per-family retention/budgets (D5).
7. **Architecture:** new code follows owner/Loader/Net/flag rules (CommsService stores nothing; TradeHistory pure over the trade store; CommsRules pure).
8. **Security:** Phase A protections re-verified post-merge; D8 (P1 reward farming) fixed; remotes validated in order and rate-limited (static tests).
9. **Defects:** P1 D4, D8; P2 D1, D5, D6, D9; P3 D3, D7, D10, D11, D12. All fixed; 0 open P0/P1. Open design questions: KI-045-01/02/05/06/07.
10. **Automated:** `tools/check.ps1` all passed: StyLua, Selene 0/0, luau-lsp strict 0 errors, sourcemap, Lune **444 passed / 0 failed** (417 after the merge; world 373, security 392 before). Offline `rojo build` OK. GitHub Checks green on every pushed integration commit.
11. **Studio:** see "Studio evidence" and "Studio, all flags" above (Tavern, Neighborhood, Map1 in default and all-flag modes; market list/search/history; extraction; 9 events incl. EV14 boss; quest encounter; both H bosses; boss respawn refusal). Single client only.
12. **Performance:** Map1 all flags, 4 events, 101 humanoids: server 60 Hz (worst 20.9 ms), client 60 fps (worst 21.5 ms). Device profiling: 0.6.
13. **Coverage:** every register row has a status and evidence; second-pass omission check done against §1-§17.
14. **Untested / blockers:** multi-client (squad/Watch channels, player-to-player trade, PvP, arrest, downed/revive), real voice, real DataStore / OrderedDataStore, cross-place travel (B1), devices.
15. **Deferred gates:** B1 (published universe); 0.6: B2 multiplayer, voice eligibility, devices; founder: Ghost timer (KI-045-01), selling as Ghost, boss respawn value, event reward risk, real purchases (off), Ascension on real profiles.
16. **Repo state:** integration worktree clean and equal to origin; main = origin/main = `f34e9d2` (untouched); other worktrees unchanged (stable-main keeps its 2 pre-existing untracked files); tag `archive/coordination/shared-contracts-96fbd8d` on origin. Local Rojo now serves this worktree (port 34872).
17. **Post-acceptance consolidation:** follow Codex Pre045 `06_POST045_CONSOLIDATION_PLAN.md`: founder accepts -> fast-forward/merge to main by founder -> retire `fix/update-0.45-security` and `integration/update-0.4` labels behind archive tags -> 0.47 worktrees from the accepted SHA.
18. **Recommendation: conditionally ready** for 0.47 planning: all offline and single-client Studio acceptance passes with no open P0/P1; conditions are B1 on the published test universe and the founder decisions above. Not ready for public enablement of the new flags until the 0.6 multi-client and voice gates pass.

## Closure report (0.45 final closure, 2026-12-02)

Evidence kinds: **V** verified implementation (code + Lune), **S** locally verified gameplay (Studio, one client, mock profile), **A** automated simulation only, **X** untested external behavior, **B** blocker.

1. **Work packages:** WP01 `f1ed914`, WP02-03 `c01d4fd`, WP04 `840547f`, WP05 `f979d29` + `7a8b570`, WP06 `7a8b570`, WP07 `b373411`, WP08 this commit. All VERIFIED in the register (C-F01..C-WP08).
2. **Founder decisions:** F01 no Ghost timer (V, S). F02 Red only after a completed expedition sale; ordinary loot sells only to expedition merchants; Mythical / Divine listable (V, S; the Mythical / Divine path is V only, no such items exist yet). F03 30 min per boss (V, S). F04 event loot at extraction risk (V, S). F05 escort control (V, S single client, A for hand-over).
3. **Locations (9/9, S):** Tavern; Willowbrook, Silvergrove, Mooncrest, Aetherhaven (each loaded separately); Hollowmere, Silverport, Moonspire, Astral Dominion. Matrix: "Closure Studio evidence".
4. **Scenarios per region (S):** walking, district permit, NPC talk, quest intake, break-in, loot, world event, permanent boss kill with the reward in the bag, merchant sale, extraction and settlement; plus extraction interruption (S), death loses the bag (S, H), re-challenge refusal and respawn at +31 min (S, H), escort (S, H).
5. **Screenshots:** 21 PNGs under `C:/Users/radum/Documents/ChatGPT/arcane extraction/evidence/0.45/` (Tavern, 4 neighborhoods x 2, 4 regions x 4: spawn, NPC, boss / hostiles, extraction gate). Not committed.
6. **Tests:** Lune 461 / 0 (444 preserved + 17 closure regressions), StyLua, Selene, luau-lsp strict 0 errors, offline rojo build, Studio checksums equal (268 files), CI green on every closure commit.
7. **Defects fixed in the closure:** D13 (P1, regions M / A had no buyer after F02); review fix: event loot goes to the latest contributing run. Earlier: D1-D12.
8. **Remaining defects / issues:** no open P0 / P1. KI-045-08 neighborhood tiers 2-4 have no player route (founder decision); `ghostTime` trait stat unused (0.47 retune); pre-F02 market listings not re-checked on purchase (Market off, none exist); F03 timer is per server and in memory (server hop / restart, KI-045-07).
9. **Regional performance (S, Studio, one process):** all four regions 60 Hz server heartbeat, worst frame 19.1-21.6 ms with an event live; client 60 fps in the foreground; event instances fully cleaned up. Not a production scalability claim.
10. **Requirement accounting:** register rows R2.1-R17 (0.45) and C-F01..C-WP08 (closure) all have status and evidence; catalog vs runtime coverage table in "Closure coverage and performance".
11. **Deferred external verification (X):** B1 published test universe (cross-place travel, real DataStore / OrderedDataStore, receipts at scale), multi-client (escort hand-over, squad / Watch channels, trades, PvP, arrest), real voice, devices / mobile performance.
12. **Flags and gates:** all high-risk flags still default off (Market, AuthoredWorld, region flags, Encounters, Monetization MOCK only, Voice / VoiceChannels). Gates open: B1, B2 (0.6). No purchase prompt or receipt callback in `src`.
13. **Checkpoint:** `integration/update-0.45` = origin, worktree clean; `main` = `f34e9d2` untouched; `fix/update-0.45-security` preserved (`c05c95c`, contains `f83f787`). Nothing published.
14. **Recommendation:** ready for founder acceptance of 0.45 as a closed integration branch. Conditions before public enablement of the flagged systems: B1 on the published test universe, B2 multi-client runs, and a decision on KI-045-08.
15. **Safe main consolidation (founder runs it after acceptance):** (a) confirm CI green on the final head; (b) tag the current main `archive/main-pre-045`; (c) from a clean clone `git checkout main && git merge --ff-only origin/integration/update-0.45` (main is an ancestor; no merge commit needed) or open a PR and merge without squash; (d) re-run `tools/check.ps1` and one Studio boot per place kind on main; (e) push main; (f) tag `archive/fix-update-0.45-security` and `archive/integration-update-0.4`, then delete those branches only after the tags are on origin; (g) start 0.47 from the new main.
