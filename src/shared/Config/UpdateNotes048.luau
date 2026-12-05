--!strict
-- 0.48 WP11 update notes (PX07-46; Bible §27 "relevant update"). Data only.
-- A note is a player-facing change that affects an existing player's
-- progression or habits. ReturnService shows a note to a returning player
-- at most once (Experience.Return.Notes[id]) and only when:
--   * every flag in `flags` is on (the change is actually live under the
--     current profile: Release = the 0.46 game, so no 0.47 / 0.48 note shows), and
--   * the `when` relevance fact holds for this profile (ReturnRules.NoteFacts).
-- A brand-new profile never gets notes: what is live when it starts is simply
-- how the game is. Text: Config/Strings048/Return "Return.Note.<id>".
-- Every note must describe the current build truthfully (tests/Return048).

export type Note = {
	id: string, -- alphanumeric, stable (saved in Experience.Return.Notes)
	version: string, -- the update that made the change
	flags: { string },
	when: "any" | "hasRuns" | "houseOwned" | "hasLearned" | "hasGrimoire" | "hasStash",
}

local list: { Note } = {
	-- 0.47 changes an existing 0.46 player meets (Gameplay profile)
	{ id = "SchoolStudy", version = "0.47", flags = { "SpellLearning047" }, when = "any" },
	{ id = "Professions", version = "0.47", flags = { "Professions047" }, when = "houseOwned" },
	-- 0.48
	{ id = "Guide", version = "0.48", flags = { "Guide048" }, when = "any" },
	{ id = "GrimoireLive", version = "0.48", flags = { "Discovery048" }, when = "hasGrimoire" },
	{ id = "ReplacementTome", version = "0.48", flags = { "Loot048" }, when = "hasLearned" },
	{ id = "Favorites", version = "0.48", flags = { "Loot048" }, when = "hasStash" },
	{ id = "Recap", version = "0.48", flags = { "Recovery048" }, when = "hasRuns" },
	{ id = "Targeting", version = "0.48", flags = { "Targeting048" }, when = "any" },
}

local byId: { [string]: Note } = {}
for _, note in list do
	assert(string.find(note.id, "^%w+$") ~= nil, `UpdateNotes048: bad id {note.id}`)
	assert(byId[note.id] == nil, `UpdateNotes048: duplicate {note.id}`)
	table.freeze(note.flags)
	byId[note.id] = table.freeze(note)
end

return table.freeze({
	List = table.freeze(list),
	ById = table.freeze(byId),
})
