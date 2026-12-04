# 0.47 founder decisions (authoritative)

Highest authority for 0.47 (DESIGN §0 "FD"). Each entry gives the decision, its interpretation as implemented, and the chapters that own it.

## FA-0.47-01: Dual spell acquisition (2026-12-04)

**Decision (founder, verbatim summary):** All ordinary researchable spells must also be obtainable through legitimate expedition loot. Research remains the reliable, deterministic route; looting is an exciting alternative that bypasses research cost and waiting time.
- Every researchable spell has at least one legitimate loot source.
- Tomes are spread across appropriate regional containers, magical libraries, hidden vaults, enemies, bosses, treasure hunts, secrets and world events.
- Rarity, regional identity and source-risk relationships are kept.
- Looted tomes stay physical, at-risk inventory items until successfully extracted.
- No permanent learning from an unsecured expedition tome; after extraction the secured tome can be consumed to learn the spell for good, without its research requirements.
- Learning never bypasses equipment, casting or expedition admission restrictions.
- Permanent knowledge, the replacement rules and normal item custody are preserved, and so are loot-exclusive spells and the Watch-issued restrictions.
- Duplicates keep value through existing economy routes.
- Drop rates must not make research obsolete.
- Required coverage: automated and runtime acceptance for discovering a tome, losing it before extraction, securing it through extraction and learning it afterward.

**Interpretation as implemented (Chapter A, commit after `fa7b1d3`):**
- *Secured* means the tome is in the stash in a safe hub, outside a run. Expedition finds sit in the run bag (`Run.Carried`) and follow the normal death / arrest rules. They reach the stash only through a successful extraction (or delivery / purchase / trade, which are already secured).
- *Study* (`RequestStudyTome(uid)`, `Util/Spellbook.studyReason`) consumes one unbound tome of an ordinary (Buy / Research) spell and learns it.
  - Refused: free-kit (bound) tomes, loot-exclusive and Watch-issued spells (their tome *is* the spell), locked items, and spells already known (the duplicate stays for sale, trade or as a spare copy).
  - UI: Menu → Spellbook "Study" rows; a reminder on arriving in a hub.
- The 0.46 automatic learning (equipping in a hub; the "Spellbook" extraction settlement step) is **removed**: learning is now an explicit choice on a secured tome. Knowledge learned before 0.47 is kept, and A10's replacement tomes are unchanged.
- A studied spell counts as researched for its home-shop offer (`ShopService` gate uses `Spellbook.isLearned`). Research, public school study and the School Starter choice still teach directly.
- Every Research spell's tome joins drop pool `ResearchTome` (`Config/Items`).
  - Loot-exclusive tomes stay in pool `Tome`; Buy tomes stay shop-only; Watch-issued spells have no tome.
  - `ResearchTome` has **no source yet**: Chapter B distributes it (regions, libraries, vaults, enemies, bosses); D/E/F complete the treasure-hunt, secret, world-event and boss sources.

**Ownership:**
- **A** (done): knowledge, study eligibility, custody, research integration, the pool contract.
- **B**: loot distribution and rates, plus the runtime acceptance of the full chain (discover → lose on death → discover → extract → study → learned).
- **D/E/F**: hunts, secrets, bosses and events as their content lands.
- **H**: final verification that every `ResearchTome` has ≥ 1 live source.

**Coverage so far:**
- Automated: `tests/TomeLearning047.spec.luau`.
- Runtime: `runtime/A-BENCH-3_tome_study.md` covers the hub legs.
- The discover → lose → extract legs run in B's benchmark, because they need a live source.

## FA-0.47-02: No silent fallbacks; registered cross-chapter obligations (2026-12-04)

**Decision (founder, verbatim summary):**
- Continue Chapter E normally.
- During the Chapter E integration pass, resolve the eight missing hazard site placements against Chapter D's authoritative world specifications. Generic district route points are not kept as permanent substitutes for authored locations.
- Register the nine missing caravan stock materials as explicit Chapter F implementation obligations, including the later caravan stock integration and its runtime verification.
- Verify both dependencies before Chapter H acceptance. No temporary fallback, disconnected content or unresolved cross-chapter obligation may be silently accepted as complete.

**Interpretation as implemented:**
- The obligations live in [`OBLIGATIONS.md`](OBLIGATIONS.md). Each one has an owner chapter, a verification method and a status, and it is closed only with evidence (a test name and/or a `runtime/*-BENCH-*` record).
- H acceptance requires every row to be `VERIFIED`. Any `[DEFAULT]` fallback that stands in for authored content is listed there, never only in a design note.
- The hazard sites are placed from the bible's `Chapters/0.47D_*/Data/Buildings_280.json` (placement, footprint, rooms, access) through the D03 site framework (`Config/Exploration047`). `Util/HazardRules` stops falling back to `<district>.route`: a contract without its authored site fails closed and is caught by a test.

**Ownership:** E (hazard sites, integration pass); F (the nine materials plus caravan stock); H (verification of the whole register).

## FA-0.47-03: Full-catalogue closure standard before each chapter transition (2026-12-04)

**Decision (founder, verbatim summary):** Before transitioning from E to F:
- Reconcile all 280 building records, including the 53 remaining site briefs not directly required by Chapter E.
- Audit every enemy, boss, event, quest finale, hazard and wildlife definition against its authoritative source and its actual runtime binding.
- Verify every boss reward has a legitimate acquisition path.
- Audit all event chains against their canonical activation and completion rules.
- Ensure no generic substitutes, unreachable rewards or undocumented temporary fallbacks remain.
- Persist all remaining obligations, and explicitly distinguish implemented, integrated, runtime-verified and fully accepted content.

The audit is not restricted to defects already discovered: it covers the entire affected catalogue. **The same closure standard applies to Chapters F and G before H.**

**Interpretation as implemented:**
- Every chapter ends with a **catalogue audit** before the next chapter starts. The audit is generated by a script (`tools/audit/<x>047_catalogue.py`) that compares every bible record of the chapter's catalogue with its runtime binding. It produces a committed report and a fixture checked by a Lune spec, so the audit re-runs on every check.
- Each entity, and each obligation, carries one status:
  `OPEN` → `IMPLEMENTED` → `INTEGRATED` → `RUNTIME_VERIFIED` → `ACCEPTED`.
- `ACCEPTED` is never self-issued: it comes from the founder or an independent review (H).
- A chapter transition requires:
  - no entity below `INTEGRATED` without an `OBLIGATIONS.md` row;
  - every runtime-bearing system of the chapter `RUNTIME_VERIFIED` on at least one representative path;
  - zero unexplained substitutes or unreachable rewards.
