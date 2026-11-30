--!strict
-- NPC daily schedules (Update 0.3 WP4, shared contract v1 "NPCs": world
-- clock HH:MM, activity, logical anchor). Representative Hollowmere fixture;
-- the full 0.4 roster is authored by Codex against the same shape. Anchors
-- are logical ids resolved by the map (unbound anchors fail closed: the NPC
-- stays where it is). Read through Util/Schedule.

export type Row = { at: string, activity: string, anchor: string, critical: boolean? }

local schedules: { [string]: { Row } } = {
	-- Pip the Fence: fence by night, tavern by day
	Pip = {
		{ at = "06:00", activity = "Sleep", anchor = "H.Tavern.Rooms" },
		{ at = "12:00", activity = "Trade", anchor = "H.Tavern.Back", critical = true },
		{ at = "22:00", activity = "Fence", anchor = "H.Docks.Shed", critical = true },
	},
	-- Old Marta: garden, market, home
	Marta = {
		{ at = "05:30", activity = "Garden", anchor = "H.Marta.Garden" },
		{ at = "09:00", activity = "Market", anchor = "H.Market.Square", critical = true },
		{ at = "18:00", activity = "Home", anchor = "H.Marta.Cottage" },
	},
}

for npc, rows in schedules do
	for i, row in rows do
		assert(string.match(row.at, "^%d%d:%d%d$"), `Schedule {npc}[{i}]: bad time {row.at}`)
		if i > 1 then
			assert(rows[i - 1].at < row.at, `Schedule {npc}: rows must be in time order`)
		end
	end
end

-- Dialogue and shelter use the 0.4.2 npcs.json fields (dialogue.greeting,
-- routeAnchors.shelter); fixture values only.
local dialogue = {
	Pip = { greeting = "Psst. Bring me something shiny and we'll talk." },
	Marta = { greeting = "Mind the mandrakes, dear. They bite." },
}
local shelters = { Pip = "H.Tavern.Rooms", Marta = "H.Marta.Cottage" }

return table.freeze({
	Version = 2,
	ByNpc = table.freeze(schedules),
	Dialogue = table.freeze(dialogue),
	Shelters = table.freeze(shelters),
})
