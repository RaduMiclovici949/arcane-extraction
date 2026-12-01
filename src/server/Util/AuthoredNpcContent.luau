--!strict
-- Converts roster tuples to the schedule resolver's runtime shape.
local Catalog = require(script.Parent.AuthoredCatalog)
local Schedule = require(game:GetService("ReplicatedStorage").Shared.Util.Schedule)

export type Record = {
	name: string,
	role: string,
	home: string,
	workAnchor: string,
	shelter: string,
	dialogue: { [string]: string },
	schedule: { Schedule.Row },
	routes: { [string]: { string } },
}

local records: { [string]: Record } = {}
for id, npc in Catalog.Npcs do
	local schedule: { Schedule.Row } = {}
	for _, row in npc.schedule do
		table.insert(schedule, { at = row[1], activity = row[2], anchor = row[3] })
	end
	local routes: { [string]: { string } } = {}
	for _, route in npc.routes do
		routes[route.id] = route.points
	end
	records[id] = {
		name = npc.name,
		role = npc.role,
		home = npc.routeAnchors.home,
		workAnchor = npc.routeAnchors.work,
		shelter = npc.routeAnchors.shelter,
		dialogue = npc.dialogue,
		schedule = schedule,
		routes = routes,
	}
end

return table.freeze(records)
