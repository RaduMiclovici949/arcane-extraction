# B16: 0.48 final acceptance corrections (FA-0.48-04, 2026-12-05)

Studio, PC (1846×932), Rojo-synced `integration/update-0.48`, fresh mock saves, `FeatureProfile = "Gameplay"`, Tavern place. Each run completed the entry flow through the real remotes (`RequestEntry("Awaken")`, `RequestSchoolStarter("Fire")`, tutorial skipped), so the wizard had Fireball and Frost Bolt on the hotbar. A server-side listener counted every `RequestCast` that reached the server.

Real mouse input reached the game world in this run. GUI buttons still ignored MCP mouse clicks (the Studio plugin asks for a restart), so the main menu's Play was pressed by keyboard selection + Enter.

## 1. Menu input isolation (client: `client/Util/CastGuard`, `Shared/Util/CastGuardRules`)

| Step (real mouse click unless noted) | Requests at the server | Result |
|---|---|---|
| Main menu up, click on the world | 0 | no cast. Before the fix, the same click cast Fireball behind the menu (mana 102 → 96): a second leak, fixed by treating the entry screens (`EntryMenu`, `EntryBack`) like an open modal |
| After Play, training corner, click on open world | 1 | cast accepted, mana 100 → 94 (the guard leaves the world alone) |
| Click on a ProximityPrompt's button | 0 | the press belongs to the prompt (Roblox marks it processed) |
| Lesson board ("Replay a lesson") open, click on its empty body | 0 | no cast |
| Book open (N), click on the book, then on open world beside it | 0 | no cast (an open modal blocks every cast) |
| Book closed, click on the hotbar tile (Frost Bolt) | 0 | selects, never casts |

Fixed during the run:
- **Entry screens:** see the first row.
- **The lesson board was drawn tangled with the book** (`34_before_lesson_card_over_book.jpg`). The prologue / lesson card is now a modal sheet. Opening the book closed it (verified), it keeps keyboard selection of its own buttons (`Modal.yieldSelection(gui, "PrologueCard")`), and its four buttons fit (card 644 px, buttons 150 px; was 340 px with clipped labels) (`33_lesson_card_modal.jpg`).

## 2. No live casting inside the Tavern (server: `SpellService` `readyToCast`, `Shared/Util/CastZones`, flag `IndoorMagic048`)

| Step | Result |
|---|---|
| Boot | `Workspace.Tavern.NoCastHall` tagged `NoCastZone` (96 × 20 × 72); 1 `PracticeDummy` stand; flag on |
| Raw `RequestCast` ×3 from the hall centre (a client that skips the guard) | `CastRejected` "Indoors" ×3; **one** Notify: Tavern keeper: "Take your magic outside, wizard. The training corner is the only place for spells in here." (throttled, `KeeperEvery` 12 s); mana 102 → 102 |
| Raw `RequestCast` at the training corner right after | accepted, mana 102 → 93: the refusals left no cooldown |
| Three real clicks in the hall | 0 requests reached the server; one keeper line on screen; no predicted orb (`32_tavern_no_cast_keeper.jpg`) |

**Kept:**
- The training corner (`PracticeRadius` 24 studs around the stand) keeps the tutorial's Attack step, the Ward lesson lane (12–17 studs) and the wand trial.
- The protected prologue scene is built far from the hall, so it is outside the volume.
- Maps and the Neighborhood have no `NoCastZone`.

## 3. Lineage decisions (tests only; no Studio step needed)

`tests/FinalAcceptance048` checks:
- the approved initial-roll odds;
- 3 starting slots;
- `ArchiveSlot` at 99, cap 46, 49 slots at most (= the 49 lineages);
- Ascension keeps the purchased count;
- `Monetization` off in every profile.

## Not checked here

- Touch: the mobile Cast button goes through the same guard (modal, entry screens, indoors), but this was not run on a device.
- Gamepad R2 goes through the same binding; not run.
- An outdoor practice area: the generated Tavern place builds no exterior (`TavernBuilderService` builds the hall only). Recorded for 0.49 (functional construction) and 0.5 (environment) in `OUTSTANDING_VALIDATION.md`.
