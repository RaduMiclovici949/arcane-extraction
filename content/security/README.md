# Offline security assessment and source recovery

Pinned runtime: `0e159069096897a9371bab94cabb95c634faa686`. Review source paths at this commit; the older 0.4 lane runtime may have different line numbers.

## Run

```powershell
$t = (Resolve-Path '../../shared-toolchain').Path
python -B content/security/snapshot_inventory.py 0e15906
python -B content/security/run_isolated.py --lune (Join-Path $t 'lune.exe') --rojo "$env:USERPROFILE/.rojo/bin/rojo.exe"
python -B content/production_tools/preview_security.py
python -B content/0.4.2/check_offline_integration.py
```

The snapshot command runs the committed Lune suite then the supplemental bounded UID conservation and save/receipt fixtures. Replay a failed sequence with `--seed N --steps PREFIX`. The first reported operation identifies the shortest failing prefix observed for that seed. This suffix-free replay has no network calls. It does not drive gameplay remotes or simulate unsupported storage and exchange services. The inventory scan prints only matching path, line and pattern category. It covers the committed snapshot and has no claim about old refs, binary files or private user config.

## WP1 recovery and divergence

1. Run `python -B content/security/repository.py --divergence` for a remote comparison. Read-only; independently checks the authorized origin URL. Compare source SHA before integrating and stop on differing refs while owners inspect history.
2. Choose an access-controlled, existing directory and a new filename. Run `python -B content/security/repository.py --backup path/to/new-file.bundle`. It bundles committed branches/tags, verifies all tip IDs, restores to a new temporary bare mirror, and checks objects with strict fsck.
3. Preserve originals after deletion or corruption. Verify a previously generated bundle, restore to a **new** directory with `git clone --mirror <bundle> <new-path>`, and recheck refs and fsck before using it. Open a branch explicitly if the restored default HEAD is unset. Bundle recovery does not preserve reflogs, working files, private configuration, credentials or uncommitted files. Worktree owners must preserve those separately. Do not restore over the active checkout.
4. Integrate only exact, owner-approved SHAs in the dedicated integration lane. Record tested commit pair and schema version. Require fresh/migrated fixtures, then isolated Studio/published evidence. The v14 checkpoint shares the existing store name; keep incompatible writers away from newer data. After writes, choose a same-schema rollback or forward repair. Do not rewind shared branches or restore stale profiles over live progress.

Seven branches matched upstream when read. Coordination, integration and inventory branches were local-only. The GitHub connector reported a public repository with `main` default. No matching credential-shaped text was found in the pinned runtime snapshot. The existing install/type input pins include SHA-256. Exact remote branch protection, effective token defaults, collaborator access, and private MCP credential settings were outside this evidence. Claude's working files and individual MCP configuration were left untouched.

## WP2-WP8 review coverage

| WP | Verified or inspected | Still open |
|---|---|---|
| WP2 requests | Inventory maps 41 client request declarations to handler source locations; no server RemoteFunction bindings discovered. Spell cast checks slot/finite aim, state, cooldown and mana, and resolves server spell/damage. Travel only accepts named hubs and server-owned destinations. UID, build, quest and contract handlers use owner APIs; see emitted handler locators. | A module-level rate limiter is not proof each endpoint uses it. Per-endpoint auth and multiplayer timing/abuse assurance remain open. ProximityPrompt effects are separate from network declarations. |
| WP3 persistence | v1-v14 shapes, future-version refusal and committed mocked persistence suites; ProfileStore protected acquisition path and bounded save wait inspected. | Published shutdown, throttling, real concurrent sessions, teleport interruption and recovery. Require positive persistence evidence (AE-SEC-001). |
| WP4 ownership | Seeded UID conservation in pure existing stash/pack/bag moves and committed transaction and Sigil suites. | Real loot races and claims; no active storage/market runtime coverage claimed for the uncommitted storage work, live escrow, Soulbound Pouch, Eternal Vault or presets. |
| WP5 purchases | Studio-only mock purchase and committed mock receipt/policy coverage. No live purchase wiring exercised. | Interrupted/cross-server fulfillment, permanent paid rights on live reset, replay retention and purchase acknowledgments. |
| WP6 progression | Existing 220-quest offline catalogue and schema tests, source and pure rules for Ascension, contribution, and contract behavior. | Validated in-game objective receipts, NPC access, durable reward claims, boss/event replay, and live schedule/board races. |
| WP7 generative checks | Eight deterministic sequences, bounded operation count and replay coordinates over the pure item ledger. Existing suite exercises invalid data and owner rejection paths. | No offensive workflow or live request driving. Add owner-reviewed service-level contract fixtures when runtimes are available. |
| WP8 capacity | Source review of receipt lifecycle and full-profile copying. Existing performance harness can ingest future measurements. | Budget driven by isolated measurements: profile bytes, receipts by family, concurrent timers/listeners, spawn caps, network rate, and cleanup after repeated events. No measured Roblox costs. |

## WP9 CI proposal

Run the commands above as a separate isolated job against the checked-out exact runtime revision. Use pinned, checksum-verified tools. Use read-only token permissions and avoid exposing fresh credentials. Fail on tests, unresolved declared request mappings, unexpected credential-shaped committed text, or a preview entering the default Rojo map. Build and verify serialized previews independently. Compare against the last known passing SHA. Keep B1/B2, load and authorization gates as separate runtime evidence. No active workflow changed.

See the [risk register](RISK_REGISTER.md). No release or gameplay changes are made from this lane.
