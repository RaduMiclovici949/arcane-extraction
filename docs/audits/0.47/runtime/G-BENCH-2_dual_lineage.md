# G-BENCH-2: dual lineage (save v32), Studio run

**Run:** 2026-12-04, Studio, mock profiles only.
**Tree:** `integration/update-0.47` at `3aae15b`. Studio scripts match `src/` (599 files, `total=887509805`, both sides).
**Script:** `G/IDENTITY.md` §9.7.

**Setup:**
- Flags: `Feature_Identities`, `Feature_Identity047`, `Feature_DualLineage047`, `Feature_Monetization` (for the MOCK purchase hook only), `Feature_Ascension`.
- Place: Tavern, then Map1 for step 3, then the Tavern again with the flag off for step 8.

**Archive:** filled through mock `LineageRoll` purchases (`ServerStorage.DebugMockPurchase`) and the real `RequestLineageRoll(true)` / `RequestArchiveResolve` remotes. Studio has no hook that sets an Ascension rank, and reaching rank V for real takes five full ascensions. So eligibility was proved through the mock early-access path, and the rank V path rests on `tests/Dual047G`.

## Results

| Step | What was done | Observed | Result |
|---|---|---|---|
| 1 | Rank 0, no early access, `RequestSetSecondary(1)` on archive entry Aetherborn | Notify "A secondary lineage needs Ascension rank 5 or early access."; candidates show `problem = rank` | PASS |
| 1b | Slot 3 = pending Thunderkin | "Thunderkin is your pending archive claim: choose what happens to it first." | PASS |
| 1c | `RequestSetSecondary(0/0)` and `RequestSetSecondary("1")` | silently dropped: no Notify, no change | PASS |
| 1d | Empty archive, `RequestSetSecondary(1)` | "That isn't a saved lineage of your Essence Archive." The archive is checked before rank, so this message is expected. | PASS |
| 6 | `DebugMockPurchase(player, "DualEarlyAccess", ...)`: first purchase, a second receipt id, then a replay of the first | `Granted` / `Rejected` (cap 1) / `Rejected` (no double grant). The snapshot shows `earlyAccess = true, eligible = true` at rank 0. | PASS |
| 2 | Primary Ashborn (Fire); set slot 2 = Tempest Elf (Storm, Epic: element 0.09, groundSpeed 0.04) | Notify "Tempest Elf is now your secondary lineage (50% of its bonuses)."; preview `stormDamage 0 + 0.045`, `groundSpeed 0 + 0.02`; primary `burnResist 0.05`, `fireDamage 0.03` unchanged; `powerFactor 1.0558` | PASS |
| 2b | Real `RequestStatSheet` (built by the live GearService) | rows `burnResist +5%`, `fireDamage +3%`, `groundSpeed +2%`, `stormDamage +4.5%`: the secondary applied at exactly ×0.5, the primary untouched | PASS |
| 5 | `RequestSetSecondary(0)` | "Tempest Elf is no longer your secondary lineage."; `secondary = nil`, `powerFactor = 1` | PASS |
| 4 | Set Tempest Elf again, then `RequestIdentitySwitch({ lineage = 2 })` (the gold switch) to Tempest Elf itself | "Your secondary lineage Tempest Elf was cleared: it is now your active lineage. Choose another in the Identity tab." Then "Identity switched." `secondary = nil`; no other lineage was picked | PASS |
| 2c | Primary is now Tempest Elf (Storm); archive slot 1 = Windborn (Storm) | "Windborn shares your active lineage's family: a secondary must come from another family."; candidate `problem = family` | PASS |
| 2d | Set slot 2 = Ashborn (Fire, values 0.05 / 0.03) | "Ashborn is now your secondary lineage (50% ...)"; preview `burnResist 0 + 0.025`, `fireDamage 0 + 0.015`; primary `stormDamage 0.09`, `groundSpeed 0.04` unchanged; `powerFactor 1.0283` | PASS |
| 3 | Map1 (`PlaceKind = Map`), `RequestSetSecondary(1)` then `(0)` | both: "Choose your secondary lineage in the Tavern or at home, not during a run or while travelling." | PASS |
| 7 | Admission power | No live route exposes `ExpeditionService:AdmissionMember`. The snapshot `powerFactor` (`EffectivePower.dualFactor`) rose to 1.0558 / 1.0283 with a secondary and returned to 1 after Clear. The admission sum itself is pinned by `tests/Dual047G`. | PARTIAL (factor observed live; admission via Lune) |
| 8 | `Feature_DualLineage047 = false`, Tavern | `IdentitySnapshot.dual = nil`; `RequestSetSecondary(1)` produces no Notify and no handler runs | PASS |

**Not run in Studio:**
- The rank V free unlock. Studio has no rank hook; it is covered by `Dual047G`.
- The flag-off "saved `Identity.Secondary` kept". Mock saves don't persist between sessions; it is covered by `Dual047G` and `SaveData`.

**Console:** the server booted clean ("Ready (77 services)"). Three entries are outside the game's code:
- the expected Studio DataStore warning;
- the Assistant plugin version notice;
- `ContentId rbxassetid://203785492 ... Asset type does not match`. No instance in the place and no line in any worktree's `src/` references this asset, so it comes from the Studio plugin.

**Rows:**
- OB-G-64 (`Identity.Secondary`, server-authoritative set / clear / re-check) and OB-G-66 (mock early access): RUNTIME_VERIFIED.
- OB-G-65 (the gear-score dual term): the factor is observed live; the admission sum stays IMPLEMENTED with its Lune evidence.

**Studio afterwards:** only `Feature_ExtraStorage` is left set.
