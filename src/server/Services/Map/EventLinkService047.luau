--!strict
-- 0.47 E seams (OB-E-02): joins the world event lifecycle
-- (WorldService:OnEvent047) to the lanes that follow it. Owns no data and
-- no remote; every consumer keeps its own rules and flag. Rules (pure):
-- Util/EventLink047.
--   * Caravan escorts: a departure (CaravanService:OnDeparture) starts its
--     escort chain GDE.Event.<R>.Chain.1 through WorldService:StartEvent047
--     when that chain is ready (both predecessors resolved; already running
--     = this trip joins it), until the wagon reaches its last stop. The
--     chain's success / failure goes to CaravanService:OnEscortResult
--     (failure = the public fallback supply). Not ready = the trip travels
--     without an escort event and nothing can fail it.
--   * Natural hazards: NaturalHazardService:StartForEvent on "started",
--     StopForEvent on "success" / "ended".
--   * Wandering bosses: EncounterService:TryStartWandering on the eligible
--     chain's "started" (bible 5 % roll; Studio Workspace attribute
--     Debug047WanderAlways = true skips the roll).
-- Inert while WorldEvents047 is off (no lifecycle signal exists then).

local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FeatureFlags = require(ReplicatedStorage.Shared.Util.FeatureFlags)
local EventLink = require(script.Parent.Parent.Parent.Util.EventLink047)

local EventLinkService047 = {}
EventLinkService047.OptionalDependencies =
	{ "WorldService", "CaravanService", "NaturalHazardService", "EncounterService" }

local WorldService: any
local CaravanService: any
local NaturalHazardService: any
local EncounterService: any

local rng = Random.new()
local runningEscorts: { [string]: string } = {} -- escort event id -> instance guid

local function onEvent(eventId: string, instanceId: string, _phase: number, state: string)
	if EventLink.Escort[eventId] then
		if state == "started" then
			runningEscorts[eventId] = instanceId
		elseif state == "ended" and runningEscorts[eventId] == instanceId then
			runningEscorts[eventId] = nil
		end
	end
	local actions = EventLink.actions(eventId, state)
	if actions.hazard == "start" and NaturalHazardService then
		NaturalHazardService:StartForEvent(eventId, nil, EventLink.hazardEndsAt(eventId, os.time()))
	elseif actions.hazard == "stop" and NaturalHazardService then
		NaturalHazardService:StopForEvent(eventId)
	end
	if actions.escortResult ~= nil and CaravanService then
		CaravanService:OnEscortResult(eventId, actions.escortResult)
	end
	if actions.wander and EncounterService then
		local always = RunService:IsStudio() and workspace:GetAttribute("Debug047WanderAlways") == true
		EncounterService:TryStartWandering(actions.wander, if always then nil else rng)
	end
end

local function onDeparture(_caravanId: string, tripId: string, escortEventId: string)
	if runningEscorts[escortEventId] then
		return -- the escort already runs: this trip shares its outcome
	end
	local endsAt: number? = nil
	for _, row in CaravanService:Active() do
		if row.tripId == tripId then
			endsAt = EventLink.escortEndsAt(row.endsAt)
		end
	end
	if endsAt and endsAt > os.time() then
		WorldService:StartEvent047(escortEventId, math.floor(endsAt))
	end
end

function EventLinkService047:Init(registry)
	WorldService = registry.WorldService
	CaravanService = registry.CaravanService
	NaturalHazardService = registry.NaturalHazardService
	EncounterService = registry.EncounterService
end

function EventLinkService047:Start()
	if not WorldService or not FeatureFlags.isEnabled("WorldEvents047") then
		return
	end
	WorldService:OnEvent047(onEvent)
	if CaravanService then
		CaravanService:OnDeparture(onDeparture)
	end
end

return EventLinkService047
