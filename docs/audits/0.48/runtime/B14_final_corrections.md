# B14: 0.48 final corrections (founder conditional acceptance, 2026-12-05)

Studio, PC, Rojo-synced `integration/update-0.48`, mock saves, `FeatureProfile = "Gameplay"`. For the lineage checks only, `Feature_Monetization = true` was set in Edit (the mock store is off in every profile) and removed afterwards.

## 1. Path chooser (founder screenshots)

| Defect | Cause | Fix | Studio result |
|---|---|---|---|
| Selection outline floating above the panel after scrolling | Roblox draws the default keyboard / gamepad selection image as an overlay that a ScrollingFrame does not clip | `Ui.clipSelection`: buttons in a scrolling list get a blank `SelectionImageObject` plus their own `UIStroke`, clipped with the row (Ui048) | top row selected, list scrolled by 400 px: no outline outside the list; the row's stroke is on |
| Blank band between the lineage text and the list | list placed at a fixed 140 px offset while the title text auto-sizes | list placed under the title's real height, re-placed when the text changes | title bottom 251, list top 259 |
| Row text clipped | fixed 44 px rows | rows grow with their text (AutomaticSize Y + padding); width leaves room for the scroll bar | every Path row fully readable |
| Raw stat ids ("healBonus +12%") | Path line printed the config key | `Shared/Util/StatNames` | "Spell healing +12%", "Trick strength +10%", "Movement speed +3%" |

**Same issue elsewhere:** every list built with `Ui.list` (all station windows, menu sections, stash, shop, Grimoire, Guide browse) gets the clipped selection automatically. The menu's two horizontal tab strips (`MenuController` `tabs` / `GroupTabs`) are the only other ScrollingFrames, and they get it too.

## 2. Readable stat names (all existing interfaces)

`Shared/Util/StatNames` with names in `Config/Strings048/Ui` (`Ui.Stat.<key>`, `Ui.Stat.Feat.<stat>`), and a fallback that splits an unknown key into words. Used by:
- the Path chooser;
- the stat sheet (studio: "Arcane damage: +3%", "Maximum mana: +2%");
- the identity tab's stat lines (`MenuSections046`);
- the equip-preview diff (`StashWindow`);
- Grimoire feat pages ("reach 10 clean extractions").

`tests/StatNames048` covers every GearStats key, every Path / lineage stat and every achievement counter.

## 3. Lineage acquisition (remotes from the client, server state from the snapshots)

| Step | Result |
|---|---|
| Initial assignment | a new profile got a random Common (Human / Ashborn on two runs), saved before reveal (`IdentityService` load path) |
| Ticket roll with 0 tickets | refused: "No lineage tickets. Weekly contracts and milestones earn them." |
| Mock buy `LineageRoll`, then roll | "Mock purchase LineageRoll: Granted"; "Lineage roll: Mosskin joins your Essence Archive"; paid rolls 1 -> 0 |
| Shard redemption over balance | Phoenixborn (Divine, 500) with 300 Shards: refused |
| Shard redemption | Solarborn (Mythical, 250): archived; Shards 300 -> 50 |
| Archive full | Emberkin: "waiting: your archive is full, choose what it replaces"; nothing replaced |
| Resolve | replace slot 1: archive [Emberkin, Solarborn] |
| Switch active (hub) | active Solarborn, Ashborn into the archive; `Lineage` attribute follows |
| Odds disclosure | the store lists all 49 premium outcomes (rarity % and each lineage's exact share); the identity tab lists the 35 ticket outcomes |
