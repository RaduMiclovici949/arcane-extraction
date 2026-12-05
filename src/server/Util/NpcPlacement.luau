--!strict
-- 0.49 (founder F18 / F20): where an NPC body may stand and walk. Pure,
-- unit-tested (tests/Npcs049); the live side is Util/NpcGround.
--   * F18 no stacking: every final destination (schedule anchor, shelter,
--     waypoint, report post, noise) is a CLAIMED spot. A shared anchor hands
--     out the anchor itself, then rings around it (offset), never closer than
--     MinSeparation to another NPC's claim. Intermediate route nodes get a
--     small personal lane offset so walkers do not share one line.
--   * F20 no falling: openings (layout trapdoor hatches and open shafts,
--     basement descent wells, tagged NpcNoGo parts, holes found at runtime)
--     are boxes. A spot inside one (plus HoleMargin) is never claimed, a
--     point inside one is moved to its rim (clearOfHoles), a straight walk
--     across one is refused (crosses), and an NPC found below an opening's
--     rim, or far below its last safe ground, has fallen (fallen).

-- An opening in walkable ground: its XZ footprint and the ground height of
-- its rim. Only points within HoleBand of the rim count as "at" the opening
-- (a basement under it is not the opening).
export type Hole = { minX: number, maxX: number, minZ: number, maxZ: number, y: number }
export type Claims = { [string]: Vector3 } -- owner -> claimed spot

local NpcPlacement = {}

-- [DEFAULT] (0.49 autonomous design)
NpcPlacement.Spacing = 3.2 -- studs between rings around a shared anchor
NpcPlacement.MinSeparation = 2.8 -- two claimed spots never closer (bodies are 2.4 wide)
NpcPlacement.MaxSlots = 37 -- the anchor + three rings (6 + 12 + 18)
NpcPlacement.Lane = 1.5 -- personal offset on intermediate route nodes
NpcPlacement.HoleMargin = 3 -- studs kept clear around an opening
NpcPlacement.HoleBand = 6 -- an opening only counts within this height of its rim
-- ground this far below the last safe ground = fell (more than Watchtower
-- Hill's 26 studs, so walking downhill between two ticks never counts; the
-- known openings are caught by their rim instead)
NpcPlacement.FallDepth = 30
NpcPlacement.ShaftHalf = 4 -- MapBuilderService cuts open shafts 8 x 8
NpcPlacement.HatchHalf = 3.5 -- trapdoors are 7 x 7 and can be left open

local TAU = 2 * math.pi
local ORIGIN = Vector3.new(0, 0, 0)

-- Offset of claim slot `slot` around its anchor: 1 = the anchor itself,
-- 2..7 the first ring, 8..19 the second, 20..37 the third.
function NpcPlacement.offset(slot: number): Vector3
	if slot <= 1 then
		return ORIGIN
	end
	local n = slot - 1
	local ring = 1
	while n > 6 * ring do
		n -= 6 * ring
		ring += 1
	end
	local angle = (n - 1) / (6 * ring) * TAU + ring * 0.5
	local radius = ring * NpcPlacement.Spacing
	return Vector3.new(math.cos(angle) * radius, 0, math.sin(angle) * radius)
end

-- A small stable per-NPC offset for intermediate nodes (golden angle).
function NpcPlacement.lane(index: number): Vector3
	local angle = index * 2.399963
	return Vector3.new(math.cos(angle) * NpcPlacement.Lane, 0, math.sin(angle) * NpcPlacement.Lane)
end

-- Stable small number for a string owner (lane index for named NPCs).
function NpcPlacement.hash(text: string): number
	local h = 7
	for i = 1, #text do
		h = (h * 31 + string.byte(text, i)) % 1000003
	end
	return h
end

function NpcPlacement.box(center: Vector3, halfX: number, halfZ: number): Hole
	return {
		minX = center.X - halfX,
		maxX = center.X + halfX,
		minZ = center.Z - halfZ,
		maxZ = center.Z + halfZ,
		y = center.Y,
	}
end

local function inBox(hole: Hole, p: Vector3, margin: number): boolean
	return p.X >= hole.minX - margin
		and p.X <= hole.maxX + margin
		and p.Z >= hole.minZ - margin
		and p.Z <= hole.maxZ + margin
end

local function nearRim(hole: Hole, p: Vector3): boolean
	return math.abs(p.Y - hole.y) <= NpcPlacement.HoleBand
end

-- Is ground point `p` on (or within `margin` of) an opening?
function NpcPlacement.inHole(holes: { Hole }, p: Vector3, margin: number?): boolean
	local m = margin or NpcPlacement.HoleMargin
	for _, hole in holes do
		if nearRim(hole, p) and inBox(hole, p, m) then
			return true
		end
	end
	return false
end

-- Moves ground point `p` out of every opening (+ margin) to the nearest rim.
function NpcPlacement.clearOfHoles(holes: { Hole }, p: Vector3, margin: number?): Vector3
	local m = margin or NpcPlacement.HoleMargin
	local at = p
	for _ = 1, 4 do
		local moved = false
		for _, hole in holes do
			if nearRim(hole, at) and inBox(hole, at, m) then
				local west = at.X - (hole.minX - m)
				local east = (hole.maxX + m) - at.X
				local north = at.Z - (hole.minZ - m)
				local south = (hole.maxZ + m) - at.Z
				local least = math.min(west, east, north, south)
				if least == west then
					at = Vector3.new(hole.minX - m - 0.5, at.Y, at.Z)
				elseif least == east then
					at = Vector3.new(hole.maxX + m + 0.5, at.Y, at.Z)
				elseif least == north then
					at = Vector3.new(at.X, at.Y, hole.minZ - m - 0.5)
				else
					at = Vector3.new(at.X, at.Y, hole.maxZ + m + 0.5)
				end
				moved = true
			end
		end
		if not moved then
			break
		end
	end
	return at
end

-- Does the straight ground walk a -> b cross an opening (+ margin)?
function NpcPlacement.crosses(holes: { Hole }, a: Vector3, b: Vector3, margin: number?): boolean
	local m = margin or 1
	local dx, dz = b.X - a.X, b.Z - a.Z
	for _, hole in holes do
		if nearRim(hole, a) then
			-- slab test of the segment against the expanded footprint
			local t0, t1 = 0, 1
			local hit = true
			for axis = 1, 2 do
				local origin = if axis == 1 then a.X else a.Z
				local delta = if axis == 1 then dx else dz
				local lo = (if axis == 1 then hole.minX else hole.minZ) - m
				local hi = (if axis == 1 then hole.maxX else hole.maxZ) + m
				if math.abs(delta) < 1e-6 then
					if origin < lo or origin > hi then
						hit = false
						break
					end
				else
					local ta, tb = (lo - origin) / delta, (hi - origin) / delta
					if ta > tb then
						ta, tb = tb, ta
					end
					t0, t1 = math.max(t0, ta), math.min(t1, tb)
					if t0 > t1 then
						hit = false
						break
					end
				end
			end
			if hit then
				return true
			end
		end
	end
	return false
end

-- Has an NPC whose ground point is `p` fallen? Below an opening's rim inside
-- its footprint, or more than FallDepth under its last safe ground.
function NpcPlacement.fallen(holes: { Hole }, safeY: number?, p: Vector3): boolean
	if safeY and p.Y < safeY - NpcPlacement.FallDepth then
		return true
	end
	for _, hole in holes do
		if inBox(hole, p, 0) and p.Y < hole.y - 2 and p.Y > hole.y - 60 then
			return true
		end
	end
	return false
end

local function gapTo(claims: Claims, owner: string, at: Vector3): number
	local gap = math.huge
	for other, spot in claims do
		if other ~= owner and math.abs(spot.Y - at.Y) < 6 then
			local d = Vector3.new(spot.X - at.X, 0, spot.Z - at.Z).Magnitude
			if d < gap then
				gap = d
			end
		end
	end
	return gap
end

-- The spot `owner` should take for `desired`: the first slot (anchor, then
-- rings) clear of openings, at least MinSeparation from every other claim
-- and accepted by `accept` (live ground / wall checks). Falls back to the
-- least crowded clear slot, then to the anchor moved out of any opening.
-- Does not record the claim (see claim).
function NpcPlacement.find(
	claims: Claims,
	owner: string,
	desired: Vector3,
	holes: { Hole },
	accept: ((Vector3) -> boolean)?
): Vector3
	local base = NpcPlacement.clearOfHoles(holes, desired)
	local best: Vector3? = nil
	local bestGap = -1
	for slot = 1, NpcPlacement.MaxSlots do
		local candidate = base + NpcPlacement.offset(slot)
		if not NpcPlacement.inHole(holes, candidate) then
			local gap = gapTo(claims, owner, candidate)
			if gap >= NpcPlacement.MinSeparation then
				if accept == nil or accept(candidate) then
					return candidate
				end
			elseif gap > bestGap then
				best, bestGap = candidate, gap
			end
		end
	end
	return best or base
end

function NpcPlacement.claim(
	claims: Claims,
	owner: string,
	desired: Vector3,
	holes: { Hole },
	accept: ((Vector3) -> boolean)?
): Vector3
	local spot = NpcPlacement.find(claims, owner, desired, holes, accept)
	claims[owner] = spot
	return spot
end

function NpcPlacement.release(claims: Claims, owner: string)
	claims[owner] = nil
end

-- Openings of a Config/Layouts map: every trapdoor hatch (it can be left
-- open) and every open shaft of an underground building.
function NpcPlacement.layoutHoles(layout: any): { Hole }
	local out: { Hole } = {}
	for _, building in (layout and layout.buildings or {}) :: { any } do
		local hatch = building.hatch
		if typeof(hatch) == "Vector3" then
			table.insert(out, NpcPlacement.box(hatch, NpcPlacement.HatchHalf, NpcPlacement.HatchHalf))
		end
		for _, shaft in (building.shafts or {}) :: { any } do
			if typeof(shaft) == "Vector3" then
				table.insert(out, NpcPlacement.box(shaft, NpcPlacement.ShaftHalf, NpcPlacement.ShaftHalf))
			end
		end
	end
	return out
end

-- Spawn spots for `count` NPCs over `points`: one per point first, then
-- rings around them, all distinct (claims are recorded under `prefix..i`).
function NpcPlacement.spread(
	claims: Claims,
	prefix: string,
	points: { Vector3 },
	count: number,
	holes: { Hole }
): { Vector3 }
	local out: { Vector3 } = {}
	if #points == 0 then
		return out
	end
	for i = 1, count do
		local point = points[(i - 1) % #points + 1]
		out[i] = NpcPlacement.claim(claims, prefix .. tostring(i), point, holes)
	end
	return out
end

return table.freeze(NpcPlacement)
