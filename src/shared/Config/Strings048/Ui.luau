--!strict
-- 0.48 Ui lane text (merged into Config/Strings; read through Shared/Util/Text).
-- Same key rules as Config/Strings: stable, namespaced, English, {name} placeholders.
-- Plain, action-first, neutral copy for all ages (no urgency, no store words).

return {
	-- menu groups (Config/MenuGroups048, PX06-21)
	["Ui.Menu048.Group.Character"] = "Character",
	["Ui.Menu048.Group.Magic"] = "Magic",
	["Ui.Menu048.Group.Possessions"] = "Possessions",
	["Ui.Menu048.Group.Adventure"] = "Adventure",
	["Ui.Menu048.Group.Progression"] = "Progression",
	["Ui.Menu048.Group.Home"] = "Home",
	["Ui.Menu048.Group.Social"] = "Social",
	["Ui.Menu048.Group.Settings"] = "Settings",
	-- menu tabs inside the groups
	["Ui.Menu048.Tab.Identity"] = "Lineage & Path",
	["Ui.Menu048.Tab.Spellbook"] = "Spellbook",
	["Ui.Menu048.Tab.Grimoire"] = "Grimoire",
	["Ui.Menu048.Tab.Mastery"] = "Mastery",
	["Ui.Menu048.Tab.Storage"] = "Vault & presets",
	["Ui.Menu048.Tab.Enhance"] = "Enhance",
	["Ui.Menu048.Tab.Market"] = "Market",
	["Ui.Menu048.Tab.Shop"] = "Shop",
	["Ui.Menu048.Tab.Quests"] = "Quests",
	["Ui.Menu048.Tab.Journal"] = "Journal",
	["Ui.Menu048.Tab.Atlas"] = "Atlas",
	["Ui.Menu048.Tab.Contracts"] = "Contracts",
	["Ui.Menu048.Tab.Directory"] = "Directory",
	["Ui.Menu048.Tab.Professions"] = "Professions",
	["Ui.Menu048.Tab.Chronicle"] = "Chronicle",
	["Ui.Menu048.Tab.Ascension"] = "Ascension",
	["Ui.Menu048.Tab.Home"] = "Property",
	["Ui.Menu048.Tab.Social"] = "Players",
	["Ui.Menu048.Tab.Settings"] = "Settings",
	-- entries that open another surface
	["Ui.Menu048.Action.Stats"] = "Stats",
	["Ui.Menu048.Action.Guide"] = "Adventure Guide",
	["Ui.Menu048.Action.Status"] = "Timers",
	-- unavailable with a reason (PX06-27)
	["Ui.Menu048.Unavailable"] = "{name} (in town)",
	["Ui.Menu048.HubOnly"] = "{name} opens in the Tavern or at home. It is not available on an expedition.",
	-- identity before numbers (PX04-41 / 42; Config/IdentityLore047)
	["Ui.Identity048.Lineage"] = "{name} · {family} family · {rarity}",
	["Ui.Identity048.Look"] = "Look: {text}",
	["Ui.Identity048.Lore"] = "{text}",
	["Ui.Identity048.Path"] = "Path: {path}. {style}",
	["Ui.Identity048.PathLore"] = "{text}",
	["Ui.Identity048.NoPath"] = "Path: not chosen yet.",
	["Ui.Identity048.Numbers"] = "The numbers",
	["Ui.Identity048.PathChoice"] = "{path}: {style} ({numbers})",
	-- crafting (PX05-44 / PX06-27)
	["Ui.Craft048.ClaimAgain"] = "Claim + start again",
	["Ui.Craft048.Busy"] = "the station is busy: claim its job first",
	["Ui.Craft048.Missing"] = "needs {name} {have}/{need}",
	-- run HUD (PX02-67 / 75)
	["Ui.RunHud048.ShowBag"] = "Bag",
	["Ui.RunHud048.HideBag"] = "Hide",
} :: { [string]: string }
