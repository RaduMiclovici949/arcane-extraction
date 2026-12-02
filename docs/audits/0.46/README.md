# Update 0.46 completeness audit: register

Starting commit `657fba4` (= `main` = tag `v0.45`), branch `integration/update-0.46`. Baseline `tools/check.ps1`: all pass, Lune 461/0. Sources and hashes: [SOURCES.md](SOURCES.md). Final report: [`docs/UPDATE_0.46.md`](../../UPDATE_0.46.md).

## Layout

| File | What it holds | How it is made |
|---|---|---|
| `requirements.json` | 984 atomic requirements (497 from 0.3 v1.1, 487 from 0.4.2 + 0.45), each with source, section, verbatim quote, area, scope, owning WP and status | extracted from the sources and checked mechanically (every quote is an exact substring of its source); merged with WP destinations |
| `requirements_notes_03.md`, `requirements_notes_042.md` | extraction notes: conflicts between sources, missing referenced documents, scoping doubts | written alongside the extraction |
| `entities/*.json` | one row per content entity: items (364), region loot, quests (220), NPCs (101), enemies (32), bosses (8 + 4 event variants), quest encounters (5), events (14 / 28 variants), secrets (20), spells (62), recipes, research | `lune run tools/audit/register` (after `rojo sourcemap default.project.json -o sourcemap.json`); reads the real config and the real adapters, so it is re-run after every fix |
| `entities/summary.json` | counts used by the final report | same tool |

## Status vocabulary

`VERIFIED_RUNTIME` (seen working in a Studio run, with the evidence recorded), `VERIFIED_AUTOMATED` (a Lune test exercises the real code), `VERIFIED_STATIC` (the code path exists and is wired, read or computed by the register tool, no execution), `IMPLEMENTED_UNVERIFIED`, `PARTIAL`, `MISSING`, `DISCONNECTED` (code exists but nothing reaches it), `INCORRECT` (does something other than the approved rule), `INTENTIONALLY_GATED` (behind a flag whose gate is external), `DEFERRED_APPROVED` (approved for a later update), `BLOCKED_EXTERNAL` (needs B1 published universe, multiple real clients, real accounts), `BLOCKED_SOURCE` (the approved sources do not define it), `NOT_APPLICABLE` (superseded).

Requirement rows start with `status: null` when in existing scope; the owning WP sets it from entity or system evidence. Superseded rows are `NOT_APPLICABLE`; future-version rows are `DEFERRED_APPROVED`.

## Scope boundary

| In scope (fix if locally actionable) | Out of scope (record only) |
|---|---|
| approved 0.3 v1.1, 0.4.2 (F01–F07) and 0.45 behavior that is missing, disconnected or incorrect | 0.47 archives (`AE047_*`), founder register CD01–CD15 |
| QA46-01 owner-reserved overflow loot (founder, 2026-12-02) | BF01–BF10 balance (0.65), ENV (0.5 art), SA (0.7) |
| intended gameplay configuration (all approved flags on in Studio) | real purchases, publishing, production data, B1/B2 runs |
| permanent completeness tests | inventing mechanics, prices or rules the sources leave open |

## Intended gameplay configuration (WP02)

`Config/Features.Profiles.Gameplay`: every flag is placed `on` (approved gameplay) or `off` with a reason (Monetization: A24 release gate; Voice / VoiceChannels: real eligible accounts, 0.6). Studio only: Workspace attribute `FeatureProfile = "Gameplay"`; a `Feature_<Name>` attribute still overrides one flag. Release defaults (`default` per flag) are unchanged: nothing new runs outside Studio.

## Founder decisions needed (consolidated; work continues meanwhile)

| Id | Question | What the sources settle | Current behavior |
|---|---|---|---|
| FD46-01 | KI-045-08: how does a player move to neighborhood tiers 2–4 (trigger, price, confirmation)? | four tiers gate craft/research tier (M §8, FDL founder quote); unlock level gates 1/10/35/60 "same as map" (FB, provisional); whole plot transfers, transactional, old released after new (GC); Ascension resets neighborhood access (FDL R8.12) | everyone stays Willowbrook; research, buildings and the home shop still gate on the 0.25 house tier (F-12) |
| FD46-02 | Mythical/Divine collectibles: add FB's eight jackpot candidates (`Val_StarboundCompass` … `Val_FracturingCore`) and the per-source rates now, or leave both for 0.65 calibration? | FB lists ids, tiers, gold values, slot sizes and a rate table, labeled "candidates"; A08/A09 premium lineages | rarities exist end to end; weights are 0 by design ("until loot calibration"); only lineages use Mythical/Divine |
| FD46-03 | Secret claims: per character (catalog, integration contracts) or once per account (KI-045-06)? | conflict between sources | once per account |
| FD46-04 | `Val_StarShard` (0.2 "meteor only, later"): bind to Starfall (EV3) samples or the central claim, or retire? | 0.2 plan only; EV3 samples give the regional local item | no source |
| FD46-05 | Container loot that does not fit the bag: QA46-01 names rewards; should ordinary container contents also become reserved drops? | not settled: 0.2 rule (LootService) keeps leftovers in the container; 0.4.2 "physical loot uses existing first collector" | stays in the container, anyone can take it |
| FD46-06 | NPCs with neither a service nor a quest: H.N18 investigator, H.N19 gate guard, T.N9 duel instructor. Should the duel instructor open the Dueling Grounds? | roles only | talk only |

Further source conflicts (with no behavior change pending) are listed in the two notes files.
