--!strict
-- Server-issued movement authorizations (0.25 WP5), read by
-- MovementGuardService. Stored as server-set Player attributes (clients
-- can't set them), so any server code can call this without a registry.
--
--   MovementGuard.teleported(player)        the server just moved the
--       character itself (Blink, Shadow Step, Recall, test helpers): accept
--       the new position as the new anchor.
--   MovementGuard.allow(player, seconds, speed)   a burst the server caused
--       (knockback, impulse): allow up to `speed` studs/s for `seconds`.

local MovementGuard = {}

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

return MovementGuard
