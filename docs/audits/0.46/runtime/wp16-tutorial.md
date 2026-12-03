# WP16 staged tutorial (merged wp16/tutorial 8e14643): Studio runtime evidence

Studio Play, 2026-12-03, Rojo synced, mock profiles only. Calls went through the real remotes from Client `execute_luau`; prompts were fired with `DebugPromptTrigger` after `MoveGuardReset`. Workspace attributes were restored to `Feature_ExtraStorage=true` afterwards.

## Tavern (`Feature_Onboarding = true`)

| Step | How it was driven | Result |
|---|---|---|
| Panel | spawn | "Move · Tutorial 1/14 · Walk around with W A S D. Space jumps.", bottom centre above the hotbar (screenshot). No raw string keys in any visible label |
| Move | `Humanoid:MoveTo` 20 studs | Cast (client reports after 12 studs walked) |
| Cast | `RequestCast` | Sprint (server: cast accepted) |
| Sprint / Crouch | `RequestMoveMode` | Crouch, Dodge (server: `MoveMode`) |
| Dodge | `RequestDodge` | Mana |
| Mana | repeated casts to half mana | Attack |
| Attack | casts at the Tavern training dummy | **Gap found:** the Tavern had no training dummy, so the step could only time out to "Got it". Fixed: `Util/TrainingDummy` is shared by the Practice Yard and a new Tavern training corner. After the fix the dummy is highlighted, takes damage (100000 → 99975, "DPS: 8") and the step completes |
| Armor | unequip + re-equip the starter robe through `RequestUnequip` / `RequestEquip` | Expedition |
| Expedition (IP.6) | — | "Your first expedition 9/14 · Go to the glowing map board…"; `TutorialHighlight` on `Tavern.MapBoard` |

## Hollowmere (`PlaceKind = Map`, `FeatureProfile = "Gameplay"`)

A Studio map session starts a fresh mock profile, so steps 1–8 were repeated there.
- Attack was done on a Giant Rat as a Ghost (legal hunting).
- The hub-only Armor step was passed over in the map, and Expedition completed early when the run started.

| Step | How it was driven | Result |
|---|---|---|
| Heal | "Got it" sent at once, then after 9 s (full health) | refused at once; accepted after the 8 s wait → Broom |
| Broom | `RequestBroom(true)` | Loot (`Flying = true`) |
| Loot (IP.6) | `TutorialHighlight` on the nearest public container ("public hall 1", `AuthoredLootAccess = public`); Search prompt | Crime; still a Ghost |
| Crime lock | crime consent confirmed, then entering the bandit camp | stayed a **Ghost** inside the camp: no crime before the decision |
| Decision | `RequestTutorial("Decide", "Legal")` | Extract; snapshot `crime = Legal` |
| Extract | Waygate "Town Hall Arch" (the Old Oak Shrine Waygate was closed by its cadence) | extracted ("First Escape"); Extract marked done; timeline of 13 steps |
| Skip | `RequestTutorial("Skip")` | `active = false`, `skipped = true`, panel hidden |

MON.10: the snapshot carries `firstExpeditionSeconds` and a per-step `timeline`. In Studio it read 0, because the run starts at join. The store closing during the tutorial was not driven in Studio, because Monetization is off in every profile; it is covered by `tests/Tutorial046.spec`.

Note: the tutorial is meant for the gameplay profile. With `CrimePolicy` off (its release default), a Ghost can't cast or search in a map, so the map Loot step can only time out to "Got it" (90 s). `Onboarding` is off by release default too.
