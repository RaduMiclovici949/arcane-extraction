# 0.48 WP10 Social (PX03-091..100, PX07-01..40)

Lane `feature/0.48-social`. Flag **`Social048`** (off in Release, on in Gameplay). With the flag off every new
service answers "as if absent": no remote reply, no notice, no sweep, no guide facts, and the owner hooks fall back
to their 0.47 paths (`tests/Social048` "flag off" cases). No new flag, no `Features.Version` / `DataVersion` bump and
no save-template change: everything new is session state or a read model over existing saved facts.

Founder rule ED-0.48-09: no new co-op puzzle content. PX07-17 adds role cues to the **existing** fixture puzzles
(`Config/Fixtures`), and every fixture can still be solved alone. PX07-13 (standalone minigame) is revoked; PX07-14
is limited to observing existing duels, exhibitions and practice with permissions; PX07-20 builds no 0.7 city.

## What was built

| Module | Role |
|---|---|
| `Shared/Config/Social048` | Cues, magic plays, meeting points, invite / assist limits, text audit table (all numbers `[DEFAULT]`) |
| `Shared/Util/SocialRules048` | Pure rules: invite limits, readiness, shared maps, match status, solo alternatives, credit lines, assistance, support tally, celebration, regroup, magic-play checks, fixture roles, stories |
| `server/Util/TextFilter` | Roblox `TextService` filtering for player-written text; fails closed (nil = refuse) |
| `SocialSafetyService` (Common) | Invite limits (`:Ask` / `:Declined`), Quiet session, preset-word eligibility (`CanUserChatAsync`, cached, fail closed); `RequestSocialSafety` |
| `SquadReadinessService` (Common) | Readiness read model (`RequestSquadReady` View / Ready), shared regions, match status, solo alternatives, credit rules, regroup, mentoring line; two Adventure Guide rows via `RegisterSource("Social048.Squad")` |
| `SquadCueService` (Common) | Preset squad cues (`RequestSquadCue`), run roster, end-of-run status to mates, assistance recognition (heal / revive / shield), celebrations, discovery reactions, fixture-use cue |
| `SocialSpaceService` (Common) | Harmless magic play in hubs (`RequestMagicPlay`), Tavern meeting-point rugs |
| `PlayerStoryService` (Common) | `RequestStories`: the player's own journal from saved achievements, secrets, quests and totals |
| `HomeVisitGuardService` (Neighborhood) | Revocation: blocked or no-longer-allowed visitors leave the lot; visit gate for `PropertyService` |
| Client `SocialHubController` | Social window (U / touch button): Squad, Cues, Play, Stories, Safety tabs |
| Client `SquadCueController` | Cue row (P), ally markers with status words, cue bubbles, celebrations, fixture role boards |
| Client `MagicPlayController` | Draws magic play / emotes (FeedbackFx motifs); skips muted players |
| Client `HomeFeelController` | Home arrival welcome, furniture glow + caption, trophy placement crown |
| Client `Util/SocialMute` | Session mute list (local) |

Owner edits (small, read-only hooks or flag-gated calls):
- `DownedService:OnRevived(cb)`: a new hook fired after a successful revive. **Unflagged**, it only notifies listeners.
- `SquadService`: `:Ask` before an invite, `:Declined` on a decline, plus `FillPoolSize()` (read-only).
- `DuelService` / `DirectTradeService`: `:Ask` before a challenge or trade request; trades also count `:Declined`.
- `SocialService:Allows`: a Quiet target refuses Invites / Duels / Trades. Inspect adds `gear` names when the flag is on.
- `CommsService` quick messages: the sender and each receiver must be chat-eligible (flag on).
- `TradeService` saved-search name: stored filtered (flag on), and refused when the filter fails.
- `PropertyService:SetVisitGate(fn)`: visit refuses gated visitors.
- `SocialController` inspect card: a "Wearing ..." line.
- Net.luau, under `-- 0.48 Social (WP10)`: 5 Request + 5 fact remotes.

Every new `Request*` handler checks argument types, then RateLimit, then the flag, then state.

## Requirement -> file / test

Abbreviations: S48 = `tests/Social048.spec.luau`; SR = `SocialRules048`.

| Id | Built as | Evidence |
|---|---|---|
| PX03-091 shared discovery reactions | SquadCueService: `AchievementService:OnDiscovered` -> squad mates within ReactRange get a reaction; no secret id sent | SquadCueService, SquadCueController; S48 text keys |
| PX03-092 cooperative celebration | `:Celebrate` on shared encounter victory / two-mate extraction; at least two people, cooldown | SR.celebrate; S48 celebration + service cases |
| PX03-093 harmless magical play | Hub-only plays, never in a run, no damage / reward fields | SocialSpaceService, MagicPlayController; S48 playAllowed + service |
| PX03-094 distinct magical emotes | 6 plays with distinct motifs / colours; targeted plays need Emotes consent and range | Config/Social048.Plays; S48 consent case |
| PX03-095 home arrival personality | Welcome caption + glow on entering your own plot | HomeFeelController |
| PX03-096 furniture interaction feedback | Glow + caption within 7 studs of a placed piece | HomeFeelController |
| PX03-097 trophy placement satisfaction | Crown + caption when a new trophy display appears on your lot | HomeFeelController |
| PX03-098 exhibit inspection | Existing museum plaques / inspection (Loot lane) + opt-in exhibitions | MuseumRules, Neighborhood/MuseumController, ExhibitionService; Loot048, Social047H |
| PX03-099 character identity presentation | Inspect card adds visible gear names (Inspect privacy unchanged) | SocialService.gearNames, SocialController; S48 Allows case |
| PX03-100 memorable player stories | Journal from saved facts only, newest first, unknown ids skipped | PlayerStoryService, SR.stories; S48 stories + view |
| PX07-01 easy friend joining | Social window Squad tab: invite / regroup in one tap through the existing RequestSquadInvite | SocialHubController, SquadReadinessService; S48 regroup |
| PX07-02 beginner-friendly co-play | Readiness rows show beginners, kit due and the admission refusal in the queue's own words | SR.readiness; S48 readiness |
| PX07-03 shared adventure selection | Regions every member is admitted to (intersection, no bypass) + guide row | SR.sharedMaps, GuideRows; S48 readiness + guide |
| PX07-04 squad readiness overview | Per-member admitted / ready / tier / packed; Ready mark per session | SquadReadinessService; S48 Ready case |
| PX07-05 individual progression clarity | Credit lines: own loot, own XP, co-op range rule | SR.creditLines; S48 readiness (credit) |
| PX07-06 contextual squad coordination | 7 preset cues with ping kinds, squad only | SquadCueService; S48 cue cases |
| PX07-07 communication-independent squads | Game-state markers (Downed / Extracting / role boards) need no chat | SquadCueController |
| PX07-08 meaningful assistance recognition | Heal (CombatService.OnHealed), revive (Downed.OnRevived), shield (Spell.OnMeaningfulUse); never self | SR.assist; S48 assist + heal case |
| PX07-09 respect individual decisions | Each mate's end-of-run status shown; leaving / extracting alone is never blocked | SquadCueService.tellMates |
| PX07-10 friendly regrouping | Last-run squad mates here, re-invite through normal checks; guide row | SR.regroup; S48 regroup + guide |
| PX07-11 social tavern layout | Three meeting rugs that avoid stations | SocialSpaceService; S48 meeting points |
| PX07-12 recognizable meeting locations | Named billboards (Hearth, Departure, Training) | Config/Social048.MeetingPoints; S48 |
| PX07-13 standalone minigame (REVOKED) | Verified: no minigame remote / category / reward surface | S48 "PX07-13 revoked scope" |
| PX07-14 social spectating (REVISED) | Squad-only spectate camera kept; duels consented and reward-free; exhibitions opt-in | SpectateController, DuelService, ExhibitionService; S48 scope |
| PX07-15 voluntary exhibition discovery | Existing opt-in ExhibitionService; Exhibition reason is a code (text audit) | ExhibitionService; Social047H, S48 text audit |
| PX07-16 friendly dueling | Duel challenges go through privacy, Quiet and invite limits | DuelService; S48 SocialService case |
| PX07-17 accessible cooperative puzzles | Role boards on existing fixtures (which equipped spell opens it); solo path stays | SR.fixtureRoles, SquadCueController; S48 fixture roles |
| PX07-18 quiet-server functionality | Solo alternatives listed when few players are here | SR.alternatives; S48 solo case |
| PX07-19 social interaction restraint | Quiet session, celebration / cue cooldowns, no global broadcasts | SocialSafetyService; S48 Quiet case |
| PX07-20 Social Capital compatibility | No city; recognition is non-currency session state over existing records | (constraint) S48 no-grant scan |
| PX07-21 organic cooperation | Public event contribution without a party (existing) + credit line | Util/Contribution, EventBannerController; SR.creditLines |
| PX07-22 contribution transparency | Existing event contribution banner + Credit.Events line | EventBannerController; S48 readiness (credit) |
| PX07-23 meaningful support roles | Run-end support tally (healed, revived, shielded) | SR.addSupport / supportLine; S48 assist |
| PX07-24 community accomplishment | Existing community restoration status (verified progress) | CommunityRestorationService; Social047H |
| PX07-25 solo progression guarantee | Every guide activity Solo / Either; no quest needs a squad | S48 solo case |
| PX07-26 optional cooperative advantages | Co-op range rule shown; nothing requires a squad | SR.creditLines; S48 solo case |
| PX07-27 low-population alternatives | Alternatives in Tavern / home when the server is quiet | SR.alternatives; S48 |
| PX07-28 matchmaking transparency | Squad size, AutoFill state and pool size in words | SR.matchStatus; SquadService.FillPoolSize |
| PX07-29 voluntary mentorship | "Mentoring" recognition line (level gap); no currency | SR.readiness; S48 readiness |
| PX07-30 anti-griefing audit | See "Anti-griefing audit" below | S48 invite / Quiet / consent / revocation cases |
| PX07-31 native communication | Roblox TextChatService eligibility (`CanUserChatAsync`), fail closed | SocialSafetyService; S48 preset words |
| PX07-32 quick words integration | Cues and quick messages need chat eligibility on both ends | SquadCueService, CommsService; S48 cue no-chat |
| PX07-33 voice eligibility | Voice / VoiceChannels stay off in Gameplay; no voice code added | S48 flags case |
| PX07-34 accessible mute and report | Safety tab: mute (local + comms mute), Roblox block prompt, report guidance | SocialHubController, SocialMute |
| PX07-35 invitation controls | Per-pair and per-target limits, declines weigh double, Quiet | SR.invite*, SocialSafetyService; S48 |
| PX07-36 housing privacy | Mode change or block revokes: visitors are moved off the lot; gate refuses entry | HomeVisitGuardService, PropertyService; S48 visits |
| PX07-37 public content moderation | Text audit of every string parameter; saved-search name filtered | TextFilter, TradeService; S48 audit + filter |
| PX07-38 age-appropriate presentation | Copy kept neutral; human rating review needed | EXTERNAL |
| PX07-39 younger-audience publishing gate | Platform eligibility / questionnaire | EXTERNAL |
| PX07-40 safety regression testing | `tests/Social048.spec.luau` (32 cases) in the Lune suite | S48 |

## Anti-griefing audit (PX07-30)

| Vector | Control |
|---|---|
| Repeated invites / duel / trade asks | `:Ask` limit (3 per pair / 60 s, 6 per target, decline = 2) then suppressed 300 s; Quiet session; privacy + blocks first |
| Emote spam at a player | Targeted play needs the target's Emotes privacy, 30 studs, cooldown; viewers' own privacy filters drawing; mute hides it |
| Cue spam | Preset keys only, 2 s cooldown, squad only, chat-eligible only |
| Unwanted home visitors | Visit gate + 2 s sweep after a block or a stricter mode |
| Beginner harassment | Readiness never queues or blocks; admission words unchanged; mentoring is recognition only |
| Obstruction at stations | Meeting rugs are non-colliding and at least 10 studs from stations |
| Free text | Only the saved-search name is player-written; it is filtered (fails closed). Everything else is a preset or code |

## [DEFAULT] values (0.48 autonomous design)

- **Invites:** WindowSeconds 60, PerPair 3, PerTarget 6, DeclineWeight 2, SuppressSeconds 300.
- **Assist:** HealMin 25, ShieldReach 6, PairCooldown 45.
- **Cooldowns:** CelebrateCooldown 60, CueCooldown 2.
- **Ranges:** ReactRange 150, RegroupSeconds 1800, MentorLevelGap 10, StoriesMax 40.
- **Plays:** PlayRange 30, PlaySeconds 3, PlayCooldown 2.5.
- **Meeting points:**
  - Hearth: offset (12, 0, 4), radius 6
  - Departure: (-16, 0, 2), radius 6
  - Training: (8, 0, 0), radius 5
- **Visit sweep:** 2 s.
- **Request rate limits:** 0.4 to 0.5 s.
- **Client:** fixture role boards within 40 studs, furniture glow within 7 studs, trophy warm-up 3 s.
- **Guide row base weights:** Regroup 6, Readiness 5.
- **Key binds:** U (Social window), P (cue row).

## Bible candidates adapted or rejected

- **Adapted:**
  - Shared discovery reactions name the discovery kind, never a secret id (no spoilers or leaks).
  - Spectating is limited to squad mates and existing consented activities (PX07-14 revised).
  - Co-op puzzles are role cues on existing fixtures (ED-0.48-09).
- **Rejected:**
  - Standalone minigames and their rewards (PX07-13 revoked).
  - A public free-text board or player-written titles: no new editable text was added.
  - A "Social Capital" currency or city (0.7).
  - Mentorship payouts (would be farmable).
- **Deferred:** custom audio for home feel. The `Social.Home` / `Social.Furniture` sound slots stay empty until the 0.5 art and audio work.

## Open seams

- **Guide:** two rows are registered via `RegisterSource("Social048.Squad")`. The Guide lane's own squad = "Either" togetherness is unchanged.
- **UI lane:** the Social window is its own controller. The menus / Grimoire / Map windows were not touched; a menu entry for the Social window is the Ui lane's call.
- **Access lane:** the Social window registers one `TouchActions.bind("SocialHub", ..., 64)` button. The cue row has no touch button: cues are also in the Social window Cues tab. Placement belongs to the Access lane.
- **Reduced effects:** magic-play and celebration FX use the WP04 FeedbackFx kit, which already honours effect intensity, reduced motion and photosensitivity. FeedbackFx draws only with `Feedback048` on (both flags are on in Gameplay); with it off, the social text still shows.
- **Report:** Roblox's own report flow (Esc menu) is described in the Safety tab. There is no in-game report form.

## Studio benchmark script (founder / reviewer; not run by this lane)

Setup: Workspace `Feature_Social048 = true` (or the Gameplay profile), two Studio test clients (Test > Clients 2).

1. **PC hub.**
   - Press U: the Social window opens on Squad.
   - Invite client 2 and accept; both see readiness rows.
   - Give client 2 tier 2 gear: its row shows the queue's own refusal, and Hollowmere drops out of the shared regions.
2. **Ready.**
   - Mark Ready on client 1; client 2 sees it.
   - Re-form the squad: the mark clears.
3. **Invite limits.**
   - Invite, decline, then invite again: "suppressed" notice. It clears after 300 s (use `DebugTimeOffset` or wait).
4. **Quiet.**
   - Client 2 Safety tab, turn on Quiet.
   - Client 1's squad invite, duel and trade are refused; emotes still work.
5. **Magic play.**
   - In the Tavern, Flourish (untargeted), then Sparkles on client 2.
   - Set client 2's Emotes privacy to Nobody: the targeted play is refused.
   - Start a run: plays are refused.
6. **Cues on a map.**
   - Workspace `PlaceKind = "Map"`, both in one squad.
   - Press P, send "Ready to extract"; the mate sees the bubble.
   - Downed / extracting markers show on the ally.
   - Heal the mate (Restoring Thread) for at least 25 HP: both get a recognition notice; the run end shows the support line.
7. **Fixtures.** Stand within 40 studs of a fixture: the board names who can open it. Solo with the right spell works.
8. **Home.**
   - Neighborhood: walking onto your own plot shows the welcome.
   - Walking near furniture glows it.
   - Placing a trophy shows the crown.
   - Set Visits = Private while client 2 visits: client 2 is moved to the spawn with a notice.
9. **Touch.** Device emulator (phone): the Social button opens the window, all tabs are reachable, and cues are sendable from the Cues tab.
10. **Denial.**
    - Simulate no chat permission (temporarily return false from `SocialSafetyService.chatCheck`): cues and quick messages are refused with a notice, and game-state markers still show.
11. **Reduced effects.** Settings > reduced effects on: plays and celebrations show text with minimal FX.
12. **Flag off.** `Feature_Social048 = false`: no Social button, no rugs, invites behave as in 0.47.
