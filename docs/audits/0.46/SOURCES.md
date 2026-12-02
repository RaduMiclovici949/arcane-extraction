# 0.46 audit: authoritative sources

Read and hashed on 2026-12-02. Hash prefixes are SHA-256 (first 16 hex). Governing order (DESIGN §0): latest explicit founder decision → 0.4.2 amendments F01–F07 on their topics → 0.3 v1.1 → `docs/DESIGN.md` → 0.2 docs.

## Archives

| Source | Location | SHA-256 | Status |
|---|---|---|---|
| 0.3 FINAL HANDOFF **v1.1** | `Downloads/Arcane_Extraction_0.3_FINAL_HANDOFF_v1.1.zip` (and identical copy `(5)`) | `95defb8ed90282f42d9ddbad29a83942d41588a5e71a251cb5c55ab3fc96ca6d` | authoritative, verified |
| 0.3 FINAL HANDOFF v1.0 | `Downloads/Arcane_Extraction_0.3_FINAL_HANDOFF.zip` | `edc97d93…` | obsolete (no A01–A24); not used |
| 0.4.2 Claude Code handoff | `Downloads/Arcane_Extraction_0.4.2_Claude_Code_Handoff.zip` | `07549bff4222b605f2aca3e4f9f04b136d41061bc4c17d569ce5f04ad1a22387` | authoritative, verified |
| Founder feedback register (2026-12-02) | `Downloads/Arcane_Extraction_Founder_Feedback_Register.md` | `a1bd058aab0a0a25…` | latest founder decisions (QA46-01, QA02, F02a/F02b, BF/CD/ENV/SA boundaries) |
| 0.47 archives (`AE047_*`, `Arcane_Extraction_047_*`) | `Documents/ChatGPT/arcane extraction/`, `Downloads/` | not hashed | FUTURE; used only for scope boundaries |

## 0.3 v1.1 documents used

| Key | File | SHA-256 prefix |
|---|---|---|
| A | `APPROVED_DEFAULTS_A01_A24.md` | `8be0c4e8988507d6` |
| D | `FINAL_DECISIONS.md` | `3fc86299b6479be8` |
| M | `design/MASTER_DESIGN.md` | `a1b43154d2799925` |
| GC | `specifications/GAMEPLAY_CONTRACTS.md` | `de2550b8e06fbf71` |
| CC | `design/specifications/CONTENT_CATALOGUE.md` | `b5335284cbabfbaf` |
| QA | `specifications/QA_ACCEPTANCE.md` | `ae4d8bd5a2acd19c` |
| RB | `design/specifications/RESEARCH_AND_BALANCE.md` | `2915c18244027b05` |
| FB | `balance/FINAL_BALANCE_AND_ECONOMY.md` | `3f3054a7a258396b` |
| MON | `balance/MONETIZATION_AND_LAUNCH.md` | `cebf48c5e99a09f6` |
| RJ | `balance/RESEARCH_AND_JOURNEY_ADDENDUM.md` | `2c36485b43612fa1` |
| CU | `CROSS_UPDATE_CONTRACTS_0.4.2.md` | `5b4d731c4b93f62c` |
| CE | `CURRENT_EXECUTION_AND_COORDINATION.md` | `8a323a272396ef73` |
| FDL | `design/FOUNDER_DECISION_LOG.md` | `322fe6be861673a4` |
| IP | `specifications/IMPLEMENTATION_PLAN.md` | `e3866741f0bea706` |

## 0.4.2 documents and catalogs (repo copies under `content/0.4.2/`)

Every catalog JSON in the repo is structurally identical to the 0.4.2 archive copy (checked by parsing both; byte differences are formatting only).

| Key | File | SHA-256 prefix (repo copy) |
|---|---|---|
| FD42 | `FOUNDER_DECISIONS.md` (67 decisions) | `8b572a9e13035d3d` (archive) |
| F | `FINAL_VERIFICATION.md` (amendments F01–F07) | `4fa4c2cbc2df1989` (archive) |
| IC | `INTEGRATION_CONTRACTS.md` | `fdbbf3882cfec545` (archive; repo copy has 0.45 notes) |
| WS | `WORLD_AND_SYSTEMS.md` | `5f3f0bcadf90f2f2` (archive) |
| QOL | `QOL.md` | `aa17d653de0a69c1` (archive) |
| catalog | `anchors` `a4ebc02d`, `bosses` `e5b48bdd`, `enemies` `aec4ffc1`, `events` `167ef1e5`, `final_rules` `cde3dd3d`, `historical_migration` `47df6d51`, `items` `8b719740`, `neighborhoods` `88fb30b8`, `npcs` `445e164f`, `quest_encounters` `24c2cd59`, `quests` `42d6f546`, `regions` `3cdf9a02`, `secrets` `8c70d703`, `service_providers` `bf3597ce` | |

## Repository records

`docs/DESIGN.md` (§0 corrections), `docs/ARCHITECTURE.md`, `docs/UPDATE_0.3.md`, `docs/UPDATE_0.45.md` (register, D1–D13, closure F01–F05), `KNOWN_ISSUES.md`, `DECISION_LOG.md`, `PROJECT_STATUS.md`, `AGENTS.md`, `TASK_OWNERSHIP.md`, `docs/coordination/ARCHIVES.md`.

## Missing or unavailable sources

| Referenced source | Status |
|---|---|
| `docs/PROJECT_STATUS.md`, `docs/KNOWN_ISSUES.md`, `docs/DECISION_LOG.md`, `docs/ARCHIVES.md`, `docs/TASK_OWNERSHIP.md` (paths named in the 0.46 assignment) | exist at the repo root / `docs/coordination/` instead; used from there |
| "Founder-approved 0.3 v1.1 handoff", "A01–A24" | present (v1.1 zip) |
| Original 0.2 content tables (`0.2_Approved_Handoff.txt`, `0.2_CONTENT_T1_snapshot.md`) | present inside the v1.1 zip (`design/archive/`); historical |
| Requirement-level notes from the subagent extraction | see `requirements.json` `notes` and the conflicts list in `README.md` |
