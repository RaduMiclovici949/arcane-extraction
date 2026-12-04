# 0.47 Chapter F: recipes (lane F-recipes)

> **Founder FA-0.47-11 (lane F-correction):** house ownership unlocks crafting. Every 0.47 recipe (bible recipes, inscriptions, boss forges, masterwork upgrades) runs only at the player's own home Workshop / Cauldron at its facility tier; the public stations and their `access` / `publicStation(s)` fields are removed. §5 and Studio step 1 are corrected; design note `F/HOUSE_UNLOCK.md`.

Branch `feature/0.47F-recipes` (base `909c52f`). Status levels follow FA-0.47-03. Everything here is **IMPLEMENTED** (code + Lune tests). Nothing is RUNTIME_VERIFIED: Studio was not used in this lane, and the script in §8 is for the parent's runtime pass.

- Tests: `tests/Recipes047F.spec.luau`.
- Generator: `tools/audit/recipes047f.py`, run as `--bible <bible root> --runtime <items.json from lune run tools/audit/items047>`. It writes these files, which must never be edited by hand:
  - `src/shared/Config/Recipes047F.luau`
  - `src/shared/Config/QuestCrafts047.luau`
  - `tests/fixtures/Recipes047F.json`
  - `RECIPES.csv` (the per-recipe purpose audit, one row per id)
- **No save change.** Every gate reads existing fields:
  - `Research.Done`
  - `Study.Proven`
  - `Grimoire`
  - `Quests.Done`
  - `Spellbook.Learned`
  - `House` / `Property`
- **No feature flag.** Hub crafting is not live-expedition behaviour, and the recipes are plain config.
- **No new remote.** `RequestCraft` and `RequestCraftClaim` are unchanged.

## 1. What exists now (213 ids)

| Group | Count | Where | Notes |
|---|---|---|---|
| Canonical, bible audit rows (`legacy_reference`) | 24 | Config/Crafting (unchanged) | The test compares output, count, station, gold, workshop level and inputs to the bible row. No 0.47 field. A stash-full refusal still behaves as in 0.46. |
| Canonical extras (not in the bible) | 12 | Config/Crafting (unchanged) | Purposes below. |
| New bible recipes built | 169 | Config/Recipes047F, merged into `Crafting.Recipes` | 148 item recipes + 21 tome inscriptions (`SP.Recipe.<Spell>` makes `Spell_<Spell>`). |
| Bible recipes not built | 8 | `Recipes047F.Blocked` | Fishing baits (FA-0.47-09, OB-F-26). Never a template, never a substitute. |
| Boss forges | 28 | Config/Recipes047F (`forge` field) | The OB-F-04 exclusive sinks, see §4 ([DEFAULT]). |

The 213-id union is 24 + 169 + 8 + 12. Inside the 201 bible rows: 24 audit rows + 177 new rows (169 built + 8 blocked).

Purposes of the 12 extras. Each one stays because it has a distinct use:

| Recipe | Purpose |
|---|---|
| `StarforgedMeteor` | The 0.46 Meteor tome craft. Benchmark, unchanged. |
| `BookcaseBlueprint`, `OakTableBlueprint`, `PlanterBlueprint`, `TapestryBlueprint`, `FrostLanternBlueprint` | 0.46 furniture blueprints. They are the furniture unlock route. |
| `DriedHerbScrolls`, `GasketCharges`, `SealedMendPlate`, `ColdBoundDraughts`, `BrassLockpicks`, `AnchorWardStone` | 0.46 business-building recipes (DryingRack, GasketBench, ColdBinding, BrassBench). They make the same canonical items at a better rate, which is the reward for owning those buildings. |

## 2. Bible to runtime mapping

| Bible field | Runtime field | How it is used |
|---|---|---|
| `station` / `station_tier` | `where` / `tier` + `facilityTier` | `homeBlocked` refuses with `Recipes047.NeedsFacilityTier` when `Relocation.facilityTier(data)` (the higher of house tier and neighborhood tier) is below `facilityTier`. For a Workshop recipe of tier 3 or 4, `workshopLevel = 2` ([DEFAULT], the same level as the 0.46 Meteor). |
| `inputs` | `materials` + `valuables` | A legacy material (Cloth, Metal, Glass, Wood, Gem, Bone, Essence) is a `Materials` counter. A bible item is a `valuables` entry, taken from the stash by template (`takeFromStash`). |
| `gold_fee_candidate` | `gold` | The fee. An inscription uses its own fee pair instead (§3). |
| `duration_seconds` | not used | Job lengths are the approved M8.22 tiers: T1 instant, T2 60 s, T3 300 s, T4 900 s (`Crafting.TimedSeconds`, pinned by `tests/Housing046`). The bible durations conflict with them. |
| `public_station_id` | none (overridden by FA-0.47-11) | Recorded only in `tests/fixtures/Recipes047F.json`, `RECIPES.csv` and the F catalogue audit. See §5. |
| `research_id` | `research` | 31 built recipes need a research. The other 5 of the bible's 36 are fishing baits. |
| `region_tier` | `regionTier` | |
| `boss_id` / `quest_id` | `boss` / `quest` | The 12 bible boss recipes. The quest is the chronicle `GDE.Quest.Region.A.2`. |
| inscription columns | `inscription = { spell, starter, firstGold, knownGold }` | |

### Settlement

All settlement goes through `CraftingService` and `InventoryService`:

- **Instant craft:** one `Transact` debits gold, materials and stash items and grants the output with a fresh server UID. If any part fails, nothing changes and no output is made.
- **Timed job:** the craft is paid when the job starts. The claim grants the output once, and a repeat claim finds no job.
- **Overflow (0.47 recipes only, `overflow = true`):** if the stash is full when the output is granted, the debit still commits in that same transaction and every output goes to `InventoryService:Deliver`, so the stash or the Recovery inbox receives it. A paid output is never lost and never made twice.
- **Canonical recipes:** they keep the 0.46 "stash full" refusal.

## 3. Gates (`src/shared/Util/RecipeGates.luau`, pure)

`CraftingService:Gate` builds the facts from the save and checks the gates in this order. The first gate that fails is the refusal:

1. **Research.** The recipe is known only when its `research` id is in `Research.Done`. Until then it is refused, and the crafting window names the research. The 36 bible research ids come from Research_100. Their runtime definitions belong to the research lane (Config/Research is not edited here). Once that lane merges, the test also requires each id to resolve.
2. **Region tier.** `Study.Proven` must be at least `SchoolStudy.proofTier(regionTier)`. Tier 1 is open to everyone. [DEFAULT] This reuses the school-study extraction proof.
3. **Boss.** Grimoire `Enemy:<boss>` must be Catalogued. That state is the verified boss defeat that ProgressionService records. [DEFAULT]
4. **Quest.** `Quests.Done[quest]`.
5. **Inscription, first learning** (the spell is not in Spellbook / research). It needs all three of these, which are the same rules as public school study, so it is never a free spell bypass:
   - the school's starter spell;
   - `SchoolStudy.lessonLevel(tier)`;
   - the extraction proof for that tier.

   **Fees:**
   - A first learning pays `firstGold` (bible `first_learning_fee`).
   - A spell you already know pays `knownGold` (the known-replacement fee) and skips the first-learning gates.

   The output is an ordinary risked tome. Learning the spell is still the canonical study of that tome.

   No sale arbitrage: `knownGold` is at least the tome's merchant price (`goldValue x MerchantSpellShare`), and a test checks this.

## 4. Boss materials (OB-F-04 / OB-F-07, FA-0.47-06)

There are 32 boss materials: a Core Fragment and a Plate for each of the 16 bosses.

- **The 4 A-boss Core Fragments** feed the 12 bible boss recipes (`GDE.Recipe.068` to `112`).
  - They are home-only, with the boss and chronicle gates.
  - They also feed the four C02 masterwork projects. Config/GearProjects now matches each project to its bible recipe:

    | Project | Output | Recipe |
    |---|---|---|
    | 01 | `GDE.Equipment.0051` | `GDE.Recipe.068` |
    | 02 | `GDE.Equipment.0055` | `GDE.Recipe.072` |
    | 04 | `GDE.Equipment.0063` | `GDE.Recipe.080` |
    | 05 | `GDE.Equipment.0067` | `GDE.Recipe.084` |

    Every project has the chronicle `GDE.Quest.Region.A.2`. ConfigCheck accepts a 0.47 quest id.
- **The other 28** have no bible recipe:
  - the H, S and M Cores and Plates (24);
  - the 4 A Plates.

  Each of these gets exactly one exclusive **boss forge**, `BossForge_<boss>_<Focus|Wardcoat>` ([DEFAULT]):
  - **Inputs:** 3 of the material, taken from the stash by template, never from Materials. The legacy materials are:
    - Core: Wood 4×tier and Essence 2×tier.
    - Plate: Cloth 3×tier, Bone 2×tier and Essence 2×tier.
  - **Fee:** the Witness attunement gold (150, 450, 1200 or 3000 by tier).
  - **Output:** that boss's own signature piece of the same tier. A Core makes the Focus wand; a Plate makes the Wardcoat armor.
  - **Gates and access:** boss Catalogued gate, home Workshop only.
- **Exclusivity:** each boss material is consumed only by recipes of its own boss, at the home Workshop.

## 5. Home access (founder FA-0.47-11; supersedes FA-0.47-10 public access)

- **Home only.** Every 0.47 recipe has `where = Workshop / Cauldron` and is made only at the player's own facility of that kind (`CraftingService` `homeBlocked`: the building, its level, and `Relocation.facilityTier` ≥ `facilityTier`, M8.17). The Cauldron Hut needs a Townhouse (house tier 2), so every Cauldron recipe does too.
- **Removed.** The FA-0.47-10 public route (82 tier ≤ 2 recipes tagged `access = "public"` and offered at the 8 public workshops / cauldrons, the `Crafting.Jobs.PublicStation` slot) was removed by FA-0.47-11. The bible `public_station_id` is recorded as overridden.
- **Unchanged.** The Tavern workbench (legacy recipes, M8.22 basic instant crafting), the School Archive, the Community Hall regional benches (0.46 CAT.nb.5; they serve no 0.47 recipe), expedition nodes, sinks, site benches and quest crafts (§6).
- **No pre-house dependency.** No quest, contract, quest giver, tutorial, onboarding step or admission rule needs a 0.47 recipe output (`tests/HouseUnlock047F`). The 21 quest crafts are made at their own quest anchors (§6).

## 6. Quest crafts (Quest_Craft_21)

`Config/QuestCrafts047` maps the 21 contracts onto their existing authored quests. For each contract it holds:

- the quest id;
- the `recipeBinding`;
- the quest-supplied input label;
- the exact count and the anchors.

The test checks all of these against `content/0.4.2/catalog/quests.json`. `AuthoredFieldQuests` reads the input labels from this config instead of its former inline table.

A craft happens at the quest's anchors, which are public work bays, so no property is needed. `CraftingService:FinishFieldRecipe` turns the matching custody packet into one quest output per requirement, held in the quest instance's custody. The output is:

- quest-bound;
- never an inventory item and never saleable;
- denied for a packet of the wrong quest or the wrong input;
- made once: a repeat makes no second output.

## 7. Liveness and open seams

- **Live recipes.** A recipe is live when every input has a live source (a fixed point that also counts live recipe outputs). 118 of the 197 built recipes are live: 90 bible recipes and all 28 forges.
- **Live outputs.** `Recipes047F.LiveOutputs` clears `sourcePending` on 119 outputs, and these become Grimoire entries:
  - Arcana: v11, size 381
  - Artifacts: v12, size 655
  - Armory: v7, size 372
- **Waiting recipes.** 79 recipes wait for an input: the OB-F-22 gather nodes, the OB-F-24 special sources, and 17 more Gather / Commission sources. These are listed in **OB-F-32** (owner F-professions). Their outputs stay `sourcePending`; no generic input is substituted.
- **OB-F-05.** `GDE.Utility.0015` and `0016` lost their MaterialSink stand-ins. `0014` and `0017` keep theirs as tracked temporary stand-ins (**OB-F-33**) until Cryostatic Salt and Canal Pearl Silt are live.
- **Bone.** Legacy Bone has a live sink: the 16 boss Wardcoat forges. The bible's own Bone recipes are accounted for: `029` and `051` are baits (blocked), and `141` is a furniture recipe that waits on OB-F-22.
- **E catalogue audit re-run** (`tools/audit/e047_catalogue.py`). It now counts a live recipe as a field-kit source and a boss forge as a boss-material consumer:
  - the 28 boss materials move to INTEGRATED;
  - the 12 waiting field-kit items map to OB-F-32;
  - findings drop from 106 to 32.

  `GDE.Utility.0015`'s special-loot path is now `Recipe` (`GDE.Recipe.004`) instead of the removed Tavern offer.
- **[DEFAULT] list:**
  - workshop level 2 for tier 3 and 4 Workshop recipes;
  - facility tier = station tier;
  - the region-proof rule and the boss-Catalogued rule;
  - inscription lesson level and proof reused from SchoolStudy;
  - boss forge inputs, fee and output;
  - ~~basic recipes offered in all four hubs~~ (removed with the public stations, FA-0.47-11);
  - M8.22 durations kept instead of the bible durations.

## 8. Studio script (not run; for the parent's runtime pass)

**Setup:**

- Edit mode: set Workspace `PlaceKind = "Neighborhood"`, `StudioStartingLevel = 60`, and `StudioStartingGold` large enough (Data config), then Play.
- Use a mock profile only.
- Grant items with a Server `execute_luau`: `ServerStorage.DebugGrantItem:Fire(player, templateId, count)`.
- Fire the remotes from a Client `execute_luau`: `RequestCraft` / `RequestCraftClaim` in `ReplicatedStorage.Remotes`.

**Steps:**

1. **Home only (FA-0.47-11).** Grant `GDE.Material.0138` ×2.
   - With no house: `RequestCraft:FireServer("GDE.Recipe.005")`. Expect the refusal "Needs a Cauldron Hut at your house." and nothing taken.
   - With a Townhouse and a Cauldron Hut: the same request gives Aldermark Clarity Tea (`GDE.Utility.0016`), Glass −1, gold −4.
2. **OB-F-05.** The Tavern vendor no longer lists `GDE.Utility.0015` or `0016`.
3. **Tome inscription.** Grant `GDE.Material.0127` ×2 and `GDE.Material.0110` ×2, then `RequestCraft:FireServer("SP.Recipe.Coalbrand")`:
   - With Fireball known, at level 10 or higher, and `Study.Proven` of 2 or more: expect a Workshop job and gold −700 (first learning).
   - Fast-forward with Workspace `DebugTimeOffset = 61`, then `RequestCraftClaim:FireServer("Workshop")`. Expect `Spell_Coalbrand` in the stash.
   - Without Fireball: expect the `Recipes047.NeedsStarter` refusal and no change.
4. **Boss forge.** Set Grimoire `Enemy:H.B1 = true` on the mock save (or defeat the Weir Bell boss) and grant `GDE.Boss.0003` ×3. Then `RequestCraft:FireServer("BossForge_WeirBell_Focus")`.
   - Expect `GDE.Boss.0001` in the stash, the 3 Plates gone, Wood −4, Essence −2, gold −150.
   - Without the Grimoire entry: expect the `Recipes047.NeedsBoss` refusal.
5. **Quest craft.** Map place (`PlaceKind = "Map"`, `MapId = "Map1"`):
   - accept `SIDE.007`;
   - collect its chapel wax at the material anchor;
   - trigger the goal anchors `H.D07.goal.SIDE.007.1` to `.3` (`ServerStorage.DebugPromptTrigger` when Studio does not render).

   Expect three custody outputs, none in the stash or bag, and the quest completes. A second trigger at the same anchor makes nothing.
6. **Overflow.** Fill the stash to capacity, start any tier 2 job, fast-forward and claim. Expect the output in the Recovery inbox.
