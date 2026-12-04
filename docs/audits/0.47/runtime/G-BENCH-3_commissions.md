# G-BENCH-3: profession orders (OB-F-51) and the chip salvage desk rule (FA-0.47-15), Studio run

**Run:** 2026-12-04, Studio, mock profiles only.
**Tree:** `integration/update-0.47` after `0693d98`, plus the new Studio-only hook `ServerStorage.DebugProfessionXp:Fire(player, trackKey, xp)` (ProfessionService, created only under `IsStudio()`). The hook is needed because rank 3 needs 240 xp, which takes days of capped gathering.

**Script:** `F/PROFESSIONS.md` §"G commissions".

**Setup:**
- Flags: `Feature_Professions047`, `Feature_Gathering047`, `Feature_AuthoredWorld`, `Feature_Exploration047`, `FeatureProfile = Gameplay`.
- Place: `PlaceKind = Map`, `MapId = Map1`. Booted with "Ready (126 services)".

## Results

| Step | Driven | Observed | Result |
|---|---|---|---|
| Samples | `RequestCrimeConsent("theft")`, then the real Gather prompts of `GDE.Gather.H.D01.1..4` (`DebugPromptTrigger`) | 4 Fine samples carried (`GDE.Material.0038/0078/0118/0158`); "You are RED (gathered at a commission site)" | PASS |
| 1.3 | Herbalism xp 80 (rank 1) at `ServiceDesk GDE.Site.H.D01.2`, `RequestProfessionOrder("Prof047.Herbalism.Service")` | "Herbarium order needs Herbalism rank 3."; 4 samples still carried; gold unchanged | PASS |
| 1.4 | xp 240 (rank 3), fired again | "Herbarium order fulfilled: +90 gold."; gold 50000 → 50090; `Rep_RegionH` = 1; 3 samples taken (1 left); snapshot `orders["Prof047.Herbalism.Service"] = true` | PASS |
| 1.5 | Fired once more | "Herbarium order is done for today. Come back tomorrow."; nothing taken or paid | PASS |
| 2 | xp 600 (rank 4), `Prof047.Herbalism.Commission` carrying only tier 1 Fine samples | "Specialist harvest: bring the proof in your bag (1 needed)."; nothing taken or paid | PASS (refusal) |
| 3 | 40+ studs from any desk: a Runecrafting service and the salvage order; also `RequestProfessionOrder(0/0)` | "Walk up to the desk first." twice; the NaN is silently dropped | PASS |
| 5 (desk rule) | `Prof047.Salvage.HorizonLock` at the **H.D01** desk | "Only the Horizon Lock service desk (A.D08) takes lock salvage." | PASS |

**Console:** clean apart from Studio's own entries (DataStore notice, Assistant plugin notice, the plugin asset warning `203785492`).

## Not run (founder-deferred, FA-0.47-17)
- **Rank 4 payout:** a tier 3+ Pristine sample only exists in regions M and A.
- **The Resonator Chip quest grant (OB-F-50) and the salvage payout at A.D08 (OB-G-69):** they need the region A `A.D08` sites.

**Correction (2026-12-05):** an earlier version of this record said these could not run because only Hollowmere has a Studio layout. That was wrong. Regions S, M and A have no hand-written layout file, but `MapBuilderService` generates them from the catalogue (`Util/AuthoredWorld`) when the Gameplay profile is on (Studio check 2026-12-05: about 20 grey-box districts each, 392-422 containers, 7 gates, 21-25 live enemies, 4 boss arenas). These steps were runnable but not run; the founder deferred them (FA-0.47-17). They are **not passed**; they stay on their Lune evidence (`tests/Commissions047G`, 17 tests) and are carried to the 0.5 runtime test pass.

## Rows
- OB-F-51: RUNTIME_VERIFIED for the rank 3 service flow (gate, proof take, pay, standing, daily cycle, desk reach) and for the rank 4 refusal. The rank 4 payout stays on Lune.
- OB-F-50 and OB-G-69: IMPLEMENTED (Lune). The wrong-desk refusal is observed live.

**Studio afterwards:** only `Feature_ExtraStorage` is left set.
