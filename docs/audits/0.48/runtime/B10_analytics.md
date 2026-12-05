# B10 Analytics (ANALYTICS.md §7): Studio run 2026-12-05

Setup: Gameplay profile, Workspace `AnalyticsDebug048 = true`, Tavern, fresh mock profile. Output `[Analytics048]` lines, in order:

`JoinReady (stage None, cohort New)`, `GuideEvent Shown (Intro)`, `FeatureUse Identity Encountered`, `ControlReady (0-10s)`, `FeatureUse Collection Encountered`, `OpeningEnded (Skipped, 0-10s)`, `FrustrationClassified (Choice, TutorialSkipped)`, `GuideEvent Shown (School)`, `GuideEvent Accepted (Expedition)`, `GoalSelected (Expedition)`, `GuideEvent Shown (Expedition)`, `RecapShown (Day)`, `RecapClaimed (Day)`.

Step 2 (skip variant), step 3 (Shown, Accepted, GoalSelected) and step 7 (RecapShown) match the script. No player names or ids in any line. Not run: 1 (full prologue funnel; covered by the B01 run's flow), 4-6 (map, failure, friction), 3's Dismissed / Refused variants (`tests/Analytics048`). Creator Hub delivery is 0.6 (published place).
