--!strict
-- Server movement authorization (0.25 WP5 + corrective H02).
--
-- MovementGuardService keeps each character's last ACCEPTED position here.
-- Anything consequential (loot, entry, extraction, merchants, quests,
-- fishing, spells) measures range from `verifiedPosition`, not from wherever
-- the client says the character is:
--   * the current position, if it is reachable from the accepted one under the
--     movement envelope (walk / broom / granted speed, falling free), else
--   * the accepted position (an unexplained jump doesn't move your reach).
--
-- Server-issued movement (stored as server-set Player attributes, which
-- clients can't write, so test scripts can set them too):
--   MovementGuard.teleported(player)              accept the new position
--   MovementGuard.allow(player, seconds, speed)   a server-caused burst

local MovementEnvelope = require(script.Parent.MovementEnvelope)

local MovementGuard = {}

type Accepted = { position: Vector3, at: number }
local accepted: { [Player]: Accepted } = setmetatable({}, { __mode = "k" }) :: any

function MovementGuard.teleported(player: Player)
	player:SetAttribute("MoveGuardReset", true)
end

function MovementGuard.allow(player: Player, seconds: number, speed: number)
	if type(seconds) ~= "number" or type(speed) ~= "number" or seconds ~= seconds or speed ~= speed then
		return
	end
	local untilTime = os.clock() + math.clamp(seconds, 0, 5)
	local current = player:GetAttribute("MoveGrantUntil")
	local currentSpeed = player:GetAttribute("MoveGrantSpeed")
	if typeof(current) == "number" and current > os.clock() and typeof(currentSpeed) == "number" then
		speed = math.max(speed, currentSpeed)
		untilTime = math.max(untilTime, current)
	end
	player:SetAttribute("MoveGrantUntil", untilTime)
	player:SetAttribute("MoveGrantSpeed", math.clamp(speed, 0, 500))
end

-- The active grant speed (0 = none).
function MovementGuard.grantSpeed(player: Player): number
	local untilTime = player:GetAttribute("MoveGrantUntil")
	local speed = player:GetAttribute("MoveGrantSpeed")
	if typeof(untilTime) == "number" and untilTime > os.clock() and typeof(speed) == "number" then
		return speed
	end
	return 0
end

-- Consumes a pending reset (true once per teleported()).
function MovementGuard.takeReset(player: Player): boolean
	if player:GetAttribute("MoveGuardReset") then
		player:SetAttribute("MoveGuardReset", nil)
		return true
	end
	return false
end

-- The envelope for this player right now.
function MovementGuard.limitsFor(player: Player, humanoid: Humanoid): MovementEnvelope.Limits
	return MovementEnvelope.limits({
		walkSpeed = humanoid.WalkSpeed,
		flying = player:GetAttribute("Flying") == true,
		broomSpeed = tonumber(player:GetAttribute("BroomSpeed")) or 0,
		jumpHeight = humanoid.JumpHeight,
		grantSpeed = MovementGuard.grantSpeed(player),
	})
end

-- MovementGuardService only.
function MovementGuard._setAccepted(player: Player, position: Vector3?, at: number)
	if position then
		accepted[player] = { position = position, at = at }
	else
		accepted[player] = nil
	end
end

function MovementGuard._getAccepted(player: Player): (Vector3?, number?)
	local entry = accepted[player]
	if entry then
		return entry.position, entry.at
	end
	return nil, nil
end

local function rootOf(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

-- Where the server accepts this player to be (nil = no living character).
-- A pending authorized teleport counts as accepted.
function MovementGuard.verifiedPosition(player: Player): Vector3?
	local root, humanoid = rootOf(player)
	if not root or not humanoid then
		return nil
	end
	local entry = accepted[player]
	if not entry or player:GetAttribute("MoveGuardReset") then
		return root.Position -- just spawned / authorized move: no anchor to compare with yet
	end
	local ok = MovementEnvelope.check(
		entry.position,
		root.Position,
		os.clock() - entry.at,
		MovementGuard.limitsFor(player, humanoid)
	)
	return if ok then root.Position else entry.position
end

-- Is the character's current position consistent with the accepted one?
function MovementGuard.isConsistent(player: Player): boolean
	local root = rootOf(player)
	local verified = MovementGuard.verifiedPosition(player)
	return root ~= nil and verified ~= nil and verified == root.Position
end

-- Is `position` within `range` studs of where the server accepts the player to be?
function MovementGuard.withinRange(player: Player, position: Vector3, range: number): boolean
	local verified = MovementGuard.verifiedPosition(player)
	return verified ~= nil and (verified - position).Magnitude <= range
end

return MovementGuard
