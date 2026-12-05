# 0.48 WP05: NPCs and the magical world (World048)

Lane: World (PX-WP05: PX03-031..050, PX03-071..090, PX05-31..40). Flag `World048` (off in Release, on in the Gameplay profile). Everything here is presentation. No line, prop, reaction or moment grants a reward, opens a door, changes a permission, moves an NPC or reveals a hidden secret. With the flag off nothing is built, tagged, sent or drawn, and NpcService keeps its 0.47 toast line.

## 1. What was built

| Piece | File | Role |
|---|---|---|
| NPC lines | `src/shared/Config/NpcLines048.luau` (generated) | 180 line sets (101 catalog + 79 roster NPC ids): voice, region, verified-reaction kinds, routine line, success line, lineage opt-in, dignified flag; 9 voices; 6 running jokes; 7 mishaps; 7 rivalries; regional / weather / night / event small talk; 4 lineage templates |
| Line rules | `src/shared/Util/NpcLineRules.luau` (pure) | talk: recognition, verified reactions once, greeting suppression, service-line stepping; ambient: caps, context lines once, deterministic rotation |
| Line service | `src/server/Services/Common/NpcLineService.luau` | owns only the per-session line memory; reads saved facts (never writes); `NpcService:SetTalkHook`; ambient tick |
| NpcService hook | `src/server/Services/Common/NpcService.luau` | `SetTalkHook(fn)`: runs after NpcService chose its line; quest / shelter / cower / Red = blocked (line passes through). No hook = 0.47 behaviour |
| Speech bubbles | `src/client/Controllers/Common/NpcLineController.luau` | bubble above the NPC (max 2), talk caption at the bottom, TextScale, no fade under Reduced motion, mishap puff via FeedbackFx |
| World data | `src/shared/Config/World048.luau` | reactions, fixture looks, Tavern / layout tags, experiment rack, roadside, viewpoints, underground, phenomena, weather, rare spectacles, wildlife, caps |
| Vignettes | `src/shared/Config/WorldMoments048.luau` (generated) | the 46 bible vignettes, each bound to a real catalog anchor (`<site>.public-intake`, or `T.N1.work` / `T.N2.work`) |
| World rules | `src/shared/Util/WorldRules.luau` (pure) | place key, element match, reaction cap / cooldown, beat pacing, vignette cooldown, rare spectacle pick, underground, viewpoint |
| World server | `src/server/Services/Common/WorldMomentService.luau` | tags decorations `WorldReactive`, places non-colliding greybox props, forwards `WorldMoment` facts after `FixtureService:OnUsed` and `AchievementService:OnDiscovered` |
| Reactions | `src/client/Controllers/Common/WorldReactionController.luau` | spell reactions, utility-magic looks + reveals, door greetings, Tavern animation, displays, architecture chime, night lanterns |
| Ambience | `src/client/Controllers/Common/WorldAmbienceController.luau` | vignettes + landmark names, phenomena, weather, rare spectacle, viewpoints, underground tint, wildlife, mystery cues, discovery card |
| Local motion | `src/client/Util/WorldProps.luau` | a moving prop is a local non-colliding copy; the server part only hides locally |
| Route audit | `src/shared/Util/RouteDensity.luau` (pure), `tools/audit/route048.luau` | PX05-31 empty-stretch report (§6) |
| Generator | `tools/audit/world048.py` | builds NpcLines048, WorldMoments048 and `Strings048/World.luau` from the bible candidates (§4) |
| Text | `src/shared/Config/Strings048/World.luau` (generated) | 506 keys, every player-visible word |
| Tags / remotes | `MapTags.WorldReactive`, `MapTags.WorldVignette`; `Net` `NpcLine`, `WorldMoment` (server -> client only) | |

No `Request*` remote, no save field, no new flag, no Features / DataVersion bump.

## 2. Rules every line and moment follows
- **Facts only.** Recognition and reactions read the loaded profile and never write it:
  - `Quests.Done`, by giver and district through `Util/NpcRapport.questIndex`;
  - `Stats.Bosses` and `Stats.Extractions`;
  - `Progress.Atlas`;
  - catalogued `Grimoire` entries;
  - `Identity.Lineage`.

  A reaction needs the saved counter to have risen during this session. It is acknowledged once, by the first NPC who remarks on it.
- **Never in the way.** Quest dialogue, danger (shelter / cower) and law (Red) lines pass through unchanged. Ambient lines go to one player only and never take input (`Active = false`). Limits:
  - one ambient line per player every `PlayerGap` (40 s);
  - the same NPC again only after `NpcGap` (150 s);
  - none in combat (damage in the last 8 s);
  - none within 12 s of a talk;
  - at most 80 a session.
- **Greetings.** First talk this session: recognition (finished quests from this NPC or its district) or the NPC's own greeting. Back after 300 s: a short welcome-back. Otherwise the service lines step without the greeting (PX03-080, PX05-39).
- **Essential staff fixed.** The 12 `Roster.Essential` Tavern NPCs keep one anchored `work` row at a TAVERN anchor at every hour. Their service is welded to them and open while `Activity == "work"`. World modules never set `Activity` or `ServiceOpen`, never call `MoveTo` / `Navigator` / `PivotTo` and never touch schedules (test).
- **Props.** Every placed prop is Anchored, with `CanCollide` / `CanQuery` / `CanTouch` false. A prop is never a Station, MagicFixture, Container or Destructible. Fixtures stay consequential. Their presentation comes only from:
  - the server fact sent after a valid use;
  - replicated state (`Broken` false, `Charged` false, `Solved` true).
- **Pacing (PX05-38 / 40).** One ambient beat at a time, 20 s apart, none in combat. Nothing shows at Minimal effects, nothing moves under Reduced motion, and lights are gentle in photosensitive mode (FeedbackFx gates from the Feedback lane). A vignette plays on the first local visit, then at most every 90 s.
- **No FOMO.** The rare spectacle is deterministic per world day and place (about 1 night in 5). It is never announced, gives no reward and has no timer.
- **Hidden stays hidden.** Mystery cues play only beside exploration step markers that are already visible. A hidden step is never hinted.

## 3. Requirement -> file / test
Tests: `tests/World048.spec.luau` (32 cases).

| Req | Built in | Test |
|---|---|---|
| PX03-031 reactive objects | `World048.Reactions`, `WorldReactionController.wake` | presentation rules: element / reach / cap |
| PX03-032 ignition | Ignite: Tavern candles + hearth, rack candle, roadside lantern, vignettes | same; motifs exist |
| PX03-033 freezing | Freeze: rack basin, Mooncrest vignette | same |
| PX03-034 lightning | Spark: rack rod; Ground fixture look + discharged reveal | same; fixture looks |
| PX03-035 levitation | Levitate: rack tome (local copy rises); Levitate fixture + Solved reveal | same |
| PX03-036 illumination | Illuminate: sun glass, milestone; Illuminate / Detect fixture looks | same |
| PX03-037 door personality | Tavern `Lintel` = Door: greeting on approach, 60 s cooldown | keys exist |
| PX03-038 cleaning / restoration | Clean: dusty shield, shrine; Restore fixture + mended reveal | same |
| PX03-039 rune mechanisms | RuneRead fixture look (after a valid use) | fixture looks |
| PX03-040 experiment spaces | 6-prop rack beside every `PracticeDummy` (Tavern corner, Practice Yard) | props never collide |
| PX03-041 curiosity landmarks | vignette props show their name on approach (70 studs) | vignettes at real anchors |
| PX03-042 environmental storytelling | 46 vignettes at public desks | same |
| PX03-043 mystery cues | leaves / dust beside visible `ExploreStep` markers | visible-only check |
| PX03-044 secret entrance satisfaction | discovery card + crown + ring after a saved Atlas entry | card follows the saved entry |
| PX03-045 room reveals | Levitate Solved / Restore whole / Ground discharged reveals | same |
| PX03-046 rooftop viewpoints | 3 Hollowmere viewpoints, caption once a session | viewpoint resolves |
| PX03-047 underground | Crypt / MillBasement / Sewer local tint + caption + motes | underground resolves |
| PX03-048 revisiting changed places | night lanterns, weather transitions, night-only vignettes | momentReady at night |
| PX03-049 wildlife | motif by `Behavior` near Wildlife047 creatures | motifs exist |
| PX03-050 discovery acknowledgment | card after `AchievementService:OnDiscovered` (journal written by its owner) | hook check |
| PX03-071 greetings | 9 voices, per-NPC routine lines, greeting on first talk | greeting test |
| PX03-072 returning recognition | `Returning1/2` from quest / district facts | returning test |
| PX03-073 accomplishment reactions | quest / boss / discovery / extraction / Grimoire, once | reaction test |
| PX03-074 lineage reactions | 8 reviewed NPCs, 4 lineage-agnostic templates, once a session | lineage tests |
| PX03-075 occupational behavior | routine line per NPC (79 new GDE lines, 6 rewrites) | binding test |
| PX03-076 rivalries | 7 pairs, both near, 900 s gap, partner answers 2.5 s later | rivalry test |
| PX03-077 running jokes | 6 NPCs x 3 steps, 600 s apart | jokes test |
| PX03-078 magical incompetence | 7 mishaps with a cosmetic puff | motifs exist; dignified excluded |
| PX03-079 ambient conversations | regional Calm / Night / weather / Event lines | context-once test |
| PX03-080 dialogue variety | revisit welcome, no repeated greeting | suppression test |
| PX03-081 animated Tavern objects | bottles animate every 25-45 s near the player | rules |
| PX03-082 harmless accidents | vignettes (bread tray, unruly mug ...) + mishaps | vignettes test |
| PX03-083 regional phenomena | `Phenomena` T / H / S / M / A every 50-90 s | phenomena keys |
| PX03-084 commercial displays | shimmer at Shop / Appraiser / Workbench / HomeShop / MarketDesk stations | rules |
| PX03-085 reactive architecture | Hollowmere bell + Chime decorations ring on `ActiveEvent` / `EclipseOpen` | rules |
| PX03-086 weather transitions | `Weather` change -> motif + caption | weather keys |
| PX03-087 rare spectacles | `WorldRules.rare` | rare test |
| PX03-088 familiar exclusion | nothing built; scan finds no familiar / companion | exclusion test |
| PX03-089 neighborhood personality | phenomena for H / S / M / A.HOME + 4 neighborhood vignettes | place-key test |
| PX03-090 shareable moments | discovery card (closable, 6 s), vignette scenes | hook check |
| PX05-31 route-density audit | `RouteDensity`, `tools/audit/route048.luau` | audit test |
| PX05-32 travel landmarks | vignette names + roadside props | audit test |
| PX05-33 roadside discoveries | 2 roadside decorations beside the road, no encounter | beside-road test |
| PX05-34 world-event discovery | event small talk + architecture chime when an event starts | context-once test |
| PX05-35 regional travel variation | region phenomena + ambient talk per region | place keys |
| PX05-36 scenic routes | viewpoints + roadside on the main roads | viewpoint test |
| PX05-37 destination readability | landmark names on approach; existing station signs untouched | vignettes test |
| PX05-38 no compulsory interruptions | beats capped, none in combat, no encounters added | beat test; no-encounter scan |
| PX05-39 repeated-route usability | no forced dialogue; greeting suppression | suppression test; no input |
| PX05-40 peaceful pacing | quiet stretches left quiet; Minimal = nothing | beat test |

## 4. Candidate dialogue: adapted, rejected, unbound
- Source: the bible NPC candidate lines. All 180 candidate ids are real runtime ids, so the **unbound list is empty**.
- Adapted: 6 routine lines rewritten for tone and clarity (T.N1, T.N6, T.N9, T.N11, M.N01, M.N03). 79 new occupational lines written for the GDE roster NPCs.
- Rejected (158):
  - 79 GDE routine candidates that repeated the 0.47 roster lines word for word;
  - 79 success lines that would spoil quest outcomes (already `NpcRoster.<id>.Success`).
- Voices: field 41, craft 38, scholar 34, trade 20, hearth 14, civic 13, watch 11, solemn 6, mentor 3. Solemn and watch NPCs are **dignified**: no jokes, mishaps or rivalries.
- **Lineage lines (PX03-074, FA-0.48-03):** T.N2 Elowen, T.N5 Silas Wren, T.N13 Weller, M.N02 Pella Page, M.N07 Arden Quire, M.N17 Rhea Index, A.N07 Cyr Seal and A.N19 Nial Relic each have their own three lines, written in their voice about their own trade. Family plays before a Path is chosen, Match when the Path's element is the lineage family, Cross otherwise. `{lineage}`, `{element}` and `{path}` are filled in; no line says what a lineage's people are like (test). Each NPC still says one at most once a session.

## 5. [DEFAULT] (0.48 autonomous design) values
- `NpcLineRules.Caps`: RevisitSeconds 300, PlayerGap 40, NpcGap 150, TalkQuiet 12, JokeGap 600, MishapGap 600, RivalryGap 900, SessionMax 80, Radius 24, PartnerRadius 30.
- `NpcLineService`: TICK 2, HURT_QUIET 8.
- `NpcLineController`: MAX_BUBBLES 2, CAPTION_SECONDS 5.
- `World048.Caps`: every value except MomentCooldown 90, which is the bible's initial tuning.
- Rack offsets, roadside positions, viewpoint radii, colours and motif choices.
- Voice assignment per role.

All of these are tuned in 0.65.

## 6. Route-density report (PX05-31)
`lune run tools/audit/route048` (default reach 45 studs, minimum gap 90):
- **Hollowmere**: 11 roads, 105 points of interest. 1 empty stretch (main road (0,-380) -> (0,-279), 100 studs), which drops to 0 with 2 roadside decorations (North Milestone, Manor Lantern).
- Tighter look (reach 30, gap 70): 5 stretches, 489 studs (main road south x2, bandit-camp trail, mine road, chapel path). These are 0.5 scenery candidates, left quiet on purpose (PX05-40).
- **Silverport / Moonspire / Astral Dominion** (generated grey-box): 13 roads and about 520-549 points each, 0 empty stretches.
- No encounter, enemy spawn or loot was added anywhere.

## 7. Seams and requests
- **0.5 art / audio request list:**
  - final models for the 46 vignette props;
  - the experiment rack (candle, frost basin, storm rod, tome, shield, sun glass);
  - roadside milestone / lantern / shrine and door-greeting faces;
  - particle art for the motifs used here;
  - sounds for the door greeting, bell chime, bottle clink, mishap puff, rare spectacle and discovery card (today: captions only);
  - bubble frame art;
  - underground colour grading per network.
- **0.5 hand-built maps:** tag decorations `WorldReactive` + `React`. Vignettes bind to anchors by id. Viewpoints and underground read the layout data.
- **0.6 (multiplayer):** ambient lines are per player. Shared conversations between players are not attempted.
- **0.65 tuning:** every [DEFAULT] above, the lineage-line review, and line frequency from playtests.
- **Other lanes:**
  - The Discovery lane owns the journal window. The card only says what the saved entry already says.
  - The Feedback lane owns FeedbackFx / FeedbackRules (consumed, not changed).
  - FixtureService rules are unchanged; only the existing `OnUsed` hook is used.

## 8. Studio benchmark (founder-run; not passed here)
Studio profile `Gameplay`, `PlaceKind` Tavern, then Map (`MapId` Map1), then Neighborhood.
1. **PC, Tavern:**
   - Walk to the bar keeper: at most one ambient bubble, none repeated within 40 s.
   - Talk twice: the greeting, then a service line. Wait 5 min and talk: the welcome-back.
   - Cast Fire at a table candle: flare + light. Cast Frost at the practice basin: tint.
   - Approach the front door: a greeting (once a minute). Bottles clink now and then.
2. **PC, Map1:**
   - Defeat a boss, then talk to any line-set NPC: one acknowledgement. A second NPC does not repeat it.
   - Light a fixture (Illuminate): lantern look + caption.
   - Find an Atlas entry: a card with its name, closed after 6 s or with Close.
   - Stand on the bell tower: viewpoint caption once. Enter the crypt: tint + caption.
   - Change the weather (`DebugStartEvent` / weather override): transition motif + caption. The bell rings on an event.
3. **Touch (Device Simulator, phone):** bubbles readable at TextScale 1.4. The caption stays above the touch buttons, and the card's Close button is tappable. Nothing blocks movement or casting.
4. **Denial:**
   - Talk to an NPC with an active quest: the quest line shows unchanged.
   - While Red: the law line shows unchanged.
   - During combat: no ambient lines, no vignettes.
5. **Reduced effects:** Reduced motion = no moving copies, glow only. Minimal = no ambience or reactions. Photosensitive = soft lights.
6. **Flag off** (`Feature_World048 = false`): no bubbles (toast line as in 0.47), no props in `WorldDecor048`, no `WorldReactive` tags, no card.
