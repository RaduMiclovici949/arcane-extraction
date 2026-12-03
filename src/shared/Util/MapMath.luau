--!strict
-- Map / minimap / compass math (0.46 WP16, M3.4, FD42.37). Pure; Lune
-- tests pin it. North is -Z (Roblox convention), east is +X; headings and
-- bearings are degrees clockwise from north, 0..360.

local MapMath = {}

export type Bounds = { minX: number, minZ: number, span: number }

local function wrap(deg: number): number
	return deg % 360
end

function MapMath.heading(look: Vector3): number
	return wrap(math.deg(math.atan2(look.X, -look.Z)))
end

function MapMath.bearing(from: Vector3, to: Vector3): number
	return MapMath.heading(to - from)
end

-- Signed turn from `heading` to `bearing`, -180..180 (negative = to the left).
function MapMath.relativeAngle(heading: number, bearing: number): number
	local d = wrap(bearing - heading)
	return if d > 180 then d - 360 else d
end

-- Minimap position of `point` (-1..1 each axis, camera-forward up), or nil
-- when it is further than `range` from `me`.
function MapMath.toMinimap(me: Vector3, point: Vector3, heading: number, range: number): (number?, number?)
	local flat = Vector3.new(point.X - me.X, 0, point.Z - me.Z)
	local distance = flat.Magnitude
	if distance > range then
		return nil, nil
	end
	if distance < 1e-6 then
		return 0, 0
	end
	local theta = math.rad(MapMath.relativeAngle(heading, MapMath.heading(flat)))
	return math.sin(theta) * distance / range, -math.cos(theta) * distance / range
end

-- A square, north-up frame around the positions with `pad` studs of margin.
function MapMath.bounds(positions: { Vector3 }, pad: number): Bounds
	if #positions == 0 then
		return { minX = -pad, minZ = -pad, span = pad * 2 }
	end
	local minX, maxX, minZ, maxZ = math.huge, -math.huge, math.huge, -math.huge
	for _, p in positions do
		minX, maxX = math.min(minX, p.X), math.max(maxX, p.X)
		minZ, maxZ = math.min(minZ, p.Z), math.max(maxZ, p.Z)
	end
	local span = math.max(maxX - minX, maxZ - minZ) + pad * 2
	local cx, cz = (minX + maxX) / 2, (minZ + maxZ) / 2
	return { minX = cx - span / 2, minZ = cz - span / 2, span = span }
end

function MapMath.toMap(b: Bounds, p: Vector3): (number, number)
	return (p.X - b.minX) / b.span, (p.Z - b.minZ) / b.span
end

function MapMath.fromMap(b: Bounds, u: number, v: number): Vector3
	return Vector3.new(b.minX + u * b.span, 0, b.minZ + v * b.span)
end

return table.freeze(MapMath)
