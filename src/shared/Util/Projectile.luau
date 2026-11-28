--!strict
-- Pure projectile math, shared by server (authority) and client (visuals).
-- Because both sides use the same function with the same inputs, the
-- client's visual flight path matches the server's real one.

local Projectile = {}

-- Position of a straight-line projectile after `elapsed` seconds.
function Projectile.positionAt(origin: Vector3, direction: Vector3, speed: number, elapsed: number): Vector3
	return origin + direction * (speed * elapsed)
end

-- True if every component is a real, finite number (rejects NaN / inf
-- that exploiters send to break math on the server).
function Projectile.isFiniteVector(v: Vector3): boolean
	return v.X == v.X and v.Y == v.Y and v.Z == v.Z
		and math.abs(v.X) < 1e6 and math.abs(v.Y) < 1e6 and math.abs(v.Z) < 1e6
end

return Projectile
