# 0.47 Lune test-suite performance (FA-0.47-14 execution-efficiency lane)

Branch `feature/0.47-perf`, base `65dc89a`. Scope: find out why `lune run tests/run` is slow and make only low-risk speed-ups. No test, assertion or spec was removed, skipped or weakened. The result lines are byte-identical before and after: 1735 lines, **1732 passed, 0 failed** in all three runs below.

## Results

Windows, Lune 0.11.1, 88 spec files. Wall time of the whole `lune` process. Up to three other lanes' `lune` processes were running at the same time, so expect about ±20 % noise per spec. Security045 took 80 s when run alone and 78 s inside the parallel run.

| Run | Wall | Pass count |
|---|---|---|
| Before (serial, base code plus opt-in timing only) | **575.6 s** | 1732 passed, 0 failed |
| After, default serial | **208.6 s** | 1732 passed, 0 failed |
| After, `--jobs 4` (opt-in) | **87.7 s** | 1732 passed, 0 failed |

The result lines (everything above `TIMING`) were diffed: before = after = `--jobs 4`, except for the parallel run's one extra `PARALLEL RUN:` line.

Top 15 spec files (serial):

| Before | s | After | s |
|---|---|---|---|
| Identity03 | 347.05 | Security045 | 114.84 (noise; 80 alone) |
| Security045 | 95.73 | Identity03 | 40.22 |
| Corrective2 | 18.76 | Corrective2 | 10.32 |
| Catalogue047F | 15.81 | Corrective | 5.67 |
| Explore047 | 7.66 | Seams047C | 3.85 |
| Corrective | 7.59 | Explore047 | 2.88 |
| Seams047C | 6.94 | Seams047D | 2.70 |
| Seams047D | 6.66 | World047D | 2.52 |
| Mastery047G | 6.37 | Mastery047G | 1.53 |
| Recipes047F | 6.34 | Factions047 | 1.43 |
| Gear047 | 5.61 | HouseUnlock047F | 1.25 |
| Factions047 | 4.26 | Sites047 | 1.17 |
| World047D | 3.77 | AuthoredWorld | 1.10 |
| BossGear047 | 2.92 | Gear047 | 1.08 |
| Items047F | 2.86 | Recipes047F | 1.07 |

Catalogue047F went from 15.81 s to 0.6 s and is no longer in the top 15.

## Findings

1. **Recompiling modules was most of the time.** The service harness (`Runtime.loadFresh` / `tests/lib/Services.load`) correctly gives every fresh service its own copy of its whole require tree. But each copy also re-read the file from disk and recompiled the source. A full run executed 166,205 module chunks (165,891 of them under `loadFresh`) and did 168,524 file reads: **311 s compiling and 64 s reading** out of 575 s. Identity03's "uniform roll over the 7 Commons" test alone builds 7,000 fresh IdentityService worlds, about 140,000 module loads.
2. **Catalogue047F re-scanned the whole server source once per profession row.** It used an unanchored lazy pattern `gmatch(text, "([^\n]-)ProfessionService:Rank%(")` over every server file for each of the 8 profession rows. Each pass took about 1.9 s, about 15.3 s in total. The result does not depend on the row.
3. **One test costs almost half of what is left: Security045, R6.5 "a year of …".** Two tests simulate about 26,600 and 2×14,600 receipt claims through the production `ReceiptLedger.admit`. Once the ledger reaches `HardCap` (4000), each `admit` sorts every expired receipt and drops one, so each claim costs O(n log n) with n ≈ 3,500. This is the cost profile of the real security module, not of the harness: about 80 s on an unloaded machine. **Left alone:** fixing it means changing `src/server/Util/ReceiptLedger` (security, so the full suite is mandatory and the founder must decide). Shortening the simulated year would weaken the test.
4. **Real sleeps: about 15 s.** `task.wait` appears in Corrective (4 calls, plus 0.05 s per DataService fixture), Corrective2 (about 5.5 s, including one 3 s wait) and Identity03 (3 × 1.1 s for RateLimit). They wait for real service timers: DataService read backoff, Loader start timeouts, ProfileStore access checks, and `RateLimit` on `os.clock()`. **No fake clock exists** for these paths, so they were left alone. Adding one would mean injecting a clock into the services under test.
5. **JSON catalogue modules are decoded on every require.** There were 2,319 decodes; AuthoredCatalog's 151 fresh loads take about 6.8 s, mostly decoding about 1.7 MB of JSON each time. Before this change the runtime returned a newly decoded, mutable table on every require, and specs may rely on that. **Left alone** (see Next steps).
6. **Not a cost:** parsing the sourcemap (65 KB, 3–6 ms, once per run), the fixture JSON files (each parsed once by one spec), loops in Catalogue047E/F apart from finding 2, and Identity047G's 2,058 dual pairs (under 0.2 s).
7. **Running specs in parallel is safe.** No spec writes files (`fs.writeFile` / `removeFile` never appear under `tests/`). Specs share only in-process module state, and in the parallel mode each spec gets its own process. The full parallel run, where every spec runs alone in a fresh runtime, gave exactly the serial results. So no spec depends on state left by an earlier spec.

## What changed (test infrastructure only; `src/` untouched)

- **`tests/lib/Runtime.luau`:** caches the source text and the `luau.compile` bytecode per file path for the length of a run. Every load still runs the chunk in a new environment, so `loadFresh` copies stay fresh and the plain `Runtime.require` cache is unchanged. This is safe because both are pure functions of the file and nothing writes under `src/` or `content/` during a run. A syntax error still goes through `luau.load`, so the message still names the file, and runtime errors keep the `debugName` path. Also adds `Runtime.stats` (counters and time per module), used only by `--timing`.
- **`tests/lib/Catalogue047F.luau`:** `rankReadersOf(c)` computes the rank-reader list once per catalogue context, with a plain-find pass over each line that follows the same rule as before. Checked three ways: the Catalogue047F spec's drift test (the facts equal the audited fixture), a direct old-vs-new comparison over `src/server` plus adversarial strings, and `tools/audit/f047_catalogue facts` over all 1,330 rows, which matched the fixture exactly.
- **`tests/lib/Test.luau`:** records each test's duration. Adds `Test.count`, `Test.slowest` and `Test.lines`; `Test.report` now prints through `Test.lines`, with the same text.
- **`tests/run.luau`:**
  - `--timing` / `TEST_TIMING=1` (opt-in): per-spec wall time, test count and module loads; the 15 slowest tests; read/compile totals; modules ranked by the time spent running their own chunk.
  - `--jobs N` (opt-in): one `lune` process per spec file, at most N at a time. The largest files start first. Results are printed in name order, so the text matches the serial run. A spec that crashes before reporting is listed as `CRASH` and counts as a failure; the exit code is non-zero on any failure or crash. The internal `--worker <spec>` flag is what the parent uses to start each child.
  - Without flags the output and exit code are unchanged.
- `docs/CODING.md` §8 lists the two options.

## Risks considered

- **Isolation:** caching affects only text and bytecode, never results. Fresh loads run fresh chunks, and shared module caching works exactly as before. Mutable service state is never shared.
- **Determinism:** the order of the serial run is unchanged. The parallel mode orders its output by spec name, so it does not depend on which process finishes first. Each process is a fresh runtime with the same deterministic `Random` stand-in.
- **A stale cache:** the cache lives only for one `lune` process. A spec that edited a source file mid-run would see the old text, but no spec writes files (checked).
- **The parallel mode hiding order dependence:** it gives more isolation than serial, not less, and serial stays the default and the CI evidence. The two agree today (finding 7).
- **Stats overhead:** a few `os.clock()` calls per module load; not measurable next to the chunk execution.

## Next steps for 0.48 (not implemented)

1. **ReceiptLedger pruning (about 80 s, the biggest single cost).** Prune to a low-water mark (for example `HardCap - 10 %`) instead of one receipt per claim at the cap. That turns about 26 k sorts into a few hundred and also makes saturated live claims cheaper. It changes a security module, so it needs a founder decision and a full suite.
2. **Identity03's 7,000-world uniformity test (about 37 s).** The module cost is now mostly running the chunks (IdentityService 1.9 ms, Text 1.1 ms per load). Two options: measure the distribution on one world with 7,000 fresh players and data (a test-design change, founder sign-off), or add an opt-in harness list of deep-frozen pure config modules shared across `loadFresh` sets.
3. **Fake clock for the real-time specs (about 15 s).** Inject `Clock`/`os.clock` and `task.delay` into DataService, Loader and RateLimit in the harness so the backoff and timeout tests advance virtual time.
4. **JSON catalogue decodes (about 7 s).** Cache the decoded catalogue per path and hand out a deep-frozen shared copy, after checking that no consumer mutates the rows; or cache AuthoredCatalog itself across fresh sets.
5. **CI:** GitHub Actions could use `--jobs 2` (ubuntu runners have 2–4 cores) once the founder accepts the mode as evidence. The wall floor is then the slowest single spec (Security045), so do step 1 first.
