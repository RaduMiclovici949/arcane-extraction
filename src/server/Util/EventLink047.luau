--!strict
-- 0.47 E seams (OB-E-02): which consumer follows which live event, and what a
-- lifecycle state means for it. Pure, unit-tested (tests/Seams047E.spec).
-- EventLinkService047 applies it to WorldService:OnEvent047.
--   escort   GDE.Event.<R>.Chain.1 is the escort of its region's caravans
--            (Config/Caravans047 escortEvent). A departure starts it (if it is
--            ready: chain rule) until the wagon reaches its last stop; its
--            success / failure goes to CaravanService:OnEscortResult.
--   hazards  a Config/NaturalHazards047 contract runs while its event does:
--            started -> StartForEvent; success (the route is restored) or
--            ended -> StopForEvent. A failure keeps it through the failure
--            aftermath (the bible "hazard remains temporarily").
--   wander   GDE.Event.<R>.Chain.2 started -> EncounterService:
--            TryStartWandering(variant, rng) (the bible 5 % roll).

local Shared = game:GetService("ReplicatedStorage").Shared
local Caravans = require(Shared.Config.Caravans047)
local Hazards = require(Shared.Config.NaturalHazards047)
local Bosses047 = require(Shared.Config.Bosses047)
local Events047 = require(Shared.Config.Events047)
local World = require(Shared.Config.World)

local EventLink = {}

local escort: { [string]: { string } } = {} -- event id -> caravan ids
for _, caravan in Caravans.List do
	escort[caravan.escortEvent] = escort[caravan.escortEvent] or {}
	table.insert(escort[caravan.escortEvent], caravan.id)
end
local hazards: { [string]: { string } } = {} -- event id -> hazard contract ids
for _, contract in Hazards.List do
	hazards[contract.event] = hazards[contract.event] or {}
	table.insert(hazards[contract.event], contract.id)
end
local wander: { [string]: string } = {} -- event id -> wandering variant id
for _, variant in Bosses047.Wandering do
	wander[variant.event] = variant.id
end

EventLink.Escort = table.freeze(escort)
EventLink.Hazards = table.freeze(hazards)
EventLink.Wander = table.freeze(wander)

export type Actions = {
	hazard: string?, -- "start" | "stop"
	escortResult: boolean?, -- success of an escort event
	wander: string?, -- wandering variant to try
}

-- What `state` ("started" | "phase" | "success" | "failure" | "ended") of
-- event `eventId` asks of the consumers.
function EventLink.actions(eventId: string, state: string): Actions
	local out: Actions = {}
	if hazards[eventId] then
		if state == "started" then
			out.hazard = "start"
		elseif state == "success" or state == "ended" then
			out.hazard = "stop"
		end
	end
	if escort[eventId] and (state == "success" or state == "failure") then
		out.escortResult = state == "success"
	end
	if wander[eventId] and state == "started" then
		out.wander = wander[eventId]
	end
	return out
end

-- The escort ends when the wagon reaches its last stop (the escort can then
-- still fail while its unsold stock has a stop to wait at).
function EventLink.escortEndsAt(tripEndsAt: number): number
	return tripEndsAt - Caravans.DwellSeconds
end

-- Upper bound for a hazard patch (os.time): the event plus its failure
-- aftermath; StopForEvent ends it earlier on success / ended.
function EventLink.hazardEndsAt(eventId: string, now: number): number
	local def = Events047.ById[eventId]
	return now + (if def then def.seconds else 0) + World.DistrictEvents.HazardSeconds
end

return table.freeze(EventLink)
