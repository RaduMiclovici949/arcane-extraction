--!strict
-- 0.48 WP10 social player experience (Social048; docs/audits/0.48/SOCIAL.md).
-- Data only. Rules: Shared/Util/SocialRules048. Text: Config/Strings048/Social.
-- Every number here is [DEFAULT] (0.48 autonomous design) unless noted; tuning
-- is 0.65 (balance) / 0.6 (multiplayer devices).

export type Cue = { key: string, icon: string, ping: string? }
export type Play = {
	id: string,
	icon: string,
	targeted: boolean, -- aimed at another player (needs their Emotes privacy)
	color: Color3,
}
export type MeetingPoint = { id: string, anchor: string, offset: Vector3, radius: number }

-- PX07-07 / PX07-32 preset squad words (Bible §25 candidates). No user text:
-- a key from this list is all a client can send. `ping` = the typed ping kind
-- (Config/Comms.PingKinds) shown at the sender's position for squad mates.
local Cues: { Cue } = {
	{ key = "Ready", icon = "✔" },
	{ key = "FollowMe", icon = "➜", ping = "Location" },
	{ key = "EnemyNearby", icon = "⚠", ping = "Danger" },
	{ key = "ReadyToExtract", icon = "⇪", ping = "Extract" },
	{ key = "NeedHelp", icon = "✚", ping = "Help" },
	{ key = "WaitHere", icon = "■", ping = "Location" },
	{ key = "WellPlayed", icon = "★" },
}

-- PX03-093 / PX03-094 wizard emotes and harmless magic play. Cosmetic only:
-- nothing here touches health, status, movement, items or permissions.
local Plays: { Play } = {
	{ id = "Flourish", icon = "✦", targeted = false, color = Color3.fromRGB(255, 220, 140) },
	{ id = "Conjure", icon = "◉", targeted = false, color = Color3.fromRGB(150, 210, 255) },
	{ id = "Levitate", icon = "☁", targeted = false, color = Color3.fromRGB(200, 180, 255) },
	{ id = "Sparkles", icon = "✧", targeted = true, color = Color3.fromRGB(255, 190, 240) },
	{ id = "Bubbles", icon = "○", targeted = true, color = Color3.fromRGB(160, 230, 255) },
	{ id = "Salute", icon = "⚑", targeted = true, color = Color3.fromRGB(255, 210, 120) },
}

-- PX07-11 / PX07-12 Tavern meeting points: flat, non-colliding greybox rugs
-- beside existing TavernBuilderService parts (found by name). Art is 0.5.
local MeetingPoints: { MeetingPoint } = {
	-- offsets keep every rug >= 10 studs from each Tavern station and the spawn
	-- (tests/Social048 "meeting points"); the hearth spot faces the fire
	{ id = "Hearth", anchor = "Hearth", offset = Vector3.new(12, 0, 4), radius = 6 },
	{ id = "Departure", anchor = "MapBoard", offset = Vector3.new(-16, 0, 2), radius = 6 },
	{ id = "Training", anchor = "DummyStand", offset = Vector3.new(8, 0, 0), radius = 5 },
}

local byCue: { [string]: Cue } = {}
for _, cue in Cues do
	byCue[cue.key] = table.freeze(cue)
end
local byPlay: { [string]: Play } = {}
for _, play in Plays do
	byPlay[play.id] = table.freeze(play)
end
for _, point in MeetingPoints do
	table.freeze(point)
end

return table.freeze({
	Cues = table.freeze(Cues),
	CueByKey = table.freeze(byCue),
	Plays = table.freeze(Plays),
	PlayById = table.freeze(byPlay),
	MeetingPoints = table.freeze(MeetingPoints),

	-- Safe spaces for magic play (PX03-093): hubs only, never on an expedition.
	PlaySpaces = table.freeze({ Tavern = true, Neighborhood = true }),
	PlayRange = 30, -- studs: a targeted play reaches a player this close
	PlaySeconds = 3, -- how long the effect shows
	PlayCooldown = 2.5, -- seconds per player

	-- PX07-35 invitation controls (squad invites, duel challenges, trade requests)
	Invites = table.freeze({
		WindowSeconds = 60, -- repeated asks are counted over this window
		PerPair = 3, -- asks from one player to the same player per window
		PerTarget = 6, -- asks to one player from everyone per window
		DeclineWeight = 2, -- a decline counts as this many asks
		SuppressSeconds = 300, -- a pair over its limit waits this long
	}),
	InviteKinds = table.freeze({ Squad = true, Duel = true, Trade = true }),
	-- the SocialService privacy keys a Quiet session covers (PX07-19 / PX07-35)
	QuietKeys = table.freeze({ Invites = true, Duels = true, Trades = true }),

	-- PX07-08 / PX07-23 assistance recognition (real facts only)
	Assist = table.freeze({
		HealMin = 25, -- effective healing on one ally before it is recognised
		ShieldReach = 6, -- studs: the protected ally stands this close to the absorbed hit
		PairCooldown = 45, -- seconds between recognitions of the same helper / ally pair
	}),
	-- PX07-19 celebration restraint
	CelebrateCooldown = 60, -- seconds between celebrations for one player
	CueCooldown = 2, -- seconds between preset cues per player
	ReactRange = 150, -- studs: squad mates this close see a discovery / fixture reaction

	-- PX07-10 friendly regrouping: last-run squad mates shown for re-invite
	RegroupSeconds = 30 * 60,
	-- PX07-29 voluntary mentorship: a run counts as mentoring when a member
	-- is still beginner-protected (Admission.isBeginner) and another member is
	-- at least this many levels above them. Recognition only, never currency.
	MentorLevelGap = 10,

	-- PX03-100 player stories: newest first, at most this many lines
	StoriesMax = 40,

	-- PX07-37 / PX07-40 text audit: every client -> server string parameter
	-- that is not an identifier must be classified here.
	--   Code     validated against a fixed list / index key (never free text)
	--   Private  free text kept for the sender only, filtered with
	--            TextService for that user before it is stored (Util/TextFilter)
	TextAudit = table.freeze({
		["RequestSetPrivacy.value"] = "Code",
		["RequestSaveSearch.query"] = "Private",
		["RequestMarketSearch.query"] = "Code",
		["RequestExhibition.reason"] = "Code",
	}),
	-- identifier-like parameter names (ids, enums, keys); anything else needs a TextAudit row
	IdentifierParams = table.freeze({
		"uid",
		"Uid",
		"Id",
		"id",
		"kind",
		"rarity",
		"key",
		"Key",
		"arg",
		"slot",
		"zone",
		"category",
		"version",
		"token",
		"spot",
		"sku",
		"school",
		"path",
		"period",
		"facility",
		"action",
		"mode",
	}),
})
