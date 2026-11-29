--!strict
-- Pure projectile math, shared by server (authority) and client (visuals).
-- Because both sides use the same function with the same inputs, the
-- client's visual flight path matches the server's real one.

local Projectile = {}

-- Position of a straight-line projectile after `elapsed` seconds.
function Projectile.positionAt(origin: Vector3, direction: Vector3, speed: number, elapsed: number): Vector3
	return origin + direction * (speed * elapsed)
end

-- Position of a lobbed projectile (constant gravity, studs/s²).
function Projectile.arcPositionAt(
	origin: Vector3,
	direction: Vector3,
	speed: number,
	gravity: number,
	elapsed: number
): Vector3
	return origin + direction * (speed * elapsed) - Vector3.new(0, 0.5 * gravity * elapsed * elapsed, 0)
end

-- Where a cast starts: slightly in front of the chest. The server uses this
-- as the real origin (never client-sent); the client uses it to predict.
function Projectile.castOrigin(root: BasePart): Vector3
	return root.Position + Vector3.new(0, 1.5, 0) + root.CFrame.LookVector * 2
end

-- Spread directions for multi-pellet spells (Ice Shards, Arcane Barrage).
-- Deterministic from `seed` (the cast's seq), so the client predicts the
-- exact same pellets the server simulates.
function Projectile.pelletDirections(
	direction: Vector3,
	count: number,
	spreadDegrees: number,
	seed: number
): { Vector3 }
	local rng = Random.new(seed)
	local frame = CFrame.lookAt(Vector3.zero, direction)
	local result: { Vector3 } = {}
	for i = 1, count do
		if i == 1 then
			table.insert(result, direction)
		else
			local yaw = math.rad((rng:NextNumber() * 2 - 1) * spreadDegrees)
			local pitch = math.rad((rng:NextNumber() * 2 - 1) * spreadDegrees * 0.5)
			table.insert(result, (frame * CFrame.Angles(pitch, yaw, 0)).LookVector)
		end
	end
	return result
end

-- Turns `direction` toward `toTarget` by at most `maxDegrees`.
function Projectile.steer(direction: Vector3, toTarget: Vector3, maxDegrees: number): Vector3
	if toTarget.Magnitude < 0.01 then
		return direction
	end
	local want = toTarget.Unit
	local angle = math.acos(math.clamp(direction:Dot(want), -1, 1))
	local max = math.rad(maxDegrees)
	if angle <= max then
		return want
	end
	local axis = direction:Cross(want)
	if axis.Magnitude < 1e-4 then
		return direction
	end
	return (CFrame.fromAxisAngle(axis.Unit, max) * direction).Unit
end

-- True if every component is a real, finite number (rejects NaN / inf
-- that exploiters send to break math on the server).
function Projectile.isFiniteVector(v: Vector3): boolean
	return v.X == v.X
		and v.Y == v.Y
		and v.Z == v.Z
		and math.abs(v.X) < 1e6
		and math.abs(v.Y) < 1e6
		and math.abs(v.Z) < 1e6
end

return Projectile
