--!strict
-- 0.46 WP16 M5.5: sprint, crouch and dodge roll (Config/CombatFeel.Movement).
--
-- RequestMoveMode(mode: "Walk"|"Sprint"|"Crouch") — unlimited sprint, slower
--   quiet crouch. Speeds go through StatusService (Sprint / Crouch statuses)
--   so slows, roots and hastes still combine; replicated as the "MoveMode"
--   Player attribute (NoiseService: crouching makes no footsteps).
-- RequestDodge(direction: Vector3) — a short roll with brief invulnerability
--   (Dodge status for CombatFeel.Movement.DodgeSeconds), 3 s cooldown,
--   replicated as "DodgeReadyAt" (server time).
-- Validation: types -> NaN/range -> rate limit -> alive/state -> rules.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Net = require(ReplicatedStorage.Shared.Net)
local CombatFeel = require(ReplicatedStorage.Shared.Config.CombatFeel)
local CombatRules = require(script.Parent.Parent.Parent.Util.CombatRules)
local RateLimit = require(script.Parent.Parent.Parent.Util.RateLimit)
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local MovementService = {}
MovementService.OptionalDependencies = { "BroomService" }

local StatusService: any
local BroomService: any

local ApplyImpulse = Net.get("ApplyImpulse")
local canMode = RateLimit.new(0.1)
local canDodge = RateLimit.new(0.2)
local dodgeReadyAt: { [Player]: number } = {}
local LONG = 1e6 -- a mode lasts until changed (statuses need a duration)

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	return if humanoid and humanoid.Health > 0 then humanoid else nil
end

local function setMode(player: Player, humanoid: Humanoid, mode: string)
	StatusService:Remove(humanoid, "Sprint")
	StatusService:Remove(humanoid, "Crouch")
	local factor = CombatRules.modeFactor(mode) or 1
	if mode ~= "Walk" then
		StatusService:Apply(humanoid, mode, { duration = LONG, magnitude = factor })
	end
	player:SetAttribute("MoveMode", if mode == "Walk" then nil else mode)
end

local function onMoveMode(player: Player, mode: unknown)
	if typeof(mode) ~= "string" or CombatRules.modeFactor(mode :: string) == nil then
		return
	end
	if not canMode(player) then
		return
	end
	local humanoid = humanoidOf(player)
	if not humanoid then
		return
	end
	setMode(player, humanoid, mode :: string)
end

local function onDodge(player: Player, direction: unknown)
	if typeof(direction) ~= "Vector3" then
		return
	end
	local velocity = CombatRules.dodgeVelocity(direction :: Vector3) -- NaN / zero / huge -> nil
	if not velocity then
		return
	end
	if not canDodge(player) then
		return
	end
	local humanoid = humanoidOf(player)
	if not humanoid or not MovementGuard.isConsistent(player) then
		return
	end
	if not StatusService:CanUseMovement(humanoid) or (BroomService and BroomService:IsFlying(player)) then
		return -- rooted, frozen or flying: no roll
	end
	local now = workspace:GetServerTimeNow()
	if now < (dodgeReadyAt[player] or 0) then
		return
	end
	local m = CombatFeel.Movement
	dodgeReadyAt[player] = now + m.DodgeCooldown
	player:SetAttribute("DodgeReadyAt", now + m.DodgeCooldown)
	StatusService:Apply(humanoid, "Dodge", { duration = m.DodgeSeconds })
	MovementGuard.allow(player, m.DodgeSeconds + 0.5, velocity.Magnitude + 16) -- server-caused burst
	ApplyImpulse:FireClient(player, velocity)
end

function MovementService:Init(registry)
	StatusService = registry.StatusService
	BroomService = registry.BroomService
end

function MovementService:Start()
	Net.get("RequestMoveMode").OnServerEvent:Connect(onMoveMode)
	Net.get("RequestDodge").OnServerEvent:Connect(onDodge)
	local function onPlayer(player: Player)
		player.CharacterAdded:Connect(function()
			player:SetAttribute("MoveMode", nil) -- a new character walks
		end)
	end
	Players.PlayerAdded:Connect(onPlayer)
	for _, player in Players:GetPlayers() do
		onPlayer(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		dodgeReadyAt[player] = nil
	end)
end

return MovementService
