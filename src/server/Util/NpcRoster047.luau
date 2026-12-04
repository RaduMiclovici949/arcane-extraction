--!strict
-- 0.47 D01 NPC roster rules (pure, unit-tested; NpcService applies them when
-- the NpcRoster047 flag is on):
--   * records: the 79 new roster NPCs (server Config/NpcRoster047, bible ids
--     kept as runtime ids) in the same Record shape as Util/AuthoredNpcContent,
--     so they walk, shelter, simulate and talk through the existing NpcService
--     framework (RouteNetwork, NpcSimulation, DangerResponse, Navigator).
--   * derive: the bible's GDE.Site.* / private_rest anchors have no part of
--     their own yet; each is a real catalog anchor of the same district (placed
--     by the existing builders) plus a small offset inside that anchor grid.
--     An anchor that is already bound (a part carries the id) is never moved.
--   * essential: the permanent Tavern staff stand at their workstation all day
--     (one "work" row, no routes, shelter = the station), so no wandering.

local Shared = game:GetService("ReplicatedStorage").Shared
local Text = require(Shared.Util.Text)
local Roster = require(script.Parent.Parent.Config.NpcRoster047)
local AuthoredNpcContent = require(script.Parent.AuthoredNpcContent)

export type Record = AuthoredNpcContent.Record

local NpcRoster047 = {}

local essential: { [string]: boolean } = {}
for _, id in Roster.Essential do
	essential[id] = true
end

-- Positions for derived anchors whose base anchor is bound here (and that are
-- not bound themselves). `bound`: logical anchor id -> position.
function NpcRoster047.derive(bound: { [string]: Vector3 }): { [string]: Vector3 }
	local out: { [string]: Vector3 } = {}
	for id, derived in Roster.Anchors do
		local base = bound[derived.base]
		if not bound[id] and base then
			out[id] = base + Vector3.new(derived.dx, 0, derived.dz)
		end
	end
	return out
end

-- The runtime record of one roster NPC. `role` is the service role it staffs
-- (Util/AuthoredNpcServices.bind), else its bible role.
function NpcRoster047.record(npc: any): Record
	local schedule = {}
	for _, row in npc.schedule do
		table.insert(schedule, { at = row.at, activity = row.activity, anchor = row.anchor })
	end
	return {
		name = npc.name,
		role = npc.service or npc.role,
		home = npc.home,
		workAnchor = npc.work,
		shelter = npc.shelter,
		dialogue = { greeting = Text.get(`NpcRoster.{npc.id}.Greeting`) },
		schedule = schedule,
		routes = {},
	}
end

function NpcRoster047.records(): { [string]: Record }
	local out: { [string]: Record } = {}
	for _, npc in Roster.Npcs do
		out[npc.id] = NpcRoster047.record(npc)
	end
	return out
end

function NpcRoster047.isEssential(id: string): boolean
	return essential[id] == true
end

-- An essential NPC's record: at the workstation around the clock.
function NpcRoster047.anchored(record: Record): Record
	return {
		name = record.name,
		role = record.role,
		home = record.workAnchor,
		workAnchor = record.workAnchor,
		shelter = record.workAnchor,
		dialogue = record.dialogue,
		schedule = { { at = "00:00", activity = "work", anchor = record.workAnchor } },
		routes = {},
	}
end

return table.freeze(NpcRoster047)
