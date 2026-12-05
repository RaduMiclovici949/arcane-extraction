--!strict
-- Hollowmere production H01: writes a generated landscape (heights, materials,
-- water surfaces) into Terrain from a data module made by
-- tools/hollowmere/terrain.py, plus temporary bridge decks where roads cross
-- water so the landscape can be walked before H02 architecture exists.
--
-- Sample (row i, column j) sits at x = -extent + j * cell, z = -extent + i * cell.
-- A terrain column spans the 4-stud cell between four samples and uses their mean.

local Terrain = workspace.Terrain

local LandscapeBuilder = {}

export type Landscape = {
	revision: string,
	extent: number,
	cell: number,
	size: number,
	alphabet: string,
	materials: { string },
	tints: { [string]: Color3 },
	waterColor: Color3,
	bridges: { { road: string, a: Vector3, b: Vector3, width: number } },
	sites: { { name: string, role: string, at: Vector3 } },
	trees: string,
	falls: { at: Vector3, dir: Vector3, top: number, bottom: number, width: number },
	landmarks: { { kind: string, at: Vector3 } },
	heights: { string },
	material: { string },
	water: { string },
}

export type Field = {
	data: Landscape,
	h: { { number } },
	w: { { number } },
	m: { { number } },
}

local Y_MIN = -24 -- bottom of the written block (multiple of 4)
local DRY = -1000

local function decoder(alphabet: string): { [number]: number }
	local map: { [number]: number } = {}
	for k = 1, #alphabet do
		map[string.byte(alphabet, k)] = k - 1
	end
	return map
end

-- Decode the data module once into numeric grids.
function LandscapeBuilder.decode(data: Landscape): Field
	local map = decoder(data.alphabet)
	local h: { { number } }, w: { { number } }, m: { { number } } = {}, {}, {}
	for i = 1, data.size do
		local hr, wr, mr = data.heights[i], data.water[i], data.material[i]
		local hrow, wrow, mrow = table.create(data.size), table.create(data.size), table.create(data.size)
		for j = 1, data.size do
			local p = 2 * j - 1
			local hv = map[string.byte(hr, p)] * 64 + map[string.byte(hr, p + 1)]
			local wv = map[string.byte(wr, p)] * 64 + map[string.byte(wr, p + 1)]
			hrow[j] = hv / 16 - 40
			wrow[j] = if wv == 0 then DRY else wv / 16 - 40
			mrow[j] = map[string.byte(mr, j)] + 1
		end
		h[i], w[i], m[i] = hrow, wrow, mrow
	end
	return { data = data, h = h, w = w, m = m }
end

-- Ground height at a world position (bilinear between samples).
function LandscapeBuilder.heightAt(field: Field, x: number, z: number): number
	local d = field.data
	local fx = math.clamp((x + d.extent) / d.cell, 0, d.size - 1.001)
	local fz = math.clamp((z + d.extent) / d.cell, 0, d.size - 1.001)
	local j, i = math.floor(fx), math.floor(fz)
	local tx, tz = fx - j, fz - i
	local h = field.h
	local a = h[i + 1][j + 1] * (1 - tx) + h[i + 1][j + 2] * tx
	local b = h[i + 2][j + 1] * (1 - tx) + h[i + 2][j + 2] * tx
	return a * (1 - tz) + b * tz
end

-- Highest water surface around a world position (DRY if none).
function LandscapeBuilder.waterAt(field: Field, x: number, z: number): number
	local d = field.data
	local j = math.clamp(math.round((x + d.extent) / d.cell), 0, d.size - 1)
	local i = math.clamp(math.round((z + d.extent) / d.cell), 0, d.size - 1)
	local best = DRY
	for di = -2, 2 do
		local row = field.w[math.clamp(i + di, 0, d.size - 1) + 1]
		for dj = -2, 2 do
			best = math.max(best, row[math.clamp(j + dj, 0, d.size - 1) + 1])
		end
	end
	return best
end

-- Write the whole landscape. Yields between tiles (call from a spawned thread).
function LandscapeBuilder.write(field: Field, tile: number?)
	local d = field.data
	local cell = d.cell
	assert(cell == 4, "LandscapeBuilder expects 4-stud samples")
	local cols = d.size - 1
	local step = tile or 40
	local enumMat: { Enum.Material } = {}
	for k, name in d.materials do
		enumMat[k] = (Enum.Material :: any)[name]
	end
	local maxH = Y_MIN
	for i = 1, d.size do
		for j = 1, d.size do
			maxH = math.max(maxH, field.h[i][j], field.w[i][j])
		end
	end
	local layers = math.ceil((maxH + 8 - Y_MIN) / 4)
	Terrain:Clear()
	for name, color in d.tints do
		Terrain:SetMaterialColor((Enum.Material :: any)[name], color)
	end
	Terrain.WaterColor = d.waterColor
	Terrain.WaterTransparency = 0.55
	Terrain.WaterReflectance = 0.6
	Terrain.WaterWaveSize = 0.08
	Terrain.WaterWaveSpeed = 6
	for ti = 0, cols - 1, step do
		for tj = 0, cols - 1, step do
			local ni, nj = math.min(step, cols - ti), math.min(step, cols - tj)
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
					local h = field.h
					local g = (h[i][j] + h[i][j + 1] + h[i + 1][j] + h[i + 1][j + 1]) / 4
					local wl = math.max(field.w[i][j], field.w[i][j + 1], field.w[i + 1][j], field.w[i + 1][j + 1])
					local top = enumMat[field.m[i][j]] or Enum.Material.Grass
					for y = 1, layers do
						local y0 = Y_MIN + (y - 1) * 4
						local solid = math.clamp((g - y0) / 4, 0, 1)
						if solid > 0 then
							mx[y][z] = if g - y0 > 8 and top ~= Enum.Material.Rock then Enum.Material.Ground else top
							ox[y][z] = solid
						elseif wl > y0 then
							mx[y][z] = Enum.Material.Water
							ox[y][z] = math.clamp((wl - y0) / 4, 0, 1)
						else
							mx[y][z] = Enum.Material.Air
							ox[y][z] = 0
						end
					end
				end
			end
			-- voxel arrays are [x][y][z]; mats[x][y][z] built above
			local x0 = -d.extent + tj * cell
			local z0 = -d.extent + ti * cell
			local region =
				Region3.new(Vector3.new(x0, Y_MIN, z0), Vector3.new(x0 + nj * cell, Y_MIN + layers * 4, z0 + ni * cell))
			Terrain:WriteVoxels(region, 4, mats, occ)
			task.wait()
		end
	end
end

-- Temporary walkable decks over water crossings (replaced by H02 bridges).
function LandscapeBuilder.bridges(field: Field, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "H01TemporaryBridges"
	for _, b in field.data.bridges do
		local ha = LandscapeBuilder.heightAt(field, b.a.X, b.a.Z)
		local hb = LandscapeBuilder.heightAt(field, b.b.X, b.b.Z)
		-- never below the water it crosses (river mouth decks sit on low sand)
		local wa = LandscapeBuilder.waterAt(field, (b.a.X + b.b.X) / 2, (b.a.Z + b.b.Z) / 2)
		local a = Vector3.new(b.a.X, math.max(ha, wa + 1.5) + 0.4, b.a.Z)
		local c = Vector3.new(b.b.X, math.max(hb, wa + 1.5) + 0.4, b.b.Z)
		local dir = (c - a).Unit
		local length = (c - a).Magnitude + 6
		local cf = CFrame.lookAt((a + c) / 2, (a + c) / 2 + dir)
		local deck = Instance.new("Part")
		deck.Name = b.road .. " crossing"
		deck.Anchored = true
		deck.Size = Vector3.new(b.width, 1.2, length)
		deck.CFrame = cf
		deck.Material = Enum.Material.WoodPlanks
		deck.Color = Color3.fromRGB(122, 92, 62)
		deck.Parent = folder
		for _, side in { -1, 1 } do
			local rail = Instance.new("Part")
			rail.Name = "Rail"
			rail.Anchored = true
			rail.Size = Vector3.new(0.6, 2.4, length)
			rail.CFrame = cf * CFrame.new(side * (b.width / 2 - 0.3), 1.8, 0)
			rail.Material = Enum.Material.Wood
			rail.Color = Color3.fromRGB(96, 70, 46)
			rail.Parent = folder
		end
	end
	folder.Parent = parent
	return folder
end

-- Blockout trees for H01 composition (kind 0 broadleaf, 1 conifer, 2 blossom).
-- Trunks collide; canopies never block movement, spells or the camera.
local LEAF = { Color3.fromRGB(84, 116, 62), Color3.fromRGB(50, 80, 52), Color3.fromRGB(170, 140, 200) }
local BARK = Color3.fromRGB(104, 78, 54)

local function piece(parent: Instance, shape: Enum.PartType, size: Vector3, cf: CFrame, color: Color3, solid: boolean)
	local p = Instance.new("Part")
	p.Anchored = true
	p.Shape = shape
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = if solid then Enum.Material.Wood else Enum.Material.SmoothPlastic
	p.CanCollide = solid
	p.CanQuery = solid
	p.CanTouch = false
	p.CastShadow = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
end

function LandscapeBuilder.trees(field: Field, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "H01BlockoutTrees"
	folder.Parent = parent
	local rng = Random.new(77)
	local batch = Instance.new("Folder")
	local count = 0
	for entry in string.gmatch(field.data.trees, "[^;]+") do
		local xs, zs, ss, ks = string.match(entry, "([^,]+),([^,]+),([^,]+),([^,]+)")
		local x, z, s, kind =
			tonumber(xs) :: number, tonumber(zs) :: number, tonumber(ss) :: number, tonumber(ks) :: number
		local y = LandscapeBuilder.heightAt(field, x, z) - 0.5
		local yaw = CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
		local tree = Instance.new("Model")
		tree.Name = if kind == 1 then "Conifer" elseif kind == 2 then "Blossom" else "Broadleaf"
		if kind == 1 then
			local trunkH = 6 * s
			piece(
				tree,
				Enum.PartType.Cylinder,
				Vector3.new(trunkH, 1.3 * s, 1.3 * s),
				CFrame.new(x, y + trunkH / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
				BARK,
				true
			)
			for t = 0, 2 do
				local r = (8.5 - t * 2.4) * s
				local hy = y + trunkH * 0.6 + t * 4.2 * s
				piece(
					tree,
					Enum.PartType.Cylinder,
					Vector3.new(4.6 * s, r, r),
					CFrame.new(x, hy, z) * CFrame.Angles(0, 0, math.pi / 2),
					LEAF[2],
					false
				)
			end
		else
			local trunkH = 7 * s
			piece(
				tree,
				Enum.PartType.Cylinder,
				Vector3.new(trunkH, 1.6 * s, 1.6 * s),
				CFrame.new(x, y + trunkH / 2, z) * CFrame.Angles(0, 0, math.pi / 2),
				BARK,
				true
			)
			local color = LEAF[if kind == 2 then 3 else 1]
			local c = CFrame.new(x, y + trunkH + 4 * s, z) * yaw
			piece(tree, Enum.PartType.Ball, Vector3.one * 11 * s, c, color, false)
			piece(
				tree,
				Enum.PartType.Ball,
				Vector3.one * 7.5 * s,
				c * CFrame.new(3.6 * s, 1.2 * s, 1.5 * s),
				color,
				false
			)
			piece(
				tree,
				Enum.PartType.Ball,
				Vector3.one * 6.5 * s,
				c * CFrame.new(-3.2 * s, 0.4 * s, -1.8 * s),
				color,
				false
			)
		end
		tree.Parent = batch
		count += 1
		if count % 150 == 0 then
			for _, m in batch:GetChildren() do
				m.Parent = folder
			end
			task.wait()
		end
	end
	for _, m in batch:GetChildren() do
		m.Parent = folder
	end
	return count
end

-- Macro landmarks for H01 sightline review: the waterfall and the Old Oak are
-- landscape; the rest are plain massing volumes (attribute H01Massing) that
-- stand in for H02 architecture so the founder can judge silhouettes.
local MASS = Color3.fromRGB(200, 190, 170)
local MASS_ROOF = Color3.fromRGB(120, 96, 86)

local function block(parent: Instance, name: string, size: Vector3, cf: CFrame, color: Color3, shape: Enum.PartType?)
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.Shape = shape or Enum.PartType.Block
	p.Size = size
	p.CFrame = cf
	p.Color = color
	p.Material = Enum.Material.SmoothPlastic
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

function LandscapeBuilder.landmarks(field: Field, parent: Instance)
	local folder = Instance.new("Folder")
	folder.Name = "H01Landmarks"
	local f = field.data.falls
	local flow = Vector3.new(f.dir.Unit.X * 0.35, 0, 1).Unit -- face the village (south)
	local fallH = f.top - f.bottom
	local sheet = block(
		folder,
		"Waterfall",
		Vector3.new(f.width, fallH + 4, 1.5),
		CFrame.lookAt(
			f.at + Vector3.new(0, f.bottom + fallH / 2, 0),
			f.at + Vector3.new(0, f.bottom + fallH / 2, 0) + flow
		),
		Color3.fromRGB(176, 222, 230)
	)
	sheet.Material = Enum.Material.Glass
	sheet.Transparency = 0.3
	sheet.CanCollide, sheet.CanQuery, sheet.CanTouch = false, false, false
	local foam = block(
		folder,
		"FallsFoam",
		Vector3.new(f.width + 8, 2, 10),
		CFrame.new(f.at + flow * 6 + Vector3.new(0, f.bottom + 0.6, 0)) * CFrame.lookAt(Vector3.zero, flow).Rotation,
		Color3.fromRGB(236, 244, 246)
	)
	foam.Transparency = 0.35
	foam.CanCollide, foam.CanQuery, foam.CanTouch = false, false, false
	for _, mark in field.data.landmarks do
		local x, z = mark.at.X, mark.at.Z
		local y = LandscapeBuilder.heightAt(field, x, z) - 0.5
		local m = Instance.new("Model")
		m.Name = mark.kind
		if mark.kind == "OldOak" then
			local bark = Color3.fromRGB(92, 70, 50)
			block(
				m,
				"Trunk",
				Vector3.new(30, 10, 10),
				CFrame.new(x, y + 15, z) * CFrame.Angles(0, 0, math.pi / 2),
				bark,
				Enum.PartType.Cylinder
			)
			block(
				m,
				"Limb",
				Vector3.new(22, 4.5, 4.5),
				CFrame.new(x + 7, y + 30, z) * CFrame.Angles(0, 0, math.rad(50)),
				bark,
				Enum.PartType.Cylinder
			)
			block(
				m,
				"Limb",
				Vector3.new(20, 4, 4),
				CFrame.new(x - 6, y + 31, z + 3) * CFrame.Angles(0, math.rad(30), math.rad(-55)),
				bark,
				Enum.PartType.Cylinder
			)
			local leaf, lilac = Color3.fromRGB(74, 108, 60), Color3.fromRGB(176, 146, 210)
			local canopy: { { at: Vector3, size: number, color: Color3 } } = {
				{ at = Vector3.new(0, 44, 0), size = 34, color = leaf },
				{ at = Vector3.new(15, 40, 6), size = 26, color = leaf },
				{ at = Vector3.new(-14, 41, -5), size = 27, color = leaf },
				{ at = Vector3.new(4, 40, -15), size = 24, color = leaf },
				{ at = Vector3.new(-4, 42, 15), size = 24, color = lilac },
			}
			for _, c in canopy do
				local ball = block(
					m,
					"Canopy",
					Vector3.one * c.size,
					CFrame.new(Vector3.new(x, y, z) + c.at),
					c.color,
					Enum.PartType.Ball
				)
				ball.CanCollide, ball.CanQuery = false, false
			end
		else
			m:SetAttribute("H01Massing", true)
			if mark.kind == "ChapelTower" then
				block(m, "Tower", Vector3.new(10, 40, 10), CFrame.new(x, y + 20, z), MASS)
				block(m, "Spire", Vector3.new(7, 12, 7), CFrame.new(x, y + 46, z), MASS_ROOF)
				block(m, "Nave", Vector3.new(16, 16, 30), CFrame.new(x + 2, y + 8, z + 20), MASS)
			elseif mark.kind == "Windmill" then
				block(
					m,
					"Tower",
					Vector3.new(26, 13, 13),
					CFrame.new(x, y + 13, z) * CFrame.Angles(0, 0, math.pi / 2),
					MASS,
					Enum.PartType.Cylinder
				)
				block(m, "Cap", Vector3.new(10, 8, 12), CFrame.new(x, y + 29, z), MASS_ROOF)
				for _, r in { 45, -45 } do
					local sail = block(
						m,
						"Sail",
						Vector3.new(1, 40, 5),
						CFrame.new(x, y + 28, z - 7.5) * CFrame.Angles(0, 0, math.rad(r)),
						Color3.fromRGB(226, 216, 196)
					)
					sail.CanCollide = false
				end
			elseif mark.kind == "ManorKeep" then
				block(m, "Hall", Vector3.new(36, 20, 24), CFrame.new(x, y + 10, z), MASS)
				block(m, "Keep", Vector3.new(12, 42, 12), CFrame.new(x - 14, y + 21, z - 8), MASS)
				block(m, "Roof", Vector3.new(38, 6, 26), CFrame.new(x, y + 23, z), MASS_ROOF)
			elseif mark.kind == "Watchtower" then
				block(m, "Tower", Vector3.new(8, 28, 8), CFrame.new(x, y + 14, z), MASS)
				block(m, "Platform", Vector3.new(13, 2, 13), CFrame.new(x, y + 29, z), MASS_ROOF)
			end
		end
		m.Parent = folder
	end
	folder.Parent = parent
	return folder
end

return LandscapeBuilder
