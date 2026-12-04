# H-BENCH-2: H02 social (community restoration, exhibition, cup refusals), Studio run (single client)

**Run:** 2026-12-04, Studio, mock profiles only.
**Tree:** `integration/update-0.47` at `fe225a3`, served by Rojo.
**Script:** `H/SOCIAL.md` §Studio script.
**Setup:**
- `FeatureProfile = Gameplay`.
- Steps were driven through the real remotes from a Client `execute_luau`, and the secret-step prompts through `DebugPromptTrigger` after `MoveGuardReset`.

## Community restoration `GDE.Community.H` (Map1)

Contributions are accepted secret-trail steps. Each one is an authored survey point keyed by its site (`ExplorationService:OnSurveyPoint`, G seams OB-G-43).

| Step | Driven | Observed | Result |
|---|---|---|---|
| 1 | `GDE.Secret.H.D01.2` step 1 (Examine) | "Hollowmere Public Restoration: your work counted (1/5). Progress 1/3." | PASS |
| 2 | step 2 (Search, at the Market Coin Repair Booth) | "... counted (2/5). Progress 2/3." | PASS |
| 3 | step 3 (Open), at the same site as step 2 | the secret is solved, but there is no community notice: the same site is not counted twice (distinct per site) | PASS |
| 4 | `GDE.Secret.H.D04.1` step 1 (a new site) | "... counted (3/5). Progress 3/3.", then "Hollowmere Public Restoration complete! +5 regional standing and a work reward."; `Rep_RegionH` 5 → 10; one work-pool item (`Val_Candlestick`) in the stash | PASS |
| 5 | `GDE.Secret.H.D04.1` step 2 (a 4th distinct site) | no community notice, `Rep_RegionH` stays 10, the stash is unchanged: closed, nothing paid twice | PASS |

Before step 4, `Rep_RegionH` was 5. That came from the earlier discovery reward, so the completion's +5 was measured from that baseline.

## Exhibition `GDE.Exhibit.Property` (Neighborhood)

| Step | Driven | Observed | Result |
|---|---|---|---|
| 1 | No house, `RequestExhibition("Open")` | "Buy a house before opening a gallery." | PASS |
| 2 | `RequestHouseUpgrade()`, `RequestVisitPrivacy("Friends")`, then Open | "You bought a Cottage!", then "Place at least one Trophy Gallery display first." | PASS |
| 3 | `DebugGrantItem("GDE.Boss.0005")`, `RequestPlaceDecor("GDE.Boss.0005","Interior",0,0,0)`, then Open | "Your gallery is listed for allowed visitors this session." | PASS |
| 4 | `RequestExhibition("List")` | `ExhibitionList { rows = {}, here = {}, listed = true }`: the owner's own row is left out | PASS |
| 5 | `RequestVisitPrivacy("Private")`, then Open | "Open your visits to Friends or Public before listing a gallery." | PASS |
| 6 | Owner's `listed` after Private | The owner's flag stays true for the session. Visibility is decided per viewer from the owner's **live** row (`VisibleRows` re-reads `RowOf`, now Private), so a Private gallery is shown to nobody. Multi-client viewing is not observable here. | NOTE (by design) |
| 7 | `RequestExhibition("Report", ownUserId, "spam")` | no effect, no error | PASS |

## Cups (single client)

`RequestTournament("GDE.Duel.Unknown", 1)`, `RequestTournament("GDE.Duel.Training", ownUserId)` and `RequestTournament(0/0, "x")` each produced nothing (no Notify, no error), as the script expects.

The real matches need two clients: normalization, titles once, and bracket refusal at bout time. They stay gated, as multi-client proof (OB-H-36).

**Console:** clean in all sessions apart from Studio's own entries (DataStore notice, Assistant plugin notice, plugin asset warning `203785492`).

## Rows
- **OB-H-34** (community restoration): RUNTIME_VERIFIED, single server. The cross-server MemoryStore total is still gated under OB-H-36.
- **OB-H-33** (exhibition): RUNTIME_VERIFIED for the owner side (gates, listing, privacy refusal). The viewer side needs multi-client (OB-H-36).
- **OB-H-30 / 31 / 32** (cups): IMPLEMENTED. Only the single-client refusals were observed live; the matches need multi-client.

**Studio afterwards:** only `Feature_ExtraStorage` is left set.
