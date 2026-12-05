# B07 Recovery (RECOVERY.md §7): Studio run 2026-12-05

Setup: Gameplay profile, `PlaceKind = "Map"`, `MapId = "Map1"`, fresh mock profile.

| Step | Result |
|---|---|
| 4 Session line | "Ghost: protected. Leaving now ends your run safely and keeps your bag." |
| 7 Extract (Mill Dock Waygate, real prompt, 8 s channel) | recap "Extracted", "You channeled out at a Waygate.", "Brought home" = the 8 carried items with tiers (rarity-coloured), buttons "Do something else" / "Done for now" / Details / Close; notices "Achievement: First Escape!", "8 new item(s) in your Grimoire!", the Flood Bell keepsake line |

**Defect found and fixed:** the unchosen Path card stayed visible behind the recap. `Foreground.onChanged` only fires when the top layer changes, and the tutorial card held the top, so the card never learned a modal had opened. `Util/Modal` now has `Modal.onChanged` (fires whenever the open modal changes), which the Path card uses. Verified: recap open = card hidden (tutorial step active); recap closed = card back.

Not run: 1-3 (Tavern Status window, readiness), 5 / 6 (defeat recap, Sigil), 8-13 (claims, disconnect, repeated failure, bag-full reserved drop, boss timers, touch, flag off; `tests/Recovery048`).
