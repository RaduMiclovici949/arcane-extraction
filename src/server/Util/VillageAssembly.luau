--!strict
-- Hollowmere village core (H02, founder decisions A7/A8) in any place, from the
-- uploaded models and the generated data in Config/VillageCore
-- (tools/hollowmere/h02/village/studio_config.py). Nothing here depends on an
-- open Studio session or local files.
-- * place: loads both village-core models, scales glTF metres to studs and puts
--   them in world studs on their shared anchor cubes (the importer recentres
--   and turns a model; two anchors recover any rotation, offset and scale).
-- * the meshes never collide: invisible gameplay colliders (walls with real
--   door and window openings, floors, stairs, roof slabs, furniture), glass
--   panes, lights, fx anchors and door leaves come from the data.
-- * carve: the building interiors, the basements, the U01 cellar and the U02
--   sewer are cut out of the terrain as air volumes.
-- * gameplay sockets are Attachments with their attributes; validate() checks
--   every one stands in air on something walkable.
local CollectionService = game:GetService("CollectionService")
local InsertService = game:GetService("InsertService")
local VillageCore = require(script.Parent.Parent.Config.VillageCore)

type Box = VillageCore.Box
type Target = VillageCore.Target

local VillageAssembly = {}

local GLASS = Color3.fromRGB(176, 204, 214)
local DOOR_OPEN_DEGREES = 95

-- packed box { x, y, z, Xx, Xy, Xz, Yx, Yy, Yz, sx, sy, sz } -> frame + size
function VillageAssembly.box(b: Box): (CFrame, Vector3)
	local X = Vector3.new(b[4], b[5], b[6])
	local Y = Vector3.new(b[7], b[8], b[9])
	return CFrame.fromMatrix(Vector3.new(b[1], b[2], b[3]), X, Y, X:Cross(Y)), Vector3.new(b[10], b[11], b[12])
end

local function block(parent: Instance, name: string, cf: CFrame, size: Vector3): Part
	local q = Instance.new("Part")
	q.Name = name
	q.Anchored = true
	q.Size = Vector3.new(math.max(size.X, 0.05), math.max(size.Y, 0.05), math.max(size.Z, 0.05))
	q.CFrame = cf
	q.TopSurface = Enum.SurfaceType.Smooth
	q.BottomSurface = Enum.SurfaceType.Smooth
	q.CanTouch = false
	q.CastShadow = false
	q.Parent = parent
	return q
end

local function anchorsOf(m: Instance): (BasePart?, BasePart?)
	local a: BasePart?, b: BasePart? = nil, nil
	for _, d in m:GetDescendants() do
		if d:IsA("BasePart") then
			local base = string.match(d.Name, "^(ANCHOR_[AB])")
			if base == "ANCHOR_A" then
				a = d
			elseif base == "ANCHOR_B" then
				b = d
			end
		end
	end
	return a, b
end

-- one loaded file in world studs: scale from the anchor spacing, then the
-- frame on anchor A looking at anchor B onto its world twin
local function placeFile(m: Model)
	local a, b = anchorsOf(m)
	assert(a and b, "village core file without anchors")
	local worldA, worldB = VillageCore.anchorA, VillageCore.anchorB
	m:ScaleTo(m:GetScale() * (worldB - worldA).Magnitude / (b.Position - a.Position).Magnitude)
	local fromA, fromB = a.Position, b.Position
	local fromFrame = CFrame.lookAt(fromA, fromB, Vector3.yAxis)
	local toFrame = CFrame.lookAt(worldA, worldB, Vector3.yAxis)
	m:PivotTo(toFrame * fromFrame:Inverse() * m:GetPivot())
	a:Destroy()
	b:Destroy()
end

-- the door leaves: KIT door units are their own MeshParts (one per material),
-- found next to each door record; they swing about the left jamb into the room
local function hangDoors(meshes: { MeshPart }, target: Target, folder: Instance, open: boolean)
	for _, d in target.doors do
		local leaf = Instance.new("Model")
		leaf.Name = d.id
		for _, p in meshes do
			if p.Parent ~= folder and string.find(p.Name, "Door_", 1, true) and (p.Position - d.at).Magnitude < 2.5 then
				p.Parent = leaf
			end
		end
		local out = d.normal.Unit
		if math.abs(out.Y) > 0.9 then -- a hatch or grate in the ground: its cover holds until opened
			local cover = block(leaf, "DoorCollider", CFrame.new(d.at), d.size)
			cover.Transparency = 1
			cover.CanCollide = not open
			leaf.PrimaryPart = cover
			leaf:SetAttribute("Lock", d.lock)
			leaf:SetAttribute("Hatch", true)
			CollectionService:AddTag(leaf, "VillageDoor")
			leaf.Parent = folder
			continue
		end
		local right = Vector3.new(0, 1, 0):Cross(out).Unit -- along the wall, seen from outside
		local hinge = d.at - right * (d.size.X / 2)
		local stop = block(leaf, "DoorCollider", CFrame.fromMatrix(d.at, right, Vector3.yAxis), d.size)
		stop.Transparency = 1
		leaf.PrimaryPart = stop
		leaf:SetAttribute("Lock", d.lock)
		leaf:SetAttribute("Hinge", hinge)
		CollectionService:AddTag(leaf, "VillageDoor")
		leaf.Parent = folder
		if open then -- review: every door stands open so the routes can be walked
			local pivot = CFrame.new(hinge)
			leaf:PivotTo(pivot * CFrame.Angles(0, math.rad(DOOR_OPEN_DEGREES), 0) * pivot:Inverse() * leaf:GetPivot())
			stop.CanCollide = false
		end
	end
end

local function dress(root: Model, meshes: { MeshPart }, openDoors: boolean)
	for _, p in meshes do
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = true
		if string.find(p.Name, "_Glass", 1, true) then -- panes and the sewer's channel water import opaque
			p.Material = Enum.Material.Glass
			p.Transparency = 0.5
			p.CastShadow = false
		end
	end
	for tid, t in VillageCore.targets do
		local folder = Instance.new("Model")
		folder.Name = `{tid} {t.label}`
		folder:SetAttribute("Target", tid)
		if t.floorY then
			folder:SetAttribute("FloorY", t.floorY)
		end
		folder.Parent = root
		local solid = Instance.new("Folder")
		solid.Name = "Colliders"
		solid.Parent = folder
		for k, c in t.colliders do
			local cf, size = VillageAssembly.box(c)
			local q = block(solid, `Collider{k}`, cf, size)
			q.Transparency = 1
		end
		for k, g in t.glass do
			local cf, size = VillageAssembly.box(g)
			local q = block(folder, `Glass{k}`, cf, size)
			q.Material = Enum.Material.Glass
			q.Color = GLASS
			q.Transparency = 0.6
		end
		for _, l in t.lights do
			local q = block(folder, `Light_{l.name}`, CFrame.new(l.at), Vector3.one * 0.4)
			q.Transparency = 1
			q.CanCollide = false
			q.CanQuery = false
			local light = Instance.new("PointLight")
			light.Color = l.color
			light.Brightness = l.brightness
			light.Range = l.range
			light.Shadows = true
			light.Parent = q
		end
		if #t.fx > 0 then
			local anchor = block(folder, "FxAnchors", CFrame.identity, Vector3.one * 0.2)
			anchor.Transparency = 1
			anchor.CanCollide = false
			anchor.CanQuery = false
			for _, x in t.fx do
				local a = Instance.new("Attachment")
				a.Name = `FX_{x.name}`
				local up = if math.abs(x.normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
				a.WorldCFrame = CFrame.lookAt(x.at, x.at + x.normal, up)
				a:SetAttribute("FxKind", x.kind)
				a.Parent = anchor
			end
		end
		if #t.sockets > 0 then
			local anchor = block(folder, "Sockets", CFrame.identity, Vector3.one * 0.2)
			anchor.Transparency = 1
			anchor.CanCollide = false
			anchor.CanQuery = false
			for _, s in t.sockets do
				local a = Instance.new("Attachment")
				a.Name = s.id
				local n = if s.normal.Magnitude > 0.5 then s.normal.Unit else Vector3.zAxis
				local up = if math.abs(n.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
				a.WorldCFrame = CFrame.lookAt(s.at, s.at + n, up)
				a:SetAttribute("SocketKind", s.kind)
				for k, v in s.attrs do
					a:SetAttribute(k, v)
				end
				a.Parent = anchor
			end
			CollectionService:AddTag(anchor, "VillageSockets")
		end
		hangDoors(meshes, t, folder, openDoors)
		for k, l in t.ladders do -- climbable runs: an invisible truss against each ladder
			local along = l.head - l.foot
			local truss = Instance.new("TrussPart")
			truss.Name = `Ladder{k}`
			truss.Anchored = true
			truss.Size = Vector3.new(2, math.max(2, along.Magnitude), 2)
			local up = along.Unit
			local side = if math.abs(up.Y) > 0.99 then Vector3.xAxis else up:Cross(Vector3.yAxis).Unit
			truss.CFrame = CFrame.fromMatrix((l.foot + l.head) / 2, side, up)
			truss.Transparency = 1
			truss.CanTouch = false
			truss.CastShadow = false
			truss.Parent = folder
		end
	end
end

-- the village core as Workspace.<parent>."Village Core": nil when an asset
-- can't load (InsertService needs it to belong to the place's creator)
function VillageAssembly.place(parent: Instance, openDoors: boolean): Model?
	local root = Instance.new("Model")
	root.Name = "Village Core"
	root:SetAttribute("Version", VillageCore.version)
	root:SetAttribute("Revision", VillageCore.revision)
	local meshes: { MeshPart } = {}
	for _, id in VillageCore.assetIds do
		local ok, loaded = pcall(InsertService.LoadAsset, InsertService, id)
		if not ok then
			warn(`[VillageAssembly] asset {id} did not load ({loaded})`)
			root:Destroy()
			return nil
		end
		local file = loaded:FindFirstChildWhichIsA("Model") or loaded
		local m = Instance.new("Model")
		m.Name = `Asset{id}`
		for _, c in file:GetChildren() do
			c.Parent = m
		end
		loaded:Destroy()
		m.Parent = root
		placeFile(m)
		for _, d in m:GetDescendants() do
			if d:IsA("MeshPart") then
				table.insert(meshes, d)
			end
		end
	end
	dress(root, meshes, openDoors)
	root.Parent = parent
	return root
end

-- the graded village-core heights and street paint over the decoded H01 field
-- (before LandscapeBuilder.write); returns the samples changed
function VillageAssembly.grade(field: any, layer: any): number
	local d = field.data
	local alphabet: { [number]: number } = {}
	for k = 1, #d.alphabet do
		alphabet[string.byte(d.alphabet, k)] = k - 1
	end
	local i0 = (layer.z0 + d.extent) // d.cell + 1
	local j0 = (layer.x0 + d.extent) // d.cell + 1
	local n = 0
	for r = 1, layer.rows do
		local hr, mr = layer.heights[r], layer.materials[r]
		local i = i0 + r - 1
		for c = 1, layer.cols do
			local j = j0 + c - 1
			local p = 2 * c - 1
			local h = (alphabet[string.byte(hr, p)] * 64 + alphabet[string.byte(hr, p + 1)]) / 10 - 60
			if math.abs(field.h[i][j] - h) > 0.05 then
				n += 1
			end
			field.h[i][j] = h
			local mat = alphabet[string.byte(mr, c)]
			if mat > 0 and i <= #field.m and j <= #field.m[i] then
				field.m[i][j] = mat
			end
		end
	end
	return n
end

-- building interiors, basements, the cellar and the sewer as air in the terrain
-- The voxel mesher draws a carved face 0.7..3.8 studs inside the FillBlock
-- boundary, depending on how the face meets the 4-stud grid (measured in the
-- U01 work room and the U02 sewer, 2026-12-06), so each volume grows past the
-- masonry that hides the cut: { side, down, up } in studs.
local GROW_INTERIOR = { 0.5, 3, 0 } -- a building's rooms: through the floor, never a gap round the walls at grade
local GROW_UNDER = { 4, 3, 1 } -- cellars, tunnels, shafts: behind their walls; the crown keeps the cover above it
local GROW_THROUGH = { 0.5, 0, 0 } -- where a shaft passes the top SURFACE_COVER studs of ground: the hatch only
local SURFACE_COVER = 6

local function grown(cf: CFrame, size: Vector3, g: { number }): (CFrame, Vector3)
	local side, down, up = g[1], g[2], g[3]
	return cf * CFrame.new(0, (up - down) / 2, 0), size + Vector3.new(2 * side, down + up, 2 * side)
end

local function fill(cf: CFrame, size: Vector3)
	workspace.Terrain:FillBlock(cf, size, Enum.Material.Air)
end

-- ground(x, z): the graded terrain height, to keep shafts tight where they
-- break the surface
function VillageAssembly.carve(ground: (number, number) -> number): number
	local n = 0
	for _, t in VillageCore.targets do
		for k, a in t.air do
			local cf, size = VillageAssembly.box(a)
			n += 1
			if t.floorY and k == 1 then -- a building's first volume is its interior; the rest are its basements
				fill(grown(cf, size, GROW_INTERIOR))
				continue
			end
			local top = cf.Position.Y + size.Y / 2
			local cut = ground(cf.Position.X, cf.Position.Z) - SURFACE_COVER
			if top + GROW_UNDER[3] <= cut then
				fill(grown(cf, size, GROW_UNDER))
				continue
			end
			-- a shaft through the surface: grown below the cover, hatch-tight through it
			local bottom = cf.Position.Y - size.Y / 2
			local lowH = math.max(cut - bottom, 0)
			if lowH > 0 then
				local low = cf * CFrame.new(0, (lowH - size.Y) / 2, 0)
				fill(grown(low, Vector3.new(size.X, lowH, size.Z), { GROW_UNDER[1], GROW_UNDER[2], 0 }))
			end
			local highH = top - math.max(cut, bottom)
			local high = cf * CFrame.new(0, (size.Y - highH) / 2, 0)
			fill(grown(high, Vector3.new(size.X, highH, size.Z), GROW_THROUGH))
		end
	end
	return n
end

-- inside the grading layer's window (the village core and its surroundings)
function VillageAssembly.inWindow(layer: any, x: number, z: number): boolean
	return x >= layer.x0
		and x <= layer.x0 + (layer.cols - 1) * 4
		and z >= layer.z0
		and z <= layer.z0 + (layer.rows - 1) * 4
end

-- where the village core now stands, so the H01 placeholder massing and trees
-- give way: every building plot (its interior air volume) plus a margin, and
-- every graded street, square or yard cell of the grading layer
function VillageAssembly.clearance(layer: any, margin: number): (number, number) -> boolean
	local plots: { { cf: CFrame, half: Vector3 } } = {}
	for _, t in VillageCore.targets do
		if t.floorY and t.air[1] then
			local cf, size = VillageAssembly.box(t.air[1])
			table.insert(plots, { cf = cf, half = size / 2 + Vector3.new(margin, 0, margin) })
		end
	end
	return function(x: number, z: number): boolean
		for _, p in plots do
			local l = p.cf:PointToObjectSpace(Vector3.new(x, p.cf.Position.Y, z))
			if math.abs(l.X) <= p.half.X and math.abs(l.Z) <= p.half.Z then
				return true
			end
		end
		local c = (x - layer.x0) // 4 + 1
		local r = (z - layer.z0) // 4 + 1
		if r >= 1 and r <= layer.rows and c >= 1 and c <= layer.cols then
			return string.sub(layer.materials[r], c, c) ~= "A"
		end
		return false
	end
end

export type Finding = { id: string, target: string, kind: string, problem: string }

-- every socket: not buried in terrain, and (for things a player walks to)
-- standing within reach of a floor, collider or terrain below it
local FLOATING_OK = {
	fixture = true,
	window = true,
	window_entry = true,
	vantage = true,
	traversal = true,
	room = true,
	clue = true, -- boards and marks on walls
	fixture_clue = true,
	site_anchor = true,
	underground_entry = true,
}
function VillageAssembly.validate(root: Instance): (number, { Finding })
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	local solids: { Instance } = { workspace.Terrain }
	for _, d in root:GetDescendants() do
		if d:IsA("Folder") and d.Name == "Colliders" then
			table.insert(solids, d)
		end
	end
	params.FilterDescendantsInstances = solids
	local checked, findings = 0, {}
	for _, anchor in CollectionService:GetTagged("VillageSockets") do
		if not anchor:IsDescendantOf(root) then
			continue
		end
		local target = (anchor.Parent :: Instance):GetAttribute("Target") :: string
		for _, a in anchor:GetChildren() do
			if not a:IsA("Attachment") then
				continue
			end
			checked += 1
			local p = a.WorldPosition
			local kind = a:GetAttribute("SocketKind") :: string
			local q = p + Vector3.new(0, 1.5, 0) -- a stud and a half up: what a player standing there occupies
			local region = Region3.new(q - Vector3.one * 0.1, q + Vector3.one * 0.1):ExpandToGrid(4)
			local mats, occ = workspace.Terrain:ReadVoxels(region, 4)
			local buried = false
			for x = 1, mats.Size.X do
				for y = 1, mats.Size.Y do
					for z = 1, mats.Size.Z do
						local m = mats[x][y][z]
						if m ~= Enum.Material.Air and m ~= Enum.Material.Water and occ[x][y][z] > 0.75 then
							buried = true
						end
					end
				end
			end
			if buried then
				table.insert(findings, { id = a.Name, target = target, kind = kind, problem = "buried in terrain" })
			elseif not FLOATING_OK[kind] then
				local hit = workspace:Raycast(p + Vector3.new(0, 1.5, 0), Vector3.new(0, -9, 0), params)
				if not hit then
					table.insert(
						findings,
						{ id = a.Name, target = target, kind = kind, problem = "no floor within 7.5" }
					)
				end
			end
		end
	end
	return checked, findings
end

return VillageAssembly
