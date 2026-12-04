# D-BENCH-1: Chapter D benchmark (NPCs, quests, exploration, factions), Studio 2026-12-04

Build: `integration/update-0.47` with D lanes merged (factions, npcs 601905c, explore 0a89085, quests, seams). Hollowmere map runs with flags on in Studio only: AuthoredWorld, ProgressExtras, Achievements, LivingNpcs, NpcRoster047, Quests047, Exploration047, Factions047, ExtractionRoutes (all 0.47 flags default off). Mock saves; real remotes / DebugPromptTrigger. Checks: StyLua/Selene/luau-lsp clean, Lune 1102/1102. Output: no errors.

## Results (raw observations)

- Factions: Factions047 attr true; 5 original Rep_* = 0 preserved; Rep_Scholar absent on fresh mock (no learned spell under FA-0.47-01, correct).
- Extraction via North Gate (H.G1) -> Rep_RegionH 0 -> 2 after settle.
- ReadRune at MillRune fixture -> Rep_Scholar nil -> 15; second read -> 15 (once by receipt).
- FINDING: no part in any place carries tag AtlasSite (AchievementService listens, nothing creates them) -> Atlas district/secret discovery and Explorer district credit cannot fire in Studio. Owner: exploration lane / D integration.
- Merged D (1083 tests). Map boot clean, 106 services. Hollowmere: 20 AtlasSite parts (district record stones + signs), 80 roster anchors, 20 GDE.NPC bodies, 240 pooled containers / 453 total.
- Secret GDE.Secret.H.D01.1 as Ghost: steps 2,3 out of order -> reset; 1,2(roof),3 -> "Secret found: The Bread That Would Not Feed. ..." ; still Ghost. Atlas prompts need Feature_Achievements (off in first run).
- With Feature_Achievements: "Record in Atlas / Reed Windmill" (H.D04) -> Rep_Explorer 10, Rep_RegionH 3; second trigger no change.
- Secret H.D01.1 completed -> Rep_Explorer 10 -> 35 (+25), RegionH +5 (3->8); repeat full sequence -> "The Bread That Would Not Feed is already recorded in your Atlas." no credit.
- After D seams merge: 120 site anchors (H), no derived roster anchor on GDE.Site.H.* (all from real buildings).
- Quest GDE.Quest.H.D01.1 (Edda Scalehand): Edda resting -> desk accepted: "New quest: The Hunger Beneath the Scales. ..." with nextLabel/where/giver rows. Identify step: 3 candidates (Examine/Weigh); examine -> 2x "Ordinary..." 1x "This one answers the sign..."; wrong weigh -> "Wrong one. The sign fades; it reforms in 15 s." (weigh during cooldown ignored); after 16 s right weigh -> "Done: ...".
- Edda's shift began -> desk turn-in refused: "Edda Scalehand is on duty in this district: take and hand in this quest with them." At Edda (Activity work): "The Hunger Beneath the Scales complete. ... (+24 gold, +40 XP)", gold +24, Rep_RegionH 0 -> 2; second turn-in: nothing.

## Not run in Studio (covered by Lune tests or open for H)
- Criminal recover branch (sealed archive break-in) vs legal records permit converging on one proof; squad-credited finales (multi-client); route/encounter quest kinds; rites; lineage inscription journal entry; NPC rumor/rapport lines; essential Tavern NPCs with no wander; finale secret gate in play; desk fallback with Feature_NpcRoster047 off.
