# 0.48 outstanding validation register (FA-0.48-04, 2026-12-05)

This register lists the validation that 0.48 does **not** claim. Each item names the version that owns it. Nothing here is passed. The accepted scope and the evidence that does exist are in `docs/UPDATE_0.48.md` and `docs/BASELINE_0.48.md`.

The generated `HANDOFFS.md` (`tools/audit/handoff048.py`, from `status/*.json` and the lane notes) still lists the detailed 0.5 / 0.6 / 0.65 rows and every `[DEFAULT]` marker. This file adds the founder's version boundaries from FA-0.48-04 on top of it.

**Basic compatibility must be established for every platform supported during the private alpha.** That obligation lands in 0.495, before any player outside the team joins.

## 0.49: remaining functional gameplay verification

| Item | Why it is open | Evidence so far |
|---|---|---|
| Greenhouse beds and crops in Studio | needs a built Greenhouse on a mock save | `tests/Home048`, B15 §3d (not run) |
| Furniture spots, room placement | not run in Studio | `tests/Home048`, `HOME.md` |
| Housing storage chests | not run in Studio | `tests/Home048` |
| Estate visits | needs a second profile | `tests/Home048` |
| **Outdoor magical practice area (functional construction)** | the generated Tavern place has only the hall; inside it only the training corner allows casting (FA-0.48-04, `IndoorMagic048`) | `runtime/B16_final_acceptance.md` §2 |
| Touch Cast button and gamepad R2 against the cast guard | same code path as the mouse, not run on input hardware | B16 "Not checked here" |
| Enchanting Table window | the inherited window (`HOME.md` gap 5) | - |
| Inherited menu pages flagged Partial in `COMPREHENSION.md` (Mastery, ladders, event schedule) | not reworked in 0.48 | `COMPREHENSION.md` |

## 0.495: restricted private alpha (needs a published, restricted place)

| Item | Why it is open |
|---|---|
| Restricted private-alpha publishing | not authorized in 0.48: nothing is published |
| Real-player usability and enjoyment testing | the external playtest kit (`PLAYTEST_KIT.md`) has not been run; all 0.48 evidence is the developer's technical verification |
| Basic multiplayer (squads, social, two clients) | Studio runs used a single client |
| Cross-place teleportation (Tavern ↔ maps ↔ Neighborhood) | Studio simulates teleports |
| Persistent saves | Studio uses the in-memory mock profile; nothing persists |
| Entry-flow continuity across sessions and teleports (no main menu after a teleport, resume at the saved creation stage) | covered by `tests/Entry048`; only a published place can show it |
| Basic compatibility of every supported alpha platform | see the obligation above |

## 0.5: visual and contextual presentation (full creative authority, FA-0.48-04)

- interface layout and navigation redesign;
- contextual information and text reduction;
- HUD composition;
- inventory and equipment presentation, including where the expedition bag sits;
- main menu, character selection and awakening cinematics;
- school demonstrations;
- character models, animations, environments, effects and audio;
- the outdoor practice area's final environment;
- replacing artificial ambient magic moments with believable environmental behaviour;
- removing placeholder labels, development descriptions and unneeded floating text.

The detailed 0.5 rows from the lanes are in `HANDOFFS.md`.

## 0.6: optimization, devices, scale and deferred functionality

- comprehensive optimization;
- device compatibility across phones, tablets, consoles and screen sizes;
- multiplayer stress testing;
- multiple independent character saves, slot purchases and deletion;
- account-wide entitlements;
- every other deferred feature listed in `HANDOFFS.md`.

## 0.65: balance

Every `[DEFAULT]` value, including:
- the targeting strengths;
- `CastZones048.PracticeRadius` and `KeeperEvery`;
- the initial-roll odds (approved for alpha, open to balance evidence).

The list is in `HANDOFFS.md`.

## Monetization (gate, not a version)

Real Robux stays disabled until the A24 gate passes. The mock products, the 99 lineage slot included, are display prices only.
