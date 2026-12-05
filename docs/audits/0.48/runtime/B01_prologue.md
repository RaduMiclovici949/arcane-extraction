# B01 Protected opening (WP01, PROLOGUE.md bench): Studio run 2026-12-05

Setup: Studio Edit, Workspace `FeatureProfile = "Gameplay"`, Tavern, fresh mock profile, Rojo-synced `integration/update-0.48`. Driven through the real remotes (`RequestCast`, `RequestPrologue`, `RequestEquip`, `RequestChoosePath`) and `DebugPromptTrigger` (real prompt handlers + distance checks); screenshots taken.

| Step | Result |
|---|---|
| Boot | `[Server] Ready (94 services)`, no errors (server or client) through the whole run |
| Arrival | Forecourt per player; wand + spells equipped; hint "Aim at the pennant. Cast."; Skip; no tutorial / Path panel |
| Sentry | 3 casts (one 2.5 studs off-centre) + a sweep -> stage Recess |
| Recess | Search -> Inspect card (name, keepsake line, story, 20 g estimate, Take / Close); Take -> Carry; 2nd Take ignored |
| Arch | Leaving after 3 s cancelled (stage stayed Carry); full 8 s channel banked; moved to the Tavern counter; welcome toast + Keep card |
| Stash | exactly one `H.I1` with `o = "intro"` |
| Ward (ED-07) | lesson grants bound `Spell_ArcaneWard`; equipped + cast -> step Ward -> Path |
| Path (ED-07) | `RequestChoosePath(recommended)` -> `PathChosen`; 0.47 tutorial continues (Sprint) |
| Wand trial (ED-06) | readout "Oak Wand 22, Oak Wand +1 22 (x1.00 vs x1.02)": real server damage; the 2 % gap rounds away (0.65 tuning note) |
| Denial | `RequestPrologue("Keepsake")` after banking: refused |
| Replay (ED-08) | full forecourt replay; stash still one bell; gold and XP unchanged |

**Defects found and fixed (re-run green):**
1. PX01-01 / PX05-58: the loading screen waited for a "Continue" click after loading. It now closes by itself during the protected opening (`src/first/LoadingScreen.client.luau`); returning players keep Skip / Continue.
2. ED-0.48-07 order: the 0.47 Path chooser opened at arrival over the Keep card and the Ward card. It now waits while the Ward step is up (`IdentityController`).
3. PX08-53: the prologue banner became an empty box once Holt's line faded with no hint. It now shows the stage goal (`PrologueController`).

Not covered here: touch (Device Simulator) and reduced-effects passes (see B12 Access), Release flag-off pass (covered by `tests/Release047H` + the full suite).
