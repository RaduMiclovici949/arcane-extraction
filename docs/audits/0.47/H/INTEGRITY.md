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

## Release reachability (lane H-release, OB-H-160 .. OB-H-169)

Branch `feature/0.47H-release`, base `0ef6d29`. Founder FA-0.47-16 "Gate it" + bible H04 "Release defaults remain 0.45": with `FeatureProfile` unset (every 0.47 flag at its default, off), no 0.47 content may reach a player through any path. The H04 gate audit above covered the 0.47 **remote owners**; this pass covers 0.47 content reached through the **0.46 owners**. No save change; `Features.Version` is not bumped (the parent bumps it for the three new flags).

**Method.** `tests/Release047H.spec.luau` derives the "0.47 set" from the generated 0.47 configs (the Items parts Catalog047 / Runestones / Quests047 / Bosses047 / Special047 / Crafted047F, `Furniture.Items047`, the Chapter A spells and their tomes / scrolls, `Recipes047F` + runestone recipes, `Research047` + Chapter A spell research). The flagged spells must be exactly the non-inherited ones: the other 62 are the 0.46 roster. Then, under the real config and the real rules (`Shared/Util/ReleaseGates`, `Util/LootRoll`), it enumerates what each 0.46 consumer offers, crafts, researches or rolls in Release, and asserts that none of it is in the set. It also drives the real ShopService / CraftingService / ResearchService through their remotes (Release refuses, Gameplay accepts, a 0.46 control is accepted in both). Finally it pins that the Gameplay profile opens every gate, so Gameplay plays exactly as before.

**`Shared/Util/ReleaseGates`** is the one rule that names the flag releasing a piece of 0.47 content in a 0.46 owner (nil = always live):

| Content | Flag |
|---|---|
| spell | Config/Spells `flag` |
| item | a spell tome / scroll follows its spell |
| offer | its item |
| recipe | `Recipes047F` row → `Recipes047`; runestone output → `GearProgression`; otherwise its item |
| research | `Research047` row → `Recipes047`; otherwise the item it unlocks |

The owners refuse gated content as if it were unknown, and the windows leave it out.

### Leaks found and fixed

| Row | Path in Release (before) | Fix |
|---|---|---|
| OB-H-160 | **Chapter A spells (72).** The Tavern shop sold 15 tomes (9 combat + 6 utility). The home shop listed all 72 (15 Buy + 57 after research). The Arcane Library offered 57 spell research projects. The `ResearchTome` pool held 57 Chapter A tomes. Hollowmere built the 0.47A utility-magic fixtures, including the Levitate / Ground hidden caches (SmugglersLockbox, WitchShelf). | New flag **`Spells047`** (default off, Gameplay on). `flag = "Spells047"` on each of the 72 spells. ShopService `offerHere` and `QuoteMissing`, the Tavern / home shop windows, ResearchService start / waiting and the library list, the `LootRoll` pool draws (`liveCandidates`) and MapBuilderService `fixtures(root, layout)` all check the flag. |
| OB-H-161 | **0.47 F recipes.** The 197 `Recipes047F` rows (169 recipes + 28 boss forges) went through the 0.46 CraftingService. Their region-proof gates read `Study.Proven`, which is never written while `SpellLearning047` is off: a dead end. The 68 knowledge projects (`Research047`) ran in the 0.46 ResearchService. | New flag **`Recipes047`** (default off, Gameplay on). CraftingService refuses the recipe and tracking it; the crafting window and the stash "Made by / Used in" hints (`RecipeIndex.inspect`) leave it out. ResearchService refuses the project and sends no waiting reason; the library list skips it. |
| OB-H-162 | **Runestone recipes (16 `Runestone_*`, 0.47 C02).** Craftable at any home Workshop, while their loot extra, sockets and RunestoneService sat behind `GearProgression`. | The same recipe gate, under **`GearProgression`** (the C02 flag that owns runestones). |
| OB-H-163 | **FA-0.47-01 research-tome drops.** 11 `ResearchTome` extras (lecterns, studies, safes, vaults, crypts...) rolled in Release, including the 25 inherited research tomes. With 0.46 learning, extracting one teaches the spell without research. | `flag = "SpellLearning047"` on every `ResearchTome` extra. This is the FA-0.47-16 flag for the FA-0.47-01 learning change. The roll skips a flagged extra without an RNG draw, so Release rolls exactly the 0.46 tables. |
| OB-H-164 | **0.47 hub placeholders.** The Tavern and home Appraiser stations stood with `RareProvenance` off (refused on use). The home Greenhouse stood with `Professions047` off. The neighborhood site row (`Util/HomeSites`: arrival lodge, property registry, furnishing showroom previewing the 220 curated pieces, guest gallery, courier kiosk, quiet pavilion) was built in both layouts. The house panel listed the six property rooms and the Trophy Gallery. | Each station is built only with the flag that runs it. New flag **`Housing047`** (default off, Gameplay on) gates `HomeSites.build` and the snapshot `rooms`. `FurnitureView.roomRows` shows nothing without rooms. |

### Pinned

- **OB-H-165, the proof-gated recipes.** In Release no live recipe waits on `Study.Proven` (Recipes047 off), so the dead end is gone. In Gameplay every proof-gated recipe is live and `SpellLearning047` is on. The proof writer, the SchoolStudyService extraction step, checks that flag.
- **OB-H-166, Gameplay unchanged.** Every offer, research project, recipe, pool candidate and loot extra is live under the Gameplay profile. The specs that test gated content now set the owning flag in their fake world, and none of their assertions changed:
  - `Recipes047F`: `Recipes047` on;
  - `Research047F`: `Recipes047` on;
  - `TomeLoot047`'s seeded lectern run: `SpellLearning047` + `Spells047` on.
- **OB-H-167, runtime refusal by the real services.**
  - ShopService: `RequestBuy("Spell_AetherDart")` and the preset quote.
  - CraftingService: a Recipes047F recipe, a runestone recipe, and tracking.
  - ResearchService: a Research047 project and a Chapter A spell research.

### Already gated (each checked by a static test in `Release047H`)

| Flag | What it gates |
|---|---|
| `EconomyVendors` | vendor stock |
| `SpellLearning047` | School Starter kit, tome study |
| `Quests047`, `Bosses047` | QuestService |
| `Contracts`, `Achievements`, `Admission`, `ExpeditionModifiers` | their 0.46 owners |
| `Onboarding` | the 0.47 tutorial steps and the Flood Bell keepsake |
| `SpellMastery047` | mastery |
| `ExtraStorage` | kit templates |
| `Enemies047` | AIService (Hollowmere spawns and building guards are 0.46 types) |
| `Encounters`, `Bosses047` | EncounterService |
| `SpecialLoot047` | socket relics |
| `TreasureTrails` | trails |
| `Exploration047` | district sites, sockets, district pools |
| `ExtractionRoutes` | route profiles |
| `WorldEvents047` | district events |
| `NpcRoster047` | the 79 roster NPCs |

Other checks:
- The 0.46 quests, the free claims and the new-player claims grant no 0.47 item.
- The Cosmetic loot pool holds no title; 0.47 titles are rewards of gated services.
- Furniture: 0.47 pieces are owned only through gated sources.

### Flag dependencies (Studio overrides only; Release has all off, Gameplay all on)

- `SpellLearning047` needs `Spells047`. Three School Starter spells (AetherDart, StoneShard, Sunlance) and the public study list are Chapter A spells.
- `Quests047` fixture steps need `Spells047`, which provides the utility spells.
- `Recipes047` region-proof recipes need `SpellLearning047`, which records the proof.

### Open (founder question)

**OB-H-168.** The Grimoire counts every catalogue entry whatever the flags. This includes the 0.47 items, enemies, secrets, research lore and the 72 Chapter A spells (Arcana v13, SpellMastery v3 ...). `GrimoireDetails` source hints also name gated shops and recipes.

- **Effect in Release:** the entries are undiscoverable. The 25 / 50 / 75 / 100 % milestones need more than in 0.46.
- **Not a new kind of gap:** 0.46 Release already counted unreachable entries (S/M/A places, the SpellMastery chapter without `ProgressExtras`). The milestone design expects growing denominators ("a later version, bigger denominator").
- **Not an acquisition path:** no Grimoire entry gives an item.

**Question:** should the Release Grimoire count and list only entries whose content is live, using a per-entry flag? That would change Release chapter sizes and milestone timing, and it would need GrimoireRules / snapshot work. Or is the full-catalogue denominator accepted?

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

### Checks run (lane H-release)

- **Static checks:** StyLua `--check src tests` clean. Selene `src`: 0 errors, 0 warnings. luau-lsp `analyze src`: 0 errors (only the existing `Friends.luau` warning).
- **regen047:** `tools/audit/regen047.py` reports "clean".
- **Targeted Lune specs, all passing:**
  - batch 1: 48 spec files, 1192 tests, including Release047H, Integrity047H, RemoteAbuse047H, Characterization, Security045, Config and every chapter spec of the gated families;
  - batch 2: 23 spec files, 429 tests.
- **Specs whose fake world now sets the owning flag.** Their assertions are unchanged.

  | Spec | Flags it sets |
  |---|---|
  | `Recipes047F` | `Recipes047` |
  | `Research047F` | `Recipes047` |
  | `Acceptance047H` | `Recipes047` + `GearProgression` |
  | `TomeLoot047` (seeded run) | `SpellLearning047` + `Spells047` |
- **Full suite:** not run by the lane; the parent runs it at merge.

### Studio script: Release reachability (parent, OB-H-169)

Use an isolated mock Studio profile with no `FeatureProfile` attribute and no `Feature_*` attribute, so Release applies.

1. **Tavern.**
   - Expect no `AppraiserCounter` and no `SchoolArchive` in Workspace.
   - From a Client `execute_luau`, fire `RequestBuy("Spell_AetherDart")`. Expect no `InventorySnapshot` change and no gold change.
   - Open the shop window. Expect no Chapter A tome (Aether Dart, Lift Fixture, ...).
2. **Neighborhood** (`PlaceKind = "Neighborhood"`).
   - Expect no `Appraiser` or `Greenhouse` station, and no site row building (no part with attribute `SiteId`).
   - At the Arcane Library, expect no 0.47 project and no Chapter A spell research.
   - Fire `RequestStartResearch("CinderStep")` and `RequestStartResearch` with a `Research047` id. Expect no change.
   - With a Wand Workshop, fire `RequestCraft("Runestone_H1")` and `RequestCraft` with a `GDE.Recipe.*` id. Expect no change.
   - Expect the decor desk to show no rooms / Trophy Gallery panel.
3. **Hollowmere** (`PlaceKind = "Map"`). Expect no part tagged `MagicFixture`.
4. **Gameplay profile.** Repeat with `FeatureProfile = "Gameplay"`. Everything above is present and works.
