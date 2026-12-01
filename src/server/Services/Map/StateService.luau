--!strict
-- Owns Ghost / Red for every player in this map (DESIGN §3).
--
--   Ghost: can't be hurt, can't attack, can't loot or sell. Passes through
--          other characters. Forced Red after Maps.GhostTimeLimit seconds.
--   Red:   can fight and be killed, loot, sell. Permanent until the run ends.
--
-- You turn Red by breaking into a building or selling (callers use MakeRed).
-- Red is persisted through RaidService:MarkRed so leaving = death.
-- Squad rule: MakeRed also turns squadmates in this server Red.
--
-- Replicates Player attributes:
--   "RunState"    : "Ghost" | "Red" | "Police" | nil (not in a run)
--   "GhostEndsAt" : workspace:GetServerTimeNow() when the ghost timer forces Red

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local Net = require(Shared.Net)
local CollisionGroups = require(Shared.Util.CollisionGroups)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local CrimePolicy = require(script.Parent.Parent.Parent.Util.CrimePolicy)

type RunState = "Ghost" | "Red" | "Police"

local StateService = {}
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)
local truces: { [string]: { center: Vector3, radius: number, endsAt: number } } = {}
function StateService:SetTruce(id: string, center: Vector3?, radius: number, endsAt: number)
	if center then
		truces[id] = { center = center, radius = radius, endsAt = endsAt }
	else
		truces[id] = nil
	end
end

local RaidService
local GearService: any
local SquadService
local StatusService
local InventoryService: any
local states: { [Player]: RunState? } = {}
local ghostEndsAt: { [Player]: number } = {}
local redCallbacks: { (Player, string) -> () } = {}

local Notify = Net.get("Notify")

local HIGHLIGHT_NAME = "RunStateHighlight"

local function applyVisuals(player: Player)
	local character = player.Character
	if not character then
		return
	end
	local state = states[player]
	CollisionGroups.setCharacter(
		character,
		if state == "Ghost" then CollisionGroups.Ghost else CollisionGroups.Character
	)

	-- Glamour hides your glow (you look like a harmless Apprentice); Siren
	-- Light shows a Red player's glow through walls.
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local disguised = humanoid ~= nil and StatusService:Has(humanoid, "Glamour")
	-- Cursed treasures want to be found: carrying one shows you through walls too
	local revealed = humanoid ~= nil and StatusService:Has(humanoid, "Revealed")
		or InventoryService:CarriesWhere(player, function(template, item)
			return template.cursed == true and not item.cleansed
		end)

	local highlight = character:FindFirstChild(HIGHLIGHT_NAME) :: Highlight?
	if not state or disguised then
		if highlight then
			highlight:Destroy()
		end
		return
	end
	if not highlight then
		local new = Instance.new("Highlight")
		new.Name = HIGHLIGHT_NAME
		new.DepthMode = Enum.HighlightDepthMode.Occluded
		new.Parent = character
		highlight = new
	end
	local h = highlight :: Highlight
	h.DepthMode = if revealed then Enum.HighlightDepthMode.AlwaysOnTop else Enum.HighlightDepthMode.Occluded
	if state == "Ghost" then
		h.FillColor = Color3.fromRGB(200, 220, 255)
		h.FillTransparency = 0.45
		h.OutlineColor = Color3.fromRGB(220, 235, 255)
		h.OutlineTransparency = 0.5
	elseif state == "Police" then
		h.FillColor = Color3.fromRGB(60, 120, 255)
		h.FillTransparency = 0.8
		h.OutlineColor = Color3.fromRGB(80, 150, 255)
		h.OutlineTransparency = 0
	else
		h.FillColor = Color3.fromRGB(255, 40, 40)
		h.FillTransparency = 0.8
		h.OutlineColor = Color3.fromRGB(255, 60, 60)
		h.OutlineTransparency = 0
	end
end

-- ghostSeconds: how much ghost time is left (defaults to the full limit)
local function setState(player: Player, state: RunState?, ghostSeconds: number?)
	states[player] = state
	player:SetAttribute("RunState", state)
	if state == "Ghost" then
		local endsAt = workspace:GetServerTimeNow() + (ghostSeconds or Maps.GhostTimeLimit)
		ghostEndsAt[player] = endsAt
		player:SetAttribute("GhostEndsAt", endsAt)
	else
		ghostEndsAt[player] = nil
		player:SetAttribute("GhostEndsAt", nil)
	end
	applyVisuals(player)
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function StateService:GetState(player: Player): RunState?
	return states[player]
end

function StateService:IsGhost(player: Player): boolean
	return states[player] == "Ghost"
end

function StateService:IsRed(player: Player): boolean
	return states[player] == "Red"
end

function StateService:IsPolice(player: Player): boolean
	return states[player] == "Police"
end

-- Can this player cast spells / deal damage at all? (Red or Police)
function StateService:CanFight(player: Player): boolean
	local state = states[player]
	return state == "Red" or state == "Police"
end

-- Can this player search containers? (Red only; police never loot.)
-- Selling is not gated by this: a Ghost may sell, which turns them Red.
function StateService:CanLoot(player: Player): boolean
	return states[player] == "Red"
end

function StateService:CanBeHurt(player: Player): boolean
	local state = states[player]
	return state == "Red" or state == "Police"
end

-- Red vs Red, Police vs Red, Red vs Police. Never Police vs Police, never Ghosts.
function StateService:CanAttack(attacker: Player, victim: Player): boolean
	if attacker == victim then
		return false
	end
	for _, zone in truces do
		if
			os.time() < zone.endsAt
			and (
				MovementGuard.withinRange(attacker, zone.center, zone.radius)
				or MovementGuard.withinRange(victim, zone.center, zone.radius)
			)
		then
			return false
		end
	end
	local a, v = states[attacker], states[victim]
	if FeatureFlags.isEnabled("CrimePolicy") then
		-- 0.3 WP5: the central matrix (same as below, plus no squad friendly fire)
		local runA, runV = RaidService:GetRun(attacker), RaidService:GetRun(victim)
		local sameSquad = runA ~= nil and runV ~= nil and runA.SquadId ~= nil and runA.SquadId == runV.SquadId
		return CrimePolicy.classify("AttackPlayer", { actorState = a, targetState = v, sameSquad = sameSquad }).allowed
	end
	return (a == "Red" and (v == "Red" or v == "Police")) or (a == "Police" and v == "Red")
end

-- Turns a ghost Red. reason is shown to the player. No-op if already Red.
function StateService:MakeRed(player: Player, reason: string)
	if states[player] ~= "Ghost" then
		return
	end
	setState(player, "Red")
	RaidService:MarkRed(player)
	Notify:FireClient(player, `You are RED ({reason}). You can now be attacked!`, "bad")
	for _, callback in redCallbacks do
		task.spawn(callback, player, reason)
	end
	-- Squad rule (DESIGN §3): one member Red = the whole squad Red.
	-- (MakeRed is a no-op for anyone already Red, so this can't loop.)
	for _, mate in SquadService:GetSquadmatesHere(player) do
		StateService:MakeRed(mate, `{player.DisplayName} went Red`)
	end
end

function StateService:OnTurnedRed(callback: (Player, string) -> ())
	table.insert(redCallbacks, callback)
end

---------------------------------------------------------------------------
-- Lifecycle
---------------------------------------------------------------------------

function StateService:Init(registry)
	RaidService = registry.RaidService
	GearService = registry.GearService
	SquadService = registry.SquadService
	StatusService = registry.StatusService
	InventoryService = registry.InventoryService
	CollisionGroups.ensure()
end

function StateService:Start()
	RaidService:OnRunStarted(function(player)
		if not RaidService:IsInRun(player) then
			return -- the run already ended again (e.g. sent straight home on arrival)
		end
		if RaidService:IsPolice(player) then
			setState(player, "Police")
			return -- PoliceService explains the role
		end
		if RaidService:IsRed(player) then
			setState(player, "Red")
			return
		end
		-- Wizards arrive as ghosts. The ghost clock is saved in the run, so
		-- leaving and rejoining continues it instead of starting over.
		-- Ghost Lantern / Nightshade Cloak add ghost time
		local limit = Maps.GhostTimeLimit + GearService:Get(player, "ghostTime")
		local remaining = RaidService:GetGhostSecondsLeft(player, limit)
		setState(player, "Ghost", remaining)
		if remaining <= 0 then
			StateService:MakeRed(player, "ghost time ran out")
			return
		end
		-- Squad rule also covers late arrivals: joining a squad that's already Red
		for _, mate in SquadService:GetSquadmatesHere(player) do
			if states[mate] == "Red" then
				StateService:MakeRed(player, "your squad is Red")
				return
			end
		end
		Notify:FireClient(player, "You are a GHOST: scout freely. Break in or sell to turn Red.", "info")
	end)
	RaidService:OnRunEnded(function(player)
		setState(player, nil)
	end)
	InventoryService:OnChanged(applyVisuals)
	StatusService:OnChanged(function(humanoid)
		local player = Players:GetPlayerFromCharacter(humanoid.Parent)
		if player then
			applyVisuals(player)
		end
	end)

	local function onCharacter(player: Player, character: Model)
		applyVisuals(player)
		-- Accessories load after CharacterAdded; keep their collision group right too
		character.DescendantAdded:Connect(function(descendant)
			if descendant:IsA("BasePart") then
				descendant.CollisionGroup = if states[player] == "Ghost"
					then CollisionGroups.Ghost
					else CollisionGroups.Character
			end
		end)
	end
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function(character)
			onCharacter(player, character)
		end)
		if player.Character then
			onCharacter(player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		states[player] = nil
		ghostEndsAt[player] = nil
	end)

	-- Ghost time limit (DESIGN §3): no permanent ghost spotters.
	task.spawn(function()
		while true do
			task.wait(0.5)
			local now = workspace:GetServerTimeNow()
			for player, endsAt in ghostEndsAt do
				if now >= endsAt then
					StateService:MakeRed(player, "ghost time ran out")
				end
			end
		end
	end)
end

return StateService
