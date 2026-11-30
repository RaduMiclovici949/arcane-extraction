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

-- The server moved the character to `position` (Blink, Recall, spawn helpers,
-- tests). Only that destination is accepted until the next sample (0.25
-- corrective H02 round 2: a bare "reset" flag no longer trusts whatever
-- position the client reports during the window).
function MovementGuard.teleported(player: Player, position: Vector3)
	player:SetAttribute("MoveGuardReset", position)
	player:SetAttribute("MoveGuardResetAt", os.clock())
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

-- The pending authorized destination and when it was granted, if any.
function MovementGuard.pendingReset(player: Player): (Vector3?, number?)
	local position = player:GetAttribute("MoveGuardReset")
	if typeof(position) ~= "Vector3" then
		return nil, nil
	end
	local at = player:GetAttribute("MoveGuardResetAt")
	return position, if typeof(at) == "number" then at else os.clock()
end

-- Consumes a pending reset: (destination, grantedAt) or nil.
function MovementGuard.takeReset(player: Player): (Vector3?, number?)
	local position, at = MovementGuard.pendingReset(player)
	player:SetAttribute("MoveGuardReset", nil)
	player:SetAttribute("MoveGuardResetAt", nil)
	return position, at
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

-- The character's current position IF the server accepts it, else nil:
--   * a pending authorized move: only positions reachable from that destination
--   * an accepted anchor: only positions reachable from it
--   * neither (not sampled yet): nothing is accepted
-- A rejected position never authorizes an interaction (nil, not the old anchor).
function MovementGuard.verifiedPosition(player: Player): Vector3?
	local root, humanoid = rootOf(player)
	if not root or not humanoid then
		return nil
	end
	local from, since = MovementGuard.pendingReset(player)
	if not from then
		local entry = accepted[player]
		if not entry then
			return nil
		end
		from, since = entry.position, entry.at
	end
	local limits = MovementGuard.limitsFor(player, humanoid)
	local ok = MovementEnvelope.check(from :: Vector3, root.Position, os.clock() - (since :: number), limits)
	return if ok then root.Position else nil
end

-- Is the character's current position accepted by the server?
function MovementGuard.isConsistent(player: Player): boolean
	return MovementGuard.verifiedPosition(player) ~= nil
end

-- Is `position` within `range` studs of where the server accepts the player to be?
function MovementGuard.withinRange(player: Player, position: Vector3, range: number): boolean
	local verified = MovementGuard.verifiedPosition(player)
	return verified ~= nil and (verified - position).Magnitude <= range
end

return MovementGuard
