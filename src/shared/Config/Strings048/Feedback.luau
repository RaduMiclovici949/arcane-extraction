--!strict
-- 0.48 Feedback lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.

return {
	-- telegraph captions (audio-independent alternative; Config/Feedback.Levels)
	["Ui.Feedback.Tell.Notice"] = "Attack wind-up",
	["Ui.Feedback.Tell.Standard"] = "Attack wind-up nearby",
	["Ui.Feedback.Tell.Heavy"] = "Heavy attack coming: step out of the marked area",
	["Ui.Feedback.Tell.Deadly"] = "Dangerous attack coming: move out of the marked area now",
	-- enemy personalities (Config/Feedback.Personalities)
	["Ui.Feedback.Personality.Aggressive"] = "Aggressive",
	["Ui.Feedback.Personality.Cowardly"] = "Skittish",
	["Ui.Feedback.Personality.Territorial"] = "Guards its post",
	["Ui.Feedback.Personality.Defensive"] = "Defensive",
	["Ui.Feedback.Personality.Ambusher"] = "Ambusher",
	["Ui.Feedback.Personality.Pack"] = "Hunts in packs",
	["Ui.Feedback.Personality.Distant"] = "Keeps its distance",
	["Ui.Feedback.Personality.Relentless"] = "Relentless",
	-- combat results (shown only from server facts)
	["Ui.Feedback.Blocked"] = "No effect",
	["Ui.Feedback.Barrier"] = "Stopped by a barrier",
	["Ui.Feedback.Reflected"] = "Reflected",
	["Ui.Feedback.NearMiss"] = "Close call",
	["Ui.Feedback.Dodged"] = "Dodged",
	["Ui.Feedback.Absorbed"] = "Ward absorbed {amount}",
	["Ui.Feedback.Combo"] = "{element} combo",
	-- cast refusals (CastRejected reason codes; practice explanations)
	["Ui.Feedback.Reject.NoMana"] = "Not enough mana: wait a moment to recover",
	["Ui.Feedback.Reject.Cooldown"] = "Still recharging",
	["Ui.Feedback.Reject.CantCast"] = "You can't cast right now",
	["Ui.Feedback.Reject.Busy"] = "Busy with something else",
	["Ui.Feedback.Reject.HandsFull"] = "Your hands are full",
	["Ui.Feedback.Reject.Moving"] = "Hold on, finding your footing",
	["Ui.Feedback.Reject.Ghost"] = "Ghosts can't fight here",
	["Ui.Feedback.Reject.Dead"] = "You are down",
	["Ui.Feedback.Reject.Indoors"] = "No spells inside the Tavern",
	["Ui.Feedback.Reject.Other"] = "The spell fizzled",
	["Ui.Feedback.Practice.Miss"] = "Missed: aim where the target will be",
	-- bosses, events, hazards
	["Ui.Feedback.BossPhase"] = "{name}: phase {phase}",
	["Ui.Feedback.BossDefeated"] = "{name} is defeated",
	["Ui.Feedback.EventStarted"] = "{name} has begun",
	["Ui.Feedback.EventStage"] = "{name}: stage {phase}",
	["Ui.Feedback.EventClosed"] = "{name} has ended",
	["Ui.Feedback.HazardWarning"] = "{name}: step out of the marked area",
	["Ui.Feedback.HazardActive"] = "{name} is active",
	-- traversal
	["Ui.Feedback.Mount"] = "Broom summoned",
	["Ui.Feedback.Dismount"] = "Broom put away",
	["Ui.Feedback.Landing"] = "Ground below",
	["Ui.Feedback.Waygate"] = "Waygate channel humming",
	-- production
	["Ui.Feedback.CraftStarted"] = "{station}: work started",
	["Ui.Feedback.CraftReady"] = "{station}: ready to collect",
	["Ui.Feedback.CraftCollected"] = "{station}: finished",
	["Ui.Feedback.Enchanted"] = "{item}: new enchantment settled",
	["Ui.Feedback.Socketed"] = "{item}: runestone set",
	["Ui.Feedback.ResearchDone"] = "New knowledge: {name}",
	["Ui.Feedback.RankUp"] = "{track}: rank {rank} reached",
	["Ui.Feedback.Appraise.rarity"] = "Rarity: {value}",
	["Ui.Feedback.Appraise.condition"] = "Condition: {value}",
	["Ui.Feedback.Appraise.merchantValue"] = "Merchant value: {value} gold",
	["Ui.Feedback.Appraise.tradable"] = "Tradable: {value}",
	["Ui.Feedback.Appraise.curse"] = "Curse: {value}",
	["Ui.Feedback.Appraise.certificate"] = "Certificate: {value}",
	["Ui.Feedback.Yes"] = "yes",
	["Ui.Feedback.No"] = "no",
} :: { [string]: string }
