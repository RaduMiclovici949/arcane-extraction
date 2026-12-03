--!strict
-- Safe arrival (0.46 GC.A.9; Config/Arrival). Pure, unit-tested on flat
-- {x, z} points. A point is safe when every hostile is at least `minDistance`
-- away and it lies in no blocked box (hostile zones, buildings).

local SafeSpawn = {}

export type Point = { x: number, z: number }
-- A box in the flat plane: center, half extents and its Y rotation (radians,
-- Roblox CFrame.Angles(0, yaw, 0) convention).
export type Box = { x: number, z: number, hx: number, hz: number, yaw: number }

local function inside(p: Point, box: Box): boolean
	local dx, dz = p.x - box.x, p.z - box.z
	local c, s = math.cos(box.yaw), math.sin(box.yaw)
	local lx, lz = dx * c - dz * s, dx * s + dz * c
	return math.abs(lx) <= box.hx and math.abs(lz) <= box.hz
end

local function nearestHostile(p: Point, hostiles: { Point }): number
	local best = math.huge
	for _, h in hostiles do
		best = math.min(best, math.sqrt((p.x - h.x) ^ 2 + (p.z - h.z) ^ 2))
	end
	return best
end

function SafeSpawn.isSafe(p: Point, hostiles: { Point }, blocked: { Box }, minDistance: number): boolean
	for _, box in blocked do
		if inside(p, box) then
			return false
		end
	end
	return nearestHostile(p, hostiles) >= minDistance
end

-- The index of the safe candidate farthest from any hostile (nil = none safe).
function SafeSpawn.pick(candidates: { Point }, hostiles: { Point }, blocked: { Box }, minDistance: number): number?
	local best, bestDistance = nil, -1
	for i, p in candidates do
		if SafeSpawn.isSafe(p, hostiles, blocked, minDistance) then
			local d = nearestHostile(p, hostiles)
			if d > bestDistance then
				best, bestDistance = i, d
			end
		end
	end
	return best
end

-- Fallback after waiting: the candidate (outside blocked boxes if possible)
-- farthest from any hostile.
function SafeSpawn.farthest(candidates: { Point }, hostiles: { Point }, blocked: { Box }): number?
	local best, bestDistance = nil, -1
	for pass = 1, 2 do
		for i, p in candidates do
			local free = true
			if pass == 1 then
				for _, box in blocked do
					if inside(p, box) then
						free = false
						break
					end
				end
			end
			local d = nearestHostile(p, hostiles)
			if free and d > bestDistance then
				best, bestDistance = i, d
			end
		end
		if best then
			return best
		end
	end
	return best
end

return table.freeze(SafeSpawn)
