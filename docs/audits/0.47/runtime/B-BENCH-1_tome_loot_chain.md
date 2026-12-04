# B-BENCH-1: FA-0.47-01 full chain on live loot, Studio run (2026-12-04)

Hollowmere map run (`PlaceKind=Map`, `MapId=Map1`), solo, fresh mock save, playing as a Ghost turned Red through the real crime-consent flow. All loot came from real container rolls. The Studio-only `DebugLootInspect` hook only *reports* which container's current roll holds a `ResearchTome` item, or re-rolls every container the way a refresh does; it never places an item. Searches, break-ins and the gate channel go through `DebugPromptTrigger` (real handlers and distance checks). Movement uses `MoveGuardReset`.

| Leg | Expected | Observed |
|---|---|---|
| Source | Hollowmere scholarly containers roll tier-1 Research tomes; risky sources roll tier 2 | Library StudyDesk6 / Bookshelf1 / Bookshelf4: `Spell_ShadowBolt` (T1); Sewers SmugglersLockbox6: `Spell_FrostNova` (T2) |
| Access | the Library is locked; taking from it is a crime | Break in refused until burglary was confirmed (CrimeWarning → confirm); then Library `Open = true`, player Red |
| Discover | the search puts the tome in the run bag | LootFound: Enchanted Quill, Alchemist's Scales, **Shadow Bolt Tome**; bag `Val_QuillSet, Spell_ShadowBolt` |
| Lose before extraction | death drops it; nothing reaches the stash | 250-stud fall, server `Died`; RunEnded `Died`, lost items include `Spell_ShadowBolt`; stash 0 tomes |
| Lose again (in play) | a Red looter who lingers in the Library can die | third discovery (bag Scales, Quill Set, Shadow Bolt), killed while Red in the Library before reaching a gate (no fall; killer not instrumented): RunEnded `Died`, all three lost |
| Secure | extract through a Waygate (8 s) with the tome | North Gate `H.G1` channel; RunEnded `Extracted`, wasRed true, items `Val_QuillSet, Spell_ShadowBolt`; stash has 1 unbound Shadow Bolt tome |
| No learning from extraction | extraction alone teaches nothing (FA-0.47-01) | SpellbookService has no extraction step (static test `TomeLearning047`); learning needs the study action |
| Study the secured tome | consume it in a hub and learn for good | hub leg in `A-BENCH-3` (same `RequestStudyTome` path). Studio mock saves don't survive the map→hub switch (known since 0.46 A10), so this chain is closed by the two runs together |

Automated coverage: `tests/TomeLoot047.spec.luau` checks:
- every Research tome is reachable;
- regional tier identity;
- next tier only from risky sources;
- rate caps;
- a seeded Lectern rate of about 4 %.

`tests/TomeLearning047.spec.luau` covers custody and learning.
