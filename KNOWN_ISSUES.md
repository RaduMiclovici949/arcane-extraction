# Known issues

- **B1, founder/test owner:** BLOCKED. Published-place mapping is empty in main and no verified isolated persistence or cross-place travel result was available.
- **B2, founder/test owner:** NOT RUN here. No verified 2–3 client evidence was available. See [0.25 runtime procedures](docs/UPDATE_0.25.md#founder-instructions-the-remaining-release-tests-b1-b2).
- **G0:** waived by the founder for 0.3. The historical Hollowmere crosswalk is resolved in 0.45: 58 aliases bound to existing containers (`Config/IdCrosswalk` v3), saved ids kept.
- **A01–A24:** resolved. The register is `APPROVED_DEFAULTS_A01_A24.md` in the 0.3 v1.1 zip (`95defb8e…`); v1.0 (`edc97d93…`) lacked it.
- **KI-045-01 Ghost timer:** RESOLVED in 0.45 (founder F01): timer removed. Follow-up for 0.47: Ghost Lantern / Nightshade Cloak "ghost time" traits now do nothing and need new effects.
- **KI-045-02 Selling as a Ghost:** RESOLVED in 0.45 (founder F02): completed expedition sale turns a Ghost Red; ordinary valuables sell only in expedition maps.
- **KI-045-03 Voice channels:** built on the Roblox audio API behind `VoiceChannels` (off). Whether Roblox applies age-group / communication rules to custom wiring is undocumented; needs real voice-eligible accounts (0.6).
- **KI-045-05 Escort stalling:** RESOLVED in 0.45 (founder F05): `Util/EscortControl` gives one eligible participant control; released at once on disconnect / leaving the run / leaving the 60-stud area / ineligibility, and after 12 s away (`Config/Events.Escort`); a released cart holds position and passes to an eligible, ready player next to it. Two-player hand-over is unit-tested; real multiplayer runs are 0.6 (B2).
- **KI-045-06 Risk-free event rewards:** RESOLVED in 0.45 (founder F04): event and field-encounter items go into the bag of the run that earned them (lost on death, banked on extraction); a full bag keeps the claim pending (retried every minute); an ended run forfeits the item while quest evidence still settles once. Secret discoveries stay once-per-account Grimoire / Atlas awards (stash), since they can't be farmed.
- **KI-045-07 Boss respawn time:** RESOLVED in 0.45 (founder F03): 30 min, configurable per boss (`Config/Encounters.RespawnSecondsByBoss`, all 8 at 1800, provisional for 0.47 balance). Limitation: the timer is per server and in memory: a new server spawns its own boss (one reward per server spawn, receipts per instance), and a server restart resets it. Reconnecting to the same server does not.
- **KI-045-04 Multi-client:** squad / Watch channel membership, trade between two players and 2–20 player runs are unit-tested only; real multi-client runs are 0.6 (B2).
- **Tuning, design and runtime owners:** Eclipse cadence and travel margin, additional reroll price, balance defaults and 0.5 golden samples require their relevant validation or approval.
- See [tool verification](docs/coordination/TOOLS.md) for local check availability and tool limitations.
