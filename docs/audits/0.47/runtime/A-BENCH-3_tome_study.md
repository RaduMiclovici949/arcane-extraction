# A-BENCH-3: FA-0.47-01 tome study in a safe hub, Studio run (2026-12-04)

Tavern solo playtest, fresh mock save. Stash tomes were placed with the Studio-only `DebugGrantItem` hook (mock saves only). This stands in for a tome secured by extraction; the real loot leg runs in Chapter B once `ResearchTome` has sources. All actions go through real remotes.

| Step | Expected | Observed |
|---|---|---|
| 2x Coalbrand tome in the stash, `RequestSpellbook` | Coalbrand offered to study once; not learned | studyable = [Coalbrand]; learned = false |
| `RequestStudyTome(first)` | one tome consumed, Coalbrand learned for good | learned; 1 tome left; "You studied the tome and learned Coalbrand for good!" |
| `RequestStudyTome(second)` | refused: already known, spare kept | "You already know that spell. Keep, sell or trade the spare tome."; still 1 tome |
| `RequestStudyTome(equipped kit tome)` | refused: only stash tomes | "Only a tome in your stash can be studied. Extract with it first." |
| Equip a Rime Disk tome in the hub | no automatic learning any more | loadout `Fireball,RimeDisk`; RimeDisk not learned; learned list = [Coalbrand] |
| Console | no game errors | clean (one line from a malformed test script, not game code) |
