--!strict
-- 0.48 Prologue lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.
-- Voice: warm, plain, action-first; no urgency, no shame, no purchase prompts.
-- Holt (whose Training Sentry is H.E2) is the opening's guide (PX01-16).

return {
	-- Optional tutorial steps (ED-0.48-07), rendered by TutorialController
	["Tutorial.Optional"] = "Optional",
	["Tutorial.Ward.Title"] = "Try a Ward",
	["Tutorial.Ward.Pc"] = "At the training corner lane, start the Ward lesson. Equip Arcane Ward, then cast it as the practice pulse comes.",
	["Tutorial.Ward.Touch"] = "At the training corner lane, tap Ward lesson. Equip Arcane Ward, then cast it as the practice pulse comes.",
	["Tutorial.Path.Title"] = "Your family and your playstyle",
	["Tutorial.Path.Pc"] = "Your family: {lineage} ({family}). Suggested playstyle: {path}. Pick any of the 12 Paths now or later; the first pick is free.",
	["Tutorial.Path.Touch"] = "Your family: {lineage} ({family}). Suggested playstyle: {path}. Tap any of the 12 Paths now or later; the first pick is free.",

	-- World labels and prompts (PrologueService / PracticeLessonService)
	["Prologue.Sign.Sentry"] = "Holt's Training Sentry",
	["Prologue.Sign.Arch"] = "Town Hall Arch",
	["Prologue.Sign.Recess"] = "Salvage recess",
	["Prologue.Sign.Sweep"] = "Sweep: step out",
	["Prologue.Sign.Forecourt"] = "Town Hall forecourt",
	["Prologue.Sign.Lane"] = "Ward practice lane",
	["Prologue.Prompt.Search"] = "Search",
	["Prologue.Prompt.Crate"] = "Salvage crate",
	["Prologue.Prompt.Inspect"] = "Inspect",
	["Prologue.Prompt.Bell"] = "Flood Bell",
	["Prologue.Prompt.Extract"] = "Extract",
	["Prologue.Prompt.Lessons"] = "Replay a lesson",
	["Prologue.Prompt.Ward"] = "Ward lesson",
	["Prologue.Prompt.Trial"] = "Wand trial",
	["Prologue.Prompt.Corner"] = "Training corner",
	["Prologue.Prompt.Keepsake"] = "Ask about a keepsake",
	["Prologue.Prompt.Counter"] = "Tavern counter",

	-- Holt, the opening's guide (contextual, one line at a time)
	["Prologue.Holt.Arrive"] = "Holt: Wand up, recruit. My sentry only spars.",
	["Prologue.Holt.Miss"] = "Holt: You scorched my wall! Aim for the pennant.",
	["Prologue.Holt.FirstHit"] = "Holt: There it is! Again.",
	["Prologue.Holt.Pennant"] = "Holt: Ha! You singed its pennant. It'll sulk about that.",
	["Prologue.Holt.Sweep"] = "Holt: Pennant's up. Step out of the painted ground!",
	["Prologue.Holt.SweepHit"] = "Holt: Caught you. No harm done; read the pennant and move.",
	["Prologue.Holt.Dodged"] = "Holt: Clean step. That's how you read a sweep.",
	["Prologue.Holt.Yield"] = "Holt: It yields! Something glints in that lit recess.",
	["Prologue.Holt.BellTaken"] = "Holt: That bell rang for this town once. Carry it home through the arch.",
	["Prologue.Holt.GateStart"] = "Holt: Stand inside the arch and let the ward carry you.",
	["Prologue.Holt.NoBell"] = "Holt: Fetch the bell from the lit recess first.",
	["Prologue.Holt.NotYet"] = "Holt: The sentry still wants its match.",

	-- Adaptive hints (Shared/Util/PrologueRules.hint): one at a time, only when stuck
	["Prologue.Hint.Aim"] = "Aim at the pennant. Cast.",
	["Prologue.Hint.AimClear"] = "Turn to face the sentry and cast toward its pennant.",
	["Prologue.Hint.Dodge"] = "When the pennant rises, step out of the painted ground.",
	["Prologue.Hint.DodgeClear"] = "Walk sideways out of the painted ground as soon as the pennant lifts.",
	["Prologue.Hint.Recess"] = "Search the lit recess behind the sentry.",
	["Prologue.Hint.Arch"] = "Carry the bell to the Town Hall Arch.",
	["Prologue.Hint.LeftGate"] = "You left the gate. Step back in and tap Extract.",

	-- Arch channel and banking
	["Prologue.Gate.Left"] = "You left the gate. Step back in and tap Extract to try again.",
	["Prologue.Bank.Failed"] = "The bell didn't bank this time. Stay in the arch and tap Extract again.",
	["Prologue.Tavern.Welcome"] = "Welcome home, wizard! Your Flood Bell is safe on the counter.",
	["Prologue.Tavern.WelcomeRecovery"] = "Welcome home, wizard! Your stash is full, so your Flood Bell waits in your recovery inbox.",
	["Prologue.Tavern.Skipped"] = "Welcome to the Tavern. You can replay the opening lesson at the training corner any time.",

	-- Keepsake catch-up (ED-0.48-05)
	["Prologue.Keepsake.Claimed"] = "Your Flood Bell keepsake is in your stash. It rang once as you picked it up.",
	["Prologue.Keepsake.ClaimedRecovery"] = "Your Flood Bell keepsake waits in your recovery inbox (your stash is full).",
	["Prologue.Keepsake.None"] = "There is no keepsake waiting for you.",

	-- Lesson replay (ED-0.48-08): zero economy
	["Prologue.Replay.Started"] = "Lesson replay. Nothing is paid, and nothing in your bags changes.",
	["Prologue.Replay.Done"] = "Lesson complete. Replays pay nothing; your gear is just as you left it.",
	["Prologue.Replay.Ended"] = "Lesson ended. Your gear is just as you left it.",
	["Prologue.Replay.Busy"] = "Finish what you're doing first, then replay a lesson.",

	-- Ward lesson lane (ED-0.48-07, FE11)
	["Prologue.Ward.Granted"] = "Lesson Arcane Ward added ({names}). Equip it in a spell slot, then cast it as a pulse comes.",
	["Prologue.Ward.Owned"] = "You already have Arcane Ward. Equip it, then cast it as a pulse comes.",
	["Prologue.Ward.Started"] = "Practice pulses start now. Stay in the lane.",
	["Prologue.Ward.Caught"] = "Your Ward caught the pulse. That's what it lets you do.",
	["Prologue.Ward.Hit"] = "Practice hit: that pulse would have dealt {amount}. Cast Arcane Ward before the next one.",
	["Prologue.Ward.Ended"] = "Ward lesson ended.",

	-- Wand trial (ED-0.48-06): loaners only, never items
	["Prologue.Trial.Start"] = "Loaner Oak Wand in hand. Hit the training dummy with any spell.",
	["Prologue.Trial.Next"] = "Now the loaner Oak Wand +1. Hit the dummy again with the same spell.",
	["Prologue.Trial.Result"] = "Same target, same spell: Oak Wand {a} damage, Oak Wand +1 {b} damage (x{ma} vs x{mb}).",
	["Prologue.Trial.SameSpell"] = "Use the same spell as your first hit so the comparison is fair.",
	["Prologue.Trial.Ended"] = "The loaner wands went back on the rack.",

	-- PrologueController (HUD, cards)
	["Ui.Prologue.Carried"] = "Carried · bring to the arch",
	["Ui.Prologue.Identity"] = "You arrive as a {lineage} of the {family} family. The details can wait in your Grimoire.",
	["Ui.Prologue.Gate"] = "Town Hall Arch",
	["Ui.Prologue.Banked"] = "Banked",
	["Ui.Prologue.Skip"] = "Skip",
	["Ui.Prologue.SkipConfirm"] = "Skip all?",
	["Ui.Prologue.Leave"] = "Leave lesson",
	["Ui.Prologue.Replay"] = "Lesson replay",
	["Ui.Prologue.Card.Title"] = "Flood Bell",
	["Ui.Prologue.Card.Story"] = "A little bell with a line of dried mud across its lip. It rang for this village long before it had a price.",
	["Ui.Prologue.Card.Keepsake"] = "First expedition keepsake",
	["Ui.Prologue.Card.Keep"] = "Keep it for your collection, or display it at home.",
	["Ui.Prologue.Card.Value"] = "Merchant estimate: {gold} gold, if you ever choose to sell it on an expedition.",
	["Ui.Prologue.Card.Take"] = "Take",
	["Ui.Prologue.Card.Close"] = "Close",
	["Ui.Prologue.Home.Title"] = "Safe in the Tavern",
	["Ui.Prologue.Home.Keep"] = "Keep",
	["Ui.Prologue.Lessons.Title"] = "Replay a lesson",
	["Ui.Prologue.Lessons.Note"] = "Replays use loaner props and pay nothing.",
	["Ui.Prologue.Lesson.Forecourt"] = "The Town Hall forecourt",
	["Ui.Prologue.Lesson.Ward"] = "Ward practice",
	["Ui.Prologue.Lesson.WandTrial"] = "Wand trial",
	["Ui.Prologue.Keepsake.Offer"] = "Claim your Flood Bell keepsake",
	["Ui.Prologue.Close"] = "Close",
} :: { [string]: string }
