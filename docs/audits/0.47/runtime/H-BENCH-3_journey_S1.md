# H-BENCH-3: acceptance journey S1 `SP04.Fire.T1` (Hollowmere, legal Ghost PvE), Studio run

**Run:** 2026-12-04, Studio, mock profiles only.
**Tree:** `integration/update-0.47` at `def884f`.
**Checklist row:** `H/ACCEPTANCE.md` S1.
**Setup:** `FeatureProfile = Gameplay`; no `StudioStartingLevel`. Calls go through the real remotes; Waygate prompts are fired through `DebugPromptTrigger`.

## Tavern leg (fresh mock save)

| Step | Observed |
|---|---|
| Buy `Spell_EmberSpray`, `Spell_CinderGuard` (`RequestBuy`) | "Bought Ember Spray Tome for 150 gold. It's in your stash." (same for Cinder Guard). Gold 50000 → 49700. |
| Starting build | The kit has two slots: `Spell_Fireball`, `Spell_FrostBolt` (bound). |
| `RequestStudyTome(EmberSpray uid)` | "You studied the tome and learned Ember Spray for good!"; the tome was consumed; `SpellbookSnapshot.learned` = 1; `offers` = EmberSpray at the known-spell price **25**. |
| `RequestEquip(CinderGuard tome, "Spell", 2)` | `Loadout = Fireball,CinderGuard`. |
| `RequestReplacementTome("EmberSpray")` while a copy is already held | "No replacement for that spell: learn it first, and you can't hold a copy." No charge. |
| Ember Spray tome in slot 2 | `Loadout = Fireball,EmberSpray`. The Tavern leg took about 49 s. |

**Observation for the founder:** the Tavern shop (`RequestBuy("Spell_EmberSpray")`) still sells a spell the player has **already learned**, at the full tier price (150). The 25-gold replacement exists only through `RequestReplacementTome` (Spellbook). Nothing is broken: both are lawful, and one copy is held at a time. But a player can overpay by 125 gold if they use the shop instead of the Spellbook. This is recorded as a UX row, not a defect.

## Hollowmere leg (Map1)

A Studio map session starts a fresh mock save, so the Tavern build was carried over with `DebugSetLoadout(player, {"Fireball","EmberSpray"})`.

| Step | Observed |
|---|---|
| PvE target near the journey site `GDE.Site.H.D06.2` | Soot Wisp (`GDE.Enemy.04`), 18 studs from the site anchor. |
| `RequestCast(1, …)` Fireball ×3, then `RequestCast(2, …)` Ember Spray | Wisp HP 95 → 40 (Fireball) → 1.8 (Ember Spray), then a final Fireball killed it. The player stayed a **Ghost** (lawful hunting). "Achievement: First Hunt!" |
| Extract at Town Hall Arch `H.G2` (8 s channel) | "Achievement: First Escape!", "5 new item(s) in your Grimoire!", and the Flood Bell keepsake (H01). It took **26 s** from the first cast to extraction. |
| Death run | After the Studio auto-restart, the character was killed (`Health = 0`). After the next restart, the bound starter kit (Pouch, Apprentice Robe, Fireball, Frost Bolt) is equipped again. The run-result notice was not captured, so this bench does not separate "lost and re-claimed" from "kept". The bound-kit-lost-on-death rule stays on its 0.46 baseline tests. |

**Console:** clean apart from Studio's own entries.

**Not run here:** the Device Simulator leg (touch Cast hold, Swap). It stays with the mobile row OB-H-15 / OB-H-159.

## Result
S1 (`SP04.Fire.T1`, fresh account, no premium: buy → learn → build → lawful PvE cast → 8 s extraction in 26 s; gold spent 300 + 150) is RUNTIME_VERIFIED for the Tavern acquisition, learning and build steps, and for the Map cast-and-extract steps. The death / reclaim leg and the mobile leg stay PARTIAL. Under OB-H-100, the other six journeys (S2–S7) remain PARTIAL.

**Studio afterwards:** only `Feature_ExtraStorage` is left set.
