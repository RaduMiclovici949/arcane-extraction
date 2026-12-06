# Hollowmere — Founder Production Contract (authoritative)

**Mandatory reading before any Hollowmere production work**, in every session, after every context compaction,
and for every delegated agent. It consolidates every founder directive given for Hollowmere production. Each
requirement has an id, a stage and an acceptance obligation. Appendix A holds the founder's directives
**verbatim**: they were recovered from the session transcript (`e1c0fe8f…jsonl`, user messages 6, 1825, 3092, 5635,
7027; A6–A10 recorded as given), and every message was complete, none truncated. Where this summary and Appendix A differ, **Appendix A
governs**.

- **Delegation:** a delegated agent receives the requirement ids and sections relevant to its task, copied from this
  file, plus the applicable Appendix A text. Never generic asset-generation instructions.
- **Changes:** only the founder changes requirements. Record each decision in §D with its date, and never edit
  Appendix A.
- **Precedence:**
  1. the latest explicit founder decision;
  2. this contract;
  3. Bible v1.3 Contracts 06/07/08 and Chapters 06/07;
  4. repository design documents (`CLAUDE.md` "Which source governs").
- **Detailed specs referenced, not duplicated:**
  - evidence and audit: [`RECONCILIATION.md`](RECONCILIATION.md);
  - live state: [`PRODUCTION.md`](PRODUCTION.md);
  - cottage brief: `H02/cottage/BRIEF.md`;
  - 0.49 open items: `docs/audits/0.49/CHECKPOINT.md`;
  - 0.48 validation: `docs/audits/0.48/OUTSTANDING_VALIDATION.md`;
  - Bible: `reference-archives/05_bible_v1.3/ae05_bible/`.

Requirement ids: `AREA-nn`. **[C]** = canonical (founder or source data). **[P]** = Claude's proposal (founder may
override). Stage columns name the stage that **owns** the requirement; later stages verify it.

## A. Governance and process

| Id | Requirement | Stage | Acceptance obligation |
|---|---|---|---|
| GOV-01 | Production order: Hollowmere (H01–H10) → Wizard's Tavern → **Willowbrook** (decided 2026-12-05) → spell and magic production → character, equipment, other regions. Do not expand into Silverport, Moonspire, the Astral Dominion or neighbourhoods independently. | all | Founder authorizes each next production. |
| GOV-02 | Shared systems needed to experience Hollowmere (movement, combat, NPC behaviour, representative spells, essential interfaces) may be developed early; broken shared systems are not preserved because their stage comes later. | H04–H09 | — |
| GOV-03 | Founder is the final creative decision-maker. Claude owns art direction, Blender modelling, Roblox implementation and production execution. Ordinary decisions need no interruption; major art direction, geography, architecture quality, gameplay experience and stage acceptance need founder review. | all | Stop at every stage gate; never proceed automatically. |
| GOV-04 | Collaborative, incremental: representative quality before expansion. Real Blender renders and Studio screenshots. Founder can walk the results. No hundreds of assets before the first representative is approved. | all | Each gate presents real renders and Studio views. |
| GOV-05 | No merge to main, tag, publish, live Robux, production flag activation or production profile reset without explicit founder authorization. **No private mobile test place yet.** | all | — |
| GOV-06 | Preserve all existing systems, content, maps, assets, docs and history. Inspect before discarding uncommitted work. Redesign inadequate implementations while keeping approved requirements. | all | — |
| GOV-07 | Design the game, not the test scenario (Appendix A1 §8). Don't fix readability with text, interface conflicts by moving panels, navigation with markers, balance by cutting enemy health, or complexity by deleting functionality. Never keep a bad implementation because its tests pass. | all | Design rationale recorded for significant decisions. |
| GOV-08 | Testing efficiency: targeted tests while iterating; full suite at integration checkpoints and stage boundaries; never weaken tests; preserve security, persistence and economy protection; minimal administrative documentation. | all | Full suite at end of H02 (migration) and H10. |
| GOV-09 | Continuity: `PRODUCTION.md` holds branch/commit, stage, accepted work, founder feedback, art decisions, reusable methods, dependencies, deficiencies, next action. Commit coherent checkpoints. Never lose or silently override a founder decision. | all | Updated at each commit that changes state. |
| GOV-10 | Uploads (A8 supersedes the 1–4 limit): additional Open Cloud uploads as reasonably necessary throughout H02 (corrections, refinements, settlement batches), to user 7663381864 only, from `art/export`. Never re-upload to dodge moderation. Inspect and refine locally before uploading. Split assets logically where necessary; never sacrifice visual quality to fit an upload count or file size. Avoid unnecessary duplicate uploads. | H02 | Every upload recorded in `ASSET_REGISTER.md` (id, version, purpose, superseded assets). |
| GOV-11 | No Chrome/browser automation or paid external generation services. Audit third-party skill scripts before running them. | all | — |
| GOV-12 | Production principle: quality, personality, gameplay depth, geographic coherence and artistic identity before speed or asset count. Rebuild inadequate work rather than preserving it for sunk cost. | all | — |

## B. Stages and gates

| Stage | Scope (Appendix A1 §5 governs) | Status (2026-12-05) |
|---|---|---|
| H01 | Geography, terrain, world composition | **H01v2 approved as geographical foundation**: not final art for placeholder trees, vegetation, bridges, falls, rocks, materials or lighting. Weaknesses carry into later stages (ENV-*). Terrain refinement stays authorized. Underground and vertical geography and building plots were not completed in H01; they move to H02 (UND-*, SET-*). |
| H02 | Architecture, interiors, **settlement plans**, underground spaces, **end-of-H02 migration to H01v2** | Cottage v006 and masterplan r5 approved (A7); village core v002 built (A8), architecture approved but spatially rejected (A9); **r6 spatial layout approved 2026-12-06 (A10)**; now A9 step 6: detailed architecture on r6; then settlement batches; then migration. |
| H03 | Environmental art and world life | not started |
| H04 | Player experience and traversal | not started |
| H05 | Combat, enemies, bosses | not started |
| H06 | NPCs and interactions | not started |
| H07 | Loot, exploration, burglary, heists | not started |
| H08 | Quests, events, secrets, discoveries | not started |
| H09 | Extraction and regional integration | not started |
| H10 | Complete founder acceptance (ACC-*) | not started |

## C. Requirements

### ART — artistic production (all stages)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| ART-01 | 0.5 Bible v1.3 + approved VB01–10, MAT-01–10, CHAR-01–10, MAGIC-01–12 reference images are the artistic foundation (actual images, not summaries). Chapter 04 gear images are excluded. Premium, highly stylized magical RPG identity, recognizably Roblox. | all | Reference images opened and compared at each gate. |
| ART-02 | Actively use the installed Blender, Roblox and art-taste skills, chosen per task (architecture, stylized modelling, materials, texturing, lighting, environment, optimization, animation, QA). Research must turn into actual geometry, materials and composition decisions. | all | — |
| ART-03 | Reject: generic AI look, primitive assemblies presented as finished, meaningless ornament, repetitive geometry, unnatural layouts, incoherent architecture, poor materials, bad proportions, clipping or floating geometry, artificial composition. | all | Separate self-critique at each gate (Contract 08 §7). |
| ART-04 | Procedural generation is a technique, not a substitute for judgement. Fix dimensions and construction rules before scaling generators; use bespoke modelling where procedural output is inadequate. | all | — |
| ART-05 | Every major batch is inspected inside Roblox: player-height, street-level, interior and aerial views. Script success, counts or tests never substitute for visual quality. | all | Studio screenshots at each gate. |

### GS — golden-sample cottage (H02)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| GS-01 | v005 approved as architectural/technical quality foundation. Preserve its construction techniques, custom materials, furnished interior and gameplay integration. Refine; do not rebuild. It is a quality standard, **not a template** to duplicate. | H02 | v006 compared against v005 from the same viewpoints. |
| GS-02 | Interior lighting too bright, orange and uniform: softer, natural, localized, with shadow and contrast. Asset-level light placement and ranges are H02; global grade, ambient and exposure are H03 (LIFE-*). | H02 / H03 | Studio interior views day and night. |
| GS-03 | Wood oversaturated and orange → desaturate. | H02 | — |
| GS-04 | Plaster too uniformly white → subtle texture, tonal variation, weathering. | H02 | — |
| GS-05 | Small props primitive (flowers, herbs, food, decor) → properly modelled. | H02 | Close-up renders. |
| GS-06 | Window lattice artefacts → find and fix. | H02 | Views that showed them. |
| GS-07 | Empty side elevations → appropriate architectural or environmental detail. Plain roof elevations → detail. | H02 | Side views. |
| GS-08 | Roof slate variation; handcrafted timber irregularity; signs of habitation; subtle irregularity overall. | H02 | — |
| GS-09 | Geometry defects: slate corners through the roof, dormer/main-roof intersections, clipping, gaps, floor coverage, jumbled hearth masonry. | H02 | Defect views re-rendered. |
| GS-10 | Furniture, doors, windows and containers: proportions, collision and interaction correct; door swing, window climb and both containers keep working. | H02 | Targeted Studio test. |
| GS-11 | Prepare attachment points: chimney smoke, fireplace fire/embers, night window glow, lanterns. | H02 (sockets) → H03 (effects) | Sockets in the export layout and in Studio. |
| GS-12 | Weaknesses caused by global light or environment are assigned to H03, not patched in the asset. | H02 | Listed in `PRODUCTION.md`. |

### PER — persistence and reproducibility

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| PER-01 | Finished architecture never depends on an open Studio session or irreplaceable untracked files. | all | Studio build from asset with no session model (done for v005). |
| PER-02 | Preserve the reproducible pipeline: source scripts, textures (regenerable), uploaded asset references (`Config/ArtAssets`), reconstruction (`Util/ArtAssembly`, `tools/hollowmere/h02/rebuild.py`). Never build with an uncommitted run-time patch; seeds must be deterministic. | all | `rebuild.py` reproduces layout and GLB content. |
| PER-03 | Collision fidelity is set at import (game scripts cannot write it). | H02 → deferred (A6 D5) | Decided at representative settlement performance validation; no upload solely for it without a measured benefit. |

### SET — settlements (H02)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| SET-01 | Placeholder H01v2 placements (about 30 massing buildings) are **not** a settlement layout. Never replace massing with finished models at the same coordinates. | H02 | — |
| SET-02 | Treat each village, hamlet, farmstead and district as a designed environment: natural streets and winding paths; squares and communal spaces; frontage and orientation; shops on commercial routes; inns with welcoming entrances, outdoor seating and service areas; gardens, backyards, courtyards, private spaces; farmhouses joined to barns, stables, fields and yards; workshops with exterior work areas; wells, fences, gates, retaining walls; natural transitions to farmland, forest and water; district entrances and landmarks; meaningful alleys, shortcuts and hidden routes; underground connections; appropriate density. | H02 | Masterplan + Studio aerial and street views per settlement. |
| SET-03 | Avoid: buildings intersecting roads, repetitive identical rows, entrances facing inaccessible terrain, floating or clipping buildings, arbitrary scatter, gaps left by old placeholders, asset-showcase compositions. | H02 | Automated checks (footprint × road, × footprint, slope, door approach) + visual review. |
| SET-04 | Authority: relocate/rotate/resize buildings, redesign plots, reroute roads, adjust terrain locally, reconfigure gardens, change density, improve bridges, reorganize NPC and gameplay placements, consolidate canonical content. Preserve content, district identities, key geographic relationships and the accepted H01v2 identity. | H02 | — |
| SET-05 | Consolidate the overlapping categories into coherent locations without removing content: 43 legacy building entries, 60 exploration sites, 240 sockets, 301 catalogue anchors, 15 underground spaces, 40 named NPCs, plus all quests, encounters and interactions. | H02 | Crosswalk table: every stable id → new location. |
| SET-06 | Per settlement: spatial plan, architectural diversity, circulation, NPC relationships, gameplay dependencies, environmental storytelling. Acceptance is the coherent settlement, not individually approved buildings. | H02 | Founder approves the masterplan (Village Square + Market Street first) **before any batch**. |
| SET-07 | Method: `RECONCILIATION.md` §8 (inventory → streets → plots → assignment → checks → evidence → review). | H02 | — |

### ARC — architecture and diversity (H02)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| ARC-01 | Real buildings: structural proportions, plans, walls, roofs, windows, doors, entrances, circulation, stairs to real levels, materials, furniture, exterior detail. Exteriors match interiors; windows match rooms; doors lead somewhere; every enterable building has a coherent functional interior. No decorated boxes. Old greybox sizes are not binding. | H02 | Contract 08 SC01–08 evidence per building family. |
| ARC-02 | Typologies to differentiate: small cottages; larger houses; long farmhouses and irregular houses; multi-storey residences; shops; workshops; inns and hospitality; barns, stables, agricultural buildings; gardens, courtyards, working yards; mills and agricultural infrastructure; chapels; manors and wealthy residences; Watch and administrative buildings; harbour buildings; unique, magical and quest locations. Bridges and constructed infrastructure are included. | H02 | Typology sheet in the masterplan. |
| ARC-03 | Vary footprint, dimensions, floor count, silhouette, height, roofs, extensions and annexes, windows and entrances, room arrangements, furniture, materials, colours, weathering and surroundings, also within one category. Reuse components and techniques, never whole buildings. Each important building has a recognizable identity. | H02 | Side-by-side batch views. |
| ARC-04 | Preserve space for NPCs, enemies, quests, containers, furniture and interactions. Furniture represents its gameplay purpose where appropriate; decorative storage is distinguishable from interactable storage. | H02 | — |

### OCC — occupant-driven design (H02, with H06)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| OCC-01 | Every relevant home, shop, workplace or private space reflects its **canonical occupant**. 40 named Hollowmere NPCs: 20 catalog (H.N01–N20) + 20 roster (`GDE.NPC.H.*`). The 2 `H.HOME` staff belong to Willowbrook. | H02 | Occupant brief per building before modelling. |
| OCC-02 | Before designing, consult personality, backstory, occupation, wealth, standing, relationships, household, magical specialization, daily activities, habits, motivations, quests, secrets, dialogue, possessions and loot. **Sources:** roster: bible `NPCs_180.json` (motivation, personality, dialogue, visual cues, relationships, quest ids); catalog: `content/0.4.2/catalog/npcs.json` (role, schedule, dialogue), `docs/CONTENT_T1.md`; dialogue `Config/Strings` `NpcRoster.*`; quests `Config/Quests047`; loot `LootTables`. | H02 | Brief cites its sources. |
| OCC-03 | Translate the occupant into size, condition, plan, furniture, decoration, possessions, storage, security, gardens, workspaces, upkeep, private rooms and canonical hidden spaces. A player learns about the occupant by exploring, without talking to them. | H02 | Founder review of occupant briefs with the masterplan. |
| OCC-04 | Never contradict canon. Enrich underspecified details (e.g. wealth, household, which the data often lacks) as [P], recorded in the brief. | H02 | — |

### UND — underground (H02 construction; later stages use it)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| UND-01 | Preserve all 15 canonical underground spaces: the Crypt (hosts H.D07.6 Crypt Passage), Mill Basement (hosts H.D04.6 Wheel Race Culvert), Sewers (3 shafts, 6 nooks, passes under the river), Manor Vault (hosts H.D10.6 Sealed Wine Vault), Old Mine, and basements H.D01.6, D02.6, D03.6, D05.6, D06.6, D08.6, D09.6. Manor Vault and Old Mine are vault-style buildings in the legacy layout; in H01v2 the Old Mine belongs in the mountain portal. | H02 | Each in the crosswalk with host, entrance, depth. |
| UND-02 | Both bosses get canonical environments: Reedwheel (H.D04.6 culvert), Mournroot (H.D08.6 ossuary). | H02 build → H05 fight | Founder fights both (ACC-06). |
| UND-03 | Underground spaces are physical parts of the world, built with their host buildings and coordinated with foundations, terrain depth (solid to y −40), waterways, cliffs, entrances/exits, traversal, loot, encounters, quests, secrets, and extraction/escape where canonical. No disconnected off-map strongrooms. | H02 | Section views + Studio walk from surface to each. |
| UND-04 | No micro-dungeons (0.47 GDE-C06 exclusion stands). Newly found canonical underground requirements join this plan; no new stages. | H02 | — |

### GPL — gameplay preservation and migration

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| GPL-01 | Every location preserves and enhances its gameplay purpose. Reconcile NPC interactions and schedules, quest objectives, containers, burglary/theft, locks and security, alternative entrances, windows and climbing, hidden passages, secret rooms, puzzles, enemy and boss encounters, Watch behaviour, criminal states, traversal (incl. broom access), extraction, persistent ids and save compatibility. | H02 | Crosswalk + per-binding test status. |
| GPL-02 | Preserve function, not placeholder geometry. Adapt old coordinates to the new architecture. Never silently remove, simplify or invalidate gameplay because integration is inconvenient. | H02–H09 | — |
| GPL-03 | **Approved migration:** at the end of H02, the gameplay world moves onto H01v2 in one integration step, with every consumer updated together (layout, Exploration047, anchors, NPC roster, quests, encounters, spawns, extraction, Atlas/minimap, navigation). H03–H10 run on the integrated Hollowmere, not a preview. | H02 end | Full suite + Studio regression; no stale coordinates or duplicate bindings. |

### LIFE — world life and atmosphere (H03; sockets in H02)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| LIFE-01 | Chimney smoke with occupancy and time-of-day behaviour. Fireplace flames, embers and smoke. Warm lit windows at night. Interior and exterior lanterns. Localized lights with believable falloff. | H03 (H02 sockets: GS-11) | Night/day Studio views. |
| LIFE-02 | Dynamic day/night; village atmosphere changing through the day; beautiful transitions. | H03 | — |
| LIFE-03 | Waterfall foam, mist, spray; flowing water; shoreline effects. | H03 | — |
| LIFE-04 | Moving vegetation, wind, weather, environmental particles, drifting leaves, dust, fireflies, appropriate magical particles. | H03 | — |
| LIFE-05 | Ambient environmental sounds; district-specific atmosphere. | H03 | — |
| LIFE-06 | NPC activity and visible habitation (H06 behaviour; H03 traces of habitation). | H03 / H06 | — |
| LIFE-07 | Effects are performance-conscious and scalable for PC and mobile. | H03 | OPT-04 measurements. |

### ENV — environmental art (H03)

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| ENV-01 | Replace all placeholder vegetation: varied, properly modelled tree species; natural forests; bushes, flowers, grass, ground cover. | H03 | — |
| ENV-02 | Detailed rock formations; refined cliffs, riverbanks, coastlines and lake shores; natural shorelines. | H03 | — |
| ENV-03 | Beautiful waterfalls and water effects. | H03 | — |
| ENV-04 | Proper bridges and constructed infrastructure: structure in H02 (ARC-02), dressing in H03. Natural road surfaces and transitions. | H02 / H03 | — |
| ENV-05 | Genuinely cultivated fields; gardens and planted spaces; environmental props and storytelling. | H03 | — |
| ENV-06 | Shadows, atmospheric depth, **reduce washed-out haze**, regional material cohesion across architecture and nature. | H03 | — |
| ENV-07 | Grass and fog never obstruct combat, aiming, interaction visibility or navigation. Storytelling through the world, not floating text. Validate from player viewpoints, not aerial renders. | H03 | Player-height review. |
| ENV-08 | H01v2 carried weaknesses (`PRODUCTION.md` H01 section): reeds, strata bands reading as quarry cuts, empty western meadow, traversal re-route spots. | H02 / H03 | — |

### Stage scopes H04–H09 (Appendix A1 §5 governs; ids for tracking)

| Id | Requirement | Stage |
|---|---|---|
| TRV-01 | Camera, walk, sprint, jump, dodge, climb, broom movement, horizontal/vertical flight (founder broom up/down-only defect), collision, interaction targeting, environmental obstruction, readability, responsiveness. | H04 |
| TRV-02 | **Representative character presentation** sufficient to judge the player experience. Fundamental movement/camera problems are not postponed to character production. | H04 |
| TRV-03 | Camera and collision in interiors and tunnels; Atlas/minimap and navigation rebuilt after migration. | H04 |
| CMB-01 | Representative spells for every encounter. Projectile origins, camera targeting, aim, raycasts, collision filtering (grass never blocks spells), cooldown prediction, casting responsiveness, hit feedback, combat readability. No projectiles stuck in the ground. No phantom projectiles or false success on rejected casts. | H05 |
| CMB-02 | Enemy healing, regeneration, disengagement and resets (0.49: boss reset heals to full); unstable state transitions. Attack preparation, commitment, recovery, vulnerability, consistent movement, readable intent, counterplay, satisfying impacts. Not hidden behind animation or UI. | H05 |
| CMB-03 | Claude plays every enemy and boss encounter for enjoyment; the founder fights every boss. Witch's Hut starter difficulty (0.49). | H05 |
| NPC-01 | Every NPC's placement, appearance, movement, idle, dialogue, personality, interaction, duties. No stacking, intersecting, shared spawns, unnatural movement or conflicting destinations. Merchants, workers and quest givers in believable spaces. Prompts respect distance, visibility and walls (never through walls). No internal terms. Interactions understandable without docs. Minimal floating labels. 0.49: NPC Talk steals E from an objective. | H06 |
| LOOT-01 | Building exploration, container placement, searching, discovery, reveals, reward distribution, infiltration, burglary, heists, consequences. Never reveal contents early through prompts (0.49 risk: `TopRarity` replicated). Investigate "≤ 2 items" observation. Differentiate containers by type, place, risk and reward. Sequential discovery. Meaningful infiltration routes and guarded places. Windows and alternative entrances have legitimate purposes. Reconcile 0.49 EN03 heist. Buildings interesting beyond sockets. 0.49: all deep-site stage prompts enabled at once. | H07 |
| QST-01 | Every quest, contract interaction, secret, discovery, event, puzzle, deep expedition, magical interaction is played. Understandable through gameplay, not text. Objective lifecycle fixed; abandoning clears stale presentation. The Last Harvest (stages 2–3), permits understandable, QuestCopy wording. Players understand what, why, how, choices, risks, rewards. | H08 |
| EXT-01 | Full expedition: preparation, entry, exploration, combat, lawful and criminal play, Watch, arrest, loot, navigation, Waygates, extraction conditions and presentation, defeat, recovery, inventory, settlement, next steps. Keep 0.49 improvements. Permanent interfaces designed for repeat play, not the tutorial (D49-10 Path chooser over the tutorial card). Natural expeditions with legitimate controls; debug teleports and grants only for diagnosis. 0.49: extraction total, arrest run, beams/cones/zones without the crime question, D49-16. | H09 |
| EXT-02 | 0.48 systems in Hollowmere context (guide, discovery, recovery, return, touch layout, menu book) verified in natural play (`OUTSTANDING_VALIDATION.md`: 0.49 functional verification). | H04 / H08 / H09 |
| DBG-01 | Knockdown during the v005 window test: cause unconfirmed. Founder recalls a mimic; LootService mimics exist (2 %), but session evidence shows no mimic notice and a normal HouseChest loot. Not investigated further (founder 2026-12-05). Studio-only death-cause log in `DeathService`. Validate when it recurs. | H04 / H05 (deferred) |

### OPT — optimization and performance

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| OPT-01 | **Artistic quality is non-negotiable.** Triangle figures are investigation targets, never caps. 35k is a target to investigate for a cottage-sized asset; the 87,562-triangle cottage is not unacceptable by count alone. Measure real performance first. | all | — |
| OPT-02 | Never: remove architectural detail for counts, substitute primitives, flatten silhouettes, box every building, strip meaningful furnishing, degrade materials, replace recognizable geometry with flat textures, strip environment detail, make the world generic. A low count is not evidence of success. | all | — |
| OPT-03 | Preferred methods: remove hidden or redundant geometry; tune bevel segments where invisible; retopology; bake small detail to normals; modular reuse; shared materials and atlases; instancing; distance LOD; interior streaming and visibility; simplified collision; efficient materials and texture memory; device scalability; efficient particles, lights and effects. | all | — |
| OPT-04 | Any substantial optimization is compared before/after from: player-height exterior, close exterior, interior, gameplay camera distance, aerial/distant, relevant lighting. A noticeable downgrade means changing the target or technique. | all | Comparison sheet with the asset. |
| OPT-05 | Allocate complexity by importance, size, proximity, prominence, interior access, gameplay relevance, reuse frequency and measured cost: a shed, cottage, inn, chapel, mill, manor and landmark get different budgets. | H02 | Per-type budget table. |
| OPT-06 | Whole-world cost: architecture + vegetation + NPCs + enemies + spells + particles + dynamic lights, measured in a representative scene (Studio Stats and MicroProfiler: frame time, triangles, draw calls, memory). | H02 → H10 | Measurements per batch. |
| OPT-07 | **Real-device mobile validation is an explicit open acceptance gate.** No private test place until the founder authorizes it; Studio validation meanwhile. | H10 | Founder-authorized device test. |

### ACC — H10 founder acceptance

| Id | Requirement |
|---|---|
| ACC-01 | A **complete founder playthrough of the integrated Hollowmere**: explore districts, walk roads, enter buildings, inspect interiors, fly, talk to NPCs, fight enemies and every boss, attempt quests, activities and heists, investigate discoveries, search containers, play lawful and criminal routes, use extraction routes, complete full expeditions. Not visual inspection or test results alone. |
| ACC-02 | Gate covers: complete geographic **and underground** exploration; coherent settlements; diverse, functional architecture; beautiful environmental art; atmospheric lighting and world life; meaningful NPC personalities; all existing gameplay content; combat and enemies; quests, secrets, loot, exploration; crime, law, extraction. |
| ACC-03 | Plus: every open 0.49 `CHECKPOINT.md` item resolved or explicitly re-decided; crosswalk regression; full test suite; OPT-07 device gate; Contract 07 golden gates and Contract 08 SC08 evidence. |
| ACC-04 | Hollowmere is complete only when the founder explicitly accepts it. The Tavern starts only with founder authorization. |

### SPA — spatial quality and playability (A9; every settlement, building, interior and underground space from H02 on, the Tavern, Willowbrook and later regions)

Spatial quality and gameplay usability rank **equal to** artistic quality. The numeric standards live in
`H02/spatial/STANDARDS.md` and are set by playable tests with the real avatar and camera, not by assumption.

| Id | Requirement | Stage | Acceptance |
|---|---|---|---|
| SPA-01 | Preserve the approved architectural language, identities, materials, construction detail, storytelling, furniture quality and occupant design. Never fix crowding by simplifying buildings or by a uniform scale multiplier; doors, windows and furniture keep believable proportions while the spaces around them grow. | all | Side-by-side before/after views. |
| SPA-02 | Design for the game: actual avatar size, third-person camera distance, rotation and obstruction, walking, sprinting, jumping, turning, three-player squads passing each other, combat, spellcasting, dodging and escape, NPC routes and schedules, container use and burglary, mobile controls and camera, readability and orientation. Historical references set the look, not the dimensions. | all | Studio walk + camera captures with the real avatar. |
| SPA-03 | Intentional negative space: open communal spaces, comfortable circulation, generous interior walkways, readable entrances, spacious commercial interiors, real gardens and courtyards, clear sightlines, transitions between dense and open. Narrow alleys only as deliberate, named exceptions. | all | Plan shows each exception and why. |
| SPA-04 | (r6 approved 2026-12-06, A10; standards are minimums, not maximums) Method, in order: (1) diagnose with the real avatar and camera; (2) standards from playable tests; (3) expanded blockout; (4) validate representative commercial and residential interiors, stairs, streets, yards and underground; (5) **founder review**; (6) only then adapt the detailed architecture. | H02 + every later settlement | Founder approves the spatial direction before detailed rebuilds. |
| SPA-05 | Four separate bars, all required: technically reachable, comfortably navigable, visually readable, enjoyable. Validate with real player movement and camera, not only pathfinding, overlap checks, area sums or automated tests. | all | Walk evidence per representative space. |
| SPA-06 | The underground (U01 cellar, sewers, basements, strongrooms, connections) meets the same standards. | all | Studio walk + captures. |
| SPA-07 | Content stays: canonical content, stable ids, occupants, containers, quests, extraction points, NPC activities, underground spaces, gameplay dependencies; the 101-row crosswalk stays binding. Spatial redesign is authorized, silent removal is not. | all | Crosswalk re-run after each layout change. |
| SPA-08 | Looks-first stays binding: no quality cut for triangles, file size or upload count (A8 uploads continue). Optimize after the visual and spatial quality is set. | all | — |

## D. Founder decision log

| Date | Decision |
|---|---|
| 2026-12-05 | HOLLOWMERE FIRST directive (A1): region-first stages H01–H10, then the Tavern. |
| 2026-12-05 | H01 (r9) rejected (A2); H01v2 approved as geographical foundation, with limitations (A3). |
| 2026-12-05 | Uploads approved: 1–4, from `art/export`, to user 7663381864. |
| 2026-12-05 | H02 cottage v005 approved as quality foundation; 12-section scope reconciliation required (A4). |
| 2026-12-05 | (A5) Migration onto H01v2 at end of H02; Willowbrook after the Tavern and before spell production; no private mobile test place yet; v006 then masterplan, approval before batches; reusable construction, shared assets, optimization and streaming approved within quality rules; knockdown not investigated further; persistence preserved; this contract created. |
| 2026-12-05 | v006 built, uploaded (114541267185009, upload 2 of 4) and validated in Studio: GS-02..GS-11 addressed at asset level, GS-10 door / window / both containers pass, GS-11 9 FX sockets, OPT-04 sheets from matching cameras. PER-03 still open (Box fidelity not settable via GLB upload). Awaiting founder approval of v006. |
| 2026-12-05 | Village-core masterplan r4 proposed (`H02/masterplan/MASTERPLAN.md`): 10 plots, 4 streets, square, U01 cellar + U02 sewers; all automated plan checks pass (SET-03); Blender + Studio massing views (SET-02); occupant briefs (OCC-01..04); 98-row SET-05 crosswalk; open decisions D1 canon suggested footprints, D2 H.HOME binding, D3 Smithy occupant, D4 Pip placement. Awaiting founder approval; no batch started. |
| 2026-12-05 | (A6) Masterplan decisions: **D1** canonical *functional* space requirements govern, not suggested dimensions; compact multi-storey approved where appropriate; authority to extend Market Street, relocate the Town Hall, expand plots, adjust terrain; masterplan dimensions are not fixed. **D2** NPC homes/workplaces bound at migration; architecture and interiors reflect each occupant. **D3** Smithy occupant at Claude's creative authority; an unstaffed forge must not read as missing content; any new inhabitant fits lore, economy and relationships without new systems. **D4** Pip: market-day pitch at the river steps, otherwise the inn. **D5** PER-03 deferred to representative settlement performance validation; no upload spent on it without a measured benefit. Final visual approval of cottage v006 and the masterplan follows founder inspection of the renders. |
| 2026-12-05 | Masterplan r5 applies A6 (`H02/masterplan/MASTERPLAN.md`; r4 kept in `r4/`): per-building canonical room programme + automated programme ≤ usable-area check (D1); market place on the crest with the Weighhouse as island market house (open vaulted arcade = canon public hall), U01 under it (84% of canon footprint), Town Hall relocated to the east head on a podium, H01v2 east roads rerouted round it to rejoin at (201,−207); D01 adjacency chain honoured; homes bound incl. Maeve Thorn P11 and Sergeant Holt P12 (D2); **D3: one new inhabitant, Hobb Ember (smith, Lark Ember's brother; dialogue + schedule only, no shop/quest/system), making 41 named NPCs (OCC-01 count) — founder may veto**; D4 Pip; D5 PER-03 deferred. All plan checks pass. Awaiting founder visual approval. |
| 2026-12-05 | (A7) **Cottage v006 approved** as the Hollowmere residential golden sample and architectural benchmark (construction language, not a template). **Masterplan r5 approved** as the village-core production foundation (dimensions remain refinable). Hobb Ember approved provisionally (low scope, no systems). Next: the village-core production batch as one place (square, Market Street, Market Place, Weighhouse, Bakery, Apothecary, Jeweler, Smithy, Watch Post, Mayor's House, key homes, yards, lanes, steps, retaining walls, stalls, plot boundaries), distinct building identities, underground (U01, U02, basements, tunnels) built with the surface, gameplay mapping preserved; looks before triangle optimization. |

| 2026-12-06 | (A8) **Option C approved** (village-core upload decision, `REVIEW_VC1.md` §6): additional uploads as reasonably necessary throughout H02; the four-upload limit is no longer binding; no visual-quality sacrifice to fit an upload count or file size; logical splits; asset register required; full-quality village-core Studio integration (terrain grading, underground carving, colliders, traversal, gameplay marker validation); refinement/optimization stays possible after representative performance testing. No merge to main, tag or publish without explicit approval. |
| 2026-12-06 | (A9) **Mandatory spatial design correction** after the founder's Studio inspection of village core v002: the buildings' architecture, identities, materials and detail are approved and must be preserved; the settlement and the interiors are rejected as overcrowded. Full authority to expand the core geographically, enlarge footprints, rooms, streets, square, market place, yards and underground; r5 plots and current dimensions are not binding. Design for the third-person Roblox avatar, camera, squad of three, combat, NPCs, burglary and mobile; intentional negative space; narrow alleys only as deliberate exceptions. Method: diagnose with the real avatar and camera → standards from playable tests → expanded blockout → validate representative spaces → **founder review** → only then adapt the detailed architecture (no uniform scale multiplier). Navigation fixes on layouts to be redesigned are stopped. Crosswalk (101 rows) and all canonical content stay binding. Applies to every later settlement, building, interior, underground, the Tavern, Willowbrook and other regions (§C SPA). |
| 2026-12-06 | (A10) **r6 spatial redesign approved** after the founder's Studio walk; proceed with A9 step 6. The four proposed corrections approved (Weighhouse 44 × 32, Thorn House hall-kitchen and Bakery shop furniture rearranged, oven house 28 × 22); the two pre-existing format failures fixed. Step 6: v002's architectural quality on the r6 layout, adapted intelligently (not stretched), without filling the new space; permanent camera-collision fix; every ladder, stair and underground connection verified; detail must not break the clearances; 101-row crosswalk and sockets preserved; validation by avatar movement and camera; representative performance measured without premature quality cuts; underground art raised toward the surface standard (H03 effects stay in H03). **The r6 standards and A9 are the binding foundation for every later settlement and are minimums, not maximums**; the spatial gym and its scripts are kept as infrastructure. Next review: the complete detailed village core in Studio. A8 uploads continue. |

## E. Coverage audit (2026-12-05): original directives vs `RECONCILIATION.md`

Checked line by line against Appendix A4 (12 sections) and A1. **Covered** = adequately in `RECONCILIATION.md`;
**corrected** = missing or summarized away, now an explicit requirement above.

| Directive section | Status before | Correction |
|---|---|---|
| A4 §1 cottage feedback | Covered (§9) except jumbled hearth masonry and plain roof elevations (raised in A5) | GS-07, GS-09 |
| A4 §2 settlement composition | **Partial**: missing inn outdoor/service areas; wells, fences, gates, retaining walls; settlement transitions; district entrances; hidden routes; the full avoid list; hamlets and farmsteads (not just the village) | SET-02, SET-03 |
| A4 §3 diversity | **Missing**: `RECONCILIATION.md` §8 pointed to a typology list that did not exist | ARC-02, ARC-03 |
| A4 §4 NPC storytelling | **Insufficient**: 5 examples, no attribute list or sources; NPC count wrong (22 → **40**: 20 catalog + 20 roster; the 2 `H.HOME` staff are Willowbrook) | OCC-01..04 |
| A4 §5 underground | Covered; secret rooms, caves and surface connections made explicit | UND-01..04 |
| A4 §6 gameplay reconciliation | **Partial**: puzzles, hidden passages, broom access, furniture as gameplay purpose, save compatibility not explicit | GPL-01, ARC-04 |
| A4 §7 world life | **Summarized away** into one matrix row | LIFE-01..07 |
| A4 §8 environmental art | **Partial**: tree species, forests, rocks, shores, bridges/infrastructure, road surfaces, fields, gardens, haze, material cohesion missing | ENV-01..08 |
| A4 §9 performance | **Misframed**: 35k presented as a budget; whole-world cost covered only for buildings | OPT-01..07 |
| A4 §10 roadmap | **Partial**: 0.48 requirements not reconciled; H10 gate list incomplete | EXT-02, ACC-01..04 |
| A4 §11 report | Delivered | — |
| A4 §12 constraints | Covered | GOV-* |
| A1 §5 H04 | **Missing**: representative character presentation | TRV-02 |
| A1 §5 H05–H09 detail | **Summarized** to 0.49 items | CMB-*, NPC-01, LOOT-01, QST-01, EXT-01 |
| A1 §6–§11 | Not restated anywhere persistent | ART-*, GOV-* |
| A1 §5 H01 "underground and vertical geography", "building plots" | Not done in H01v2, **no owner** | Moved to H02 (stage B table, UND-*, SET-*) |

**Remaining genuine blockers:**
- OPT-07 real-device mobile (founder gate);
- founder approval of the v006 cottage and the masterplan before batches.

Founder decisions D1–D5 answered 2026-12-05 (A6; decision log). Open: founder visual approval of cottage v006 and the masterplan (renders); PER-03 deferred to settlement performance validation (D5).

---

## Appendix A — founder directives, verbatim

Copied by script from the session transcript; never edit. A1 = HOLLOWMERE FIRST (message 6). A2 = H01 rejection
(1825). A3 = H01v2 approval and H02 start (3092). A4 = H02 v005 approval + the 12-section Golden Sample Review & Scope
Reconciliation (5635). A5 = Executive Production Decisions & Mandatory Contract Reconciliation (7027). A6 = masterplan decisions D1–D5 (after masterplan r4). A7 = approval of cottage v006 + masterplan r5; village-core production batch.

### A1 — HOLLOWMERE FIRST (transcript message 6)

<!-- verbatim founder text below; do not edit -->

### ARCANE EXTRACTION — HOLLOWMERE FIRST
#### Collaborative Game Production & Development Restructure

We are fundamentally changing the development methodology of Arcane Extraction.

The previous approach produced substantial functionality, extensive content and thousands of passing automated tests, but an unsatisfactory actual player experience.

My personal gameplay testing revealed unreliable combat, broken movement, confusing interactions, unstable enemy behavior, poor NPC placement, inadequate environments and numerous other deficiencies.

We are no longer pursuing update completion, implementation statistics or content quantity as our primary objectives.

We will gradually develop the game, beginning with the complete production of Hollowmere.

I am the founder and final creative decision-maker.

You are responsible for artistic design, creative direction, Blender modeling, Roblox implementation, technical development and production execution.

I will personally inspect, play and approve the results.

---

### 1. AUTHORITATIVE SOURCE MATERIALS

Locate and use:

- The latest Arcane Extraction 0.5 Master Bible v1.3.
- The approved VB01–VB10 visual benchmarks.
- MAT-01–MAT-10 material references.
- CHAR-01–CHAR-10 character references.
- MAGIC-01–MAGIC-12 magical references.
- The latest 0.49 R4 Master Bible.
- Existing Hollowmere content definitions, gameplay requirements, maps and implementation.
- All subsequent founder decisions, corrections and playtest observations.

Search the existing project directories, reference archives, repository documentation and Downloads folder for these sources.

Use the actual approved visual reference images, not merely written descriptions or summaries.

Do not use discarded Chapter 04 gear reference images as authoritative art direction.

The existing design documents establish our long-term vision, approved content and production requirements. They are not instructions to implement everything simultaneously.

Load only the materials relevant to the current production stage.

Preserve all applicable approved requirements unless I explicitly authorize a change.

---

### 2. MANDATORY 0.49 IMPLEMENTATION RECONCILIATION

Before beginning Hollowmere production, inspect the current state of Update 0.49.

Do not assume that 0.49 was completed.

Do not assume that its implementation is identical to the accepted 0.48 baseline.

Inspect:

- The `integration/update-0.49` branch.
- The existing 0.49 integration worktree.
- Current HEAD and remote checkpoints.
- Uncommitted changes.
- Commit history since the accepted 0.48 baseline.
- Existing 0.49 continuation records.
- Claude project memory and session handoff records where accessible.
- `docs/audits/0.49/CH00_BASELINE.md`.
- `docs/audits/0.49/CH01_EXPEDITION.md`.
- `docs/audits/0.49/FOUNDER_DECISIONS.md`.
- The 0.49 decision, requirement and gameplay-loop registers.
- Any additional chapter records created during the previous session.
- All implemented corrections, unfinished improvements and known deficiencies.
- Existing Studio test configuration and active gameplay feature profiles.

Determine precisely:

1. What was completed during 0.49.
2. What was partially implemented.
3. What remains unimplemented.
4. Which improvements have actual runtime evidence.
5. Which changes were only technically validated.
6. Which founder-reported defects remain unresolved.
7. Which implementations appear to address symptoms rather than underlying design problems.
8. Which gameplay improvements should be preserved and incorporated into Hollowmere production.
9. Which remaining requirements belong to later production stages.

Pay particular attention to:

- Expedition navigation.
- Waygate accessibility and presentation.
- Burglary and crime confirmation.
- Enemy readability.
- Tutorial interaction conflicts.
- Prologue camera corrections.
- Player identity selection.
- Quest comprehension.
- Loot discovery.
- Movement and broom flight.
- Spell targeting and projectile behavior.
- Enemy state instability and healing.
- NPC stacking.
- Incomplete heist production.
- Unfinished spatial surveys.
- Watch and arrest gameplay.

Do not blindly trust previous completion reports.

Inspect the actual implementation where necessary.

Preserve useful 0.49 improvements.

Reconsider inadequate implementations where their underlying design is flawed.

Do not restart 0.49 from scratch or continue its previous autonomous chapter sequence.

Integrate its applicable requirements and completed work into our new production methodology.

Produce a concise reconciliation report. Do not spend hours creating another exhaustive audit.

---

### 3. PRESERVE EXISTING WORK

Preserve the complete existing project.

Establish a safe checkpoint for completed and unfinished 0.49 work.

Do not discard uncommitted changes without inspecting and preserving them.

Establish a dedicated `development/hollowmere-production` branch and worktree from the appropriate preserved checkpoint.

Do not delete existing systems, content, maps, assets, documentation or repository history.

Reuse existing infrastructure wherever it is genuinely useful.

Existing implementations are not automatically correct.

You may substantially redesign, reconstruct or replace inadequate implementations while preserving approved gameplay requirements and necessary dependencies.

Do not merge into main, publish the game or create a release tag without my explicit approval.

---

### 4. EXCLUSIVE PRODUCTION FOCUS

Our immediate and exclusive primary production focus is Hollowmere.

The previous update-based roadmap is suspended.

We will combine the applicable gameplay refinement requirements from 0.49 with the applicable visual production requirements from 0.5.

Our intended major production order is:

1. Complete Hollowmere.
2. Complete the Wizard's Tavern.
3. Comprehensive spell and magical production.
4. Subsequent character, equipment, regional and gameplay production.

Do not independently expand production into Silverport, Moonspire, the Astral Dominion or residential neighborhoods.

Shared systems necessary to properly experience Hollowmere, including movement, combat, NPC behavior, representative spells and essential interfaces, may be developed earlier.

Do not preserve broken shared systems merely because their dedicated production stage comes later.

Hollowmere must establish the quality standard for the entire game.

---

### 5. HOLLOWMERE PRODUCTION STAGES

#### H01 — Geography, Terrain and World Composition

Establish Hollowmere's complete geographical and environmental identity.

Design its:

- Terrain.
- Elevation.
- Hills and valleys.
- Rivers and water features.
- Forests.
- Agricultural areas.
- Roads and paths.
- District geography.
- Major landmarks.
- Building plots.
- Traversal routes.
- Underground and vertical geography.
- Environmental composition.
- Regional lighting and atmosphere.

Review every existing Hollowmere district and its approved gameplay purpose before restructuring the map.

Do not blindly inherit the current greybox layout.

You have full creative authority to redesign Hollowmere's geographical composition.

Preserve its approved content, geographical scale and gameplay commitments.

Establish meaningful relationships between:

- Districts.
- Buildings.
- Natural environments.
- Enemy habitats.
- Settlements.
- Quest locations.
- Extraction gates.
- Landmarks.
- Roads.
- Infiltration routes.
- Points of interest.

Avoid:

- Repetitive grid layouts.
- Excessively straight and unnatural roads.
- Randomly distributed buildings.
- Artificially enlarged structures.
- Excessive empty terrain.
- Meaningless decorative clutter.
- Incoherent geographical relationships.
- Vegetation that obstructs gameplay.
- Fog that makes navigation unnecessarily difficult.

Develop a believable magical region with distinct areas, intentional sightlines and meaningful exploration.

Use actual Blender and Roblox Studio results.

Review aerial composition, ground-level perspectives, geographical scale, traversal and environmental readability.

I must be able to walk through the developing landscape in Studio.

Stop for founder approval before proceeding to H02.

#### H02 — Architecture and Interiors

Develop Hollowmere's buildings gradually.

Begin with one representative building and establish the architectural quality standard.

Develop believable:

- Structural proportions.
- Floor plans.
- Walls.
- Roofs.
- Windows.
- Doors.
- Entrances.
- Internal circulation.
- Stairs.
- Materials.
- Furniture.
- Exterior details.
- Functional interiors.

Buildings must have coherent relationships between their exteriors and interiors.

Windows should correspond to plausible interior positions.

Doors should lead somewhere meaningful.

Stairs should connect actual levels.

Furniture should serve a believable purpose.

Every building intended to be enterable must possess a coherent and functional interior.

Do not generate decorative boxes and disguise them with superficial ornamentation.

Do not assume existing room sizes or building dimensions must be preserved.

Reconstruct inadequate buildings entirely where necessary.

Create meaningful architectural variety.

Develop the complete region's buildings and interiors in manageable batches after representative quality is approved.

Preserve appropriate spaces for NPCs, enemies, quests, containers, furniture and environmental interactions.

Stop at agreed founder review points.

#### H03 — Environmental Art and Life

Develop Hollowmere's:

- Vegetation.
- Materials.
- Furniture.
- Props.
- Lighting.
- Water.
- Environmental details.
- Atmospheric presentation.
- Environmental movement.
- Environmental storytelling.

Make the environment feel coherent, inhabited and magical.

Grass and fog must not obstruct combat, aiming, interaction visibility or navigation.

Use believable visual storytelling rather than excessive floating text.

Avoid meaningless ornamentation and repetitive procedural decoration.

Validate actual player viewpoints rather than attractive aerial renders alone.

#### H04 — Player Experience and Traversal

Establish excellent player movement and controls within Hollowmere.

Correct and refine:

- Camera behavior.
- Walking.
- Sprinting.
- Jumping.
- Dodging.
- Climbing.
- Broom movement.
- Horizontal and vertical flight controls.
- Collision.
- Interaction targeting.
- Environmental obstruction.
- Player readability.
- Movement responsiveness.

Investigate the founder-reported broom defect where flight appeared limited to upward and downward movement.

Develop representative character presentation sufficient to assess the actual player experience.

Do not postpone fundamental movement and camera problems until later character production.

Traversal must feel natural, responsive and reliable.

#### H05 — Combat, Enemies and Bosses

Establish satisfying representative spellcasting and combat.

Use enough representative spells to properly experience every Hollowmere encounter.

Correct:

- Projectile origins.
- Camera targeting.
- Aim behavior.
- Raycasting.
- Collision filtering.
- Cooldown prediction.
- Casting responsiveness.
- Hit feedback.
- Environmental obstruction.
- Combat readability.

Decorative grass must not incorrectly obstruct spells.

Projectiles must not repeatedly become stuck in the ground due to inadequate casting or targeting implementation.

Rejected casts must not create misleading phantom projectiles or successful-cast feedback.

Investigate excessive enemy healing, regeneration, disengagement and encounter resets.

Correct unstable enemy state transitions.

Enemies must exhibit coherent, readable and intentional behavior rather than rapidly oscillating between states.

Establish:

- Understandable attack preparation.
- Meaningful attack commitment.
- Appropriate recovery.
- Legitimate vulnerability windows.
- Consistent movement.
- Readable intent.
- Meaningful counterplay.
- Satisfying impacts and victories.

Do not merely hide unstable behavior behind improved animations or interface changes.

Develop and personally play every Hollowmere enemy and boss encounter.

Evaluate whether each encounter is actually enjoyable, not merely technically functional.

I will personally inspect and fight every Hollowmere boss.

#### H06 — NPCs and Interactions

Develop every applicable Hollowmere NPC's:

- Placement.
- Appearance.
- Movement.
- Idle behavior.
- Dialogue.
- Personality.
- Interaction presentation.
- Functional responsibilities.

Correct NPC stacking, intersecting characters, shared spawn positions, unnatural movement and conflicting destinations.

NPCs must belong naturally within their environments.

Merchants should have appropriate merchant spaces.

Workers should have appropriate working environments.

Quest characters should occupy believable locations.

Interaction prompts must respect appropriate distance, visibility and physical obstruction.

Loot and interaction prompts must not incorrectly appear through walls.

Do not expose internal implementation terminology.

Make interactions understandable without requiring players to read design documentation.

Avoid unnecessary floating labels and intrusive contextual interfaces.

#### H07 — Loot, Building Exploration and Burglary

Develop satisfying:

- Building exploration.
- Container placement.
- Searching.
- Item discovery.
- Loot reveals.
- Reward distribution.
- Infiltration.
- Burglary.
- Heists.
- Criminal consequences.

Do not reveal container contents prematurely through proximity prompts.

Investigate actual container contents and reward distributions, including the founder observation that containers rarely appeared to contain more than two items.

Establish meaningful differentiation between container types, locations, risks and expected rewards.

Preserve anticipation and sequential item discovery.

Make valuable discoveries feel rewarding.

Develop meaningful infiltration routes and guarded locations.

Ensure windows, alternative entrances and magical interactions have legitimate and understandable gameplay purposes.

Reconcile unfinished 0.49 heist work.

Preserve approved risk, reward, lawful choices and criminal consequences.

Ensure buildings are genuinely interesting to explore rather than merely containing functioning loot sockets.

#### H08 — Quests, Events, Secrets and Discoveries

Develop and personally experience every applicable Hollowmere:

- Quest.
- Contract interaction.
- Secret.
- Environmental discovery.
- Event.
- Puzzle.
- Deep expedition.
- Magical environmental interaction.

Ensure objectives are understandable through natural gameplay.

Do not solve confusion merely by adding more text or floating labels.

Provide coherent environmental interactions, meaningful discoveries and appropriate rewards.

Correct inadequate quest interfaces, objective lifecycle and activity presentation.

Investigate The Last Harvest and other founder-reported confusing activities.

Ensure stopping or abandoning an activity correctly clears obsolete contextual presentation.

Make district permits and access conditions understandable through appropriate interaction design.

Players must understand:

- What they are attempting.
- Why it matters.
- How to interact.
- What choices are available.
- What risks exist.
- What rewards or consequences follow.

Do not assume a mechanically functional quest is an enjoyable quest.

#### H09 — Extraction and Regional Integration

Develop the complete Hollowmere expedition experience.

Verify and refine:

- Expedition preparation.
- Entry.
- Exploration.
- Combat.
- Lawful activities.
- Criminal activities.
- Watch interactions.
- Arrest.
- Loot discovery.
- Navigation.
- Waygates.
- Extraction conditions.
- Extraction presentation.
- Defeat.
- Recovery.
- Inventory.
- Reward settlement.
- Meaningful next steps.

Preserve useful improvements already implemented during 0.49.

Design permanent gameplay interfaces around ordinary repeatable gameplay, not temporary tutorial circumstances.

The tutorial happens once.

Expeditions happen repeatedly.

Temporary onboarding elements must accommodate the normal player experience rather than dictate permanent HUD design.

Play complete natural expeditions using legitimate controls.

Do not substitute isolated service calls, developer teleports or artificial inventory grants for actual connected gameplay verification.

Such tools remain acceptable for diagnosis and controlled testing when clearly distinguished from normal gameplay.

#### H10 — Complete Hollowmere Founder Acceptance

We will personally experience the complete region.

I will:

- Explore its districts.
- Walk its roads.
- Enter its buildings.
- Inspect its interiors.
- Fly through its environments.
- Interact with its NPCs.
- Fight its enemies.
- Fight every boss.
- Attempt its quests and activities.
- Investigate its discoveries.
- Search its containers.
- Attempt its heists.
- Experience its criminal and lawful gameplay.
- Use its extraction routes.
- Complete full expeditions.

Correct deficiencies discovered during these sessions.

Do not declare Hollowmere complete until I explicitly accept it.

Do not proceed into Wizard's Tavern production without my authorization.

---

### 6. ARTISTIC PRODUCTION REQUIREMENTS

Use the 0.5 Master Bible and approved visual references as the primary artistic foundation.

Preserve the intended highly stylized, premium magical RPG identity while remaining recognizably Roblox.

Use the installed Blender production skills, Roblox environment skills and artistic taste skills where appropriate.

Use:

- Blender MCP for interactive construction and inspection.
- Local Python and Blender background execution for repeatable operations.
- Geometry Nodes where they genuinely improve production.
- Roblox Studio MCP for actual in-game inspection and verification.
- Existing local reference images and approved production documents.

Do not require Chrome integration, browser automation or external paid generation services.

Work using the available local production toolchain.

Audit third-party skills before executing their bundled scripts.

Do not blindly follow generic third-party artistic conventions.

Arcane Extraction's approved artistic direction takes precedence.

Reject:

- Generic AI-generated appearance.
- Primitive assemblies presented as finished models.
- Meaningless ornamentation.
- Repetitive geometry.
- Unnatural layouts.
- Incoherent architecture.
- Visually inadequate materials.
- Poorly proportioned objects.
- Clipping and floating geometry.
- Artificial-looking environmental composition.

Procedural generation is a production technique, not a substitute for artistic judgment.

Establish precise dimensions, proportions, construction rules and production specifications before scaling reusable generators.

Inspect actual rendered output.

Where procedural generation produces inadequate results, use bespoke modeling or alternative construction techniques.

---

### 7. COLLABORATIVE DEVELOPMENT RULES

This is no longer an autonomous mass-production exercise.

Work with me incrementally.

- Present actual artistic alternatives when meaningful.
- Establish representative quality before expanding production.
- Show actual Blender renders and Studio screenshots.
- Allow me to inspect and walk through implemented results.
- Incorporate my feedback.
- Stop at major production-stage approval gates.
- Do not automatically proceed into subsequent stages.
- Do not claim completion based on automated tests or written reports alone.

I do not want hundreds of assets produced before inspecting the first representative asset.

I do not want beautiful reference images followed by mediocre actual implementation.

I do not want superficial changes made merely to satisfy individual written requirements.

Actual in-game quality is the standard.

You retain creative and technical responsibility for ordinary production decisions.

Do not interrupt me for trivial implementation details.

However, major artistic direction, geographical composition, architectural quality, gameplay experience and production-stage acceptance remain subject to my personal review.

---

### 8. DESIGN THE GAME, NOT THE TEST SCENARIO

Do not blindly interpret existing implementations or individual test circumstances as authoritative design.

Understand the actual purpose of each mechanic before changing it.

For significant design decisions, consider:

- What the player sees.
- What the player understands.
- What the player can do.
- Why the interaction exists.
- How frequently the interaction occurs.
- Whether it is a temporary or permanent gameplay state.
- Whether it is enjoyable.
- Whether it creates unnecessary frustration.
- Whether it communicates naturally.
- Whether the implementation is coherent with the rest of the game.

Do not solve every readability problem by adding text.

Do not solve every interface conflict by moving individual panels.

Do not solve every navigation problem by adding another marker.

Do not solve every balance problem by reducing enemy health.

Do not solve complexity by deleting approved functionality.

Do not preserve a bad implementation merely because it satisfies its automated tests.

Correct underlying design and implementation deficiencies.

---

### 9. TESTING AND DEVELOPMENT EFFICIENCY

Prioritize actual gameplay and visual inspection.

I want substantial in-game testing, exploration and personal playthroughs.

I do not want the complete automated regression suite executed after every individual correction.

- Run targeted automated tests during implementation.
- Batch related changes.
- Run full regression suites at significant integration checkpoints and major production-stage boundaries.
- Preserve security, persistence, economy integrity and relevant regression protection.
- Do not weaken existing tests.
- Do not spend excessive time producing administrative documentation.
- Reuse valid existing evidence where appropriate.
- Use focused agents for independent tasks where beneficial.
- Maintain concise continuation records for future sessions.

Use Studio to assess the complete experience rather than only carefully controlled scenarios.

Play naturally and investigate unexpected deficiencies.

Pay attention to problems outside the immediate objective and record them for appropriate correction.

Actual gameplay quality takes precedence over completion statistics.

Passing thousands of tests does not establish that the game is enjoyable.

---

### 10. PRODUCTION CONTINUITY

Maintain concise persistent records containing:

- Current branch and commit.
- Active Hollowmere production stage.
- Completed and accepted work.
- Founder feedback.
- Established artistic decisions.
- Reusable production methods.
- Existing gameplay dependencies.
- Unresolved deficiencies.
- Pending improvements.
- Next intended action.

Preserve reversible checkpoints.

Commit coherent work at appropriate intervals.

Avoid repeatedly loading the entire Master Bible.

Fresh sessions must be able to resume the current production stage without reconstructing the complete project history.

Do not lose or silently override previously accepted founder decisions.

---

### 11. PRODUCTION PRINCIPLE

Make things properly, one stage at a time.

I would rather rebuild an inadequate system than preserve it because substantial time was previously invested in it.

The objective is not to finish quickly.

The objective is to create a magical world that I genuinely enjoy exploring and playing.

Hollowmere must establish the artistic, architectural, environmental and gameplay quality standard for the entire game.

The entire region must eventually feel like a coherent world rather than a collection of independently implemented systems.

We will only expand after establishing that quality.

---

### 12. BEGIN EXECUTION

Perform the following initial actions:

1. Verify the current repository and all relevant worktrees.
2. Inspect what was actually completed during 0.49.
3. Preserve completed and unfinished 0.49 work.
4. Reconcile applicable 0.49 improvements and outstanding requirements with Hollowmere production.
5. Establish the dedicated Hollowmere production branch and worktree.
6. Locate the authoritative 0.5 Master Bible and original approved visual references.
7. Verify the installed Blender and Roblox production skills.
8. Verify Blender and Roblox Studio MCP connections.
9. Start Rojo for the correct production worktree and allow me to connect Studio.
10. Inspect Hollowmere's existing geographical layout, districts, dimensions and gameplay dependencies.
11. Begin H01 only.

Provide a concise initial reconciliation summary and proceed into Hollowmere geography and terrain design.

Do not begin mass-producing buildings, NPCs, spells or unrelated assets.

Do not require Chrome or browser integration.

Work collaboratively with me.

Our first objective is establishing a Hollowmere landscape and settlement layout that I genuinely love.

Magic comes at a price.

### A2 — H01 rejection (message 1825)

<!-- verbatim founder text below; do not edit -->

H01 — REJECTED. Major artistic and geographical revision required.

I have personally reviewed the landscape in Studio. I am extremely dissatisfied with the result.

I understand that the buildings, trees, bridges and other assets are placeholders. My criticism is directed at the geography and environmental composition itself.

It still looks like a generic procedurally generated Roblox heightmap rather than a professionally designed fantasy landscape.

I want a substantial redesign, not another minor adjustment to terrain elevation, colors or fog.

##### Required improvements

- Dramatically improve the natural shape and composition of the landscape.
- Create organically connected hills, valleys, ridges, meadows and riverbanks.
- Eliminate artificial-looking cliff walls, abrupt terrain transitions and repetitive landforms.
- Make the river feel naturally embedded within the geography.
- Create interesting winding roads with believable gradients and destinations.
- Establish distinctive geographical features that make individual districts memorable.
- Create deliberate sightlines, scenic viewpoints and visually interesting approaches to landmarks.
- Improve the relationship between foreground, middle ground and distant scenery.
- Avoid the appearance of a rectangular terrain slab surrounded by empty space.
- Make the landscape feel expansive, natural, inviting and worth exploring.
- Preserve gameplay accessibility without making the entire landscape artificially flat.

##### Artistic methodology

Actively load and apply design-taste, roblox-world-builder and the relevant Blender environment skills.

Re-examine VB01 and VB04 closely.

Do not simply extract their color palettes. Study their composition, geographical relationships, visual depth, proportions and environmental character.

Use your creative authority to fundamentally revise the current generator or replace its methodology if necessary.

Explore substantially different geographical compositions rather than repeatedly adjusting the same underlying heightmap.

Do not settle for the first technically functional result.

##### Quality expectations

I am not expecting finished architecture or vegetation during H01.

However, I am expecting the landscape itself to possess strong artistic direction. Even with temporary assets, the geographical composition should make me excited to explore the region.

Use temporary vegetation and landmark silhouettes intelligently to demonstrate the intended final composition.

Inspect the result from actual player height. Walk a character through the landscape rather than relying exclusively on aerial renders and camera flythroughs.

For this revision, prioritize artistic quality over execution speed, documentation and automated test counts.

Do not merely describe why the revised geography is better. Demonstrate it in Blender and Roblox Studio.

Continue working on H01. Do not begin H02.

I want a dramatically better Hollowmere, not a marginally improved version of the current one.

### A3 — H01v2 approval, H02 start (message 3092)

<!-- verbatim founder text below; do not edit -->

approve 


H01v2 — Approved as the geographical foundation.

This approval does not constitute final artistic acceptance of the placeholder trees, vegetation, bridges, waterfalls, rock formations, materials or lighting.

Carry all identified weaknesses and traversal issues into the appropriate subsequent production stages. Terrain refinement remains authorized throughout architectural and environmental production.

Proceed to H02.

Begin with ONE fully developed, production-quality representative Hollowmere cottage, including its complete exterior, materials and furnished functional interior.

Actively use the relevant Blender modeling skills, blender-game-artist, design-taste and the approved 0.5 architectural and material references.

I want to see genuine artistic modeling, not another greybox with decorative parts attached.

Show me the completed model from multiple angles in Blender and its actual appearance in Roblox Studio.

Stop for my approval before scaling architectural production.

### A4 — H02 v005 approval + 12-section scope reconciliation (message 5635)

<!-- verbatim founder text below; do not edit -->

H02 golden-sample cottage v005 — Approved as the architectural and technical quality foundation, subject to minor artistic and technical refinements.

I am very pleased with the result in Roblox Studio. This is a substantial improvement over our previous architecture.

Preserve the successful construction techniques, custom materials, functional furnished interiors and gameplay integration.

Resolve the identified geometry defects, slate intersections, window artifacts and other visible construction issues. Improve small props, material variation and weathering where appropriate. Assign global lighting and atmospheric refinements to H03.

Establish reliable asset persistence, source preservation and reproducible Studio reconstruction. The finished architecture must not depend on an open Studio session or irreplaceable untracked local files.

Preserve the reported gameplay functionality and investigate the unexplained character knockdown when appropriate.

Mobile performance and representative settlement performance remain open validation requirements.

This approval establishes the architectural quality standard, not approval of the current settlement layout or authorization to duplicate this cottage throughout Hollowmere.

Before scaling production, execute the following complete production scope and settlement reconciliation.




### Hollowmere — Golden Sample Review & Complete Production Scope Reconciliation

#### 1. Founder feedback on the H02 golden-sample cottage

The cottage is a substantial improvement over the previous architectural implementation. I am very pleased with the direction, the custom Blender geometry, the furnished interior, the architectural details and its actual appearance in Roblox Studio.

This establishes a promising architectural quality foundation for Hollowmere.

However, identify and address the following remaining artistic weaknesses before establishing the definitive golden-sample standard:

- Interior lighting is excessively bright, orange and uniform. Develop softer, more natural and localized illumination, with meaningful shadows and contrast.
- Wood materials are oversaturated and sometimes appear excessively orange.
- Plaster surfaces are too uniformly white and could benefit from subtle texture, tonal variation and weathering.
- Small props, particularly flowers, herbs, food and some decorative objects, remain overly primitive.
- Window lattice geometry appears to contain visual artifacts in certain views. Investigate and correct them.
- Some side elevations feel empty and could benefit from appropriate architectural or environmental detailing.
- Introduce additional roof slate variation, handcrafted timber irregularity and convincing signs of habitation where appropriate.
- Resolve visible clipping, unintended gaps, roof intersections, floor coverage and other geometry defects.
- Ensure furniture, doors, windows and containers have appropriate proportions, collision and interaction behavior.

Distinguish improvements that belong to H02 from global lighting, vegetation, atmosphere and environmental improvements scheduled for H03.

Do not unnecessarily rebuild a successful cottage. Refine what already works.

The cottage establishes the quality standard, not a universal architectural template.

#### 2. Mandatory settlement planning — build real villages

This is a major production requirement.

The current H01v2 placeholder building placements are not approved as final settlement layouts. During personal exploration, I noticed buildings positioned awkwardly, including buildings intersecting roads.

Do not simply replace existing massing blocks with finished Blender models at their current coordinates.

Before scaling architectural production, consolidate individual buildings into coherent, believable settlements.

Treat each village, hamlet, farmstead and district as a complete designed environment rather than a collection of independently generated assets.

##### Settlement composition

Design:

- Naturally arranged streets and winding pedestrian paths.
- Village squares and recognizable communal spaces.
- Appropriate building frontage and orientation.
- Shops positioned along commercially sensible routes.
- Inns with welcoming entrances, outdoor seating, service areas and surrounding spaces appropriate to their function.
- Residential gardens, backyards, courtyards and private spaces.
- Farmhouses connected logically to barns, stables, fields and agricultural yards.
- Workshops with appropriate exterior working areas.
- Wells, fences, gates, retaining walls and other village infrastructure.
- Natural transitions between settlements, farmland, forests and waterways.
- District entrances and memorable landmarks.
- Meaningful alleys, shortcuts, hidden routes and exploration opportunities.

Avoid:

- Buildings intersecting roads.
- Identical buildings arranged in repetitive rows.
- Entrances facing inaccessible terrain.
- Buildings floating above or clipping into the landscape.
- Arbitrarily scattered buildings without geographical or social relationships.
- Empty spaces that exist only because placeholders were previously positioned there.
- Settlements that resemble asset showcases rather than inhabited places.

##### Spatial creative authority

You are explicitly authorized to:

- Relocate and rotate buildings.
- Change building dimensions and footprints.
- Redesign individual plots.
- Reroute roads and paths.
- Adjust terrain elevation locally.
- Reconfigure gardens and courtyards.
- Change settlement density.
- Improve bridge connections.
- Reorganize NPC and gameplay interaction placements.
- Consolidate the placement of existing canonical content into coherent villages.

Preserve required gameplay content, district identities and important geographical relationships.

The approved H01v2 geographical composition remains the foundation, but its local terrain, roads and building placements are editable.

##### Settlement-level production

Do not evaluate buildings exclusively in isolation.

For each settlement, establish its overall spatial plan, architectural diversity, circulation, NPC relationships, gameplay dependencies and environmental storytelling.

Produce representative in-game street-level and aerial views during construction.

The acceptance standard is a coherent, beautiful, functional settlement — not merely a collection of individually approved buildings.

#### 3. Architectural diversity

Confirm that the golden-sample cottage establishes reusable construction techniques, material standards and artistic quality rather than a single building template.

Architectural production must account for the actual purpose of each canonical building, including:

- Small cottages and larger residential houses.
- Long farmhouses and irregular residential buildings.
- Shops and workshops.
- Inns and hospitality buildings.
- Barns, stables and agricultural buildings.
- Gardens, courtyards and working yards.
- Mills and agricultural infrastructure.
- Chapels and religious buildings.
- Manors and wealthy residences.
- Watch and administrative buildings.
- Harbour buildings.
- Unique, magical and quest-specific locations.

Introduce meaningful variation in:

- Building dimensions and footprints.
- Roof configurations.
- Silhouettes and heights.
- Floor counts.
- Extensions and annexes.
- Window and entrance configurations.
- Interior room arrangements.
- Furniture and decorative objects.
- Materials, colors and weathering.
- Exterior gardens and surrounding spaces.

Reuse individual components and construction techniques intelligently, but avoid obvious duplication of complete buildings.

Each important building should possess a recognizable identity.

#### 4. NPC personality and environmental storytelling

Confirm that architectural design will reflect the canonical inhabitants of each relevant building.

Before designing a location, consult its associated NPCs and existing design specifications, including:

- Personality and backstory.
- Occupation and daily activities.
- Wealth and social standing.
- Relationships and household composition.
- Magical specialization, where applicable.
- Associated quests, secrets and dialogue.
- Existing possessions and loot.
- Habits and motivations.

Translate these characteristics into architecture, furniture, decorations, personal belongings, storage arrangements, gardens, maintenance conditions and environmental storytelling.

A wealthy merchant's home should not feel like a poor farmer's cottage. An herbalist's home should not feel like a Watch officer's residence. A suspicious or secretive character may have different security arrangements and private spaces.

These are illustrative principles, not authorization to invent contradictory NPC identities.

Players should be able to learn something about an inhabitant simply by exploring their home.

Use the existing canonical personalities and gameplay content as the basis.

#### 5. Underground environments

During my personal exploration of the H01v2 landscape preview, I found no visible underground environments.

Confirm whether underground construction is intentionally deferred to later production stages.

Audit all approved Hollowmere requirements concerning:

- Basements and cellars.
- Natural caves and caverns.
- Underground tunnels and passages.
- Secret rooms and entrances.
- Underground vaults.
- Underground quests, secrets, loot and encounters.
- Underground enemy and boss locations.
- Connections between surface and underground locations.

Identify the planned production stage for every relevant canonical requirement.

Confirm that the removal of micro-dungeons in 0.47 did not accidentally remove ordinary underground environments.

Coordinate underground spatial planning with settlement layouts, building foundations, terrain depth, rivers, lakes, cliffs and traversal requirements.

It is acceptable to construct basements and tunnels alongside their associated buildings. It is not acceptable to discover after architectural production that required underground spaces can no longer be accommodated.

Do not introduce unnecessary additional stages or replacement micro-dungeons.

If underground requirements are already properly scheduled, preserve the current roadmap.

#### 6. Existing gameplay and code reconciliation

Every building, settlement and location must be reconciled against the existing implementation and all approved gameplay requirements before production.

This includes:

- NPC placements, schedules and interactions.
- Quest objectives and interaction locations.
- Loot containers, contents and accessibility.
- Burglary and theft mechanics.
- Doors, windows and alternative entrances.
- Locks, security and restricted areas.
- Hidden passages and secrets.
- Puzzles and environmental interactions.
- Enemy and boss encounters.
- Law and Watch mechanics.
- Player traversal and broom accessibility.
- Extraction mechanics.
- Existing persistent identifiers and saved player data dependencies.

Preserve intended gameplay functionality, but do not constrain new architecture to the exact dimensions, coordinates or floor plans of outdated greyboxes.

Adapt the implementation to the improved architecture, rather than sacrificing architectural quality to accommodate placeholder geometry.

Ensure all required interactions are physically meaningful within the new environment.

Furniture and environmental objects should represent their actual gameplay purposes wherever appropriate.

Do not silently remove, simplify or invalidate existing gameplay content because it is inconvenient to integrate.

#### 7. Environmental atmosphere and world life

Confirm which production stages are responsible for making Hollowmere feel alive.

Account for:

- Chimney smoke with appropriate time-of-day and occupancy behavior.
- Fireplace flames, embers and smoke.
- Warm illuminated windows at night.
- Interior and exterior lanterns.
- Localized light sources and believable light falloff.
- Dynamic day/night lighting.
- Appropriate changes in village atmosphere throughout the day.
- Waterfall foam, mist and spray.
- Flowing water and natural shoreline effects.
- Moving vegetation and wind effects.
- Weather and environmental particles.
- Fireflies and appropriate magical particles.
- Dust, drifting leaves and other subtle environmental effects.
- Ambient environmental sounds.
- District-specific atmosphere.
- NPC activity and visible signs of habitation.
- Performance-conscious PC and mobile scalability.

Prepare appropriate attachment points and architectural integration for these effects during H02 wherever necessary.

Do not require architectural reconstruction later simply because the necessary lantern, chimney, fireplace or window-light integration was overlooked.

Hollowmere should feel like an inhabited fantasy world rather than a static collection of buildings.

#### 8. Environmental art and visual cohesion

The current H01v2 environment is a geographical foundation, not an accepted final artistic environment.

Ensure the roadmap explicitly covers:

- Replacement of all placeholder vegetation.
- Properly modeled and varied tree species.
- Natural forest composition.
- Bushes, flowers, grass and ground cover.
- Detailed and believable rock formations.
- Refined riverbanks, coastlines and lake shores.
- Beautiful waterfalls.
- Proper bridges and constructed infrastructure.
- Natural road surfaces and transitions.
- Agricultural fields that look genuinely cultivated.
- Gardens and planted spaces.
- Environmental props and storytelling.
- Improved atmosphere, shadows and lighting.
- Reduction of excessively washed-out haze.
- Cohesive material treatments across architecture and natural environments.

Use the approved 0.5 references as the artistic benchmark.

Terrain refinement remains authorized wherever necessary to integrate architecture and environmental art.

Buildings, landscape, vegetation, characters and lighting should ultimately belong to the same coherent visual world.

#### 9. Asset quality and performance

The current cottage contains approximately 87,600 triangles. Individual meshes are reportedly within Roblox's per-mesh limits.

However, individual mesh compliance does not establish acceptable whole-world performance.

Before scaling architecture:

- Establish a reusable architectural optimization pipeline.
- Evaluate the cumulative cost of fully populated settlements.
- Identify geometry that can be simplified without meaningful visual degradation.
- Use appropriate mesh reuse and instancing where beneficial.
- Evaluate appropriate levels of detail.
- Optimize texture reuse, material organization and asset memory.
- Separate collision requirements from decorative visual geometry.
- Account for interior visibility and streaming.
- Preserve PC and mobile compatibility.
- Consider the combined cost of architecture, vegetation, NPCs, enemies, spells, particles and dynamic lighting.

Do not arbitrarily reduce visual quality merely to achieve speculative triangle targets.

Establish performance requirements through meaningful measurements and representative in-game testing.

The objective is a beautiful world that remains genuinely playable.

#### 10. Complete H01–H10 roadmap reconciliation

Review the complete region-first production roadmap against:

- The accepted gameplay baseline.
- Existing repository implementation.
- Approved 0.47 requirements.
- Approved 0.48 requirements.
- Approved 0.49 requirements.
- The latest 0.5 Master Bible and visual references.
- Current Hollowmere production documents.
- Founder decisions made during H01 and H02.

Identify whether any canonical content, gameplay systems, visual requirements or important dependencies have accidentally been omitted from the new production approach.

Pay particular attention to requirements spanning multiple stages that could otherwise fall between them.

Verify that the final Hollowmere acceptance gate includes:

- Complete geographical and underground exploration.
- Coherent settlements.
- Diverse and fully functional architecture.
- Beautiful environmental art.
- Atmospheric lighting and world life.
- Meaningful NPC personalities and interactions.
- Existing gameplay content.
- Combat and enemy encounters.
- Quests, secrets, loot and exploration.
- Crime, law and extraction mechanics.
- Actual founder playtesting.

#### 11. Required verification report

Provide a concise, evidence-based report containing:

1. What is already implemented.
2. What is explicitly scheduled for later stages.
3. What is partially covered or insufficiently specified.
4. What is genuinely missing.
5. The authoritative source files supporting your conclusions.
6. Necessary corrections before architectural production scales.
7. An updated H01–H10 responsibility matrix where genuine gaps exist.
8. Your proposed settlement-level architectural production methodology.
9. Remaining golden-sample refinements and their assigned production stages.
10. Your approach to architectural optimization and representative settlement performance validation.

Do not simply reassure me that everything will be covered.

Verify against the actual repository, approved Bibles and current production documents.

Distinguish canonical requirements from your proposed creative improvements.

#### 12. Execution constraints

Preserve the approved H01v2 geographical foundation and the successful H02 cottage direction.

Do not unnecessarily restart accepted work, introduce redundant production stages, create excessive documentation or run unrelated full test suites.

Maintain your existing executive creative authority and actively use relevant installed artistic, Blender and Roblox production skills.

Prioritize actual artistic results, believable environments and functional gameplay.

Do not scale architectural production until the golden-sample review and this scope reconciliation are complete.

The objective is not merely to create beautiful individual assets.

The objective is to create beautiful, coherent, inhabited and explorable fantasy settlements that preserve and enhance the full depth of Arcane Extraction.

### A5 — Executive production decisions & contract reconciliation (message 7027)

<!-- verbatim founder text below; do not edit -->

### Hollowmere — Executive Production Decisions & Mandatory Contract Reconciliation

#### 1. Founder decisions

The reconciliation report is provisionally accepted, subject to complete verification against my previous 12-section production scope prompt.

My decisions are:

1. Approve migration of the actual gameplay world onto H01v2 at the end of H02. H03–H10 must operate on the real integrated Hollowmere rather than an isolated visual preview.

2. Willowbrook will be produced separately after Wizard's Tavern and before full spell production. Preserve its existing canonical requirements.

3. Do not publish a private mobile test place yet. Continue with available Studio performance validation. Real-device validation remains an explicit open acceptance gate.

4. Approve v006 cottage refinements, followed by the settlement masterplan for Village Square and Market Street. Obtain founder approval of the masterplan before architectural batch production.

5. Approve reusable architectural construction techniques, shared assets, optimization and appropriate streaming, subject to the artistic quality requirements below.

6. Regarding the unexplained character knockdown, I remember a cottage playtest in which opening a chest triggered a mimic encounter and the player died. Check existing evidence for whether this explains the incident. Do not spend further production time extensively investigating it. Retain diagnostic logging and deferred validation if the cause remains unconfirmed.

7. Preserve the reproducible asset pipeline, source files, textures, uploaded asset references and reconstruction procedures.

#### 2. Mandatory recovery of the previous founder directive

My previous comprehensive 12-section prompt, titled "Hollowmere — Golden Sample Review & Complete Production Scope Reconciliation", remains fully binding.

Your latest summary addressed many technical and canonical reconciliation requirements, but did not explicitly demonstrate coverage of every artistic, architectural, environmental storytelling and settlement requirement.

Recover that complete directive from the conversation transcript.

Do not rely exclusively on your latest summary, compacted context, memory notes or RECONCILIATION.md.

Compare the complete original directive against:

- RECONCILIATION.md.
- PRODUCTION.md.
- The current H01–H10 roadmap.
- Existing architectural production contracts.
- The latest 0.5 Master Bible.
- Current implementation and planned production work.

Identify anything that was omitted, insufficiently specified, summarized away or unintentionally deferred without an assigned production stage.

If the original directive cannot be recovered in full, explicitly report that limitation. Do not silently reconstruct missing requirements from memory and claim complete coverage.

#### 3. Persistent production contract

Create a consolidated, authoritative founder production contract within docs/production/hollowmere/.

Suggested filename:

FOUNDER_PRODUCTION_CONTRACT.md

This document must preserve the complete substance of:

- The original H01–H10 production directive.
- The H01v2 approval and its limitations.
- The H02 golden-sample approval and required refinements.
- My complete previous 12-section scope reconciliation directive.
- All findings from RECONCILIATION.md.
- The decisions and requirements in this message.

Use explicit requirement identifiers and assigned production stages.

Every requirement must have an identifiable implementation or acceptance obligation.

Update the relevant repository entry points, including CLAUDE.md and PRODUCTION.md, so future sessions know that this contract is mandatory reading before beginning Hollowmere production.

Context compaction, session restarts and agent delegation must not result in the loss of founder requirements.

Delegated agents must receive the relevant portions of this contract, rather than generic asset-generation instructions.

Do not create excessive disconnected documentation. Consolidate the requirements into a single authoritative production contract with references to existing detailed specifications.

#### 4. Artistic quality is non-negotiable

The current golden-sample cottage is a promising artistic foundation. Do not degrade it merely to achieve a numerical optimization target.

I explicitly reject any interpretation of the proposed 35,000-triangle budget as a hard cap that overrides artistic quality.

35,000 triangles is an optimization investigation target for a cottage-sized asset, not a mandatory maximum.

The finished world must remain beautiful, richly detailed, highly stylized and visually competitive.

Do not:

- Remove architectural details simply to reduce triangle counts.
- Replace carefully modeled assets with crude primitive assemblies.
- Flatten interesting silhouettes.
- Simplify all buildings into rectangular forms.
- Remove meaningful interior furnishings.
- Reduce material quality unnecessarily.
- Replace recognizable artistic geometry with unconvincing flat textures.
- Remove environmental detail indiscriminately.
- Make the world look generic or low quality to satisfy speculative performance budgets.
- Treat a low triangle count as evidence of artistic success.

Optimization must be intelligent and visually conservative.

##### Preferred optimization methods

Investigate:

- Removing hidden and genuinely unnecessary geometry.
- Eliminating redundant vertices and faces.
- Optimizing bevel segments where visual differences are negligible.
- Appropriate retopology.
- Baking sufficiently small surface details into normal maps.
- Reusable modular meshes.
- Shared materials and texture atlases.
- Mesh instancing where appropriate.
- Distance-based levels of detail.
- Appropriate interior streaming and visibility management.
- Simplified collision meshes.
- Efficient material organization.
- Appropriate texture resolution and memory management.
- Device-specific rendering scalability.
- Efficient particles, lighting and environmental effects.

Preserve detailed silhouettes, important architectural geometry and recognizable artistic identity.

##### Visual comparison requirement

Whenever substantial optimization is performed, compare the original and optimized assets from representative viewpoints:

- Player-height exterior.
- Close-up exterior.
- Interior.
- Typical gameplay camera distance.
- Aerial or distant view.
- Relevant lighting conditions.

An optimized asset should retain the original asset's visual appeal and important details.

If reaching a numerical target requires a noticeable visual downgrade, reconsider the target or optimization technique.

##### Complexity allocation

Different assets warrant different levels of complexity.

A small storage shed, ordinary cottage, large inn, chapel, mill, grand manor and magical landmark should not receive identical geometry budgets.

Allocate complexity according to:

- Architectural importance.
- Physical size.
- Player proximity.
- Visual prominence.
- Interior accessibility.
- Gameplay relevance.
- Frequency of reuse.
- Measured rendering performance.

The existing 87,562-triangle cottage is not automatically unacceptable simply because of its triangle count.

Measure actual performance and optimize responsibly.

The final goal is excellent visual quality and genuine playability, not impressive optimization statistics.

#### 5. Real settlements, not scattered finished assets

Reconfirm that H02 production will be organized around coherent settlements.

The approximately 30 decorative H01v2 placeholder buildings are not an approved canonical settlement layout.

Do not replace them one by one without reconsidering the entire spatial arrangement.

Reconcile:

- 43 legacy buildings.
- 60 canonical exploration sites.
- 240 exploration loot sockets.
- 301 catalogue anchors.
- 15 currently identified underground spaces.
- 22 named NPC home assignments.
- All associated quests, encounters, interactions and geographical relationships.

These are overlapping content categories, not necessarily separate physical buildings.

Consolidate overlapping representations into coherent locations without removing canonical content or gameplay depth.

For every settlement, design:

- Natural street networks.
- Village squares and communal spaces.
- Commercial streets.
- Residential areas.
- Agricultural properties.
- Gardens, courtyards and working yards.
- Inns, shops, workshops and other functional buildings.
- Paths and entrances.
- Underground connections.
- Meaningful alleys and shortcuts.
- Landmark relationships.
- Appropriate density and spacing.
- Environmental storytelling.

Avoid repetitive rows, arbitrary building placement, road intersections, inaccessible entrances, unnatural gaps and generic asset-showcase compositions.

You retain creative authority to change local terrain, roads, building orientations, footprints, elevations, gardens and gameplay interaction placements.

Preserve the accepted overall H01v2 geographical identity while improving settlement-level spatial design.

The village masterplan must demonstrate how actual canonical content becomes a believable physical village.

#### 6. Architectural individuality and diversity

The golden-sample cottage establishes construction quality and artistic language, not a universal model to duplicate.

Preserve meaningful differences between:

- Small cottages.
- Larger residential houses.
- Long farmhouses.
- Multi-storey residences.
- Shops.
- Workshops.
- Inns.
- Barns.
- Stables.
- Mills.
- Chapels.
- Manors.
- Watch buildings.
- Harbour buildings.
- Magical and quest-specific locations.

Vary their footprints, dimensions, floor counts, silhouettes, roof configurations, extensions, windows, entrances, construction details, materials, interiors and exterior surroundings.

Even buildings belonging to the same category must possess appropriate variation.

Reuse architectural components and construction techniques intelligently, but do not produce obvious copies of the same completed building.

#### 7. Mandatory occupant-driven architectural design

The audit identified 22 named NPCs with pending home assignments.

Assigning each NPC a physical building is necessary but insufficient.

Every relevant home, shop, workplace or private space must reflect its actual canonical occupant.

Before architectural production, consult the associated NPC's:

- Personality.
- Backstory.
- Occupation.
- Wealth.
- Social standing.
- Relationships.
- Household composition.
- Magical specialization.
- Daily activities.
- Habits.
- Motivations.
- Quests.
- Secrets.
- Dialogue.
- Existing possessions and loot.

Translate these into actual architectural and environmental decisions.

An inhabitant's identity should influence:

- Building size and condition.
- Floor plan.
- Furniture.
- Decorative objects.
- Personal possessions.
- Storage arrangements.
- Security measures.
- Gardens.
- Workspaces.
- Maintenance and cleanliness.
- Private rooms.
- Hidden spaces where canonically appropriate.
- Environmental storytelling.

Do not merely produce generic buildings and assign NPC names afterward.

A player should learn something about the occupant by exploring their home or workplace without necessarily speaking to them.

Preserve canonical identities. Exercise creative authority to enrich underspecified details without introducing contradictions.

#### 8. Underground spatial integration

Preserve all 15 currently identified canonical underground spaces, including the Crypt, Mill Basement, Sewers, Manor Vault, Old Mine and ten basement exploration sites.

Both Hollowmere bosses must receive their appropriate canonical environments.

Underground spaces should become meaningful physical components of the new world rather than disconnected off-map strongrooms.

Coordinate their construction with:

- Settlement plans.
- Building foundations.
- Terrain depth.
- Waterways.
- Cliffs.
- Entrances and exits.
- Traversal.
- Loot placement.
- Enemy encounters.
- Boss arenas.
- Quests.
- Secrets.
- Extraction and escape opportunities where canonically appropriate.

Do not reintroduce removed micro-dungeons.

If additional canonical underground requirements are discovered, reconcile them into the same plan.

#### 9. Complete gameplay preservation

Every newly designed location must preserve and enhance its intended gameplay purpose.

Reconcile against existing code, approved design documents and canonical content.

Account for:

- NPC interactions and schedules.
- Quest objectives.
- Loot containers.
- Burglary and theft.
- Locks and security.
- Alternative entrances.
- Windows and climbing.
- Hidden passages.
- Secret rooms.
- Environmental puzzles.
- Enemy encounters.
- Boss encounters.
- Watch behavior.
- Criminal states.
- Player traversal.
- Extraction.
- Persistent identifiers.
- Saved data compatibility.

Preserve functional requirements rather than outdated placeholder geometry.

Adapt old coordinates and implementation details to the improved architecture and settlement plan.

Do not silently remove, simplify or invalidate gameplay because it is inconvenient to integrate.

The end-of-H02 migration must consolidate these systems into one authoritative physical Hollowmere.

#### 10. Cottage v006 artistic refinement

Proceed with v006 while preserving what made v005 successful.

Address the existing identified weaknesses:

- Slate corners protruding through the roof.
- Dormer and main-roof intersections.
- Visible clipping and unintended gaps.
- Window lattice artifacts.
- Jumbled hearth masonry.
- Overly primitive herbs, flowers and small props.
- Plain roof elevations.
- Excessively clean plaster.
- Excessively saturated orange timber and lighting.
- Appropriate additional architectural details.
- Subtle handcrafted irregularity.
- Material variation and signs of habitation.

Do not unnecessarily rebuild the entire cottage.

Where global lighting or environmental context is responsible for a weakness, explicitly assign its resolution to H03 rather than introducing inappropriate asset-level workarounds.

Prepare the cottage for later chimney smoke, fireplace effects, nighttime window illumination and environmental integration.

Preserve its functional door, window, loot interactions and reproducible construction pipeline.

Use the remaining authorized uploads responsibly. Inspect and refine locally before uploading.

#### 11. H03 environmental art and world life

Explicitly verify that the persistent roadmap covers every environmental and atmospheric requirement from my previous directive.

H03 must transform Hollowmere from its current terrain and placeholder environment into a visually cohesive fantasy world.

Its responsibilities must include:

- Replacement of placeholder trees.
- Varied, beautifully modeled vegetation.
- Natural forests.
- Grass, flowers, bushes and ground cover.
- Detailed rock formations.
- Refined cliffs and riverbanks.
- Beautiful waterfalls and water effects.
- Natural shorelines.
- Cultivated agricultural fields.
- Gardens and planted spaces.
- Environmental props.
- Natural road surfaces and transitions.
- Regional material cohesion.
- Appropriate shadows.
- Improved atmospheric depth.
- Reduction of excessively washed-out haze.
- Beautiful day/night transitions.
- Warm nighttime window illumination.
- Interior and exterior lanterns.
- Fireplace flames and embers.
- Chimney smoke with appropriate occupancy and time-of-day behavior.
- Waterfall foam, mist and spray.
- Weather.
- Moving vegetation.
- Wind effects.
- Drifting leaves and dust.
- Fireflies and appropriate magical particles.
- Ambient environmental sounds.
- District-specific atmosphere.
- Visible signs of habitation.

Coordinate later NPC activity with H06.

Prepare necessary architectural attachment points and integration requirements during H02.

These requirements must not disappear merely because their implementation belongs to later stages.

#### 12. Artistic production discipline

Continue actively using the relevant installed artistic, Blender and Roblox production skills.

Select specialized skills according to the task, including architecture, stylized modeling, materials, texturing, lighting, environment production, optimization, animation and asset quality assurance.

Study the approved 0.5 visual references and relevant professional production techniques.

Research must become actual artistic decisions, geometry, material treatments and environmental composition.

Do not treat research summaries, successful script execution, asset counts or automated tests as substitutes for artistic quality.

Every major production batch should be visually inspected inside the actual Roblox environment.

Use meaningful player-height views, street-level perspectives, interior views and aerial views.

The finished world must maintain the premium, highly stylized fantasy identity established in the approved references.

#### 13. Verification and acceptance

Before scaling architectural production, confirm that the persistent founder contract contains every requirement from the original 12-section directive and this message.

Provide a concise reconciliation summary specifying:

- Previously covered requirements.
- Requirements that were missing or insufficiently specified.
- Corrections made to the persistent contract.
- Assigned production stages.
- Remaining genuine blockers.
- Any founder decisions still required.

Do not claim complete coverage unless you have checked the actual source directives.

Preserve all device validation and other unresolved acceptance requirements.

H10 must include a complete founder playthrough of the integrated Hollowmere, not simply visual inspection or automated test results.

#### 14. Execution order

Proceed in the following order:

1. Recover and consolidate all founder production requirements into the authoritative persistent contract.
2. Complete v006 cottage refinements.
3. Perform visual and targeted functional validation.
4. Develop the Village Square and Market Street settlement masterplan, using canonical content and occupant-driven architectural briefs.
5. Present the refined cottage and settlement masterplan for founder approval.
6. Only after approval, scale architectural production in coherent settlement-level batches.
7. Complete the canonical gameplay migration at the end of H02.
8. Continue H03–H10 using the persistent founder contract.

Do not perform another prolonged general audit when the required information is already available.

Do not create unnecessary production stages.

Do not spend substantial time investigating unrelated deferred gameplay defects.

Do not repeatedly execute unrelated full test suites during small artistic iterations.

Maintain creative authority and production momentum.

Nothing may be merged into main, tagged or published without explicit founder authorization.

#### Final governing principle

We are not trying to produce the maximum number of assets at the minimum possible triangle count.

We are building a beautiful, distinctive, inhabited, explorable and deeply functional wizarding world.

Quality, personality, gameplay depth, geographical coherence and artistic identity must remain visible throughout production.

Optimization exists to make that world playable. It must not be used as an excuse to make that world ugly.

Preserve these requirements permanently in the repository and proceed.

### A6 — Masterplan decisions D1–D5 (2026-12-05, after masterplan r4)

<!-- verbatim founder text below; do not edit -->

The masterplan direction is promising. My decisions are:

1. Building sizes: do not sacrifice architectural quality, meaningful interiors, gameplay functionality or exploration depth merely to fit the current street arrangement. Compact multi-storey buildings are approved where appropriate, but you retain authority to extend Market Street, relocate the Town Hall, expand plots and adjust local terrain. Choose the most beautiful and believable settlement composition. Preserve canonical functional space requirements rather than blindly enforcing or reducing suggested dimensions.

2. NPC homes: approved. Bind canonical NPCs to appropriate physical homes and workplaces during migration. Ensure their architectural and interior designs reflect their individual personalities and circumstances.

3. Smithy: use your existing creative authority to determine whether an appropriate blacksmith NPC is necessary. A permanently unstaffed working forge should not feel like missing content. Any new inhabitant must fit existing lore, economy and NPC relationships without creating unnecessary gameplay systems.

4. Pip: approve the proposed market-day pitch and normal activity at the inn.

5. Collision fidelity: defer until representative settlement performance validation. Do not spend another upload solely on this unless a meaningful measured benefit justifies it.

Preserve the complete founder production contract, particularly architectural individuality, occupant-driven environmental storytelling, coherent settlement composition and artistic quality.

Do not treat the current masterplan's dimensions as immutable constraints. Continue refining spatial composition wherever necessary.

Final visual approval of the cottage and masterplan follows my inspection of the renders.

### A7 — Approval of cottage v006 and masterplan r5; village-core production batch (2026-12-05)

<!-- verbatim founder text below; do not edit -->

Approved: cottage v006 and masterplan r5.

This is the right direction. Continue.
Approval notes
- Cottage v006 is approved as the Hollowmere residential golden sample and architectural benchmark.
- Masterplan r5 is approved as the village-core production foundation.
Important execution conditions
1. Do not turn this into isolated hero pieces.
   The next goal is not “another nice house.”
   The goal is to consolidate a real, believable village core with coherent streets, plots, yards, relationships, elevation changes, sightlines and occupant logic.
2. Preserve settlement beauty over artificial compactness.
   Room programmes, visual composition, gameplay function and believable settlement character matter more than rigid footprint minimization.
   If a building or street needs more room to look right, function right or feel right, expand it.
3. Do not copy-paste the cottage.
   Use it as a construction language benchmark, not a repeated building.
   Each building type must have its own identity:
   - bakery
   - apothecary
   - jeweler
   - linen loft
   - watch post
   - mayor’s house
   - weighhouse
   - smithy
   - cottages / homes
     They should feel like members of the same settlement family, not duplicates.
4. Consolidate a real village before broad batching.
   Build the village core as an actual place first:
   - Village Square
   - Market Street
   - Market Place
   - Weighhouse
   - Bakery
   - Apothecary
   - Jeweler
   - Smithy
   - Watch Post
   - Mayor’s House
   - key homes, yards, lanes, steps, retaining walls, stalls and plot boundaries
   I want this to read as a lived-in settlement, not scattered approved assets.
5. Underground spaces are mandatory, not optional later decoration.
   Preserve and integrate:
   - Under-Market Cellar
   - Sewers
   - basements
   - tunnels
   - boss-related underground spaces
   - hidden or explorable underground connections where canon requires them
   Do not forget them during surface production.
6. Follow coded gameplay content and canonical mapping.
   The visual world must accommodate existing gameplay:
   - content ids
   - sites
   - NPC homes
   - workplaces
   - quest locations
   - containers
   - underground spaces
   - boss spaces
   - routes and adjacencies
   Do not make a beautiful but non-functional village.
7. Do not sacrifice looks just to reduce triangle count.
   Visual quality remains a priority.
   Optimize after validating the intended look and composition.
   Use triangle counts as a measured production concern, not as permission to make buildings visually weak.
8. Hobb Ember is approved provisionally.
   He is acceptable as a practical settlement inhabitant if he remains a low-scope NPC with no unnecessary systems expansion.
Next step
Proceed with the village-core production batch, not random building production.

I want the next review to show:
- a coherent village core,
- multiple finished building types with distinct personalities,
- integrated streets / plots / steps / lanes / yards,
- visible settlement life logic,
- and clear evidence that underground and gameplay mapping are being preserved.
Do not merge anything to main. Continue on the production branch.

### A8 — Upload authority extended; village-core Studio integration (2026-12-06, reply to REVIEW_VC1 §6)

Option C approved.

You are authorized to perform additional asset uploads as reasonably necessary throughout H02, including subsequent corrections, refinements and settlement production batches.

The original four-upload limit is no longer a binding production constraint. Do not sacrifice visual quality to fit an arbitrary upload count or file size. Split assets logically where necessary.

Maintain an asset register with upload IDs, versions, purposes and superseded assets. Avoid unnecessary duplicate uploads.

Proceed with full-quality village-core integration into Studio, including terrain grading, underground carving, colliders, traversal and gameplay marker validation.

Preserve the ability to refine and optimize assets after representative performance testing.

Do not merge to main, tag or publish the game without my explicit approval.

### A9 — Mandatory founder spatial design correction (2026-12-06, after the founder's Studio inspection of the village core v002)

# H02 — Mandatory Founder Spatial Design Correction

Stop the current navigation remediation temporarily and review this founder feedback before proceeding.

I have personally inspected the village core in Studio.

**The buildings look incredible. The architectural quality, individuality, materials and attention to detail are exactly the direction I want. However, the settlement is extremely overcrowded, both inside and outside the buildings. This is a major level-design problem.**

I am not rejecting the architectural direction. I am rejecting the current spatial proportions and density.

## 1. Preserve the artistic quality

Preserve the existing architectural language, building identities, materials, construction details, environmental storytelling, furniture quality and occupant-specific designs.

Do not solve overcrowding by making buildings visually simplistic, removing their personalities or reverting to generic boxes.

The architectural work is valuable and should be reused wherever possible.

## 2. Redesign the settlement spatially

You have full creative authority to:

- Expand the entire village core geographically.
- Increase building footprints and room dimensions.
- Relocate, rotate and reposition buildings.
- Extend and widen streets.
- Enlarge the Village Square and Market Place.
- Increase separation between buildings.
- Expand gardens, courtyards, working yards and residential plots.
- Reshape local terrain, elevations and road connections.
- Reconsider floor counts and internal layouts.
- Reposition furniture and decorative objects.
- Expand underground rooms, corridors and entrances.

Do not treat masterplan r5, existing plot boundaries or current building dimensions as immutable constraints.

If the settlement needs significantly more land, use more land. Do not compress it artificially.

## 3. Design for a video game, not historical architectural realism

Arcane Extraction is a third-person Roblox extraction RPG, not a medieval architectural simulator.

Historical references should inform the aesthetics, not dictate restrictive spatial dimensions.

Account for:

- Actual player avatar dimensions.
- Third-person camera distance, rotation and obstruction.
- Comfortable walking, sprinting, jumping and turning.
- Three-player squad movement.
- Players passing one another comfortably.
- Combat, spellcasting, dodging and escape routes where applicable.
- NPC navigation and daily schedules.
- Container interaction and burglary.
- Mobile controls and camera limitations.
- Clear visual readability and environmental orientation.

A room is not acceptable merely because its furniture mathematically fits or because one player can technically enter it.

Spaces must feel comfortable, natural and enjoyable to use.

## 4. Introduce intentional negative space

The village currently feels excessively dense.

Not every available square stud needs to contain furniture, props, buildings, fences or decorations.

Create intentional breathing room through:

- Open communal spaces.
- Comfortable circulation areas.
- Generous interior walkways.
- Visually readable entrances.
- Spacious commercial interiors.
- Believable gardens and courtyards.
- Clear sightlines.
- Natural transitions between dense and open areas.

Some narrow medieval alleys are desirable for atmosphere and gameplay variety, but they must be deliberate exceptions rather than the dominant experience.

## 5. Correct the production methodology

The existing construction pipeline has demonstrated that it can produce beautiful architecture.

The missing discipline is gameplay-oriented level design and spatial validation.

Review your installed skills and identify any relevant level-design, environmental composition, Roblox world-building and game-design guidance. Research professional third-person game level-design methodologies, player-scale spatial design, camera clearance and playable settlement design where necessary.

Translate that research into actionable production rules.

Do not simply generate another extensive theoretical document.

Before rebuilding all twelve buildings:

1. Diagnose the existing spatial problems using the actual Roblox avatar and camera.
2. Establish appropriate spatial standards through playable tests rather than arbitrary numerical assumptions.
3. Produce an expanded settlement blockout.
4. Validate representative commercial interiors, residential interiors, stairs, streets, yards and underground spaces.
5. Present the revised spatial direction for founder review.
6. Only then adapt the existing detailed architecture to the validated spatial layout.

Reuse the existing procedural construction kit and assets intelligently.

Do not blindly apply a uniform scale multiplier to every object. Preserve believable proportions for furniture, doors, windows and decorative elements while redesigning the spaces around them.

## 6. Navigation is necessary but insufficient

The current pathfinder result of 29 reachable targets out of 114 is concerning.

However, resolving pathfinding failures alone will not satisfy this correction.

Distinguish between:

- Technically reachable.
- Comfortably navigable.
- Visually readable.
- Enjoyable to explore and play within.

All four matter.

Validate using actual player movement and camera behavior, not exclusively pathfinding, geometric overlap checks, room-area calculations or automated tests.

Do not waste time individually correcting navigation defects in layouts that will subsequently be redesigned.

## 7. Preserve gameplay and underground content

Preserve all canonical content, stable IDs, occupant assignments, loot containers, quest locations, extraction points, NPC activities, underground spaces and gameplay dependencies.

The existing 101-row crosswalk remains binding.

Spatial redesign is authorized; silent content removal is not.

Apply the same spatial quality requirements to the Under-Market Cellar, sewers, basements, strongrooms and underground connections.

## 8. Performance and asset production

The existing looks-first directive remains binding.

Do not reduce artistic quality solely to meet triangle targets, file-size limits or upload counts.

Additional reasonable asset uploads remain authorized under A8.

Measure performance and optimize intelligently after the intended visual and spatial quality has been established.

## 9. Permanent production requirement

Record this entire founder message verbatim in the permanent FOUNDER_PRODUCTION_CONTRACT.md and update the relevant production instructions.

This correction applies not only to the village core but to every subsequent Hollowmere settlement, building, interior, underground environment, the Wizard's Tavern, Willowbrook and future regional production.

Do not lose these requirements during context compaction.

## Final direction

The buildings themselves are incredible. Preserve that achievement.

But I want a beautiful, spacious, immersive and genuinely playable world — not an overcrowded architectural exhibition.

Treat spatial quality and gameplay usability as equally important as artistic quality.

Continue on the existing Hollowmere production branch. Do not merge, tag or publish without my approval.

### A10 — Founder approval of the r6 spatial redesign; A9 step 6 (2026-12-06, after the founder's Studio walk of the r6 blockout)

# H02 — Founder Approval of r6 Spatial Redesign

I have personally walked through the r6 blockout in Roblox Studio, and I like the new spatial proportions.

**r6 is approved. Proceed with step 6 of A9: adapting the detailed architecture to the approved spatial layout.**

## 1. Approved corrections

Implement all four proposed corrections:

- Enlarge the Weighhouse to 44 × 32 studs.
- Rearrange the Thorn House hall-kitchen furniture to provide sufficient free floor space.
- Rearrange the Bakery shop furniture to improve circulation.
- Enlarge the oven house to 28 × 22 studs.

Correct the two pre-existing formatting issues so CI passes cleanly.

## 2. Restore the architectural quality

The previous detailed buildings looked incredible. I want that same architectural quality applied to the expanded r6 layout.

Preserve and improve:

- Individual architectural identities.
- Detailed masonry, timber framing and roofing.
- Materials, weathering and construction details.
- Occupant-specific interiors and environmental storytelling.
- Furniture, props, gardens, courtyards and working yards.
- Architectural variation, silhouettes and visual landmarks.

Do not simply stretch the existing models. Adapt their construction intelligently to the larger footprints while maintaining believable proportions and architectural composition.

Do not fill the newly available space with unnecessary furniture or decorations. Preserve the breathing room that makes r6 enjoyable.

## 3. Complete technical integration

- Permanently implement and validate the camera collision correction.
- Verify all remaining ladder routes, stairs and underground connections.
- Ensure furniture, decorations and detailed geometry do not compromise the approved spatial clearances.
- Preserve all 101 crosswalk requirements and associated gameplay sockets.
- Validate the finished settlement through actual avatar movement and camera behavior.
- Measure representative performance without prematurely sacrificing visual quality.

## 4. Improve underground visual quality

Bring the cellar, sewers, basements and strongrooms closer to the artistic standard of the surface buildings.

Improve vault geometry, masonry, environmental storytelling, architectural variation and appropriate furnishing.

Preserve the newly approved movement and camera clearances. Leave environmental effects assigned to H03 in their proper stage.

## 5. Permanent production methodology

The r6 spatial standards and A9 requirements are approved as the binding production foundation for subsequent settlements.

Retain the Spatial Gym and its testing scripts as reusable development infrastructure.

Every subsequent settlement must establish playable spatial proportions before investing heavily in detailed architecture.

Treat the approved standards as minimums, not maximums or reasons to artificially constrain creative design.

## 6. Next review

The next review should show the complete detailed village core inside Studio, combining:

- The architectural quality of v002.
- The spatial quality of r6.
- Functional interiors and underground environments.
- Coherent streets, gardens, yards and public spaces.
- Comfortable player movement and camera behavior.
- Preserved canonical gameplay content.

Record this approval verbatim in the permanent founder production contract and update the production status.

Additional reasonable asset uploads remain authorized under A8.

Continue on development/hollowmere-production. Do not merge, tag or publish without my explicit approval.

Proceed.
