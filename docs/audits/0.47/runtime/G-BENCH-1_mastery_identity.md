# G-BENCH-1 (part 1): mastery and identity (Studio, 2026-12-04)

A Studio playtest of `integration/update-0.47` at `ed0c6d8` (G collections, endgame, mastery, identity and the FA-0.47-13 remediation merged), served by Rojo:
- mock profiles only;
- every action fired through the real client remotes;
- prompts driven through `ServerStorage.DebugPromptTrigger` (the real handler and its distance check);
- mastery state set with the Studio-only `ServerStorage.DebugMastery`.

This bench extended `DebugMastery` (Studio and mock only) with an optional sixth argument: an amount of Watch reputation added through `ProgressExtrasService:AddReputation`. That lets the Watch-choice gate be checked without a police run.

## Tavern: mastery gates (`Feature_SpellMastery047`, `Feature_ProgressExtras`)
1. With Fireball at 7600 XP but no trial: `RequestMasteryChoice("Fireball", "GDE.Mastery.Fireball.B")` gives "Complete this spell's mastery trial first.", with `MasteryEquip = ""`.
2. After the trial: "Fireball: Far Ember equipped." and `MasteryEquip = GDE.Mastery.Fireball.B`.
3. `("Fireball", "")` gives "Fireball: back to the base spell." and `MasteryEquip = ""`.
4. **Watch Bind.A (OB-G-16):**
   - with `Rep_Watch = 0`: "Watch mastery choices are for those who have served the Watch, and work only on Watch duty.", nothing equipped;
   - after 10 Watch reputation: "Bind: Patient Bind equipped.", `MasteryEquip = GDE.Mastery.Bind.A`.

## Tavern: identity (`Feature_Identities`, `Feature_Identity047`, `Feature_Ascension`, level 100 mock)
1. **Snapshot:** `IdentitySnapshot` carries `evolution` and 12 `journeys`. The evolution preview reads Windborn → Skykin (Uncommon), needs rank 1, with stat deltas `stormDamage 0.03 → 0.05` (cap 0.5) and `groundSpeed 0.01 → 0.02` (cap 0.15).
2. **Evolve at rank 0:** "Skykin needs Ascension rank 1.", nothing changes.
3. **Ascension (G01 benchmark):**
   - The Preview lists keep (Identity, Grimoire, Unlocks, Cosmetics, Quests, Contracts, Stats, Receipts, Settlements, Sigils, brooms, chests, shards, Professions) and lose (level, gold, items, house).
   - `Confirm` with a forged token: no notice, no change.
   - `Confirm` with the real token: "+10 Aether Shards (Ascension rank 1).", "+1 lineage ticket (Ascension rank 1).", "You ascended to rank 1." Level is 1, shards 10, tickets 1. Each reward was paid once.
4. **Evolution:**
   - A target that is not the previewed one (`Galeborn`): "Your evolution preview changed. Review it again before you confirm." Nothing changed.
   - Confirming Skykin: "Your lineage evolved: Skykin (Uncommon) is now active. Windborn stays in your Essence Archive." The `Lineage` attribute is now Skykin, and the archive holds `Windborn`.
   - Re-confirming the old preview: refused. The next form (Galeborn) gives "Galeborn needs Ascension rank 2.".
   - Note: a confirm sent within 1 s of a previous identity request is dropped by the remote's rate limit, without a notice (the 0.46 RateLimit pattern).

## Map (`Map1`): mastery
- Booted with 122 services and no errors.
- **No in-run respec:** `RequestMasteryChoice("Fireball", "")` gives "Choose mastery at the Tavern or your home, never during an expedition."
- **Meaningful XP:**
  - A Ghost cannot cast at all (`CastRejected "Ghost"`, DESIGN §3). The bench turned Red through a real "Break in" prompt.
  - A Fireball into the sky gave Fireball XP 0 → 0.
  - A Fireball at a Swamp Toad gave 0 → 10.
- **Bench observation:** a Red player standing in the swamp is attacked by the Swamp Witch / toads and dies within seconds. That is the hostile-zone behaviour, not a defect. As a Ghost at the same spot, nothing happened (100 HP for 6 s).

## Part 2: map mastery behaviour (Studio, same day, `65dc89a`)
This part added the Studio-only bench hook `DebugNoDeath`: a Player attribute read by a death preventer that CombatService registers only when `RunService:IsStudio()`. It keeps a Red bench player alive in hostile zones. It is not set during Phoenix Rebirth checks, because it is first in the preventer list.

How the player turned Red: crime consent through `RequestCrimeConsent`, then a real "Break in" prompt through `DebugPromptTrigger`.

- **Step 4, Fireball Ember Wake (`GDE.Mastery.Fireball.A`):**
  - A hit on a Giant Rat (30 → 8 HP) spawned exactly one `FireballPatch` (`SpellObjects`) at the hit.
  - A cast into the ground 12 studs ahead spawned no patch.
- **Step 7, Cinder Guard Flashpoint (`SP.Mastery.CinderGuard.A`, FA-0.47-13):** cast beside a Bandit. When its melee broke the guard, the cinder burst hit the Bandit for **10** (base 8, +25 %). Cinder Guard XP went 7600 → 7610 (a `shield` meaningful use).
  - The exact absorb (about 14) was not isolated, because several melee hits landed in the same tick; `MasteryAdapt047G` pins it.
- **Step 8, Eye of the Tempest Extended Reach (`SP.Mastery.EyeOfTheTempest.B`):**
  - Mana spent: 60 for the base spell, **69** with B (+15 %).
  - The push strength could not be read reliably from an AI-driven enemy's velocity (base 13.9 vs B 10.5 studs/s, noise). The 25 → 30 entry push is pinned by the handler test, not by this bench.
- **Steps 9 / 10** (Recall under threat with a real tome; police Bind on a Red player) were not run. A police Bind needs a second player (a multi-client run, gated: B2 / 0.6). The Recall needs a packed tome profile. Both stay covered by `MasteryAdapt047G` (fake-context handler tests) and `Mastery047G`, and are listed for the H integrated journeys.

## Still to run (G-BENCH-1 part 2, after the G-dual and G-seams merges)
- mastery: the region trial (step 5); Recall under threat (9); police Bind (10, multi-client);
- identity: the full archive and pending form, a journey paid once, the flag-off check;
- dual lineage (save v32);
- collections and endgame (their lane scripts in `G/COLLECTIONS.md` and `G/ENDGAME.md`).
