# 0.46 WP16 batch 2 + UI fork: Studio runtime evidence (2026-12-03)

Studio, Rojo live-synced (Edit DataModel checked for PresetQuote, SeasonService,
SettingsService, MenuSections046 before Play). Mock profile only (ProfileStore
mock store; nothing persisted). Workspace attributes during the runs:
FeatureProfile=Gameplay, Feature_Monetization=true, Feature_Market=true,
StudioStartingLevel=30 (+ PlaceKind=Map, MapId=Map1 for the map run); restored
to exactly `Feature_ExtraStorage=true` afterwards. Debug setup only moved the
player (MoveGuardReset) and lowered health; every verified action went through
the real remotes / real enemies.

## Tavern (51 services, no errors)
- Stations in the authored Tavern include **SigilShrine** (M6.S1 reachable).
- RequestSigilState: appraisal 225 -> cover 225, price 68 (ceil 30 %).
  RequestBuySigil(10) -> "Your loadout changed. Here is the new price.", no
  charge. RequestBuySigil(68) -> gold 50000 -> 49932, credits 1, armed,
  goldPending 1. A second buy -> "Use your gold-bought Sigil before buying
  another." (M6.S1)
- Shop rotation: 27/32 Tavern offers in stock this window. Armor_BattlemageCoat
  (out) -> "That's out of stock until the next delivery.", no charge;
  Spell_StoneSkin (in) bought for 450. (M6.7)
- Preset buy-missing: preset 1 saved with Wand_Oak, the wand listed on the
  market; Quote -> [Wand_Oak=200]; Buy with a stale version -> "Prices or stock
  changed", no charge; Buy with the quote version -> 200 gold charged, wand
  re-equipped. (A bound starter robe correctly satisfied the armor slot, so it
  was not quoted.) (FD42.30.b)
- Privacy: Invites -> Nobody set; an invalid value ("Bogus") ignored.
- Season S1 snapshot: xp 0, level 0, premium false.
- Mock BoostXP granted; a second BoostXP refused ("already running"); spend
  limit 500 set; KitT4 refused ("would pass your 30-day spending limit");
  history shows BoostXP Granted, spent30 49. (M12.5, M12.13)
- Settings: TextScale 1.25 -> stored 1.2; 99 refused. **Bug found**: some
  screens (Comms, Notifications, TradeWindow, ...) kept UIScale 1.0 because
  Util/Ui kept them in a weak-keyed table of Instances (Luau may drop the
  userdata key while the gui lives). Fixed (strong table + Destroying cleanup);
  after restart all 15 screens scaled to 1.3. 16 ScreenGuis use
  DeviceSafeInsets. Quest pin RiverDelivery saved. (QOL.47.a/b, FD42.21.b)
- AnalyticsService economy events logged on purchases (D.R13).

## Map1 (76 services, no errors)
- MapHud: minimap (player arrow, Waygate dot), compass (N/E/W + marker), full
  map canvas with marker hint. (M3.4, FD42.37.a/c)
- Fireball at a Bandit: DamageFact dealt 23; bandits hit back: taken 12, 12,
  12, 9. (M5.17)
- A Ghost killed by bandits respawns and the run continues (DeathService rule).
- Confirmed the restricted-area crime (RequestCrimeConsent), entered the bandit
  camp, died Red: RunEnded reason "Killed by Bandit Archer", xp split
  {action, extraction, discoveries}; screen: "YOU DIED", "Killed by Bandit
  Archer. Lost: ..." and "Back in the Tavern: claim the free kit or re-equip a
  saved preset." (GC.C.6, RB.4)
- RequestUnstuck: "stand still for 10 seconds" -> after 10.5 s moved to a safe
  anchor, "You're free." (FD42.41, QOL.33)

## Not run in Studio
Two-player flows (trade window, gifts, buy-order fill, invite privacy denial),
season claims, deploy preview, event banner, touch layout editor (device
simulator), key remaps, captions.
