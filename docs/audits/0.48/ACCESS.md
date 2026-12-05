# 0.48 WP09: mobile and accessibility (Access048)

Lane: Access (branch `feature/0.48-access`). Flag `Access048` (`default = false`, on in the Gameplay profile). Spec: `tests/Access048.spec.luau` (40 tests). Wave 1 (Targeting lane) already did PX06-01..06, 09, 16, 19; this lane did the remainder of PX-WP09.

## 1. What was built

| Piece | Where | What |
|---|---|---|
| Layout data | `src/shared/Config/TouchLayout.luau` | controls (Cast, Swap, the action bar, 17 detachable bar actions), small / large-screen default anchors, size range 0.75-1.5 with a 44 px floor, reserved zones (Roblox movement stick + jump button, hotbar + vitals, compass), reference screens, Ground / Flight contexts, 0.46 legacy prefs |
| Layout rules | `src/shared/Util/TouchLayoutRules.luau` (pure) | `validEntry` / `validate` (request: all valid or refused) / `clean` (saved: per entry), `mirror`, `legacy`, `safeArea`, `reserved`, `resolve` (safe bounds, no overlap, fallback order custom -> default -> nearest free spot -> smallest size -> reported conflict), `entryFor`, `mirrorX` (Roblox frame mirror) |
| Layout owner | `SettingsService` + `SettingsRules.validateLayout / layoutOf` (contract C-OWN) | `RequestTouchLayout("Set"/"Reset", layout, seq)`; the snapshot carries the cleaned `layout` and `layoutAck = { seq, ok }`. Flag off: the remote does nothing, the snapshot has no layout |
| Layout on device + editor | `src/client/Controllers/Common/TouchLayoutController.luau` | places Cast / Swap / bar / detached actions; re-places on layout, hand, screen size / orientation, spell-slot count and buttons appearing; mirrors Roblox's thumbstick / jump frames for the left hand. The editor: drag, or buttons only (Previous / Next, arrows, Smaller / Larger, Back to bar / Default spot, Hand, Reset all, Save, Close with a second-tap guard). Save status follows `TxAck`: Saving... / Saved / Not saved / Not confirmed |
| Bar | `src/client/Util/TouchActions.luau` | hidden buttons leave the flow, contexts (Flight hides Sprint / Crouch / Strike / Dodge and shows Climb / Descend), `placeBar` (move, scale, left-aligned for the left hand), `detach`, `releaseAll` (Cancel to every held button), `alias` (the tutorial's "UseHeal" lands on the quick slot holding Heal), `onChanged` |
| Accessibility controller | `src/client/Controllers/Common/AccessController.luau` | volume groups, high contrast, flight context, `InputKind` attribute, focus-loss / orientation-flip release, `Hint(action)`, WP12 friction hook `OnFriction(fn(kind, category))` |
| Rules + data | `src/shared/Util/AccessRules.luau`, `src/shared/Config/Access.luau`, `src/shared/Config/InputActions.luau` | sprint hold / toggle, contexts, input kind, device category, audio groups, platform text scale, reading pace, low-end effect step-down, two-tap confirm, quick slots, glossary; the shared input action registry |
| Client utils | `Util/AudioGroups.luau`, `Util/InputKind.luau` | SoundGroups Music / Ambience / Combat / UI under `SoundService.AccessAudio`; the input in use |
| Settings | `Config/Settings` block `-- 0.48 Access` (18 prefs, `flag = "Access048"`) + group `Audio` | TouchHand, SprintMode, Volume_Music / Ambience / Combat / UI, HighContrast, ReadingPace, DeviceTextSize, AutoEffects, QuickSlot1-4, Key_Quick1-4. The 0.46 `TouchCast*` / `TouchSwap*` prefs are `supersededBy = "Access048"`: hidden and unsettable while the flag is on, still read once as the Cast / Swap layout when no newer entry exists |
| Edits to existing code (all gated) | InputController (placement / editor hand-off only, no aim logic), MovementController (sprint toggle), BroomController (Climb / Descend), ConsumableController (4 item quick slots), RunHudController (Drop two-tap), PlacementMode (Hold spot + arrows), MenuTabs (Touch / Controls rows, empty groups hidden), SettingsController (layout, device text size), CaptionController + FixtureController (reading pace), TutorialController (input-kind text), FeedbackFx (audio group, low-end step-down), LootRevealController (audio group) |

## 2. Requirement -> file / test

| Req | Status | Evidence (file; `tests/Access048` test) |
|---|---|---|
| PX06-11 familiar movement | IMPLEMENTED | Roblox thumbstick / jump / WASD untouched, reserved zones; "defaults fit every reference screen", "a spot on ... jump / stick is never kept" |
| PX06-12 reposition | IMPLEMENTED | TouchLayoutRules, TouchLayoutController editor, SettingsService; "layout validation", "edges are clamped", "SettingsService ... remote" |
| PX06-13 sizes | IMPLEMENTED | S 0.75-1.5, 44 px floor, no overlap; "crowded small screen ... shrink only to 44 px" |
| PX06-14 left-handed preset | IMPLEMENTED | TouchHand pref, `mirror`, `mirrorX`, entries stay right-handed (per-control adjustments = the exceptions); "left-handed preset" tests |
| PX06-15 reset | IMPLEMENTED | editor Reset all, Settings > Touch Reset (two taps), `RequestTouchLayout("Reset")`; "reset ... restores the tested default exactly" |
| PX06-17 sprint options | IMPLEMENTED | SprintMode Hold / Toggle (MovementController, `AccessRules.sprint`); "sprint hold and toggle" |
| PX06-18 flight controls | IMPLEMENTED | Flight context + BroomUp / BroomDown; "flight swaps ground-only actions" |
| PX06-20 persistent prefs | IMPLEMENTED | Settings.Layout (v34) + prefs; per-device `resolve`; legacy prefs kept; "a corrupt saved entry is dropped ... never erased", "0.46 Cast / Swap prefs become the layout" |
| PX06-31 tap item management | IMPLEMENTED | every item action is a button (ItemUi rows, StashWindow, ItemCardView); "no essential action needs a gesture or a drag" |
| PX06-32 placement preview | IMPLEMENTED | PlacementMode ghost (green / red + reason, 0.46) + Hold spot / arrows; same test + tests/Housing046 |
| PX06-33 equipment comparison | IMPLEMENTED | StashWindow compare popup (M5.E4) + ItemCardView basic / advanced layers (Loot lane, tests/Loot048); phone readability EXTERNAL (0.6) |
| PX06-34 quick slots | IMPLEMENTED | ConsumableController Quick1-4 (QuickSlot / Key_Quick prefs); "four item quick slots" |
| PX06-35 touch loot | EXTERNAL | prompts are single taps, Loot All unchanged (Loot lane); "comfortable" needs real phones (0.6) |
| PX06-36 discard protection | IMPLEMENTED | Drop two-tap (RunHudController), editor Close / Reset guards, existing ItemCardView.confirm / crime consent / tutorial Skip; "a consequential tap needs a second tap" |
| PX06-37 bulk usability | IMPLEMENTED | BulkService / BulkController versioned quotes (0.46, tests/Inventory046): one tap per batch, no repeated precision |
| PX06-38 housing placement | IMPLEMENTED | Rotate / Place / Cancel buttons (0.46) + Hold spot + arrows (1 grid step, camera-relative) |
| PX06-39 map gestures | IMPLEMENTED | the full map fits one screen (no pan / zoom needed); tap = a personal marker with a Remove list; no gesture handlers (test) |
| PX06-40 button alternatives | IMPLEMENTED | editor buttons, placement arrows, Climb / Descend; "no essential action needs a gesture or a drag" |
| PX06-41 colour-independent | IMPLEMENTED | GHOST / RED words, target shapes (Targeting), colourblind palettes, editor selection = thick outline + text; "state is never colour-only" |
| PX06-42 typography | IMPLEMENTED | Gotham family only; "only readable fonts" |
| PX06-43 text preferences | IMPLEMENTED | TextScale + DeviceTextSize (`GuiService.PreferredTextSize`, `AccessRules.textScale`); "text scale follows ..." |
| PX06-44 contrast | IMPLEMENTED | HighContrast (text outline 0.2, panels 0.08 transparency; restored when off) |
| PX06-45 reduced motion | IMPLEMENTED | ReducedMotion read by Feedback / Loot / DamageNumber / NpcLine / Prologue; fixture clue fade removed; no camera shake / FOV anywhere |
| PX06-46 photosensitivity | IMPLEMENTED | reuses the Feedback flash gate (FeedbackRules, LootCeremony burst; tests/Feedback048); final-art re-audit 0.5 |
| PX06-47 effect intensity | IMPLEMENTED | EffectIntensity (Feedback) + AutoEffects low-end step-down; critical cues never reduced; "low-end devices step ..." |
| PX06-48 audio-independent | IMPLEMENTED | every cue has a caption (Feedback / Captions); captions now follow reading pace |
| PX06-49 separate audio | IMPLEMENTED | AudioGroups + Volume_*; FeedbackFx / LootReveal sounds assigned; "audio groups" |
| PX06-50 accessible cinematics | IMPLEMENTED | LootCeremony / Prologue keep text and captions with motion / effects reduced (FeedbackRules.effects); Studio step 9 |
| PX06-51 plain language | IMPLEMENTED | Access text is action-first; whole-game copy pass = Ui lane seam |
| PX06-52 terminology | IMPLEMENTED | `Config/Access.Glossary` + `AccessRules.glossary` over every string; "one term per mechanic" |
| PX06-53 labelled icons | IMPLEMENTED | every touch button is a text button; "every control and input action has a short label" |
| PX06-54 demonstration-first | IMPLEMENTED | tutorial steps complete by doing (signals = actions, tests/Tutorial046), training dummy, lesson replay (Prologue lane) |
| PX06-55 reading pace | IMPLEMENTED | ReadingPace for captions / fixture clues; tutorial panel never auto-dismisses; "reading pace ..." |
| PX06-56 expanded explanations | IMPLEMENTED | Discovery advanced text / help (tests/Discovery048), item card advanced layer (tests/Loot048) |
| PX06-57 language-ready | IMPLEMENTED | text centralized (tests/Strings046); Access UI uses AutomaticSize + wrapped buttons, short-label test; older fixed-width windows = Ui lane seam |
| PX06-58 settings before risk | IMPLEMENTED | Settings tab drawn unconditionally, Menu button in every place; "settings are reachable before any risk" |
| PX06-59 no mandatory comms | IMPLEMENTED | no chat / voice step; voice flags off by default; same test |
| PX06-60 input alternatives | IMPLEMENTED | sprint toggle, Climb / Descend, lockpick = one timed press with key / breach / window alternatives; "every held / precision input has ... alternative" |
| PX06-61 shared action architecture | IMPLEMENTED | `Config/InputActions` (inspected, not migrated); "every TouchActions action in src is in the shared registry" |
| PX06-62 dynamic input detection | IMPLEMENTED | `Util/InputKind`, `InputKind` attribute, tutorial text + Settings row switch; "input kind ..." |
| PX06-63 safe area | IMPLEMENTED | every Ui.screen = DeviceSafeInsets (0.46) + reserved zones + margin; "safe-area math", "defaults fit ..." |
| PX06-64 controller foundations | IMPLEMENTED | gamepad bindings in the registry, `Hint` pad prompts, the editor is fully button-driven (gamepad selection); no console launch |
| PX06-65 low-end presentation | IMPLEMENTED | AutoEffects (quality <= 3 steps decor down one level); real performance 0.6 |
| PX06-66 network-aware feedback | IMPLEMENTED | layout save: Saving... -> Saved / Not saved / Not confirmed (TxAck; Unknown is never a rejection); prefs show at once and the snapshot confirms or reverts (0.46) |
| PX06-67 interruption recovery | IMPLEMENTED | focus lost: held buttons get Cancel, a held beam releases, a toggled sprint stops; orientation flip releases held buttons and re-places the layout; the editor keeps its draft; real calls / backgrounding EXTERNAL (plan §6) |
| PX06-68 device telemetry hook | IMPLEMENTED | `AccessController:OnFriction(fn(kind, category))`, kinds LayoutConflict / LayoutFallback / LayoutRejected / PlatformMirrorUnavailable / InputInterrupted, once a minute per kind, category only; WP12 subscribes (no analytics here) |
| PX06-69 real-device validation | EXTERNAL | plan §6 (0.6) |
| PX06-70 release gates | IMPLEMENTED | checklist §7; the automated half is tests/Access048 |

## 3. [DEFAULT]s (0.48 autonomous design)
Every number in `Config/TouchLayout` (anchors, size range, 44 px floor, margin 8, gap 4, search step 8, 32 entries, nudge 2 %, reserved geometry, reference screens) and `Config/Access` (volume groups and slot mapping, platform text scales 1 / 1.15 / 1.3 / 1.4, reading pace 1 / 1.75 / 2.5 and 0.3 s a word, 3 s minimum, contrast 0.2 / 0.08, low-end quality 3, phone axis 500, confirm window 3 s, quick-slot defaults Heal / Mend / Mana / Haste with keys F / G / none / none). SettingsService layout rate limit 0.5 s. Editor ack timeout 6 s. Friction cooldown 60 s. Pref defaults: Right hand, Hold sprint, volumes 1, contrast off, Standard pace, device text size on, adapt effects on.

## 4. Bible candidates adapted / rejected
- **Adapted:** "left/right preset" = one mirrored layout with per-control adjustments (saved right-handed, so switching hands never loses anything). "Four distinct item quick slots" = consumable effects (the weakest matching scroll is used, as 0.46 Heal / Mend did), never items, so a quick slot can't equip or grant. "Map pan / zoom" = not added: the whole map fits one screen; markers are a tap with a Remove list.
- **Rejected:** replacing Roblox's movement controls (PX06-11 keeps platform conventions; we only mirror their frames for the left hand). Auto-dodge / auto-cast / rotation help (§24). Console launch (foundation only). Extra analytics (WP12 owns events; this lane only exposes the hook).

## 5. Open seams
| Seam | Owner |
|---|---|
| Terminology baseline: `Onboarding.Extract` says "extraction point" (Waygate); the player role is "Police" in ~15 strings while the faction is the (Arcane) Watch | Ui lane copy pass (WP08) |
| `NotifyController` toasts could use `AccessRules.readSeconds` / ReadingPace | Ui lane (WP08) |
| Fixed-width windows (MenuTabs rows, StashWindow, etc.) truncate long translations; a pseudo-localization pass | Ui lane / 0.5 |
| Guide (N) shares the N key with Key_Menu's default | Guide lane (WP02) |
| LootCeremony does not take the low-end step-down (FeedbackFx does) | Loot lane / 0.5 |
| Roblox TouchGui frame mirroring relies on the PlayerModule frame names (ThumbstickFrame / DynamicThumbstickFrame / JumpButton); if Roblox renames them, our controls still stay clear (fallback tested) and a friction event fires | 0.6 device check |
| Final art photosensitivity re-audit; sound assets for the Music / Ambience groups | 0.5 |
| Touch comfort, reach, tap accuracy, thumb zones; low-end performance | 0.6 |

## 6. Real-device validation plan (0.6, PX06-69, Bible §37)
Devices: a budget, a mid and a high Android phone; an iPhone with a notch / Dynamic Island; a small iPhone (SE class); an Android tablet and an iPad; a Windows touch laptop; a PC with an Xbox controller. Record OS, category, screen + safe area, build SHA and the result of each step.
1. Join, Tavern: every touch control is inside the safe area, nothing under the notch / home indicator, nothing over the thumbstick, jump, hotbar or compass.
2. Settings > Touch > Edit: drag Cast, use only the arrows for Swap, detach Dodge, make Cast Largest; Save shows Saving... then Saved. Rejoin on another device: the layout comes back and fits (moved controls never overlap).
3. Hand = Left: our controls and the movement stick / jump switch sides; play 2 minutes; switch back.
4. Reset (two taps): the starting layout returns.
5. Sprint Toggle: one tap sprints, one tap walks; background the app mid-sprint: you walk on return.
6. Broom in a map: Sprint / Crouch / Strike / Dodge leave, Climb / Descend appear and work; land: they swap back.
7. Rotate the device during a held Cast / Sprint: nothing sticks; the layout re-places.
8. Device text size to Largest: UI grows; Text scale setting still wins when larger.
9. High contrast, Colourblind, Reduced motion, Effect intensity Minimal, Photosensitivity safe: readable, no flashing, telegraphs still visible.
10. Mute the device: every critical cue still has a visual + caption (Captions on); per-group volumes change only their group.
11. Quick slots 1-4 and Drop two-tap; furniture Hold spot + arrows in the house.
12. Controller: every menu and the layout editor reachable with the D-pad / A only.
13. Phone call / notification during an extraction channel: on return the run state is correct.
Pass criteria: zero critical overlap, clipped essential text, input blocker or unintended action (§24).

## 7. Accessibility release gates (PX06-70)
Acceptance of 0.48 accessibility is blocked while any of these is open:
- [auto] tests/Access048 green: layout validation, no overlap on every reference screen (both hands, 2 / 4 / 6 slots), flag gates, glossary, fonts, no CAS touch buttons, no gesture-only input, registry complete.
- [auto] tests/Strings046, Targeting048, Feedback048, Ui046 green.
- [studio] §8 benchmark passed and recorded in `docs/audits/0.48/runtime/`.
- [device] §6 steps 1-7 on at least one phone and one tablet with zero critical findings.
- [review] no essential instruction auto-dismissed; no essential action colour-only, sound-only, hold-only or drag-only.

## 8. Studio benchmark script (parent session)
Setup: Workspace `FeatureProfile = "Gameplay"` (Access048 on); for map steps `PlaceKind = "Map"`, `MapId = "Map1"`. Touch steps in the Device Simulator (iPhone 14 landscape, then iPad). Remove the attributes afterwards.
1. **Layout snapshot:** Client `execute_luau`: `PlayerGui.TouchControls.TouchCast.AbsolutePosition/Size` and `PlayerGui.TouchActions.Bar` are inside the screen and don't overlap; `TouchLayoutProbe` exists.
2. **Save via the real remote:** Client: `Net.get("RequestTouchLayout"):FireServer("Set", { Cast = { X = 0.7, Y = 0.5, S = 1.3 } }, 1)`; Cast moves; the `SettingsSnapshot` carries `layoutAck = { seq = 1, ok = true }`. Then `("Set", { Cast = { X = 0/0, Y = 0.5 } }, 2)`: `ok = false`, Cast stays.
3. **Editor:** Settings > Touch > Edit; Next to Dodge, arrows twice: Dodge leaves the bar; Save: "Saving..." then "Saved." Close with no changes closes at once; with changes asks for a second tap.
4. **Left hand:** set TouchHand = Left: Cast / Swap / bar mirror; `PlayerGui.TouchGui.TouchControlFrame.*` carry `AccessMirroredPos`. Back to Right restores them.
5. **Reset:** Settings > Touch > Reset twice: `Settings.Layout` is empty, defaults return.
6. **Sprint toggle (PC):** SprintMode = Toggle; tap LeftShift: `MoveMode` sprint stays after release; tap again: walk.
7. **Flight (Map):** `RequestBroom:FireServer(true)`: Sprint / Crouch / Strike / Dodge hidden, Climb / Descend shown (Device Simulator); hold Climb: altitude rises.
8. **Quick slots (Map):** `Data.StudioStartingPacked` with heal + mana scrolls; press F: a heal scroll is used; set QuickSlot3 = None: its button hides.
9. **Reduced effects:** EffectIntensity Minimal + ReducedMotion + PhotosensitiveSafe + Captions; trigger a loot reveal and a boss telegraph: text, outlines and captions stay.
10. **Audio:** `SoundService.AccessAudio` has 4 SoundGroups; Volume_UI = 0 mutes the rarity chime only.
11. **Denials:** `RequestTouchLayout("Delete")`, `("Set", "junk")`, a 40-entry layout: nothing saved, no error in Output.
12. **Flag off:** `Feature_Access048 = false`: no Audio group, the 0.46 Cast / Swap editor, Heal (F) / Mend (G) buttons, one-tap Drop, `RequestTouchLayout` does nothing.

## 9. Unflagged changes (identical outcome with the flag off)
- `TouchActions.bind` skips `BindAction` when an action has no keys (only the new Climb / Descend do).
- `Settings.Groups` gains "Audio"; MenuTabs hides a group with no live setting (every 0.47 group has live settings, so the menu is unchanged).
- `Settings.Pref.supersededBy` + `SettingsRules.active` (no pref uses it unless Access048 is on).
