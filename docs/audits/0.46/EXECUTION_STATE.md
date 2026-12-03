# 0.46 execution state (for continuation after context resets)

Founder instruction 2026-12-03: continue WP09 -> WP17 autonomously; in WP16
resolve every in-scope MISSING / PARTIAL / INCORRECT / DISCONNECTED row
(incl. earlier WPs) with real gameplay; only genuine approved deferrals and
external gates stay open. Then final omission audit, status reconciliation,
CLAUDE.md update, `docs/UPDATE_0.46.md` closure report.

## Workflow per WP
1. List open rows: `python -X utf8 -c` over `requirements.json` (`wp == "WPxx"`, `status is None`).
2. Evidence: grep `tests/*.luau` `it("...")` names + code; fix gaps in `src/`.
3. Tests in `tests/Completeness046.spec.luau` (describe "0.46 WPxx | ...").
4. Statuses: `docs/audits/0.46/status/WPxx.json` -> `python -X utf8 tools/audit/apply_status.py`.
5. `tools/check.ps1 -ToolDir <shared-toolchain>` (regenerate sourcemap first for new files), commit, push.

## Done
WP00-WP15 + WP03 statuses (every row has a status). WP16 in progress.
Save is v23 (Spellbook v21, Conduct v22, WP16 fields v23: Extras.Records, Settings.Prefs,
Recovery.Inbox, Social.Recent, Identity.Paths/Archive/Tickets, Law.WatchXP). v23 is pushed:
further save fields need v24 (scratchpad bump.py helper: spec JSON -> all test touchpoints).

## WP16 mechanics
- Status overrides go in `status/WP16.json` (applied last, may touch any WP's row, sets resolvedIn).
- Gap count (MISSING+PARTIAL+INCORRECT+DISCONNECTED): start 212.
- Parallel fork (2026-12-03): branch `wp16/ui` in worktrees/wp16-ui (from bb5f56d) owns the WP13 settings/HUD/
  map/minimap/run-result/journal/deploy-preview/unstuck items (+ WP03 FD42.37/39/41, FD42.32, QOL.22-24/33-35).
  Merge it into integration/update-0.46 when it reports; then Studio-verify. Main lane: economy, progression,
  law, social, housing, combat, world.

## WP titles
09 civilian / criminal / Watch; 10 economy, merchants, market; 11 housing, storage,
crafting, research; 12 progression, lineages, paths, contracts, collections;
13 UI + accessibility; 14 player journey; 15 hidden gap search; 16 remediation +
coverage; 17 final self-review + acceptance.

## WP16 backlog (from earlier WPs; resolve in WP16)
WP06: bulk sell/salvage/transfer, equipment comparison, View All Storage, drop
item, Grimoire stages + chapter rewards, new-item highlight, preset buy-missing,
provenance certificate, consumable refill, equipment undo, one-tier-higher draw.
WP07: sprint/crouch/dodge, CC diminishing returns, wand melee when out of mana,
channel interrupt only by heavy hits, heal-over-time scrolls, armor repair channel,
spell affinity, wind-up for powerful spells, group scaling of bosses (done M10.7).
WP08: multi-stage treasure maps.
WP09: corpse bag / lootable remains (M4.15, M4.10), corrupt officer path (A16, GC.B.20),
police district marker expiry + last known position (M4.6), visible hostile-zone
boundaries (GC.B.2), Tavern bounty board (GC.B.18), 3 s surrender hold (GC.B.22),
Watch ranks (GC.B.23), 2 s finish interaction (GC.B.25), recovery inbox (FB.14).

WP10 (gameplay): gold-bought Sigils ceil(30% appraisal) (M6.S1), healer cleanse price 20% + Essence
(GC.D.15), Veiled Exchange relocation + randomized 5-8 stock (M10.19/21), shop rotation (M6.7),
shard grants L35/60/100/Ascension (M6.2), market context in inspection (FD42.28.d/QOL.14),
preset buy-missing (FD42.30.b), trade privacy (FD42.55.b), saved searches (QOL.40), buy orders
(GC.F.5), gifts (GC.F.8), two-sided trade window (GC.F.7/M6.G6), extra listings (M6.G2),
scam warnings (GC.F.11), purchase history UI (M12.13).
WP10 (mock monetization, flag off): A06 HP/MP upgrades, A22/MON.8 season pass, A23 VIP, M6.3 gold
packs, M12.4/5/6/7/9/10 products.

WP11: functional Community Hall (noticeboard, collect-all, jobs overview, regional facility
station) + Property Row (property directory, visiting controls, construction preview, showcase)
- these are signed buildings only (DISCONNECTED); businesses Bakery/Distillery/Loom/... with
level unlocks + shared cap (M8.28/FB.24/25); timed crafting (M8.22); research queues (M8.27);
furniture preview/rotate/move/undo (FD42.56); furniture from crafting/loot; themes (M8.6).

WP12: INCORRECT rules to correct: level gold 10xL cap 500 + milestones (FB.30), rested XP
72 h / +25% / 60 min (M9.18), history 50 + records (M9.21), spell mastery 6 ranks XP (M5.B5),
Path mastery 100+20L from action XP (M5.B4), limited spells while flying (M5.6). Missing:
extra Paths 1000 g (M5.B1/FB.13), saved identities / Essence Archive + switch (A19/M5.B2),
earned tickets + shard redemption (A07/A09), shard grants (M6.2), Ascension rank rewards
(FB.32) + XP growth per cycle (M9.3) + ranks I-X enabled (FD42.52.b), achievements/titles
categories (M9.9/CC.10), faction standings (M9.10/CC.6), per-event action XP (FB.27).

WP13: saved Settings (save field) for HUD toggles, notification categories, text scale,
colorblind, captions, camera distance, touch button layout, key remaps (FD42.42/43, QOL.42-48,
IP.5, FDL.R12.55); damage numbers (M5.17); minimap (M3.4); death recap cause + recovery
buttons + XP split (GC.C.6/RB.4); quest pin (FD42.21.b); journal available tab (QOL.36);
menu Grimoire/Atlas tabs (M13.2); event progress (IC.F03.4); stash search/compare (M7.19);
safe insets (QOL.47.b); gamepad (QOL.48); deploy preview (D.J12).

WP14: squad max 3 (M3.9); cooperative quest credit for the 43 catalog quests (FD42.23/
CAT.q.4/WS.41); loot requests; recent players + nearby/friends invites; social privacy
settings (invites, duels, inspect, emotes, trades) + block checks; duels 2v2/3v3; broom
course + spell trial; leaderboards weekly/wealth/discoveries.

WP15: analytics events (D.R13); far-NPC simulation skip (WS.28).
WP03: day 20 min 12/8 (M10.1); weathers clear/rain/fog/thunderstorm/aurora 4-8 min (M10.2);
rain -20% hearing (M10.3); night enemies (M10.4); destructible doors/windows (M10.14/M5.16);
Waygate camping (GC.A.16); safe spawn 60 studs (GC.A.9); map/minimap/compass/markers
(FD42.37/39); unstuck (FD42.41/QOL.33-35); deploy warnings (FD42.32/QOL.23/24); remember last
region (QOL.22); extraction XP formula (FB.28).

## Studio runtime pending (Studio closed 2026-12-03 during WP09; needs the founder to reopen + Rojo Connect)
WP09: Ghost hunts a creature (stays Ghost, creature fights back, drops); break-in as
Ghost -> CrimeWarning -> confirm -> Red; Watch join refused under level 20.

## Progress log
- 2026-12-03 CLOSURE (WP17). Provenance certificates (M7.12), story branch rule (FD42.20), merged string centralization (MON.11) and the staged tutorial (RB.3/MON.10/IP.6). Studio: all 14 tutorial steps, the crime lock, extraction and Skip (runtime/wp16-tutorial.md); a missing Tavern training dummy was found and fixed (Util/TrainingDummy). Register: 0 gaps; 212 of 212 audit gaps corrected. check.ps1 all pass, 808 tests; rojo build ok. Final report docs/UPDATE_0.46.md: CONDITIONALLY READY for 0.47 (founder acceptance, [DEFAULT] review, B1). Awaiting the founder: no merge into main. Technical closure checkpoint: c09b778.
- 2026-12-03 Merged the NPC + enemy batch (5763e7d): enemy states/telegraphs, ranks + hazard combos, route networks + pathfinding, near-player simulation, danger responses, hub bounty board, Watch issued kit. Studio: chase/telegraph/attack loop, ranks, NPC simulation, bounty row, kit (runtime/wp16-npc-enemy.md); a leash-state bug was found and fixed. Gaps 13 -> 6. Agents started for the staged tutorial (RB.3/MON.10/IP.6) and string centralization (MON.11).
- 2026-12-03 WP16 batch 6 + merged housing (34f09f4, save v26) + save v27. Housing Studio-verified: house, themes, furniture buy/place/move/rotate/undo with refusals, business, showcase, directory, noticeboard. Batch 6: vault expansions (M7.13), storage totals, tooltips, context menu, drag-and-drop, "Pack all", authored-quest lines on inspection (needs + rewards). Batch 6b: multi-stage treasure maps (M10.17), Ascension trials I-X (FB.32), recovery inbox wired to the v23 Recovery.Inbox (FB.14), wand-skin and effect cosmetic slots (M12.9, v27). Mobile run on an iPhone simulator (QA.Q54) found and fixed missing touch buttons and minimap/consumables covering Cast (Util/TouchActions). Evidence: runtime/wp16-housing.md. Gaps 46 -> 13, 756 tests.
- 2026-12-03 WP16 batch 5 (container refresh, tier-up gear, in-run equip, item drops + ground-bag lifetime/log, disclosed curses incl. Hollow Heart, consumable refill, named/last-used presets, collapsed + universe find announcements) + merged Grimoire batch (e9f6a9b: entry states, 9 chapters, milestone rewards, entry pages, inspection line). Studio: drop/pickup, Grimoire discover -> catalogue on extraction (runtime/wp16-batch5.md). 715 tests.
- 2026-12-03 WP16 batch 4 (bulk sell/salvage/move with versioned quotes, View All Storage, equip compare + undo, sorts, NEW marks) + merged agent batches combat/law (d3eaa91) and social/world (a60c592). Studio: bulk salvage/move, stale-quote refusal, compare, undo, movement runtime-verified (runtime/wp16-batch4.md). Gaps 111 -> 63, 678 tests.
- 2026-12-03 WP16 batch 3 Studio: Path unlock/switch, Ascension rank 1 (re-replication, shards, ticket, title), ticket roll, shard redemption, archive pending claim, mock switch, emotes, inspect, Red extraction reputation + First Escape title runtime-verified (runtime/wp16-batch3.md). VERIFIED_RUNTIME 64 -> 76; gaps 111.
- 2026-12-03 WP16 batch 3 progression (save v25): Path unlocks (gold / mock), Essence Archive + pending claim, lineage tickets + rolls, shard redemption, identity switching (gold / mock), Ascension ranks I-X (titles, tickets, XP growth, open-trade block, re-replication), 24 achievements + wearable titles (Title_ disconnect fixed), stat counters, five factions + scaled reputation (Red extractions now counted), inspect title/badges, emote display + privacy. Gaps 126 -> 111 (+2 IMPLEMENTED_UNVERIFIED), 620 tests.
- 2026-12-03 WP16 batch 2 (save v24; gold Sigils + SigilShrine; shop rotation; shards; two-sided trades, gifts, buy orders, price context, saved searches; privacy, recent/nearby players, block checks; mock kits/boosts/gold packs/cosmetics/club/season/spend limit + history; preset buy-missing; analytics): gaps 196 -> 165, 572 tests, commit 0f48d15.
- 2026-12-03 WP16 UI fork merged (settings, remaps, HUD toggles, captions, camera, touch layout, minimap/compass/markers, damage numbers, death recap, XP split, deploy preview, unstuck, quest pins, Quests/Grimoire/Atlas/Chronicle tabs, event contribution). Studio: Sigil shrine, rotation, buy-missing, boosts/spend limit, text scale (bug fixed), minimap/compass, damage numbers, death recap, unstuck runtime-verified (runtime/wp16-batch2.md). Gaps 165 -> 126, 600 tests.
- 2026-12-03 WP16 batch 1 (XP rules, mastery, rested, records, world clock/weather, squad 3, broom spells, cleanse, vitality mock, Veiled Exchange): gaps 212 -> 196. Studio: Veiled Exchange buy + container action XP runtime-verified.
- 2026-12-03 WP15 + WP03 statuses done (no code). Next: WP16 implementation.
- 2026-12-03 WP14 statuses done (no code).
- 2026-12-03 WP13 statuses done (no code).
- 2026-12-03 WP12 statuses done (no code).
- 2026-12-03 WP11 statuses done (no code).
- 2026-12-03 WP10 statuses done (no code changes).
- 2026-12-03 WP09 done (crime confirmation, legal hunting, individual crime, Watch admission, FB.17 bounty).
