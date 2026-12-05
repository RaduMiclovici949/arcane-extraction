--!strict
-- 0.48 Return lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.
-- Copy is plain, kind and optional (Bible §27 / §28): no guilt for being away,
-- no urgency, no streaks, no store or purchase, and every line states a real
-- fact of the current build (tests/Return048 audits it).

return {
	-- recap header (absence tier) and footer
	["Return.Title"] = "Welcome back",
	["Return.Sub.Day"] = "Here is what is waiting for you.",
	["Return.Sub.Week"] = "Here is what is waiting for you, and where things stand.",
	["Return.Sub.Month"] = "Continue your previous goal or choose a new adventure.",
	["Return.Sub.Months"] = "Continue your previous goal or choose a new adventure. Take your time: all of this is optional.",
	["Return.Sub.Returning"] = "Continue your previous goal or choose a new adventure.",
	["Return.Footer"] = "Everything here is optional. Your goals and items wait for you.",
	["Return.Empty"] = "Nothing is waiting for you. Enjoy your adventure.",
	-- claims (PX07-43)
	["Return.Claim.Settlement"] = "Your last expedition is still being settled. Its rewards appear once that is confirmed.",
	["Return.Claim.Inbox"] = "{count} recovered item(s) wait in your recovery inbox. They never expire.",
	["Return.Claim.Login"] = "Today's login gift is ready: day {day} of 7, {gold} gold. Missed days never reset the cycle.",
	["Return.Claim.Keepsake"] = "A first-expedition keepsake, the Flood Bell, is yours to claim if you would like it.",
	-- goal (PX07-42)
	["Return.Goal.Pin"] = "Your goal: {name}. Next: {step}",
	["Return.Goal.PinNoStep"] = "Your goal: {name}.",
	["Return.Goal.PinDone"] = "Your goal {name} is complete. Pin a new one whenever you like.",
	["Return.Goal.PinUnavailable"] = "Your goal {name} is not available right now: {why} The guide card has other options.",
	["Return.Goal.Continue"] = "Pick up where you left off: {title}.",
	["Return.Goal.Unavailable"] = "Your last plan, {title}, is not available right now: {why} The guide card has other options.",
	["Return.Goal.Changed"] = "Your last plan is finished or no longer applies. The guide card has a fresh suggestion.",
	-- finished work (PX07-44)
	["Return.Done.Craft.Tavern"] = "A craft is finished: collect it at the Tavern workbench.",
	["Return.Done.Craft.Workshop"] = "A craft is finished: collect it at your home Workshop.",
	["Return.Done.Craft.Cauldron"] = "A brew is finished: collect it at your home Cauldron.",
	["Return.Done.Craft"] = "A craft is finished: collect it at its station.",
	["Return.Done.Research"] = "Your research is finished: collect it at your home library.",
	["Return.Done.Garden"] = "{count} garden plot(s) are ready to harvest in your home Greenhouse.",
	["Return.Done.Study"] = "Your school study is complete: collect it at the School Archive.",
	["Return.Done.Business"] = "Your businesses earned {gold} gold. Collect it at home.",
	["Return.Done.BusinessFull"] = "Your businesses earned {gold} gold. The till is full, so it earns nothing more until you collect it at home.",
	-- status (PX07-47 / PX07-52 / PX07-54)
	["Return.Ready.Match"] = "Your equipped gear matches the tier of {name}.",
	["Return.Status.Rested"] = "Rested: +{pct}% action XP for your next {minutes} min of play. It only counts down while you play, so there is no rush.",
	["Return.Status.Contracts"] = "{count} contract(s) in progress. A contract that expires simply leaves the board: skipping one costs nothing.",
	["Return.Status.LastRecap"] = "The summary of your last expedition.",
	-- update notes (Config/UpdateNotes048; PX07-46)
	["Return.Note.SchoolStudy"] = "Spells by school: choose a school of magic and study its spells at the School Archive in the Tavern.",
	["Return.Note.Professions"] = "Professions: gather materials on expeditions, grow plants in your home Greenhouse and restore items at your home Workshop.",
	["Return.Note.Guide"] = "The Adventure Guide card suggests something to do and remembers goals you pin. Hide or change it any time.",
	["Return.Note.GrimoireLive"] = "The Grimoire now counts only entries you can find right now, so chapter percentages may look different. Rewards you already received stay yours.",
	["Return.Note.ReplacementTome"] = "Buying a spell you already know now costs the replacement-copy price, the same as in your Spellbook.",
	["Return.Note.Favorites"] = "You can mark items as favorites. A mark is a reminder only: it does not protect the item from loss.",
	["Return.Note.Recap"] = "After every expedition, a summary shows what you kept, lost and got back. Press L (Status on touch) to see your timers.",
	["Return.Note.Targeting"] = "Spell aiming can help pick your target. Choose Assisted, Lock-on or Manual in Settings.",
	-- optional refresher (PX07-45)
	["Return.Refresher.Lessons"] = "Want a refresher? Replay a short lesson at the training corner. It is optional and changes nothing.",
	["Return.Refresher.Practice"] = "Want a refresher? The training dummy in the Tavern is always open for practice.",
	-- ways to play beyond levels (PX07-59)
	["Return.Way.Mastery"] = "Spell mastery: spells you use well climb six ranks. See them in the Journal.",
	["Return.Way.CollectionNear"] = "Grimoire: one of your chapters is close to its next milestone.",
	["Return.Way.Collection"] = "The Grimoire records the creatures, places and treasures you discover.",
	["Return.Way.Builds"] = "Builds: runestones and masterwork projects let you shape your gear your way.",
	["Return.Way.Professions"] = "Professions: gathering, gardening and restoration grow at their own pace.",
	["Return.Way.Social"] = "Play together: invite friends to a squad in the Tavern.",
	-- answers
	["Return.Keepsake.NotNow"] = "There is no keepsake to claim here right now.",
	-- Adventure Guide row (ED-0.48-05: the keepsake offer among the alternatives)
	["Guide.Act.Return.Keepsake.Title"] = "Claim your first-expedition keepsake",
	-- client card (ReturnController)
	["Ui.ReturnController.Play"] = "Play",
	["Ui.ReturnController.More"] = "More",
	["Ui.ReturnController.Less"] = "Less",
	["Ui.ReturnController.Chip"] = "Summary",
	["Ui.ReturnController.Action.Login"] = "Claim",
	["Ui.ReturnController.Action.Inbox"] = "Move to stash",
	["Ui.ReturnController.Action.Keepsake"] = "Claim keepsake",
	["Ui.ReturnController.Action.Recap"] = "View",
	["Ui.ReturnController.Action.Lessons"] = "Lessons",
	["Ui.ReturnController.Controls.PC"] = "Controls: left click casts (hold for beams), 1-4 or the scroll wheel picks a spell, Q swaps, E interacts.",
	["Ui.ReturnController.Controls.Touch"] = "Controls: hold Cast to cast, tap Swap to change spells, tap a prompt to interact.",
} :: { [string]: string }
