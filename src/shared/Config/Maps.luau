--!strict
-- Every map and the rules that apply inside it (DESIGN §4).
-- New map = new entry here + a place in Config/Places. No code changes.

export type MapDef = {
	id: string,
	displayName: string,
	gearScore: { min: number, max: number }, -- inclusive bracket (DESIGN §4 power level lock)
	maxPlayers: number, -- set the same value in the place's Game Settings
	layout: string?, -- Config/Layouts module MapBuilderService builds when the place has no hand-built map
}

local list: { MapDef } = {
	-- [DEFAULT] brackets and sizes (Map1 from CONTENT_T1 §4)
	{
		id = "Map1",
		displayName = "Hollowmere Village",
		gearScore = { min = 0, max = 4 },
		maxPlayers = 20, -- Hollowmere v2 (UPDATE_0.2 WP8)
		layout = "Hollowmere",
	},
	{ id = "Map2", displayName = "Duskward Town", gearScore = { min = 3, max = 8 }, maxPlayers = 20 },
	{ id = "Map3", displayName = "The Gilded Spires", gearScore = { min = 7, max = 99 }, maxPlayers = 24 },
	{ id = "Silverport", displayName = "Silverport", gearScore = { min = 3, max = 8 }, maxPlayers = 20 },
	{ id = "Moonspire", displayName = "Moonspire", gearScore = { min = 7, max = 99 }, maxPlayers = 24 },
	{ id = "AstralDominion", displayName = "The Astral Dominion", gearScore = { min = 7, max = 99 }, maxPlayers = 24 },
}

local byId: { [string]: MapDef } = {}
for _, def in list do
	assert(not byId[def.id], `Duplicate map id {def.id}`)
	assert(def.gearScore.min <= def.gearScore.max, `Bad gear score range on {def.id}`)
	byId[def.id] = table.freeze(def)
end

return table.freeze({
	ById = table.freeze(byId),
	Order = table.freeze({ "Map1", "Silverport", "Moonspire", "AstralDominion" }), -- display order in the Tavern

	-- Rules shared by every map
	GhostTimeLimit = 180, -- seconds as a ghost before you are forced Red (DESIGN §3) [DEFAULT]
	ChannelSeconds = 8, -- extraction channel time, interrupted by damage. 0.3: 8 s (F07, Config/Expedition)
	ChannelRadius = 10, -- studs you may move from the channel while channeling
	InteractRange = 12, -- max studs from a door / container / merchant (server check)

	-- Server closing (DESIGN §4) [DEFAULT]: a server that has had at least
	-- CloseBelowPlayers players and then stays under it for CloseAfterSeconds
	-- sends everyone home as if they extracted. Servers that never filled up
	-- don't close, so a quiet launch day doesn't kick lone players.
	CloseBelowPlayers = 4,
	CloseAfterSeconds = 300,

	StudioRestartDelay = 3, -- Studio only: seconds before a new run starts after one ends
})
