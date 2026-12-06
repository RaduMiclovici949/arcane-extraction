--!strict
-- A9 spatial diagnosis probe (SPA-02/05). Run from a Server execute_luau during a Studio playtest of the
-- village core (Workspace LandscapePreview = "HollowmereVillage"); paste this file as the code.
--
-- For every walkable floor point (2-stud grid) inside each building's interior volume, and along sample
-- lines in the streets and the underground, it measures with the game's real numbers:
--   * clearance: the horizontal distance from the avatar's centre to the nearest solid or visible thing in
--     its body band (0.5 to 5 studs over the floor), 16 directions;
--   * camera: how far the default third-person camera (CameraDistance 14, pitch 26 degrees down, focus
--     1.5 over the root) gets before an opaque part or terrain stops it, as Popper does, 8 headings;
--   * headroom over the point.
-- The camera model is a spherecast of radius 0.4 (Popper's near-plane samples); it is spot-checked against
-- the live camera separately.
local VA = require(game.ServerScriptService.Server.Util.VillageAssembly)
local VC = require(game.ServerScriptService.Server.Config.VillageCore)

local CAM_DIST, PITCH, FOCUS_UP, CELL = 14, math.rad(26), 4.6, 2
local root = workspace:FindFirstChild("Hollowmere Landscape Preview")
local core = root and root:FindFirstChild("Village Core")
assert(core, "no village core placed")

-- v002 dresses every mesh CanQuery = false, so the live Popper sees no wall at all (the camera passes through
-- buildings). Measure the spaces as they must play: meshes queryable for this run, restored at the end.
local restore = {}
for _, d in core:GetDescendants() do
	if d:IsA("MeshPart") and not d.CanQuery then
		d.CanQuery = true
		table.insert(restore, d)
	end
end
local solids, visible = {}, {}
for _, d in core:GetDescendants() do
	if d:IsA("BasePart") then
		if d.CanCollide then
			table.insert(solids, d)
		end
		if d.Transparency < 0.25 then
			table.insert(visible, d)
		end
	end
end
table.insert(solids, workspace.Terrain)
table.insert(visible, workspace.Terrain)
local floorQ = RaycastParams.new()
floorQ.FilterType = Enum.RaycastFilterType.Include
floorQ.FilterDescendantsInstances = solids
local bodyQ = RaycastParams.new()
bodyQ.FilterType = Enum.RaycastFilterType.Include
bodyQ.FilterDescendantsInstances = { core, workspace.Terrain } -- walls, furniture (visual meshes) and colliders
local camQ = RaycastParams.new()
camQ.FilterType = Enum.RaycastFilterType.Include
camQ.FilterDescendantsInstances = visible

local function clearance(p: Vector3): number
	local best = 8
	for i = 0, 15 do
		local a = i * math.pi / 8
		local dir = Vector3.new(math.cos(a), 0, math.sin(a))
		for _, h in { 0.8, 2.6, 4.4 } do
			local hit = workspace:Raycast(p + Vector3.new(0, h, 0), dir * 8, bodyQ)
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
		local hit = workspace:Spherecast(focus, 0.4, back * CAM_DIST, camQ)
		table.insert(out, hit and hit.Distance or CAM_DIST)
	end
	return out
end

local function headroom(p: Vector3): number
	local hit = workspace:Raycast(p + Vector3.new(0, 0.5, 0), Vector3.new(0, 40, 0), camQ)
	return hit and hit.Distance + 0.5 or 40
end

local function pct(t: { number }, q: number): number
	if #t == 0 then
		return 0
	end
	table.sort(t)
	return t[math.max(1, math.ceil(#t * q))]
end

type Stats = { points: number, free: number, clear: { number }, cam: { number }, head: { number } }
local function newStats(): Stats
	return { points = 0, free = 0, clear = {}, cam = {}, head = {} }
end
local function sample(st: Stats, p: Vector3)
	local c = clearance(p)
	st.points += 1
	table.insert(st.clear, c)
	if c >= 1.9 then -- the avatar (3.4 wide with arms) stands here without touching anything
		st.free += 1
	end
	for _, d in camera(p) do
		table.insert(st.cam, d)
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
		"%-26s pts %4d free %3d%% | clear p50 %4.1f p90 %4.1f | cam p10 %4.1f p50 %4.1f  <6 %3d%% | head p50 %4.1f",
		name,
		st.points,
		math.floor(100 * st.free / math.max(1, st.points)),
		pct(st.clear, 0.5),
		pct(st.clear, 0.9),
		pct(st.cam, 0.1),
		pct(st.cam, 0.5),
		math.floor(100 * low / math.max(1, #st.cam)),
		pct(st.head, 0.5)
	)
end

local lines = {}
-- building interiors: every floor found under each grid point of the interior volume
for tid, t in VC.targets do
	if t.floorY == nil or #t.air == 0 then
		continue
	end
	local cf, size = VA.box(t.air[1])
	local floors: { [number]: Stats } = {}
	for gx = -size.X / 2 + 1, size.X / 2 - 1, CELL do
		for gz = -size.Z / 2 + 1, size.Z / 2 - 1, CELL do
			local top = cf:PointToWorldSpace(Vector3.new(gx, size.Y / 2, gz))
			local y = top.Y
			for _ = 1, 6 do
				local hit = workspace:Raycast(
					Vector3.new(top.X, y, top.Z),
					Vector3.new(0, -(y - (cf.Position.Y - size.Y / 2) + 4), 0),
					floorQ
				)
				if not hit then
					break
				end
				if hit.Normal.Y > 0.7 and hit.Instance ~= workspace.Terrain then
					local p = hit.Position
					local level = math.floor((p.Y - t.floorY) / 9 + 0.5) -- storeys are 9-13 studs apart
					floors[level] = floors[level] or newStats()
					sample(floors[level], p)
				end
				y = hit.Position.Y - 0.6
			end
			task.wait()
		end
	end
	for level, st in floors do
		if st.points >= 3 then
			table.insert(lines, summary(string.format("%s %s L%d", tid, t.label:sub(1, 14), level), st))
		end
	end
end
table.sort(lines)

-- streets, square, market place and the underground: polylines sampled every 2 studs at ground level
local routes = {
	{ "Square (upper)", { Vector3.new(48, 0, -200), Vector3.new(62, 0, -190), Vector3.new(54, 0, -182) } },
	{ "Market Street", { Vector3.new(68, 0, -206), Vector3.new(84, 0, -212), Vector3.new(97, 0, -214) } },
	{
		"Market Place",
		{ Vector3.new(104, 0, -200), Vector3.new(130, 0, -194), Vector3.new(150, 0, -200), Vector3.new(150, 0, -224) },
	},
	{ "Oven Passage", { Vector3.new(97.6, 0, -236), Vector3.new(97.6, 0, -252) } },
	{ "Back Lane", { Vector3.new(66, 0, -238), Vector3.new(96, 0, -256), Vector3.new(130, 0, -260) } },
}
for _, r in routes do
	local st = newStats()
	local pts = r[2]
	for i = 1, #pts - 1 do
		local a, b = pts[i], pts[i + 1]
		local n = math.max(1, math.floor((b - a).Magnitude / CELL))
		for k = 0, n do
			local q = a:Lerp(b, k / n)
			local hit = workspace:Raycast(Vector3.new(q.X, 200, q.Z), Vector3.new(0, -260, 0), floorQ)
			if hit then
				sample(st, hit.Position)
			end
		end
		task.wait()
	end
	table.insert(lines, summary(r[1], st))
end
-- the underground: the U01 / U02 air volumes, floor points under their centre lines
local under = VC.targets.UNDER
if under then
	local st1, st2 = newStats(), newStats()
	for _, b in under.air do
		local cf, size = VA.box(b)
		local long = if size.X >= size.Z then cf.RightVector * size.X else cf.LookVector * size.Z
		local n = math.max(1, math.floor(long.Magnitude / CELL))
		for k = 0, n do
			local q = cf.Position - long / 2 + long * (k / n)
			local hit =
				workspace:Raycast(q + Vector3.new(0, size.Y / 2 - 0.5, 0), Vector3.new(0, -size.Y - 2, 0), floorQ)
			if hit and hit.Normal.Y > 0.7 then
				sample(if hit.Position.Y > 20 then st1 else st2, hit.Position)
			end
		end
		task.wait()
	end
	table.insert(lines, summary("U01 cellar (centre lines)", st1))
	table.insert(lines, summary("U02 sewer (centre lines)", st2))
end
local doors = {}
for tid, t in VC.targets do
	for _, d in t.doors do
		if math.abs(d.normal.Y) < 0.5 then
			table.insert(doors, string.format("%s %.1fx%.1f", d.id, d.size.X, d.size.Y))
		end
	end
end
table.sort(doors)
for _, d in restore do
	d.CanQuery = false
end
return table.concat(lines, "\n") .. "\nDOORS (w x h): " .. table.concat(doors, ", ")
