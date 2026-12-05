--!strict
-- Hollowmere production art in any place: rebuilds ServerStorage.MapAssets.<name>
-- from the uploaded Roblox asset and the generated data in Config/ArtAssets
-- (tools/hollowmere/h02/studio_assemble.py --module), so the finished
-- architecture never depends on an open Studio session or local files.
-- MapBuilderService then uses MapAssets.<name> like any drop-in model.
-- InsertService:LoadAsset needs the asset to belong to the place's creator
-- (in Studio: the signed-in account). A model already there with the same
-- ArtVersion is reused; an older one is kept aside, never destroyed.
local InsertService = game:GetService("InsertService")
local ServerStorage = game:GetService("ServerStorage")
local ArtAssets = require(script.Parent.Parent.Config.ArtAssets)

type Art = ArtAssets.Art

local ArtAssembly = {}

local defs: { [string]: Art } = ArtAssets :: any

local function part(m: Model, at: CFrame, name: string, size: Vector3): Part
	local q = Instance.new("Part")
	q.Name = name
	q.Anchored = true
	q.Size = size
	q.CFrame = at
	q.TopSurface = Enum.SurfaceType.Smooth
	q.BottomSurface = Enum.SurfaceType.Smooth
	q.CanTouch = false
	q.CastShadow = false
	q.Parent = m
	return q
end

-- The imported MeshParts as one model in building space: names without the
-- export prefix, glTF metres scaled to studs, pivot = floor centre with the
-- door facing +Z. The GLB import turns the model 180 degrees about Y; the
-- door's own frame undoes that.
function ArtAssembly.normalize(imported: Instance, art: Art, name: string): Model
	local m = Instance.new("Model")
	m.Name = name
	for _, d in imported:GetDescendants() do
		if d:IsA("MeshPart") then
			local c = d:Clone()
			c.Name = (string.gsub(d.Name, "^" .. art.meshPrefix, ""))
			c.Parent = m
		end
	end
	local door = m:FindFirstChild("Door")
	assert(door and door:IsA("BasePart"), "art asset has no Door mesh")
	local rot = door.CFrame.Rotation * CFrame.Angles(0, math.pi, 0)
	m.WorldPivot = CFrame.new(door.Position) * rot
	m:ScaleTo(art.scale)
	m.WorldPivot = CFrame.new(door.Position) * rot * CFrame.new(-art.doorCentre)
	return m
end

-- Gameplay and presentation on top of the meshes: visual meshes never
-- collide; invisible box colliders, the swinging door, glass panes (the
-- climbable window pane closes its gap in the wall colliders) and lights.
function ArtAssembly.assemble(m: Model, art: Art)
	local P = m:GetPivot()
	for _, p in m:GetChildren() do
		if p:IsA("MeshPart") then
			p.Anchored = true
			p.CanCollide = false
			p.CanTouch = false
			p.CanQuery = false
			-- game scripts can't write CollisionFidelity (plugin / Open Cloud only):
			-- Box comes with the asset from its import; set it here only when allowed
			pcall(function()
				p.CollisionFidelity = Enum.CollisionFidelity.Box
			end)
			p.CastShadow = true
		end
	end
	local door = m:FindFirstChild("Door") :: BasePart
	door.CanCollide = true
	door.CanQuery = true
	local iron = m:FindFirstChild("DoorIron")
	if iron then
		iron.Parent = door
	end
	door:SetAttribute("SwingDegrees", art.swingDegrees)
	door:SetAttribute("HingeOffset", door.CFrame:PointToObjectSpace(P:PointToWorldSpace(art.hinge)))
	for _, g in art.glass do
		local q = part(m, P * CFrame.fromMatrix(g.at, g.right, g.up, g.back), g.kind, g.size)
		q.Material = Enum.Material.Glass
		q.Color = Color3.fromRGB(176, 204, 214)
		q.Transparency = 0.6
		q.CanCollide = g.kind == "Window"
	end
	for _, c in art.colliders do
		local q = part(m, P * CFrame.new(c.at) * CFrame.Angles(c.rx, 0, 0), "Collider_" .. c.name, c.size)
		q.Transparency = 1
	end
	for _, l in art.lights do
		local q = part(m, P * CFrame.new(l.at), "Light_" .. l.name, Vector3.new(0.4, 0.4, 0.4))
		q.Transparency = 1
		q.CanCollide = false
		q.CanQuery = false
		local light = Instance.new("PointLight")
		light.Color = l.color
		light.Brightness = l.brightness
		light.Range = l.range
		light.Shadows = true -- local pools of light with real shadow, not a uniformly lit room
		light.Parent = q
		if l.flicker then
			local fire = Instance.new("Fire")
			fire.Size = 2.6
			fire.Heat = 4
			fire.Color = Color3.fromRGB(255, 150, 60)
			fire.SecondaryColor = Color3.fromRGB(255, 80, 20)
			fire.Parent = q
		end
	end
	-- H03 effect sockets: one invisible anchor with an Attachment per socket,
	-- facing its normal; FxKind tells the H03 effect systems what belongs there
	if #art.fx > 0 then
		local anchor = part(m, P, "FxAnchors", Vector3.new(0.2, 0.2, 0.2))
		anchor.Transparency = 1
		anchor.CanCollide = false
		anchor.CanQuery = false
		for _, x in art.fx do
			local a = Instance.new("Attachment")
			a.Name = "FX_" .. x.name
			local up = if math.abs(x.normal.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
			a.CFrame = CFrame.lookAt(x.at, x.at + x.normal, up)
			a:SetAttribute("FxKind", x.kind)
			a.Parent = anchor
		end
	end
	m:SetAttribute("ArtContainers", true)
	m:SetAttribute("ArtVersion", art.version)
	m:SetAttribute("ArtSource", `{art.version} tools/hollowmere/h02 (asset {art.assetId})`)
end

-- ServerStorage.MapAssets.<name> at the configured version, built from the
-- asset when missing or older. Yields (LoadAsset). Nil when there is no art
-- entry or the asset can't load and nothing usable is there already.
function ArtAssembly.ensure(name: string): Model?
	local art = defs[name]
	if not art then
		return nil
	end
	local folder: Instance? = ServerStorage:FindFirstChild("MapAssets")
	if not folder then
		local made = Instance.new("Folder")
		made.Name = "MapAssets"
		made.Parent = ServerStorage
		folder = made
	end
	assert(folder, "MapAssets folder")
	local have: Instance? = folder:FindFirstChild(name)
	if have and have:IsA("Model") and have:GetAttribute("ArtVersion") == art.version then
		return have
	end
	local ok, loaded = pcall(InsertService.LoadAsset, InsertService, art.assetId)
	if not ok then
		warn(`[ArtAssembly] {name} {art.version}: asset {art.assetId} did not load ({loaded})`)
		return if have and have:IsA("Model") then have else nil
	end
	local m = ArtAssembly.normalize(loaded, art, name)
	loaded:Destroy()
	ArtAssembly.assemble(m, art)
	local old: Instance? = have
	if old then
		old.Name = `{name}_superseded`
	end
	m.Parent = folder
	return m
end

return ArtAssembly
