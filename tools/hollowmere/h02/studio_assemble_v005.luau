local m = game:GetService("ServerStorage").Cottage
local P = m:GetPivot()
local made = {}
for _, p in m:GetChildren() do
	if p:IsA("MeshPart") then
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CollisionFidelity = Enum.CollisionFidelity.Box
		p.CastShadow = true
	end
end
-- the art door: a solid, queryable leaf that swings on its left hinge; its fittings ride along
local door = m.Door
door.CanCollide = true
door.CanQuery = true
m.DoorIron.Parent = door
door:SetAttribute("SwingDegrees", 95)
door:SetAttribute("HingeOffset", door.CFrame:PointToObjectSpace(P:PointToWorldSpace(Vector3.new(-2.95, 4.475, 10.3))))
local function part(name, c, size, rx)
	local q = Instance.new("Part")
	q.Name = name
	q.Anchored = true
	q.Size = size
	q.CFrame = P * CFrame.new(c) * CFrame.Angles(rx or 0, 0, 0)
	q.TopSurface = Enum.SurfaceType.Smooth
	q.BottomSurface = Enum.SurfaceType.Smooth
	q.Parent = m
	return q
end
local GLASS = {{'Glass',{-8.500,5.200,10.530},{3.500,4.300,0.120},{1.000,0.000,0.000},{0.000,1.000,0.000},{0.000,0.000,1.000}},{'Glass',{9.000,5.200,10.530},{3.500,4.300,0.120},{1.000,0.000,0.000},{0.000,1.000,0.000},{0.000,0.000,1.000}},{'Glass',{-2.000,5.200,-10.530},{3.500,4.300,0.120},{-1.000,0.000,0.000},{0.000,1.000,0.000},{0.000,0.000,-1.000}},{'Window',{14.530,5.200,4.000},{3.500,4.300,0.120},{0.000,0.000,-1.000},{0.000,1.000,0.000},{1.000,0.000,0.000}},{'Glass',{0.000,14.100,10.530},{2.900,2.500,0.120},{1.000,0.000,0.000},{0.000,1.000,0.000},{0.000,0.000,1.000}}}
local COLS = {{'Floor',{0.000,-0.300,0.000},{30.000,0.600,22.000},0.0},{'WallFrontW',{-9.150,4.500,10.475},{12.300,15.000,1.750},0.0},{'WallFrontE',{9.150,4.500,10.475},{12.300,15.000,1.750},0.0},{'DoorHead',{0.000,10.500,10.475},{6.000,3.000,1.750},0.0},{'DormerWall',{0.000,14.400,10.400},{8.000,4.800,1.600},0.0},{'WallBack',{0.000,4.500,-10.475},{30.600,15.000,1.750},0.0},{'WallWest',{-14.475,4.500,0.000},{1.750,15.000,22.000},0.0},{'WallEastS',{14.475,4.500,-4.400},{1.750,15.000,13.200},0.0},{'WallEastN',{14.475,4.500,8.400},{1.750,15.000,5.200},0.0},{'WallEastSill',{14.475,0.000,4.000},{1.750,6.000,3.600},0.0},{'WallEastHead',{14.475,9.700,4.000},{1.750,4.600,3.600},0.0},{'DoorStep',{0.000,-0.550,12.300},{7.600,0.500,2.000},0.0},{'PartitionS',{6.000,6.000,-3.400},{0.800,12.000,12.800},0.0},{'PartitionN',{6.000,6.000,8.650},{0.800,12.000,2.300},0.0},{'PartitionHead',{6.000,10.000,5.250},{0.800,4.000,4.500},0.0},{'ChimneyBreast',{-12.600,10.300,0.000},{2.400,11.400,8.000},0.0},{'Firebox',{-14.200,2.300,0.000},{5.600,4.600,8.000},0.0},{'StackLow',{-16.700,3.800,0.000},{3.400,13.600,7.000},0.0},{'StackHigh',{-16.300,19.500,0.000},{2.600,17.800,5.600},0.0},{'Dresser',{-8.000,3.900,-8.750},{5.400,7.800,2.100},0.0},{'Table',{-3.400,1.375,3.000},{6.200,2.750,2.800},0.0},{'BenchBack',{-3.500,0.825,0.550},{5.200,1.650,1.000},0.0},{'BenchFront',{-3.500,0.825,5.450},{5.200,1.650,1.000},0.0},{'Armchair',{-9.000,1.500,4.700},{2.600,3.000,2.600},0.0},{'Worktable',{-2.000,1.575,-8.800},{5.000,3.150,2.000},0.0},{'Barrel',{2.400,1.500,-8.500},{2.000,3.000,2.000},0.0},{'Bed',{11.000,1.400,-6.300},{5.200,2.800,7.000},0.0},{'Chest',{11.000,1.050,-1.400},{3.400,2.100,2.000},0.0},{'Washstand',{13.000,1.500,8.300},{1.600,3.000,2.400},0.0},{'WaterButt',{13.200,1.350,-12.900},{2.300,3.900,2.300},0.0},{'LogStack',{-7.250,1.425,-12.450},{7.500,4.050,1.700},0.0},{'RoofFront',{0.000,17.601,6.300},{32.000,1.000,19.602},0.87266},{'RoofBack',{0.000,17.601,-6.300},{32.000,1.000,19.602},-0.87266},{'Dormer',{0.000,17.500,9.000},{9.200,5.000,5.600},0.0}}
local LIGHTS = {{'TableCandle',{-2.979,4.000,3.688},{255.000,186.000,110.000},0.5,11,false},{'HearthFire',{-13.600,1.600,0.000},{255.000,140.000,64.000},1.3,20,true},{'ChamberCandle',{7.300,3.150,-8.400},{255.000,186.000,110.000},0.5,11,false},{'DoorLantern',{4.200,8.150,12.300},{255.000,190.000,120.000},0.9,16,false}}
local function V(t) return Vector3.new(t[1], t[2], t[3]) end
for _, g in GLASS do
	local q = part(g[1], V(g[2]), V(g[3]))
	q.CFrame = P * CFrame.fromMatrix(V(g[2]), V(g[4]), V(g[5]), V(g[6]))
	q.Material = Enum.Material.Glass
	q.Color = Color3.fromRGB(176, 204, 214)
	q.Transparency = 0.6
	q.CanCollide = g[1] == "Window" -- the climbable pane closes its gap in the wall colliders
	q.CanTouch = false
	q.CastShadow = false
end
for _, c in COLS do
	local q = part("Collider_" .. c[1], V(c[2]), V(c[3]), c[4])
	q.Transparency = 1
	q.CanTouch = false
	q.CastShadow = false
end
for _, l in LIGHTS do
	local q = part("Light_" .. l[1], V(l[2]), Vector3.new(0.4, 0.4, 0.4))
	q.Transparency = 1
	q.CanCollide = false
	q.CanTouch = false
	q.CanQuery = false
	q.CastShadow = false
	local L = Instance.new("PointLight")
	L.Color = Color3.fromRGB(l[3][1], l[3][2], l[3][3])
	L.Brightness = l[4]
	L.Range = l[5]
	L.Shadows = l[6]
	L.Parent = q
	if l[6] then
		local f = Instance.new("Fire")
		f.Size = 2.6
		f.Heat = 4
		f.Color = Color3.fromRGB(255, 150, 60)
		f.SecondaryColor = Color3.fromRGB(255, 80, 20)
		f.Parent = q
	end
end
m:SetAttribute("ArtContainers", true)
m:SetAttribute("ArtSource", "v005 tools/hollowmere/h02 (asset 82746184324906)")
local n = 0
for _ in m:GetDescendants() do n += 1 end
return "assembled descendants=" .. n
