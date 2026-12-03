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

## Founder decisions (asked 2026-12-02, answered 2026-12-03)

The founder answered all six and granted Claude delegated creative authority (global amendment, 2026-12-03). Designs Claude made under it are marked "Claude 0.46" in code and in the final report, never as founder-approved content.

| Id | Founder answer | What 0.46 did |
|---|---|---|
| FD46-01 | relocation through a permanent property official, approved level gates, transactional transfer; Claude sets prices, eligibility, preview, confirmation | property clerk (House Office) moves the whole plot up; gates 1/10/35/60; provisional prices 6000 / 20000 / 55000 per tier entered; preview + confirm; one receipt per target per Ascension lineage; facility tier = max(house tier, neighborhood tier); Ascension returns to Willowbrook (FDL R8.12). `Util/Relocation`, `RelocationService` |
| FD46-02 | implement the eight Mythical/Divine collectibles now, provisional rates | the eight FB items (ids, tiers, gold, slots as listed); rates per source risk from FB §2 (`Config/Jackpots`); bosses and event bosses give each eligible participant one major-source draw at settlement |
| FD46-03 | once per account; Ascension must not reset it | already true (receipt + item claim + atlas are preserved); pinned by a test |
| FD46-04 | Star Shard = exclusive Starfall reward with a purpose | one per eligible EV3 contributor at settlement; five forge the Meteor tome (Wand Workshop L2) |
| FD46-05 | container leftovers stay in the container; reserved drops only for earned rewards | unchanged container rule confirmed; QA46-01 drops cover event, encounter, boss jackpot, enemy and quest-item rewards |
| FD46-06 | give the investigator, gate guard and duel instructor real functions | see the final report |

Further source conflicts (with no behavior change pending) are listed in the two notes files.
