--!strict
-- 0.47 Chapter E03: natural hazard contracts (Config/NaturalHazards047,
-- rules in Util/HazardRules). Inert while the NaturalHazards047 flag is off.
--   * Event-only: a hazard exists only while a live event instance asks for
--     it (StartForEvent / StopForEvent, the events lane's interface) or the
--     Studio hook starts one. No remote creates or extends a hazard, so a
--     player cast can't either.
--   * One clearly marked patch (radius from the contract) beside the site's
--     anchor ("<site>", "<site>.entry"), else beside the district route
--     anchor; never within radius + ExitClearance of an extraction channel
--     or a map spawn, never inside a building or hostile zone. No valid spot
--     = refused and reported (warn), nothing is built.
--   * Pulses: the marker warns first (faint), then hurts while solid, then
--     rests; repeats until the instance ends. Damage goes through
--     CombatService (environment damage: its caps and the accepted rule that
--     it hurts Red players and the Watch, never Ghosts); the debuff is the
--     existing Slow status (never stacked on another source's Slow).
--     Exposure per player per instance is capped (maxExposure).
--   * Counter without an item: walk around the marker or wait. The bible
--     counter recipes are a Chapter F seam (no recipe, nothing claims one).
--   * 0.47 E closure (OB-E-15, Config/FieldKit047): a Warmth Elixir ward
--     (ColdWard / WeatherWard status) cuts the damage of a contract of its
--     class (HazardRules.warded); a Clarity Tea ends one debuff instance on
--     its drinker (:Cleanse). Both only ever touch this service's own effects.
-- Nothing here is saved and no player item is ever touched.
-- Studio only: ServerStorage.DebugHazard:Fire(hazardId, seconds?) starts a
-- contract at its site now (seconds 0 = StopForEvent of its event).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage.Shared
local Hazards = require(Shared.Config.NaturalHazards047)
local FieldKit = require(Shared.Config.FieldKit047)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local StableIds = require(Shared.Util.StableIds)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local HazardRules = require(Util.HazardRules)
local MovementGuard = require(Util.MovementGuard)
local SafeSpawn = require(Util.SafeSpawn)

local NaturalHazardService = {}

local RaidService: any
local StateService: any
local CombatService: any
local StatusService: any
local GearService: any -- 0.47 F: Hazard Mantles (gear stat hazardTaken)

local Notify = Net.get("Notify")

type Live = {
	key: string,
	contract: Hazards.Contract,
	eventId: string,
	startedAt: number, -- os.clock
	endsAt: number, -- os.clock
	part: BasePart,
	exposure: HazardRules.Exposure,
	told: { [Player]: boolean },
	slowed: { [Humanoid]: number }, -- until when our own Slow runs (os.clock)
}

local enabled = false
local region: string? = nil
local folder: Folder? = nil
local live: { [string]: Live } = {}

local COLORS = {
	damage = Color3.fromRGB(120, 200, 255),
	debuff = Color3.fromRGB(170, 210, 120),
}

---------------------------------------------------------------------------
-- Placement
---------------------------------------------------------------------------

local function anchorAt(id: string): Vector3?
	for _, part in CollectionService:GetTagged(MapTags.Anchor) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) and part:GetAttribute("Anchor") == id then
			return part.Position
		end
	end
	return nil
end

-- Exits (extraction channels / Waygates) and map spawns.
local function forbidden(): { Vector3 }
	local out: { Vector3 } = {}
	for _, part in CollectionService:GetTagged(MapTags.Channel) do
		if part:IsA("BasePart") and part:IsDescendantOf(workspace) then
			table.insert(out, part.Position)
		end
	end
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") then
			table.insert(out, inst.Position)
		end
	end
	return out
end

local function box(cf: CFrame, size: Vector3): SafeSpawn.Box
	local _, yaw = cf:ToOrientation()
	return { x = cf.Position.X, z = cf.Position.Z, hx = size.X / 2, hz = size.Z / 2, yaw = yaw }
end

-- Buildings and hostile zones (a patch never stands inside one).
local function blocked(): { SafeSpawn.Box }
	local out: { SafeSpawn.Box } = {}
	for _, part in CollectionService:GetTagged(MapTags.HostileZone) do
		if part:IsA("BasePart") then
			table.insert(out, box(part.CFrame, part.Size))
		end
	end
	for _, building in CollectionService:GetTagged(MapTags.Building) do
		if building:IsA("Model") then
			local cf, size = building:GetBoundingBox()
			table.insert(out, box(cf, size))
		end
	end
	return out
end

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if folder then { folder } else {}
	local hit = workspace:Raycast(at + Vector3.new(0, 40, 0), Vector3.new(0, -120, 0), params)
	return if hit then hit.Position else at
end

-- Where the contract's patch may stand now (nil = blocked, with the reason).
local function placement(contract: Hazards.Contract): (Vector3?, string?)
	local anchor: Vector3? = nil
	for _, id in HazardRules.anchorIds(contract) do
		anchor = anchorAt(id)
		if anchor then
			break
		end
	end
	if not anchor then
		return nil, "authored site not built in this map"
	end
	local boxes = blocked()
	local spot = HazardRules.choose(anchor, contract.radius, forbidden(), function(point: Vector3): boolean
		local p = { x = point.X, z = point.Z }
		return SafeSpawn.isSafe(p, {}, boxes, 0)
	end)
	if not spot then
		return nil, "every spot is near an exit / spawn or inside a building"
	end
	return ground(spot), nil
end

---------------------------------------------------------------------------
-- Instances
---------------------------------------------------------------------------

local function stop(key: string)
	local entry = live[key]
	if entry then
		live[key] = nil
		entry.part:Destroy()
	end
end

-- Starts one contract for an event instance. Returns whether it started.
local function startContract(contract: Hazards.Contract, eventId: string, endsAt: number): boolean
	local key = `{eventId}|{contract.id}`
	if live[key] or contract.region ~= region or endsAt <= os.time() then
		return false -- one patch per contract per event; never extended
	end
	local at, reason = placement(contract)
	if not at then
		warn(`[NaturalHazardService] {contract.id} blocked: {reason}`)
		return false
	end
	local size = contract.radius * 2
	local part = Build.part(
		folder :: Folder,
		"NaturalHazard",
		Vector3.new(0.3, size, size),
		CFrame.new(at + Vector3.new(0, 0.15, 0)) * CFrame.Angles(0, 0, math.pi / 2),
		COLORS[contract.kind] or COLORS.damage,
		Enum.Material.Neon
	)
	part.Shape = Enum.PartType.Cylinder
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.Transparency = 0.6
	part:SetAttribute("HazardId", contract.id)
	part:SetAttribute("EventId", eventId)
	part:SetAttribute("Phase", "Warning")
	part:SetAttribute("NaturalSource", true) -- server-tagged natural source (bible rule)
	Build.sign(part, Text.format("NaturalHazard.Sign", { name = contract.name }), Color3.fromRGB(255, 235, 200), {
		maxDistance = 70,
	})
	local now = os.clock()
	live[key] = {
		key = key,
		contract = contract,
		eventId = eventId,
		startedAt = now,
		endsAt = now + (endsAt - os.time()),
		part = part,
		exposure = {},
		told = {},
		slowed = {},
	}
	return true
end

-- Active Warmth Elixir wards on this humanoid: class -> percent.
local function wardsOf(humanoid: Humanoid): { [string]: number }
	local out: { [string]: number } = {}
	for class: string, statusId: string in FieldKit.Wards :: { [string]: string } do
		local magnitude = StatusService:MagnitudeOf(humanoid, statusId)
		if magnitude then
			out[class] = magnitude * 100
		end
	end
	return out
end

local function affect(entry: Live, now: number)
	local contract = entry.contract
	local center = entry.part.Position + Vector3.new(0, 3, 0) -- a standing root
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if humanoid and humanoid.Health > 0 and RaidService:IsInRun(player) then
			local inside = MovementGuard.withinRange(player, center, contract.radius + 0.5)
			-- the environment rule: Red players and the Watch, never Ghosts
			local eligible = inside and StateService:CanBeHurt(player)
			local effect = HazardRules.step(contract, entry.exposure, player.UserId, now, eligible)
			if effect then
				local damage = HazardRules.warded(effect.damage, HazardRules.wardPct(contract, wardsOf(humanoid)))
				damage *= GearService:Get(player, "hazardTaken") -- 0.47 F Hazard Mantle (1 = none)
				if damage > 0 then
					CombatService:ApplyDamage(humanoid, {
						amount = damage,
						isTick = true,
						cause = Text.format("NaturalHazard.Cause", { name = contract.name }),
					})
				end
				local speed = effect.speed
				-- no stacking: never on top of a Slow from another source
				local ours = (entry.slowed[humanoid] or 0) > now
				if speed and (ours or not StatusService:Has(humanoid, "Slow")) then
					local duration = HazardRules.interval(contract) + 0.25
					if StatusService:Apply(humanoid, "Slow", { duration = duration, magnitude = speed }) then
						entry.slowed[humanoid] = now + duration
					end
				end
				if not entry.told[player] then
					entry.told[player] = true
					Notify:FireClient(player, Text.format("NaturalHazard.StepOut", { name = contract.name }), "bad")
				end
			end
		end
	end
end

local function update()
	local now = os.clock()
	for key, entry in table.clone(live) do
		local phase = HazardRules.phase(entry.contract, entry.startedAt, entry.endsAt, now)
		if phase == "Ended" or not entry.part.Parent then
			stop(key)
		else
			entry.part:SetAttribute("Phase", phase)
			entry.part.Transparency = if phase == "Warning" then 0.6 elseif phase == "Active" then 0.15 else 0.85
			if phase == "Active" then
				affect(entry, now)
			end
		end
	end
end

---------------------------------------------------------------------------
-- Interface for the events lane (seam: World event instances call these)
---------------------------------------------------------------------------

-- A live event instance `eventId` (GDE.Event.*) at `siteId` (GDE.Site.*;
-- nil = every site of the event) runs until `endsAt` (os.time): start its
-- hazard contracts in this region. Returns how many patches started.
function NaturalHazardService:StartForEvent(eventId: string, siteId: string?, endsAt: number): number
	if not enabled then
		return 0
	end
	local started = 0
	for _, contract in Hazards.List do
		if contract.event == eventId and (siteId == nil or contract.site == siteId) then
			if startContract(contract, eventId, endsAt) then
				started += 1
			end
		end
	end
	return started
end

-- The event instance ended (success, failure or cleanup): remove its patches.
function NaturalHazardService:StopForEvent(eventId: string)
	for key, entry in table.clone(live) do
		if entry.eventId == eventId then
			stop(key)
		end
	end
end

-- 0.47 E closure (OB-E-15): the live debuff instance of `class` this
-- player is irritated by now, if any.
local function irritation(player: Player, class: string): (Live?, Humanoid?)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if not humanoid or humanoid.Health <= 0 then
		return nil, nil
	end
	local now = os.clock()
	for _, entry in live do
		if
			HazardRules.inClass(entry.contract, class)
			and HazardRules.irritated(entry.contract, entry.exposure, player.UserId, now)
		then
			return entry, humanoid
		end
	end
	return nil, humanoid
end

-- Could a Clarity Tea of `class` cleanse this player right now?
function NaturalHazardService:CanCleanse(player: Player, class: string): boolean
	return (irritation(player, class)) ~= nil
end

-- Cleanses one irritation of `class`: removes this service's own Slow (never
-- another source's) and spends the player's exposure to that instance.
-- False = nothing eligible (the tea is not used up).
function NaturalHazardService:Cleanse(player: Player, class: string): boolean
	local entry, humanoid = irritation(player, class)
	if not entry or not humanoid then
		return false
	end
	local now = os.clock()
	if not HazardRules.cleanse(entry.contract, entry.exposure, player.UserId, now) then
		return false
	end
	if (entry.slowed[humanoid] or 0) > now and StatusService:GetSource(humanoid, "Slow") == nil then
		StatusService:Remove(humanoid, "Slow")
	end
	entry.slowed[humanoid] = nil
	return true
end

-- Live patches (tests, Studio checks): { { id, eventId, position, phase } }
function NaturalHazardService:Active(): { { id: string, eventId: string, position: Vector3, phase: string } }
	local out = {}
	for _, entry in live do
		table.insert(out, {
			id = entry.contract.id,
			eventId = entry.eventId,
			position = entry.part.Position,
			phase = entry.part:GetAttribute("Phase") :: string,
		})
	end
	return out
end

function NaturalHazardService:Init(registry)
	RaidService = registry.RaidService
	StateService = registry.StateService
	CombatService = registry.CombatService
	StatusService = registry.StatusService
	GearService = registry.GearService
end

function NaturalHazardService:Start()
	if not FeatureFlags.isEnabled("NaturalHazards047") then
		return
	end
	enabled = true
	region = StableIds.region(PlaceInfo.mapId() or "Map1")
	local f = Instance.new("Folder")
	f.Name = "NaturalHazards"
	f.Parent = workspace
	folder = f
	Players.PlayerRemoving:Connect(function(player)
		for _, entry in live do
			entry.told[player] = nil
		end
	end)
	if RunService:IsStudio() then
		local hook = Instance.new("BindableEvent")
		hook.Name = "DebugHazard"
		hook.Event:Connect(function(hazardId: string, seconds: number?)
			local contract = Hazards.ById[hazardId]
			if not contract then
				warn(`[NaturalHazardService] unknown hazard {hazardId}`)
				return
			end
			if seconds == 0 then
				NaturalHazardService:StopForEvent(contract.event)
				return
			end
			local ok = startContract(contract, contract.event, os.time() + (seconds or 60))
			print(`[NaturalHazardService] DebugHazard {hazardId}: {if ok then "started" else "not started"}`)
		end)
		hook.Parent = ServerStorage
	end
	task.spawn(function()
		while true do
			update()
			task.wait(0.25)
		end
	end)
end

return NaturalHazardService
