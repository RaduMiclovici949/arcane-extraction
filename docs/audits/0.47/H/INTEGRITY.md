# 0.47 H03 / H04: persistence, security and gates (lane H-integrity)

Branch `feature/0.47H-integrity`, base `d498cd8` (save v32). No DataVersion change: the H-obligations lane owns v33. Obligations: OB-H-150 .. OB-H-159 in `OBLIGATIONS.md`.

## What is covered

| Area | Test | Obligation |
|---|---|---|
| Migration matrix v20 → current: production load path (SaveGuard → normalize → `runAtomic`), guard-clean result, full current shape without Reconcile, idempotent, same item UIDs per place, no pre-existing value reset (only the documented v26 FB.25 Alchemy Lab → Potion Distillery differs) | `Integrity047H` "migration matrix" (one case per fixture version) | OB-H-150 |
| Future save (current + 1, + 100) refused untouched; DataService guards before it migrates | same | OB-H-150 |
| Crash in every step from every fixture version: save untouched, retry = clean run; v23 mastery x10 applies once across crash + retry | same | OB-H-150 |
| A malformed 0.47 field refuses the save untouched (Study, Professions, MasteryChoice, Secondary, item `u`, duplicate UID) | same | OB-H-150 |
| SaveGuard requires every top-level field from the first fixture that has it (derived from the fixtures) | `Integrity047H` "SaveGuard requires every field" | OB-H-154 |
| One owner per 0.47 save field (direct, `table.*` and alias writes, src/server + src/shared) | `Integrity047H` "one owner per 0.47 save field" | OB-H-151 |
| Remote abuse for all 25 0.47 client → server remotes (+ RequestPreset; RequestRestore in both owners; RequestProfessionOrder's order and FA-0.47-15 salvage paths): 28 handler cases × wrong types, NaN / ±inf / out-of-range / fractional numbers, 100k strings, 20k-entry and 300-deep tables, NaN Vector3, unknown ids, junk extra arguments, wrong place, flags off, run in progress, 60-call spam | `RemoteAbuse047H` (152 cases) | OB-H-152 |
| Receipt keys valid for every config-derived 0.47 family; all GUIDs unbraced; claim twice / failed half-way / reload from the pre-claim or the committed save → exactly once (10 families) | `Integrity047H` "receipts" | OB-H-155 |
| 0.47 settlement steps are no-ops on replay (SchoolStudy, SecretCustody, Factions, DeepExpeditions, TreasureTrails) | `RemoteAbuse047H` "settlement replayed" | OB-H-155 |
| Release keeps every 0.47 flag and the external gates off; no Studio profile or override outside Studio; nothing forces a flag; no purchase path | `Integrity047H` "release gates hold" | OB-H-156 |
| Studio-only hooks only under `RunService:IsStudio()` (static scan + self-check) | `Integrity047H` "Studio-only hooks" | OB-H-157 |

**Harness.** `RemoteAbuse047H` loads the real owner service with the real InventoryService and ReceiptService, a DataService over a migrated current-version profile with items, and records every call to any other dependency. The world is permissive: every flag on (except Monetization), the right place, the identity revealed, and a live run for map remotes. Spies answer "no" / 0 / nothing. A refused request must cause no Lua error, no profile change, and no call to a state-changing method (Add / Remove / Grant / Claim / Transact / Deliver / Credit / Set ...). Positive controls (School Starter, clearing the secondary, clearing a mastery choice) prove that the harness sees real changes. The per-service specs (Gear047, Professions047F, Dual047G, ...) still cover the rule paths beyond state checks.

## Defects found

- **OB-H-153 (fixed).** `GardenService` RequestRestore read the profile before its rate limiter. Reordered to types → range → rate limit → state.
- **OB-H-154 (fixed).** `SaveGuard.REQUIRED_SINCE` lacked Spellbook (v21), Conduct (v22), Settings / Recovery / Social (v23). A damaged v21+ save without `Recovery.Inbox` (items) was refilled empty instead of refused.
- **OB-H-158 (IMPLEMENTED, FA-0.47-16 "Gate it").** Chapter A learning (School Starter, public study, tome study) is behind `SpellLearning047` (default false). Off = 0.46 learning (hub equip, extraction step "Spellbook"), the 0.46 kit, no Archive station or School tutorial step, and v28 `Spellbook.Starter` / `Study` untouched. The test now requires every 0.47 remote owner to check a flag. Side effect for the parent: 0.47 F recipe region-proof gates (`RecipeGates`, `Study.Proven`) cannot be met while the flag is off, because no proof is recorded.

## Gated external evidence (not claimed)

Each item below is **not claimed** as complete. Lune and isolated mock Studio cannot produce it.

| Gate | Evidence still needed | Status |
|---|---|---|
| B1 | published place, real TeleportService travel and reserved servers | not claimed |
| B2 | multi-client death / extract / downed / arrest races on a published place | not claimed |
| Voice | `Voice` / `VoiceChannels` with real eligible accounts (0.6) | not claimed |
| A24 | real developer products, receipts, PolicyService eligibility (0.7) | not claimed |
| Physical device | touch / mobile hardware runs (emulator only so far) | not claimed |
| Multi-client | 2-3 client Studio sessions (trades, squads, duels, bounties) | not claimed |
| MemoryStore live | HubBountyService cross-server board (Studio fallback = this server) | not claimed |
| Live DataStore | ProfileStore session locks and Market escrow on real profiles | not claimed |

## Checks run (lane)

- **StyLua** `--check src tests`: clean.
- **Selene** `src`: 0 errors, 0 warnings.
- **Rojo sourcemap**, then **luau-lsp** `analyze src`: 0 errors. Only the existing `Friends.luau` deprecation warning remains.
- **Rojo build**: `rojo build default.project.json -o <scratch>/integrity047H.rbxlx` succeeded (7.8 MB).
- **`tools/check.ps1`**: its StyLua, Selene, sourcemap and luau-lsp steps were run individually (above). Its Lune step is the full suite, which lanes do not run; the parent runs it at merge.
- **Targeted Lune specs**, 23 files, 688 tests, all passing: Integrity047H, RemoteAbuse047H, Characterization, Persistence, Security045, SaveData, Corrective, Corrective2, Custody047E, Dual047G, Economy046, Foundation03, Housing046, Housing047F, HouseUnlock047F, Inventory046, Mastery047G, Professions047F, Progression046, Schools047, Tutorial046, Monetization03, Completion03.

## v33 note

The matrix iterates `Saves.ByVersion` up to `Template.DataVersion`. When v33 merges with its fixture, it is covered with no edit. The REQUIRED_SINCE test also expects any new top-level v33 field in `SaveGuard.REQUIRED_SINCE = 33`.

## Studio script (parent)

Use an isolated mock Studio profile.

1. Play the Tavern with `FeatureProfile = "Gameplay"`.
2. From a Client `execute_luau`, fire each 0.47 remote with junk:
   ```lua
   local R = game.ReplicatedStorage.Remotes
   R.RequestSetSecondary:FireServer(0/0)
   R.RequestGearProject:FireServer({}, string.rep("x", 1e5))
   R.RequestAppraise:FireServer(Vector3.new(0/0, 0, 0), "yes")
   R.RequestSchoolStarter:FireServer(string.rep("x", 1e5))
   R.RequestStudy:FireServer("start", {})
   R.RequestCollections:FireServer(table.create(20000, "x"))
   ```
3. Then fire `R.RequestEndgame:FireServer("Status")` 60 times in one loop.
4. Expect no server errors in Output and an unchanged `InventorySnapshot` / gold. The spam produces at most one `EndgameSnapshot`.
5. In the Map (`PlaceKind = "Map"`), repeat with `RequestMaterialSink`, `RequestSiteCounterBuy` (`index = 0/0`) and `RequestCaravanBuy` (`index = 1e9`).
6. Stop. In a **non-Studio build**, `ServerStorage` has no `Debug*` objects. This needs a published place, so it is not claimed (B1). The static scan, OB-H-157, stands in for it locally.
