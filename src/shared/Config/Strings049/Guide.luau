--!strict
-- 0.49 quest guidance (FA-0.49-02 F11 / F17): the Journal's Quests page and
-- the on-screen pointer (QuestController). Short, verb-first, one action per
-- button; the pointer names the place and the distance, never an id.
return {
	["Guide049.ShowWay"] = "Show the way",
	["Guide049.Accept"] = "Accept",
	["Guide049.HandIn"] = "Hand in",
	["Guide049.Pin"] = "Pin",
	["Guide049.Unpin"] = "Unpin",
	["Guide049.More"] = "More",
	["Guide049.Less"] = "Less",
	["Guide049.Abandon"] = "Abandon",
	["Guide049.Pointer"] = "{label} · {distance} m",
	["Guide049.Arrived"] = "You are there: {label}",
	["Guide049.NotHere"] = "That is in another place. Travel there first.",
	["Guide049.NowActive"] = "Under way ({n} of {max})",
	["Guide049.NoneActive"] = "No quest under way. Pick one below and press Accept or Show the way.",
	["Guide049.CanStart"] = "Quests you can start ({n})",
	["Guide049.CanStartHere"] = "Start here ({n})",
	["Guide049.CanStartElsewhere"] = "Start elsewhere ({n})",
	["Guide049.EmptyTavern"] = "Nothing new to start. Walk to the quest board in the Tavern, or set out for Hollowmere: its townsfolk give quests.",
	["Guide049.EmptyMap"] = "Nothing new to start here. Talk to the townsfolk with a gold marker on the map.",
	["Guide049.BoardTarget"] = "Quest board",
	["Guide049.Full"] = "You have {max} quests under way: finish or abandon one to take another.",
	["Guide049.Story"] = "Story: {text}",
	["Guide049.Tracker"] = "{title}\n{line}",
	["Guide049.TrackerMore"] = "+{n} more in the Journal",
}
