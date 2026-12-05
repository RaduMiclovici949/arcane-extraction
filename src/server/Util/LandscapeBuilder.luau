--!strict
-- Hollowmere production H01 v2: builds the generated landscape (tools/hollowmere/hollow.py)
-- in Studio: Terrain (heights, surface materials, stone strata on exposed faces, water),
-- temporary vegetation, placeholder massing (buildings, bridges, landmarks) and
-- waterfall sheets. Everything except Terrain goes under the given parent.
--
-- Sample (row i, column j) sits at x = -extent + (j - 1) * cell, z = -extent + (i - 1) * cell.
-- A terrain column spans the 4-stud cell between four samples and uses their mean.

local Terrain = workspace.Terrain

local LandscapeBuilder = {}

export type Meta = {
	revision: string,
	extent: number,
	cell: number,
	size: number,
	alphabet: string,
	materials: { string },
	tints: { [string]: Color3 },
	waterColor: Color3,
	palette: { Color3 },
	sites: { { name: string, role: string, at: Vector3 } },
	falls: { { at: Vector3, dir: Vector3, top: number, bottom: number, width: number } },
	trees: string,
	blocks: string,
}

export type Surface = { material: { string }, water: { string } }

export type Field = {
	data: Meta,
	h: { { number } },
	w: { { number } },
	m: { { number } },
}

local Y_MIN = -40 -- bottom of the written block (multiple of 4)
local DRY = -1000
local BUDGET = 1 / 45 -- seconds of work between yields
-- Roblox's mesher draws a partly filled voxel's surface ~2 studs above its
-- occupancy height (measured H02 village core, 2026-12-06: +1.8..+2.2 at five
-- graded points). Writing the occupancy that much lower puts the rendered and
-- colliding ground on the data heights the buildings, floors and sockets use.
local SURFACE_RISE = 2

local function decoder(alphabet: string): { [number]: number }
	local map = {}
	for k = 1, #alphabet do
		map[string.byte(alphabet, k)] = k - 1
	end
	return map
end

function LandscapeBuilder.decode(meta: Meta, heights: { { string } }, surface: Surface): Field
	local map = decoder(meta.alphabet)
	local h: { { number } }, w: { { number } }, m: { { number } } = {}, {}, {}
	local rows: { string } = {}
	for _, part in heights do
		for _, row in part do
			table.insert(rows, row)
		end
	end
	for i = 1, meta.size do
		local hr = rows[i]
		local hrow = table.create(meta.size)
		for j = 1, meta.size do
			local p = 2 * j - 1
			hrow[j] = (map[string.byte(hr, p)] * 64 + map[string.byte(hr, p + 1)]) / 10 - 60
		end
		local mrow, wrow = table.create(meta.size), table.create(meta.size)
		local mr = surface.material[i]
		for p = 1, #mr, 2 do
			local v, run = map[string.byte(mr, p)] + 1, map[string.byte(mr, p + 1)] + 1
			for _ = 1, run do
				table.insert(mrow, v)
			end
		end
		local wr = surface.water[i]
		for p = 1, #wr, 3 do
			local raw = map[string.byte(wr, p)] * 64 + map[string.byte(wr, p + 1)]
			local v = if raw == 0 then DRY else raw / 10 - 60
			for _ = 1, map[string.byte(wr, p + 2)] + 1 do
				table.insert(wrow, v)
			end
		end
		h[i], w[i], m[i] = hrow, wrow, mrow
	end
	return { data = meta, h = h, w = w, m = m }
end

function LandscapeBuilder.heightAt(field: Field, x: number, z: number): number
	local d = field.data
	local fj = math.clamp((x + d.extent) / d.cell + 1, 1, d.size - 0.001)
	local fi = math.clamp((z + d.extent) / d.cell + 1, 1, d.size - 0.001)
	local i, j = math.floor(fi), math.floor(fj)
	local ti, tj = fi - i, fj - j
	local h = field.h
	local top = h[i][j] * (1 - tj) + h[i][j + 1] * tj
	local bottom = h[i + 1][j] * (1 - tj) + h[i + 1][j + 1] * tj
	return top * (1 - ti) + bottom * ti
end

local STONE = {
	Rock = true,
	Limestone = true,
	Slate = true,
	Basalt = true,
	Snow = true,
}

-- the stone shown on an exposed face at height y: warm rock courses with a pale
-- limestone band and a dark slate seam (VB04 ledges); basalt stays basalt; high ground is rock and slate
local function strata(top: string, y: number): Enum.Material
	if top == "Basalt" then
		return Enum.Material.Basalt
	end
	local band = math.floor((y + 1.5 * math.sin(y * 0.37)) / 4.5) % 4
	if y > 150 then
		return if band % 2 == 0 then Enum.Material.Rock else Enum.Material.Slate
	end
	return if band == 2 then Enum.Material.Limestone elseif band == 3 then Enum.Material.Slate else Enum.Material.Rock
end

function LandscapeBuilder.write(field: Field)
	local d = field.data
	local cell = d.cell
	assert(cell == 4, "LandscapeBuilder expects 4-stud samples")
	local cols = d.size - 1
	local step = 20
	local names: { string } = d.materials
	local enumMat: { Enum.Material } = {}
	for k, name in names do
		enumMat[k] = (Enum.Material :: any)[name]
	end
	Terrain:Clear()
	for name, color in d.tints do
		Terrain:SetMaterialColor((Enum.Material :: any)[name], color)
	end
	Terrain.WaterColor = d.waterColor
	Terrain.WaterTransparency = 0.6
	Terrain.WaterReflectance = 0.55
	Terrain.WaterWaveSize = 0.06
	Terrain.WaterWaveSpeed = 5
	local h, wmap, m = field.h, field.w, field.m
	local clock = os.clock()
	for ti = 0, cols - 1, step do
		for tj = 0, cols - 1, step do
			local ni, nj = math.min(step, cols - ti), math.min(step, cols - tj)
			local top = Y_MIN
			for i = ti + 1, ti + ni + 1 do
				for j = tj + 1, tj + nj + 1 do
					top = math.max(top, h[i][j], wmap[i][j])
				end
			end
			local layers = math.ceil((top + 4 - Y_MIN) / 4)
			local mats: { { { Enum.Material } } } = table.create(nj)
			local occ: { { { number } } } = table.create(nj)
			for x = 1, nj do
				local mx, ox = table.create(layers), table.create(layers)
				for y = 1, layers do
					mx[y], ox[y] = table.create(ni), table.create(ni)
				end
				mats[x], occ[x] = mx, ox
				local j = tj + x
				for z = 1, ni do
					local i = ti + z
					local a, b, c, e = h[i][j], h[i][j + 1], h[i + 1][j], h[i + 1][j + 1]
					local g = (a + b + c + e) / 4
					local relief = math.max(a, b, c, e) - math.min(a, b, c, e)
					local wl = math.max(wmap[i][j], wmap[i][j + 1], wmap[i + 1][j], wmap[i + 1][j + 1])
					local name = names[m[i][j]] or "Grass"
					local surface = enumMat[m[i][j]] or Enum.Material.Grass
					local exposed = relief > 5 or STONE[name] == true
					for y = 1, layers do
						local y0 = Y_MIN + (y - 1) * 4
						local solid = math.clamp((g - SURFACE_RISE - y0) / 4, 0, 1)
						if solid > 0 then
							local depth = g - y0
							-- soft ground keeps its surface material deep enough that voxel
							-- steps on slopes never show a brown soil course; exposed faces
							-- show stone strata
							if depth <= 4.5 or (not exposed and depth <= 16) then
								mx[y][z] = surface
							elseif exposed then
								mx[y][z] = strata(name, y0)
							else
								mx[y][z] = Enum.Material.Ground
							end
							ox[y][z] = solid
						elseif wl - SURFACE_RISE > y0 then
							mx[y][z] = Enum.Material.Water
							ox[y][z] = math.clamp((wl - SURFACE_RISE - y0) / 4, 0, 1)
						else
							mx[y][z] = Enum.Material.Air
							ox[y][z] = 0
						end
					end
				end
			end
			local x0 = -d.extent + tj * cell
			local z0 = -d.extent + ti * cell
			local region =
				Region3.new(Vector3.new(x0, Y_MIN, z0), Vector3.new(x0 + nj * cell, Y_MIN + layers * 4, z0 + ni * cell))
			Terrain:WriteVoxels(region, 4, mats, occ)
			if os.clock() - clock > BUDGET then
				task.wait()
				clock = os.clock()
			end
		end
	end
	-- the open sea runs on past the generated land to the horizon (a thin water sheet)
	local e, far, depth = d.extent, 3200, 8
	local seaTop = 2
	for _, slab in
		{
			{ Vector3.new(0, 0, e + far / 2), Vector3.new(2 * (e + far), depth, far) },
			{ Vector3.new(e + far / 2, 0, 300 + (e - 300) / 2), Vector3.new(far, depth, e - 300) },
			{ Vector3.new(-(e + far / 2), 0, 300 + (e - 300) / 2), Vector3.new(far, depth, e - 300) },
		}
	do
		Terrain:FillBlock(CFrame.new(slab[1] + Vector3.new(0, seaTop - depth / 2, 0)), slab[2], Enum.Material.Water)
	end
end

-- ------------------------------------------------------------------ placeholder parts
local function part(parent: Instance, shape: string, size: Vector3, cf: CFrame, color: Color3, solid: boolean): BasePart
	local p: BasePart
	if shape == "W" then
		p = Instance.new("WedgePart")
	else
		local q = Instance.new("Part")
		q.Shape = if shape == "C"
			then Enum.PartType.Cylinder
			elseif shape == "S" then Enum.PartType.Ball
			else Enum.PartType.Block
		p = q
	end
	p.Anchored = true
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.CanCollide = solid
	p.CanTouch = false
	if not solid then
		p.CanQuery = false
	end
	p.Parent = parent
	return p
end

local UP = CFrame.Angles(0, 0, math.pi / 2) -- Roblox cylinders run along X; this stands them up
local LEAF: { [number]: { Color3 } } = {
	[0] = { Color3.fromRGB(84, 120, 58), Color3.fromRGB(70, 108, 54), Color3.fromRGB(98, 132, 64) },
	[1] = { Color3.fromRGB(42, 74, 46), Color3.fromRGB(50, 84, 52) },
	[2] = { Color3.fromRGB(176, 142, 210) },
	[3] = { Color3.fromRGB(46, 76, 44), Color3.fromRGB(56, 84, 50) },
	[4] = { Color3.fromRGB(30, 52, 34) },
	[5] = { Color3.fromRGB(72, 108, 50), Color3.fromRGB(82, 118, 56) },
}
local BARK = Color3.fromRGB(92, 70, 50)

local function tree(parent: Instance, field: Field, x: number, z: number, s: number, k: number)
	local y = LandscapeBuilder.heightAt(field, x, z) - 0.6
	local rng = Random.new(math.floor(math.abs(x) * 7 + math.abs(z) * 13))
	local tones = LEAF[k] or LEAF[0]
	local leaf = tones[rng:NextInteger(1, #tones)]
	local yaw = rng:NextNumber(0, 2 * math.pi)
	local turn = CFrame.Angles(0, yaw, 0)
	if k == 1 or k == 4 then
		local th = 4 * s
		part(parent, "C", Vector3.new(th, 1.4 * s, 1.4 * s), CFrame.new(x, y + th / 2, z) * UP, BARK, true)
		local narrow = if k == 4 then 0.6 else 1
		local tiers = { { 5.4, 5.0 }, { 4.3, 4.6 }, { 3.1, 4.2 }, { 1.8, 3.6 } }
		for i, t in tiers do
			local r, hh = t[1] * s * narrow, t[2] * s
			part(
				parent,
				"C",
				Vector3.new(hh, 2 * r, 2 * r),
				CFrame.new(x, y + th + ((i - 1) * 4 + t[2] / 2) * s, z) * turn * UP,
				leaf:Lerp(Color3.new(1, 1, 1), 0.03 * (i - 1)),
				false
			)
		end
	elseif k == 5 then
		for _, b in { { -1.6, 0.4, 3.2 }, { 1.7, -0.3, 2.9 } } do
			local o = turn:VectorToWorldSpace(Vector3.new(b[1] * s, 0, b[2] * s))
			part(parent, "S", Vector3.one * 2 * b[3] * s, CFrame.new(x + o.X, y + 2.6 * s, z + o.Z), leaf, false)
		end
	else
		local th = 6.5 * s
		part(parent, "C", Vector3.new(th, 1.8 * s, 1.8 * s), CFrame.new(x, y + th / 2, z) * UP, BARK, true)
		for _, b in
			{
				{ 0, 4.5, 0, 6.0, 0 },
				{ 3.6, 3.0, 1.6, 4.5, -0.06 },
				{ -3.1, 3.4, -2.0, 4.8, 0.04 },
				{ 0.6, 7.6, -0.6, 4.0, 0.08 },
			}
		do
			local o = turn:VectorToWorldSpace(Vector3.new(b[1] * s, 0, b[3] * s))
			local tone = if b[5] >= 0
				then leaf:Lerp(Color3.new(1, 1, 0.8), b[5])
				else leaf:Lerp(Color3.new(0, 0, 0), -b[5])
			part(parent, "S", Vector3.one * 2 * b[4] * s, CFrame.new(x + o.X, y + th + b[2] * s, z + o.Z), tone, false)
		end
	end
end

-- skip(x, z): true where something else now stands (the H02 village core)
function LandscapeBuilder.trees(field: Field, parent: Instance, skip: ((number, number) -> boolean)?)
	local folder = Instance.new("Folder")
	folder.Name = "H01Vegetation"
	folder.Parent = parent
	local batch = Instance.new("Model")
	local count = 0
	for entry in string.gmatch(field.data.trees, "[^;]+") do
		local x, z, s, k = string.match(entry, "^(-?%d+),(-?%d+),([%d%.]+),(%d+)$")
		if x and z and s and k and not (skip and skip(tonumber(x) :: number, tonumber(z) :: number)) then
			tree(
				batch,
				field,
				tonumber(x) :: number,
				tonumber(z) :: number,
				tonumber(s) :: number,
				tonumber(k) :: number
			)
			count += 1
			if count % 150 == 0 then
				batch.Parent = folder
				batch = Instance.new("Model")
				task.wait()
			end
		end
	end
	batch.Parent = folder
	return count
end

function LandscapeBuilder.blocks(field: Field, parent: Instance, skip: ((number, number) -> boolean)?)
	local folder = Instance.new("Folder")
	folder.Name = "H01Massing"
	folder:SetAttribute("H01Massing", true) -- placeholder silhouettes; architecture is H02
	local palette = field.data.palette
	for entry in string.gmatch(field.data.blocks, "[^;]+") do
		local v = string.split(entry, ",")
		local n = table.create(10)
		for k = 2, 11 do
			n[k - 1] = tonumber(v[k]) :: number
		end
		if skip and skip(n[1], n[3]) then
			continue
		end
		local cf = CFrame.new(n[1], n[2], n[3]) * CFrame.Angles(0, n[7], 0) * CFrame.Angles(0, 0, n[9])
		part(folder, v[1], Vector3.new(n[4], n[5], n[6]), cf, palette[n[8] + 1], n[10] == 1)
	end
	folder.Parent = parent
end

function LandscapeBuilder.falls(field: Field, parent: Instance)
	-- placeholder cascades: a few stepped ribbons running down the fall line from the lip,
	-- narrowing and shifting sideways as they drop (VB04 broken ledges), with a foam skirt
	local folder = Instance.new("Folder")
	folder.Name = "H01Waterfalls"
	for k, f in field.data.falls do
		local flow = Vector3.new(f.dir.X, 0, f.dir.Z).Unit
		local side = flow:Cross(Vector3.yAxis)
		local drop = f.top - f.bottom
		local steps = math.clamp(math.floor(drop / 7), 1, 4)
		local run = drop * 0.45
		local lip = f.at + Vector3.new(0, f.top + 0.6, 0) - flow * 1.5
		for i = 1, steps do
			local a = (i - 1) / steps
			local b = i / steps
			local shift = side * (((k + i) % 3) - 1) * f.width * 0.08
			local p0 = lip + flow * (run * a) - Vector3.new(0, drop * a, 0) + shift
			local p1 = lip + flow * (run * b) - Vector3.new(0, drop * b + 0.6, 0) + shift
			local line = p1 - p0
			local up = -line.Unit
			local width = f.width * (0.78 - 0.1 * a)
			for layer = 0, 1 do
				local w = width * (1 - 0.22 * layer)
				local ribbon = part(
					folder,
					"B",
					Vector3.new(w, line.Magnitude + 1, 0.6),
					CFrame.fromMatrix((p0 + p1) / 2 + flow * (0.35 * layer), side, up),
					if layer == 0 then Color3.fromRGB(176, 214, 220) else Color3.fromRGB(232, 244, 246),
					false
				)
				ribbon.Material = Enum.Material.SmoothPlastic
				ribbon.Transparency = if layer == 0 then 0.25 else 0.45
				ribbon.CastShadow = false
			end
		end
		local base = f.at + flow * (run + 4) + Vector3.new(0, f.bottom + 0.4, 0)
		for n = 0, 2 do
			local foam = part(
				folder,
				"B",
				Vector3.new(f.width * (0.9 - 0.18 * n), 0.8, 6 + 3 * n),
				CFrame.lookAt(base + flow * (2.5 * n), base + flow * (2.5 * n + 1)),
				Color3.fromRGB(240, 248, 250),
				false
			)
			foam.Transparency = 0.35 + 0.15 * n
			foam.CastShadow = false
		end
	end
	folder.Parent = parent
end

return LandscapeBuilder
