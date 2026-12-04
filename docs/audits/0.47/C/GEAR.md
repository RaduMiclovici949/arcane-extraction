# 0.47 C — GEAR: gear, enhancement, rerolls, runestones, cursed and endgame equipment (C02)

Branch `feature/0.47C-gear`. New flag `GearProgression` (`default = false`, Gameplay profile `on`; `Features.Version` not bumped, the parent bumps it at merge). Tests: `tests/Gear047.spec.luau` (36). No save-schema change: everything persists in item-instance fields (`rs` is new on the instance, like `e`/`s`; `cleansed`, `id`, `tier`, `s` already existed).

## What was built

### Fixed primary traits, bounded secondary reroll (M5.E3 / MON.5)
- **Enchanting Table** (`CraftingService.onRequestEnchant`): with `GearProgression` on it calls `rerollSecondaries`. Only a wand / armor / trinket that has rolled secondaries (`r` with a budget > 0) can be rerolled. The new `s` comes from `GearRarity.roll`, so it spends the same rarity budget with the same per-attribute cap. Payment and the new `s` are **one** `InventoryService:Transact`. The primary trait is never touched. A legacy per-item `trait` (0.46 reroll) stays as it is. Flag off = the 0.46 trait reroll, unchanged.
- **`ItemLedger.Tx.setFields`** (new, `{ uid, fields?, clear? }`) changes fields of one stash item inside a transaction. Only `ItemLedger.SettableFields` may change (`rs, s, cleansed, id, tier, trait`), and each is type-checked; `id` must be a real template and `tier` must be 1..4. `uid`, `bound`, marks and provenance can never be changed. The change is copy-on-write, so the M03 rollback restores the original table.
- **Caps:** `StatCaps.Caps` gains `manaCost = { min = 0.70 }` and `cooldown = { min = 0.70 }`. The best 0.46 build plus the full rarity budget stays above both (tested), so legacy gear is unchanged. Damage runes use `damageBonus`, which falls under `DamageAdditiveCap`. Health runes use `maxHealthPct` (cap 0.20).
- **No re-equip repair:** every gear state (socket, curse, secondaries, enhancement) lives on the instance. Equip and unequip move the same table and never reset or refill anything. This is tested with 3 unequip/re-equip cycles.

### Runestones (GDE.Runestone.*, 16 profiles)
- `Config/Runestones.luau` holds the 16 profiles and keeps the bible ids as runtime ids. `Config/Items/Runestones.luau` holds 16 templates of the new kind `"Runestone"` (added to `Items/Types`, registered in `Items/init`). They are not merchant-sellable and trade like equipment. They are outside the Grimoire (its kind map does not list them, so no chapter size changes).
- Workshop recipes `Runestone_H1 … Runestone_A4` are generated in `Config/Crafting`. Tiers 2-4 are timed jobs (the existing M8.22 rule).
- `Shared/Util/SocketRules` (pure): `canSocket` allows one socket per wand / armor / trinket, an eligible slot only, the **same tier as the gear**, and no free-kit item. It also provides `canUnsocket`, `modifiers` (`rune:<slot>`), `score` and `describe`.
- **RunestoneService** (Common, new) is the single owner of `RequestSocket(gearUid, runeUid)` and `RequestUnsocket(gearUid)`. It works at the Tavern or a home Wand Workshop, never in a run, and both items must be in the stash. A socket is one Transact: it takes the runestone uid, spends the fee and sets `setFields rs`. Removal is one Transact that clears `rs`; the runestone is destroyed (no refund, no duplicated reagent).
- **GearService** adds socket modifiers to the same capped pipeline. `applyMaxHealth` also runs when an equipped item is socketed, so Ward runes act with the flags off.
- **Gear score / admission:** `GearScore.compute` adds `ScorePerSocket` (1) per socketed non-bound item. QueueService brackets, ExpeditionService power, StatSheet, Social and the equip preview all read it live. The same-tier rule means a socket never raises an item's admission tier. `EffectivePower` fingerprint keys gain `+<rs>` / `~c` only when present, so legacy fingerprints are identical.

### Ghost Lantern and Nightshade (inert since 0.45)
- `GhostLantern` → "Spirit Light": `containerSense = 25` (Cat's Eye is 15 at T1). `Nightshade` → "Muffled": `noiseReduction = 0.15` (NoiseService, capped at 0.45; Shadow set +0.05 still stacks).
- Neither one changes Ghost or Red time. Nothing rewards idling as a Ghost: footsteps only make noise when Red, and a quieter break-in is still a crime. `ghostTime` stays in `GearStats.Rules` but is marked retired and has no source.
- No test pinned the inert state (only `Integration045` pins "no Ghost timer", which is unchanged). The new `Regression | 0.47 C02 Ghost Lantern and Nightshade act` tests that no trait uses `ghostTime`, that nothing in `src` reads it, and that the real GearService gives the stats.

### Cursed equipment (GDE.Curse.*, 17 entries)
- `Config/CursedEquipment.luau` is keyed by the bible item ids. Penalties map as follows: mana_flat -8 → `maxMana -8`, ground_speed_pct -3 → `walkSpeed x0.97`, mana_cost_pct 8 → `manaCost x1.08`. Purification costs 3 Essence + 3 Bone plus the bible gold fee.
- `CurseRules.equipmentEntry / equipmentText / equipmentModifiers` are new; the cursed-valuable rules are unchanged. GearService adds the penalty only while the item is equipped and not `cleansed`.
- **Disclosure before equip:** `InventoryService:AddEquipGuard` is new and is consulted by `RequestEquip` for both the stash path and the in-run bag path. **CursedGearService** (Common, new) refuses the first equip request of each uncleansed cursed item in a session with the penalty text (`CursedGear.Disclose`); a second request equips it. Item info (StashWindow) and the equip preview (`EquipPreview.curse`) show the same text.
- **Lawful removal:** unequip always works. `RequestPurify(uid)` works at the Tavern (the public specialist) or at a home Cauldron Hut, never in a run. It is one Transact: gold + materials, then `cleansed = true` on the same UID. There are no new rolls and gear score does not change.

### Masterwork projects (GDE.EndgameProject.*)
- `Config/GearProjects.luau` has 4 projects, one per gear role. Each upgrades a **tier-3 item in place** to a tier-4 item of the same kind. It keeps the UID, `e`, `r`, `s` and history, and clears a legacy `trait` override so the new template's fixed primary applies.
- Steps are read from saved facts, so no save fields are needed: (1) a chronicle quest in `Quests.Done`, (2) N trophy valuables in the stash, (3) the base at least +3 (Enhancement), (4) the craft at a Wand Workshop L2 with materials + gold. The craft is **one** Transact (trophies, materials, gold, `setFields id/tier`, clear `trait`). A socketed base must be emptied first.
- **GearProjectService** (Common, new) handles `RequestGearProject("Status"|"Craft", projectId?, baseUid?)` and replies with `GearProjectSnapshot`. `Shared/Util/GearProjectRules` (pure) provides `status` and `transaction`.

### Client
The Enchanting Table window (`HomeStationsController.buildEnchanting`) becomes a gear bench when the flag is on. Each wand / armor / trinket row shows the trait, secondaries, rune and curse, with **Reroll**, **Set rune** (the first fitting stash runestone) or **Remove**, and **Purify** buttons. A Masterwork list below shows each project's steps (chronicle, trophies x/y, +level), its state and a **Craft** button. StashWindow item info shows the rune and the equipment curse; the equip preview shows the curse first. All text is in `Config/Strings` (block after `Provenance.Found`).

### Other
- ConfigCheck validates the runestones (template, stat, fee), the cursed entries (kind when the template exists, stat, fee) and the projects (same kind, higher tier, trophy, quest).
- Studio hook: `ServerStorage.DebugGrantItem:Fire(player, templateId, count?, fixture?)` takes an optional `{ r, s, e }` (mock saves only).

## Bible id → runtime

| Bible | Runtime |
|---|---|
| GDE.Runestone.{H,S,M,A}.{1..4} | same ids, item kind `Runestone`; Focus → manaCost x0.98, Reach → damageBonus +0.02, Ward → maxHealthPct +0.03 (=+3 HP), Flow → cooldown x0.98; slots as bible; fee = bible fee_candidate (socket fee) |
| reagent GDE.Material.0046-0061 | **OPEN** (not in runtime); the Workshop recipe uses Gem/Essence by tier |
| GDE.Curse.GDE.Equipment.{0061…0347} (17) | `Config/CursedEquipment` entries; **live since the C seams pass** (`SEAMS.md`): catalogue templates plus the `CursedGear` loot extra. ConfigCheck requires a real gear template in a rolled pool |
| purification reagents GDE.Item.* / GDE.Material.* ×3 | 3 Essence + 3 Bone; gold = bible fee |
| "restoration mastery 3 or public specialist" | Tavern = public specialist; home = Cauldron Hut (**OPEN** mastery, Chapter F) |
| GDE.EndgameProject.01 (Hazard Mantle, armor) | Armor_StormguardRobe +3 → Armor_CelestialRobe; quest ChiefsStrongbox; 2× Val_BanditChiefsMedal; Cloth 24 / Essence 16 / Gem 8; 3000 g |
| GDE.EndgameProject.02 (Wayfinder Charm, trinket) | Trinket_LuckyClover +3 → Trinket_CollectorsMonocle; LostLetters; 3× Val_StarShard; Metal 16 / Gem 10 / Essence 12; 3000 g |
| GDE.EndgameProject.04 (Reservoir Staff, wand) | Wand_Stormcaller +3 → Wand_ArchmagesStaff; ToadTrouble; 2× Val_WitchsLadle; Wood 24 / Essence 16 / Gem 8; 3000 g |
| GDE.EndgameProject.05 (Counterspell Tome) | Wand_Shadowthorn +3 → Wand_VoidScepter; MayorsLedger; 1× Val_HollowKingsCrown; Wood 24 / Essence 20 / Gem 10; 3500 g |
| GDE.EndgameProject.03, 06-12 | not built (same pattern; outputs are C01 GDE.Equipment items) |
| GDE.Quest.Region.A.2, GDE.Boss.*, GDE.Recipe.068+ | **OPEN** (E bosses / F recipes); runtime quests and trophy valuables stand in |
| Equipment_Specialist_Revisions.json (104 trait revisions) | **not built**: all 104 target GDE.Equipment items not in the runtime (C01). They also need new stats (broom turn, gather/fishing windows) |

## [DEFAULT] (0.47 autonomous design)
Runestone recipe inputs: Gem 1/2/4/8 and Essence 2/4/8/16 by tier. Runestone rarities: Uncommon for T1-2, Rare for T3-4. `ScorePerSocket = 1`. A rune fits only gear of its own tier. Removal is free and destroys the rune. Mana-cost and cooldown floors are 0.70. The Ghost Lantern gets 25-stud container sense and Nightshade gets -15 % noise. Purification costs 3 Essence + 3 Bone. Purification happens at the Tavern or the Cauldron Hut. Masterwork projects: the quests, trophies, +3 requirement, Workshop L2, materials and gold listed above. The secondary reroll needs a rolled rarity (`r`); unrolled gear never gains secondaries.

## Open seams
- **C01 items:** the GDE.Equipment templates (cursed list, project outputs, specialist revisions); the socket reagent materials; runestone loot pools (`Config/LootTables`).
- **E bosses:** the boss-material steps (GDE.Boss.*) replace the trophy valuables.
- **F crafting:** restoration mastery for purification; bible recipes GDE.Recipe.*; reagent-based runestone recipes.
- **H:** the numbers are provisional; final calibration is in 0.65.
- **CLAUDE.md codebase reference:** list RunestoneService / CursedGearService / GearProjectService, SocketRules / GearProjectRules and the `Runestone` kind. Left for the parent at merge, to avoid conflicts between three lanes.

## Studio test script (parent; mock profiles only)
Setup, Edit mode: set Workspace `Feature_GearProgression = true`, `Feature_GearRarity = true` and `Feature_Enhancement = true`. Then press Play (Tavern). From a Server `execute_luau`, `P = game.Players:GetPlayers()[1]` and `G = game.ServerStorage.DebugGrantItem`.
1. **Socket:** `G:Fire(P, "Wand_EmberStaff")`, `G:Fire(P, "GDE.Runestone.S.2")`, `G:Fire(P, "GDE.Runestone.H.2")`. On the client, read the stash uids from `InventorySnapshot` (`ServerStorage.DebugInventoryRefresh:Fire(P)`). Fire `RequestSocket(wandUid, H2uid)` → Notify "fits only gear of its own tier" and nothing changes. Fire `RequestSocket(wandUid, S2uid)` → the wand has `rs = GDE.Runestone.S.2`, gold is -100, and the S.2 runestone is gone.
2. **Score:** `RequestEquip(wandUid, "Wand")` → the snapshot `gearScore` is 1 higher than with the plain wand (compare with `RequestUnequip` + `RequestEquipPreview`). The Stat sheet `damageBonus` is +0.02. Unequip/re-equip 3× → the instance is identical.
3. **Unsocket:** unequip, then `RequestUnsocket(wandUid)` → `rs` is cleared, no runestone comes back and gold is unchanged.
4. **Reroll:** `G:Fire(P, "Trinket_ManaPearl", 1, { r = "Epic", s = { mana = 6 } })`. Fire `RequestEnchant(uid)` (Neighborhood with an Enchanting Table: set `PlaceKind = "Neighborhood"` and build it, or test step 4 in the home place) → `s` changes, its total stays 6 with every attribute ≤ 6, and the trait is still ManaPearl. A plain Willow wand → "no secondary modifiers to reroll".
5. **Traits:** equip `Trinket_GhostLantern` → Player attribute `ContainerSense = 25`. In a Map run, equip `Armor_NightshadeCloak` and break a door → `NoiseRadius` is 15 % smaller than without it.
6. **Masterwork** (Neighborhood with a Wand Workshop L2): `G:Fire(P, "Wand_Stormcaller", 1, { e = 3 })` and `G:Fire(P, "Val_WitchsLadle", 2)`, with quest ToadTrouble done (or check the "Finish the chronicle quest first" refusal). `RequestGearProject("Status")` → the `GearProjectSnapshot` steps. Then `RequestGearProject("Craft", "GDE.EndgameProject.04")` → the same uid is now `Wand_ArchmagesStaff` tier 4 at +3, the ladles are gone, and gold is -3000. Equip it → gearScore uses tier 4. The Tavern queue refuses T1-T3 regions with `Admission` on.
7. **Cursed gear:** only after the C01 catalogue lands (e.g. `GDE.Equipment.0061`). `G:Fire(P, "GDE.Equipment.0061")`. The first `RequestEquip` gives the "is cursed: -8 max mana…" Notify and leaves it unequipped. The second request equips it → `MaxMana` is -8. `RequestPurify(uid)` at the Tavern (after unequip) → `cleansed`, gold -400, 3 Essence + 3 Bone taken, and `MaxMana` is back to normal after re-equip.
Afterwards remove the Workspace attributes.
