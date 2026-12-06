--!strict
-- A9 step 4: measure the r6 blockout's spaces with the same model as the v002 diagnosis
-- (probe_spaces.luau) and the spatial gym: per walkable floor point (2-stud grid) the avatar's clearance
-- (16 directions x 3 body heights, free = >= 1.9), the default camera (CameraDistance 14, pitch 26, focus
-- +4.6, spherecast 0.4, 8 headings) against everything opaque, and headroom.
-- Run from a Server execute_luau during a playtest with Workspace LandscapePreview = "HollowmereBlockout".
local B = require(game.ServerScriptService.Server.Config.SpatialBlockout)
local SB = require(game.ServerScriptService.Server.Util.SpatialBlockout)

local CAM_DIST, PITCH, FOCUS_UP, CELL = 14, math.rad(26), 4.6, 2
local root = workspace:FindFirstChild("Hollowmere Landscape Preview")
local blockout = root and root:FindFirstChild("Village Blockout r6")
assert(blockout, "no blockout placed")

local solidQ = RaycastParams.new()
solidQ.FilterType = Enum.RaycastFilterType.Include
solidQ.FilterDescendantsInstances = { blockout, workspace.Terrain }

local function clearance(p: Vector3): number
	local best = 8
	for i = 0, 15 do
		local a = i * math.pi / 8
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		for _, h in { 0.8, 2.6, 4.4 } do
			local hit = workspace:Raycast(p + Vector3.new(0, h, 0), dir * 8, solidQ)
			if hit and hit.Distance < best then
				best = hit.Distance
			end
		end
	end
	return best
end

local function camera(p: Vector3): { number }
	local out = {}
	local focus = p + Vector3.new(0, FOCUS_UP, 0)
	for i = 0, 7 do
		local a = i * math.pi / 4
		local back = Vector3.new(-math.cos(a) * math.cos(PITCH), math.sin(PITCH), -math.sin(a) * math.cos(PITCH))
		local hit = workspace:Spherecast(focus, 0.4, back * CAM_DIST, solidQ)
		table.insert(out, hit and hit.Distance or CAM_DIST)
	end
	return out
end

local function headroom(p: Vector3): number
	local hit = workspace:Raycast(p + Vector3.new(0, 0.5, 0), Vector3.new(0, 40, 0), solidQ)
	return hit and hit.Distance + 0.5 or 40
end

local function pct(t: { number }, q: number): number
	if #t == 0 then
		return 0
	end
	table.sort(t)
	return t[math.max(1, math.ceil(#t * q))]
end

-- free floor is reported twice: over every floor point, and over the floor that is not a stair (stairs are
-- circulation, like stair halls; STANDARDS.md judges rooms on the second figure)
type Stats = {
	points: number,
	free: number,
	stair: number,
	clear: { number },
	cam: { number },
	head: { number },
}
local function newStats(): Stats
	return { points = 0, free = 0, stair = 0, clear = {}, cam = {}, head = {} }
end
local function sample(st: Stats, p: Vector3, onStair: boolean?)
	local c = clearance(p)
	st.points += 1
	table.insert(st.clear, c)
	if onStair then
		st.stair += 1
	elseif c >= 1.9 then
		st.free += 1
	end
	if c >= 1.0 then
		for _, d in camera(p) do
			table.insert(st.cam, d)
		end
	end
	table.insert(st.head, headroom(p))
end
local function summary(name: string, st: Stats): string
	local low = 0
	for _, d in st.cam do
		if d < 6 then
			low += 1
		end
	end
	return string.format(
		"%-28s pts %4d free %3d%% (excl. stair %3d%%) | cam p10 %4.1f p50 %4.1f  <6 %3d%% | head p50 %4.1f",
		name,
		st.points,
		math.floor(100 * st.free / math.max(1, st.points)),
		math.floor(100 * st.free / math.max(1, st.points - st.stair)),
		pct(st.cam, 0.1),
		pct(st.cam, 0.5),
		math.floor(100 * low / math.max(1, #st.cam)),
		pct(st.head, 0.5)
	)
end

local lines = {}
for _, pr in B.probes do
	local st = newStats()
	if pr.box then
		local cf, size = SB.box(pr.box)
		for gx = -size.X / 2 + 1, size.X / 2 - 1, CELL do
			for gz = -size.Z / 2 + 1, size.Z / 2 - 1, CELL do
				local top = cf:PointToWorldSpace(Vector3.new(gx, size.Y / 2 - 0.5, gz))
				local hit = workspace:Raycast(top, Vector3.new(0, -(size.Y + 1.5), 0), solidQ)
				if hit and hit.Normal.Y > 0.7 then
					sample(st, hit.Position, (hit.Instance.Parent :: Instance).Name == "Parts:Stair")
				end
			end
			task.wait()
		end
	elseif pr.pts then
		for i = 1, #pr.pts - 1 do
			local a, b = pr.pts[i], pr.pts[i + 1]
			local n = math.max(1, math.floor((b - a).Magnitude / CELL))
			for k = 0, n do
				local q = a:Lerp(b, k / n)
				local hit = workspace:Raycast(Vector3.new(q.X, 200, q.Z), Vector3.new(0, -260, 0), solidQ)
				if hit then
					sample(st, hit.Position)
				end
			end
			task.wait()
		end
	end
	table.insert(lines, summary(pr.name, st))
end
return table.concat(lines, "\n")
