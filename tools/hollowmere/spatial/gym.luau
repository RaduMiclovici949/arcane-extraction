--!strict
-- A9 spatial test range (SPA-04 step 2). Run from a Server execute_luau during a Studio playtest; it builds
-- "A9 Spatial Gym" in the sky east of the map (x 1200, y 200; playtest only, never saved) and returns the
-- measured table. Plain opaque parts, so the live Popper camera collides with them as it must with buildings.
--
-- Spaces (all 60 studs long unless noted):
--   L<w>      open lanes (walls 18 high, open sky), w = 6 8 10 12 16 20 24
--   C<w>h<h>  roofed corridors, w = 8 12 16, ceiling h = 12 16
--   R<s>      square rooms with a 6 x 10 door, ceiling 13, furnished like a shop: wall shelves (depth 2),
--             a counter (depth 3, half the room long) and a 4 x 6 table; s = 12 16 20 24 28 32; R24h10 / R24h16
--   S<w>      a straight stair (riser 1, tread 1.6) between two 13-stud storeys, w = 4 6 8
-- Measured per space with the same camera model as probe_spaces.luau (CameraDistance 14, pitch 26 degrees,
-- spherecast 0.4) plus the avatar's clearance (body band) and the fraction of free floor.
local ORIGIN = Vector3.new(1200, 200, 0)
local CAM_DIST, PITCH, FOCUS_UP = 14, math.rad(26), 4.6

local old = workspace:FindFirstChild("A9 Spatial Gym")
if old then
	old:Destroy()
end
local gym = Instance.new("Model")
gym.Name = "A9 Spatial Gym"
gym.Parent = workspace

local function part(name: string, cf: CFrame, size: Vector3, color: Color3, parent: Instance?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CFrame = cf
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.Parent = parent or gym
	return p
end
local WALL, FLOOR, ROOF, FURN =
	Color3.fromRGB(205, 196, 178),
	Color3.fromRGB(120, 112, 98),
	Color3.fromRGB(150, 90, 70),
	Color3.fromRGB(110, 78, 52)

part("Base", CFrame.new(ORIGIN + Vector3.new(300, -1, 120)), Vector3.new(760, 2, 420), FLOOR)

type Space = { name: string, folder: Model, samples: { Vector3 } }
local spaces: { Space } = {}
local function space(name: string): Space
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = gym
	local s = { name = name, folder = m, samples = {} }
	table.insert(spaces, s)
	return s
end

-- open lanes and roofed corridors along +z
local x = 0
local function lane(name: string, w: number, ceiling: number?)
	local s = space(name)
	local c = ORIGIN + Vector3.new(x + w / 2, 0, 30)
	for side = -1, 1, 2 do
		part("Wall", CFrame.new(c + Vector3.new(side * (w / 2 + 1), 9, 0)), Vector3.new(2, 18, 60), WALL, s.folder)
	end
	if ceiling then
		part("Roof", CFrame.new(c + Vector3.new(0, ceiling + 1, 0)), Vector3.new(w + 4, 2, 60), ROOF, s.folder)
	end
	for z = -24, 24, 4 do
		for _, f in { -0.3, 0, 0.3 } do
			table.insert(s.samples, c + Vector3.new(f * w, 0, z))
		end
	end
	x += w + 8
end
for _, w in { 6, 8, 10, 12, 16, 20, 24 } do
	lane("L" .. w, w, nil)
end
for _, w in { 8, 12, 16 } do
	for _, h in { 12, 16 } do
		lane(string.format("C%dh%d", w, h), w, h)
	end
end

-- furnished rooms along +x at z = 120
x = 0
local function room(name: string, sz: number, ceiling: number)
	local s = space(name)
	local c = ORIGIN + Vector3.new(x + sz / 2, 0, 120)
	local t = 1.4
	local door = 6
	-- walls: back (-z), left, right full; front (+z) with the door in the middle
	part(
		"Back",
		CFrame.new(c + Vector3.new(0, ceiling / 2, -sz / 2 - t / 2)),
		Vector3.new(sz + 2 * t, ceiling, t),
		WALL,
		s.folder
	)
	for side = -1, 1, 2 do
		part(
			"Side",
			CFrame.new(c + Vector3.new(side * (sz / 2 + t / 2), ceiling / 2, 0)),
			Vector3.new(t, ceiling, sz),
			WALL,
			s.folder
		)
		local seg = (sz - door) / 2
		part(
			"Front",
			CFrame.new(c + Vector3.new(side * (door / 2 + seg / 2), ceiling / 2, sz / 2 + t / 2)),
			Vector3.new(seg, ceiling, t),
			WALL,
			s.folder
		)
	end
	part(
		"Lintel",
		CFrame.new(c + Vector3.new(0, (ceiling + 10) / 2, sz / 2 + t / 2)),
		Vector3.new(door, ceiling - 10, t),
		WALL,
		s.folder
	)
	part(
		"Ceiling",
		CFrame.new(c + Vector3.new(0, ceiling + 0.5, 0)),
		Vector3.new(sz + 2 * t, 1, sz + 2 * t),
		ROOF,
		s.folder
	)
	-- shop furniture: shelves on the back wall, a counter in front of them, a table near the door
	part("Shelves", CFrame.new(c + Vector3.new(0, 3.5, -sz / 2 + 1)), Vector3.new(sz - 4, 7, 2), FURN, s.folder)
	part(
		"Counter",
		CFrame.new(c + Vector3.new(-sz / 8, 1.75, -sz / 2 + 2 + 3.5)),
		Vector3.new(sz / 2, 3.5, 3),
		FURN,
		s.folder
	)
	part("Table", CFrame.new(c + Vector3.new(sz / 4, 1.5, sz / 6)), Vector3.new(4, 3, 6), FURN, s.folder)
	for gx = -sz / 2 + 1, sz / 2 - 1, 2 do
		for gz = -sz / 2 + 1, sz / 2 - 1, 2 do
			table.insert(s.samples, c + Vector3.new(gx, 0, gz))
		end
	end
	x += sz + 10
end
for _, sz in { 12, 16, 20, 24, 28, 32 } do
	room("R" .. sz, sz, 13)
end
room("R24h10", 24, 10)
room("R24h16", 24, 16)

-- stairs at z = 200: a 13-stud storey, straight flight along +z, landing above, opening over the flight
x = 0
local function stair(name: string, w: number)
	local s = space(name)
	local c = ORIGIN + Vector3.new(x + 14, 0, 200)
	local riser, tread, storey = 1, 1.6, 13
	local n = storey // riser
	for i = 1, n do
		part(
			"Step",
			CFrame.new(c + Vector3.new(0, i * riser - riser / 2, -n * tread / 2 + (i - 0.5) * tread)),
			Vector3.new(w, riser, tread),
			FURN,
			s.folder
		)
		part(
			"Under",
			CFrame.new(c + Vector3.new(0, (i * riser - riser) / 2, -n * tread / 2 + (i - 0.5) * tread)),
			Vector3.new(w, i * riser - riser + 0.01, tread),
			FURN,
			s.folder
		)
	end
	-- the upper floor with an opening over the whole flight, side walls 26 high, the hall below 28 x 40
	local run = n * tread
	part(
		"UpperBack",
		CFrame.new(c + Vector3.new(0, storey - 0.5, run / 2 + 6)),
		Vector3.new(28, 1, 12),
		FLOOR,
		s.folder
	)
	for side = -1, 1, 2 do
		part(
			"UpperSide",
			CFrame.new(c + Vector3.new(side * (w / 2 + (14 - w / 2) / 2), storey - 0.5, 0)),
			Vector3.new(14 - w / 2, 1, run),
			FLOOR,
			s.folder
		)
		part(
			"Wall",
			CFrame.new(c + Vector3.new(side * 15, storey, 0)),
			Vector3.new(2, storey * 2, run + 24),
			WALL,
			s.folder
		)
	end
	part("Roof", CFrame.new(c + Vector3.new(0, 2 * storey + 0.5, 0)), Vector3.new(32, 1, run + 24), ROOF, s.folder)
	for i = 1, n, 2 do
		table.insert(s.samples, c + Vector3.new(0, i * riser, -n * tread / 2 + (i - 0.5) * tread))
	end
	x += 40
end
for _, w in { 4, 6, 8 } do
	stair("S" .. w, w)
end

-- measure
local camQ = RaycastParams.new()
camQ.FilterType = Enum.RaycastFilterType.Include
camQ.FilterDescendantsInstances = { gym }
local function pct(t: { number }, q: number): number
	if #t == 0 then
		return 0
	end
	table.sort(t)
	return t[math.max(1, math.ceil(#t * q))]
end
local lines = {}
for _, s in spaces do
	local cams, clears, free = {}, {}, 0
	for _, p in s.samples do
		local best = 8
		for i = 0, 15 do
			local a = i * math.pi / 8
			for _, h in { 0.8, 2.6, 4.4 } do
				local hit =
					workspace:Raycast(p + Vector3.new(0, h, 0), Vector3.new(math.cos(a), 0, math.sin(a)) * 8, camQ)
				if hit and hit.Distance < best then
					best = hit.Distance
				end
			end
		end
		table.insert(clears, best)
		if best >= 1.9 then
			free += 1
		end
		if best >= 1.0 then -- only where the avatar can stand
			for i = 0, 7 do
				local a = i * math.pi / 4
				local back =
					Vector3.new(-math.cos(a) * math.cos(PITCH), math.sin(PITCH), -math.sin(a) * math.cos(PITCH))
				local hit = workspace:Spherecast(p + Vector3.new(0, FOCUS_UP, 0), 0.4, back * CAM_DIST, camQ)
				table.insert(cams, hit and hit.Distance or CAM_DIST)
			end
		end
	end
	local low = 0
	for _, d in cams do
		if d < 6 then
			low += 1
		end
	end
	table.insert(
		lines,
		string.format(
			"%-7s free %3d%% | cam p10 %4.1f p25 %4.1f p50 %4.1f  <6 %3d%%",
			s.name,
			math.floor(100 * free / math.max(1, #s.samples)),
			pct(cams, 0.1),
			pct(cams, 0.25),
			pct(cams, 0.5),
			math.floor(100 * low / math.max(1, #cams))
		)
	)
end
return table.concat(lines, "\n")
