# 0.48 player comprehension reassessment (founder directive §6, 2026-12-05)

Viewpoint: someone who has never seen Arcane Extraction or an extraction RPG. The 11 questions:
1. what it is;
2. why it matters;
3. how to reach it;
4. what I can do now;
5. what I need first;
6. where to go;
7. how it progresses;
8. what I get;
9. why it failed;
10. what next;
11. how it connects.

**Status per system:**
- **Corrected:** this pass changed the interface so every question has an on-screen answer. Checked in Studio where the evidence says so.
- **Partial:** some questions are answered; the gaps are listed with an owner.
- **Open:** not reworked in this pass. The gap is recorded, not hidden.

This is technical verification by the developer, **not** human usability validation. The external playtest (`PLAYTEST_KIT.md`) is still owed.

**Where each answer lives:**
- **Book:** the menu, organised by destination (`UI_ARCHITECTURE.md`).
- **Goals:** Journal › Goals, the Guide's recommendation and pinned ambitions.
- **Refusals:** server Notify text (`Config/Strings`). It names the reason and contains no ids (`tests/Language048`).

| System | Status | Answered by | Remaining gaps (owner) |
|---|---|---|---|
| First-session onboarding | Corrected (Studio, amendment) | main menu → Characters → Lineage Awakening Chamber → school selection → protected prologue → Tavern (B15 §3b); keyboard conflict with the tutorial fixed (B15 §1) | skipping the menu after a teleport needs a published place (0.6) |
| Movement, combat, targeting, spellcasting | Partial | opening lessons, hotbar, assisted targeting, Spells › Spellbook "On your hotbar now" (how to cast and swap) | combat-state explanations beyond the opening (cooldowns, mana) are HUD-only (0.5 HUD art) |
| Spell acquisition, learning, mastery | Corrected | Spellbook explains equipped versus learned, every route to a spell, Pin a spell (Goals shows the route, the next step, where, the reward); replacement tomes | Mastery page is still the inherited list (Partial for Q7) |
| Lineage: acquisition, rolling, evolution, dual | Corrected (Studio) | Character › Lineage: how it works, active / archive cards with "switching changes", tickets (how earned, every chance), premium rolls, Shards chooser with costs, pending preview (identity, rarity, lore, benefits, comparison, what each replace loses) | evolution / dual rows are the inherited lines with readable stats (Partial for Q2 / Q8) |
| Arcane Paths | Corrected | Character › Paths: how Paths work (free first, cost of more), owned Paths with mastery and Switch, learn another, journeys | none recorded |
| Equipment, upgrades, gear score | Corrected (Studio, amendment) | Items › Inventory doll, numbers card (gear score explained), inspector comparison + server full comparison; Items › Enhance cards (effect now / next, chance, guarantee, cost) | none recorded |
| Looting, extraction, death, recovery | Corrected (0.48 WP06 / WP07) | reveal cards ("bring it home to keep it"), run recap, recovery paths | none new |
| Inventory, storage, item management | Corrected (Studio, amendment) | Items › Inventory: sized grids for bag / pouch / stash / Eternal Vault / recovery, risk strips + legend, inspector with "If you fall / If arrested" and every action; key I and the dock | touch layout not run on devices (0.6) |
| Shops, currencies, transactions | Corrected (Studio, amendment) | Journal › How it works › currencies: every currency with purpose, how to earn, uses, loss rule, live balance, Open; "?" beside the Tavern and home gold, crafting, Greenhouse | none recorded |
| Quests, contracts, NPCs | Corrected (Studio) | Journal › Quests cards (objective, progress, giver and place, reward, pin); Contracts cards (objective, place, reward, difficulty, progress bar, reroll rule, capacity) | catalogue quest rewards are server data, so they are shown as a kind, not an amount |
| Adventure Guide, ambitions | Corrected (Studio) | Goals: recommendation + why + where + facts; ambition cards with how, progress, next step, where, next entries, reward, Show the way / Open | none recorded |
| Bestiary, Grimoire, collections, achievements | Corrected (tests) | the Bestiary ambition explains discover versus catalogue, names counts, the reward per milestone and the next creatures with their habitat; per-category Grimoire hints; no spoilers (unseen secrets counted, never named) | Grimoire chapter deep link from Goals opens the chapter list (Nav has no chapter argument) |
| Housing, furniture, home facilities | Corrected (Studio, amendment) | World › Property: status, next step, running jobs, facility grid (cost, unlocks, lock reason), rooms, chests, visits; furniture spot cards | outside the Neighborhood the page shows general guidance (no house tier on the client; HOME.md gap 1) |
| Crafting, research, professions | Corrected (Studio, amendment) | Workshop / Cauldron recipe cards with have / need chips and filters; Library research cards; Greenhouse bed / crop cards; Character › Progress professions track cards | Enchanting Table window is the inherited one (HOME.md gap 5) |
| Regional progression, travel | Corrected (Studio) | World › Atlas: every region with gear tier and the level it opens at, how to start an expedition | none recorded |
| Events, bosses, secrets, exploration | Partial | event banners (0.48 WP04), Guide suggests only seen bosses, secrets counted not named | event schedule has no menu page (0.5) |
| Ghost, Red, Watch | Corrected (Studio, amendment) | Journal › How it works: the three states, how you become Red, wanted level and witnesses, the Watch, how a run ends; "?" on the run HUD state, "What is Red?" on the crime warning (does not commit the crime), bounty board | none recorded |
| Squads, social | Open | Squad window, Social › Players | needs two clients to evaluate (0.6 multiplayer) |
| Ascension, endgame | Partial | Character › Progress › Ascension (preview of resets / keeps, 0.48 WP06) | ladder pages are the inherited lists |
| Menus, HUD, prompts, settings | Corrected (Studio) | the book: 7 destinations, at most 4 sections each, where-am-I title, Back, contextual dock, no clipping; selection survives redraws | touch, small screens and gamepad not run on devices (0.6) |
