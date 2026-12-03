--!strict
-- 0.47A shaped spell geometry (pure). The server decides hits with it and
-- the client draws the same telegraphs from it, so what you see is what
-- lands. Every shape lives in a flat "cast frame": origin at the area's
-- center, -Z (LookVector) = the caster's facing, +X = their right.
--
--   Circle : radius around offset
--   Ring   : between inner and radius around offset (inside is safe)
--   Sector : wedge of `width` degrees, pointing `angle` degrees from facing
--            (positive = clockwise seen from above), out to radius
--   Line   : strip `width` studs wide and `length` long, starting at
--            offset and heading `angle` degrees from facing
--
-- Zones can animate shapes: spokes (Inferno Crown) rotate Lines over the
-- zone's life; lanes (Worldroot) alternate parallel Lines each tick.

export type Shape = {
	shape: "Circle" | "Ring" | "Sector" | "Line",
	offset: { number }?, -- { right, forward } studs from the center
	radius: number?, -- Circle / Ring outer / Sector reach
	inner: number?, -- Ring safe radius
	angle: number?, -- Sector / Line heading, degrees from facing
	width: number?, -- Sector: degrees; Line: studs
	length: number?, -- Line length
}

-- One timed hit of a pattern (Area spells). `at` = seconds after release.
export type Strike = Shape & {
	at: number,
	damage: number?,
}

export type Spokes = { count: number, width: number, length: number, sweep: number }
export type Lanes = { count: number, width: number, length: number, spacing: number }

local SpellPatterns = {}

-- Height window: a target counts if it stands within this many studs above
-- or below the pattern's plane (so a ledge or bridge above is not hit).
SpellPatterns.HEIGHT = 8

-- The flat frame for a pattern at `center` facing `facing` (any vector).
function SpellPatterns.frame(center: Vector3, facing: Vector3): CFrame
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(center, center + flat.Unit)
end

-- Unit heading in the frame's local XZ plane for `angle` degrees from facing.
local function heading(angle: number?): Vector3
	local radians = math.rad(angle or 0)
	return Vector3.new(math.sin(radians), 0, -math.cos(radians))
end

-- Local point of a shape's anchor (its offset), in frame space.
local function anchor(shape: Shape): Vector3
	local offset = shape.offset
	if not offset then
		return Vector3.zero
	end
	return Vector3.new(offset[1] or 0, 0, -(offset[2] or 0))
end

-- Is `point` (world space) inside `shape` placed in `frame`?
function SpellPatterns.contains(shape: Shape, frame: CFrame, point: Vector3): boolean
	local localPoint = frame:PointToObjectSpace(point)
	if math.abs(localPoint.Y) > SpellPatterns.HEIGHT then
		return false
	end
	local flat = Vector3.new(localPoint.X, 0, localPoint.Z) - anchor(shape)
	local distance = flat.Magnitude
	local kind = shape.shape
	if kind == "Circle" then
		return distance <= (shape.radius or 0)
	elseif kind == "Ring" then
		return distance <= (shape.radius or 0) and distance >= (shape.inner or 0)
	elseif kind == "Sector" then
		if distance > (shape.radius or 0) then
			return false
		end
		if distance < 1e-3 then
			return true -- standing on the tip counts
		end
		local dir = heading(shape.angle)
		local cosHalf = math.cos(math.rad((shape.width or 0) / 2))
		return flat.Unit:Dot(dir) >= cosHalf - 1e-9
	elseif kind == "Line" then
		local dir = heading(shape.angle)
		local along = flat:Dot(dir)
		if along < 0 or along > (shape.length or 0) then
			return false
		end
		local sideways = (flat - dir * along).Magnitude
		return sideways <= (shape.width or 0) / 2
	end
	return false
end

-- Inferno Crown: `count` evenly spaced Line spokes that rotate `sweep`
-- degrees over `duration`; returns the spokes at time `t`.
function SpellPatterns.spokes(spec: Spokes, t: number, duration: number): { Shape }
	local progress = if duration > 0 then math.clamp(t / duration, 0, 1) else 0
	local base = spec.sweep * progress
	local result: { Shape } = {}
	for i = 0, spec.count - 1 do
		table.insert(result, {
			shape = "Line",
			angle = base + i * (360 / spec.count),
			width = spec.width,
			length = spec.length,
		})
	end
	return result
end

-- Worldroot: `count` parallel lanes along the facing, `spacing` studs apart
-- (centered on the cast), alternating: on tick k only lanes with
-- (index + k) even are live. Returns the live lanes.
function SpellPatterns.lanes(spec: Lanes, tick: number): { Shape }
	local result: { Shape } = {}
	local first = -(spec.count - 1) * spec.spacing / 2
	for i = 0, spec.count - 1 do
		if (i + tick) % 2 == 0 then
			table.insert(result, {
				shape = "Line",
				offset = { first + i * spec.spacing, -spec.length / 2 },
				angle = 0,
				width = spec.width,
				length = spec.length,
			})
		end
	end
	return result
end

-- Any shape in the list containing the point?
function SpellPatterns.anyContains(shapes: { Shape }, frame: CFrame, point: Vector3): boolean
	for _, shape in shapes do
		if SpellPatterns.contains(shape, frame, point) then
			return true
		end
	end
	return false
end

-- Damage allowed after `already` was dealt under a per-target `cap`
-- (nil cap = unlimited). Never negative.
function SpellPatterns.capped(amount: number, already: number, cap: number?): number
	if not cap then
		return amount
	end
	return math.max(0, math.min(amount, cap - already))
end

-- Config check: returns an error string for a malformed strike list.
function SpellPatterns.validate(strikes: { Strike }): string?
	if #strikes == 0 then
		return "empty pattern"
	end
	local last = -1
	for i, strike in strikes do
		if type(strike.at) ~= "number" or strike.at < 0 or strike.at < last then
			return `strike {i}: 'at' must be >= 0 and non-decreasing`
		end
		last = strike.at
		local kind = strike.shape
		if kind == "Circle" then
			if not strike.radius or strike.radius <= 0 then
				return `strike {i}: Circle needs radius`
			end
		elseif kind == "Ring" then
			if not strike.radius or not strike.inner or strike.inner < 0 or strike.inner >= strike.radius then
				return `strike {i}: Ring needs 0 <= inner < radius`
			end
		elseif kind == "Sector" then
			if not strike.radius or not strike.width or strike.width <= 0 or strike.width > 360 then
				return `strike {i}: Sector needs radius and 0 < width <= 360`
			end
		elseif kind == "Line" then
			if not strike.length or not strike.width or strike.length <= 0 or strike.width <= 0 then
				return `strike {i}: Line needs length and width`
			end
		else
			return `strike {i}: unknown shape {tostring(kind)}`
		end
	end
	return nil
end

-- Seconds from release until the last strike lands.
function SpellPatterns.span(strikes: { Strike }): number
	local last = 0
	for _, strike in strikes do
		last = math.max(last, strike.at)
	end
	return last
end

return SpellPatterns
