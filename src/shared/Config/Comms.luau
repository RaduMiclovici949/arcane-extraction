--!strict
-- Squad and Arcane Watch communication (Update 0.45, completing 0.3
-- MASTER_DESIGN §11 "private squad channel and Watch Radio" and
-- GAMEPLAY_CONTRACTS social row: "dedicated squad and police channels ...
-- text/pings equal access ... no gameplay gated behind voice"). Owner:
-- CommsService. Flags: SquadComms (text, quick messages, typed pings, Watch
-- routing), VoiceChannels (native Roblox audio API channels; also needs
-- Voice). Every value here is [DEFAULT].

return table.freeze({
	-- Who shares a channel: squad mates in THIS server (Map: same saved
	-- Run.SquadId; Tavern: the same Tavern squad), and on-duty Watch officers
	-- in THIS server. A channel needs at least this many members.
	MinMembers = 2,

	-- Typed pings (GAMEPLAY_CONTRACTS: location / object / target / danger /
	-- extract / help). Pings carry only a point the sender can reach
	-- (Social.PingRange); the server never adds hidden information.
	PingKinds = table.freeze({ "Location", "Danger", "Target", "Loot", "Extract", "Help" }),
	PingSeconds = 8, -- how long a ping marker stays on screen

	-- Preset messages: no user text, so nothing to filter. watch = Watch only.
	QuickMessages = table.freeze({
		{ key = "Regroup", text = "Regroup on me!" },
		{ key = "NeedHelp", text = "I need help!" },
		{ key = "Danger", text = "Danger nearby, be careful." },
		{ key = "Extracting", text = "Heading to an extraction point." },
		{ key = "OnMyWay", text = "On my way." },
		{ key = "Wait", text = "Wait for me." },
		{ key = "Yes", text = "Yes." },
		{ key = "No", text = "No." },
		{ key = "Thanks", text = "Thanks!" },
		{ key = "SuspectSpotted", text = "Red suspect spotted at my position.", watch = true },
		{ key = "Backup", text = "Officer requests backup!", watch = true },
		{ key = "SuspectDown", text = "Suspect downed, moving to arrest.", watch = true },
	}),
	QuickMessageCooldown = 1.5, -- seconds per player

	-- Channel names shown in the chat tabs.
	SquadChannelName = "Squad",
	WatchChannelName = "Watch Radio",

	-- Voice channels: the most per-listener mutes / blocks the server keeps.
	MaxMutes = 200,
})
