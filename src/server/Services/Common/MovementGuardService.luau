--!strict
-- Server-side movement sanity check (0.25 WP5). Movement stays
-- client-simulated (responsive on mobile); the server checks it.
--
-- Every SAMPLE seconds, each living character's position is compared with
-- its last accepted position ("anchor") using Util/MovementEnvelope (walk
-- speed, broom speed, server-granted bursts; falling is free).
--   * Within the envelope -> new anchor.
--   * Outside it -> a strike. STRIKES in a row (or one move far outside it)
--     -> the character is put back at the anchor. Never a kick.
--   * Server moves (Util/MovementGuard.teleported), respawns and arrival
--     reset the anchor; knockback etc. grant a burst (MovementGuard.allow).
-- Corrections are logged at most once per LOG_EVERY seconds per player
-- (user id + distances only).

local Players = game:GetService("Players")

local Util = script.Parent.Parent.Parent.Util
local MovementEnvelope = require(Util.MovementEnvelope)
local MovementGuard = require(Util.MovementGuard)

local MovementGuardService = {}

local SAMPLE = 0.25
local STRIKES = 3
local FAR = 3 -- x allowed: correct immediately
local LOG_EVERY = 10

type Track = { anchor: Vector3, at: number, strikes: number, lastLog: number, corrections: number }

local tracks: { [Player]: Track } = {}

local function rootOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function correct(player: Player, root: BasePart, track: Track, horizontal: number, allowed: number)
	local character = player.Character :: Model
	local look = root.CFrame.LookVector
	character:PivotTo(CFrame.lookAt(track.anchor, track.anchor + Vector3.new(look.X, 0, look.Z)))
	root.AssemblyLinearVelocity = Vector3.zero
	track.strikes = 0
	track.corrections += 1
	local now = os.clock()
	if now - track.lastLog >= LOG_EVERY then
		track.lastLog = now
		warn(
			`[MovementGuard] corrected {player.UserId}: moved {math.floor(horizontal)} studs, allowed {math.floor(
				allowed
			)} (corrections this session: {track.corrections})`
		)
	end
	player:SetAttribute("MoveCorrections", track.corrections)
end

local function sample(player: Player, now: number)
	local root, humanoid = rootOf(player)
	if not root or not humanoid then
		tracks[player] = nil
		return
	end
	local track = tracks[player]
	if not track or MovementGuard.takeReset(player) then
		local corrections = if track then track.corrections else 0
		local lastLog = if track then track.lastLog else -math.huge
		tracks[player] = { anchor = root.Position, at = now, strikes = 0, lastLog = lastLog, corrections = corrections }
		return
	end
	local limits = MovementEnvelope.limits({
		walkSpeed = humanoid.WalkSpeed,
		flying = player:GetAttribute("Flying") == true,
		broomSpeed = tonumber(player:GetAttribute("BroomSpeed")) or 0,
		jumpHeight = humanoid.JumpHeight,
		grantSpeed = MovementGuard.grantSpeed(player),
	})
	local ok, horizontal, allowed = MovementEnvelope.check(track.anchor, root.Position, now - track.at, limits)
	if ok then
		track.anchor = root.Position
		track.at = now
		track.strikes = 0
		return
	end
	track.strikes += 1
	if track.strikes >= STRIKES or horizontal > allowed * FAR then
		correct(player, root, track, horizontal, allowed)
		track.at = now
	end
end

function MovementGuardService:Start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function()
			tracks[player] = nil -- respawn: new anchor
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player)
		tracks[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(SAMPLE)
			local now = os.clock()
			for _, player in Players:GetPlayers() do
				sample(player, now)
			end
		end
	end)
end

return MovementGuardService
