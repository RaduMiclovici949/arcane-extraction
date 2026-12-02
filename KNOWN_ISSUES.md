# Known issues

- **B1, founder/test owner:** BLOCKED. Published-place mapping is empty in main and no verified isolated persistence or cross-place travel result was available.
- **B2, founder/test owner:** NOT RUN here. No verified 2–3 client evidence was available. See [0.25 runtime procedures](docs/UPDATE_0.25.md#founder-instructions-the-remaining-release-tests-b1-b2).
- **G0:** waived by the founder for 0.3. The historical Hollowmere crosswalk is resolved in 0.45: 58 aliases bound to existing containers (`Config/IdCrosswalk` v3), saved ids kept.
- **A01–A24:** resolved. The register is `APPROVED_DEFAULTS_A01_A24.md` in the 0.3 v1.1 zip (`95defb8e…`); v1.0 (`edc97d93…`) lacked it.
- **KI-045-01 Ghost timer (design vs built):** approved rule "No neutral timer" (GC §B); the build forces Red after 180 s (`Config/Maps.GhostTimeLimit`). Not changed in 0.45 (stabilization); needs a founder-scheduled gameplay change.
- **KI-045-02 Selling as a Ghost:** built `MerchantService` turns a seller Red; no approved source calls selling a crime. Open founder question (`docs/DESIGN.md` §0 conflict 1).
- **KI-045-03 Voice channels:** built on the Roblox audio API behind `VoiceChannels` (off). Whether Roblox applies age-group / communication rules to custom wiring is undocumented; needs real voice-eligible accounts (0.6).
- **KI-045-05 Escort stalling:** authored escort events (EV2/EV9/EV13) share one "moving" flag; one player can start the cart and walk away, stalling it for everyone. Design question (who may drive an escort).
- **KI-045-06 Risk-free event rewards:** authored world-event rewards go to the stash, so a Ghost with one legal contribution gets a regional item without extraction risk (server hopping multiplies it). Confirm against F03 / DESIGN before enabling `AuthoredWorld` publicly.
- **KI-045-07 Boss respawn time:** `Config/Encounters.PermanentRespawnSeconds = 1800` is a [DEFAULT] added in 0.45 (D8); founder to confirm the value.
- **KI-045-04 Multi-client:** squad / Watch channel membership, trade between two players and 2–20 player runs are unit-tested only; real multi-client runs are 0.6 (B2).
- **Tuning, design and runtime owners:** Eclipse cadence and travel margin, additional reroll price, balance defaults and 0.5 golden samples require their relevant validation or approval.
- See [tool verification](docs/coordination/TOOLS.md) for local check availability and tool limitations.
