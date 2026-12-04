# A-BENCH-2: School Starter choice and public school study, Studio run (2026-12-03)

Build: `integration/update-0.47` (A3 commit). Tavern solo playtest, mock save, `StudioStartingLevel = 12`. All actions go through the real remotes (`RequestSchoolStarter`, `RequestStudy`). Setup used two Studio-only hooks, both limited to mock saves: `DebugStudyProof` (extraction proof tier 2) and `DebugGrantItem` (2x Enchanted Quill). The clock was advanced with `DebugTimeOffset`. All attributes were cleared afterwards.

| Step | Expected | Observed |
|---|---|---|
| Fresh profile loadout | 0.46 kit: Fireball, Frost Bolt | `Fireball,FrostBolt` |
| Choose Storm | Spark learned; bound kit Fireball exchanged in place for Spark; no extra tome or slot | loadout `Spark,FrostBolt`; message "You joined the Storm school! You know Spark…" |
| Choose again (Fire) | refused, nothing changes | "You have already chosen your school." |
| Archive catalogue | 82 Research spells, each with a reason | 82 entries; before proof: School 45 / Level 25 / Proof 12 |
| Proof tier 2, level 12 | T2 lessons of known schools open | 12 open (Fire, Frost, Storm T2) |
| Start Slipstream | 1500 gold (1200 × 1.25) and 2 quills taken; 3600 s (2400 × 1.5) | gold −1500; active 3600 s |
| Start a second study / collect early | refused | "already studying" / "isn't finished yet" |
| Collect after +3700 s | learned once; exactly one tome in the stash | learned; 1 `Spell_Slipstream`; second collect did nothing |
| Window | walk-up station, gates readable | screenshot: status line, school filters, Study buttons, "Needs level 35" |
| Console | no errors | clean (62 services) |

Fixes from this run: the message now uses the spell name ("Spark", not "Spark Tome"); the school buttons follow the config order.
