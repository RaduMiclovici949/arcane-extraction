--!strict
-- Destructible objects (0.46 M10.14, M5.16; Config/Destructibles). Inert
-- while the CombatModel flag is off. Each destructible gets a hit box: an
-- invisible model with a Humanoid (server-owned health) that spells can hit
-- like a creature (LegalHunt: hitting it is never a crime by itself). It
-- never dies (death preventer), so there is no kill credit.
--   Crates / barrels: placed beside townsfolk waypoints (Scatter) or any part
--     tagged "Destructible" (attribute Kind). Break, then come back after
--     `respawn` seconds. They drop nothing.
--   Doors and windows of buildings: smashing one is breaking in, through
--     BreakInService:OpenBy (crime confirmation for a Ghost; police can't);
--     refused = nothing breaks and the health refills. A smashed window
--     shatters; a smashed door opens. Both come back when the building
--     relocks. Their hit boxes sleep while the building is open.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Destructibles = require(Shared.Config.Destructibles)
local Text = require(Shared.Util.Text)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Build = require(script.Parent.Parent.Parent.Util.Build)

local DestructibleService = {}

local CombatService: any
local BreakInService: any
local Notify = Net.get("Notify")

type Entry = {
	kind: string, -- "Prop" | "Door" | "Window"
	model: Model,
	root: BasePart,
	humanoid: Humanoid,
	visuals: { BasePart },
	saved: { [BasePart]: { transparency: number, collide: boolean, query: boolean } },
	building: Model?,
	respawn: number?,
	broken: boolean,
}

local entries: { [Humanoid]: Entry } = {}
local folder: Folder

local function setActive(entry: Entry, active: boolean)
	entry.root.CanQuery = active
	if active then
		entry.humanoid.Health = entry.humanoid.MaxHealth
		CollectionService:AddTag(entry.model, MapTags.Npc)
	else
		CollectionService:RemoveTag(entry.model, MapTags.Npc)
	end
end

local function hitbox(name: string, cframe: CFrame, size: Vector3, health: number): (Model, BasePart, Humanoid)
	local model = Instance.new("Model")
	model.Name = name
	local root = Build.part(model, "HumanoidRootPart", size, cframe, Color3.new(1, 1, 1))
	root.Transparency = 1
	root.CanCollide = false
	root.CanTouch = false
	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = health
	humanoid.Health = health
	humanoid.DisplayName = name
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model
	model.PrimaryPart = root
	model:SetAttribute("LegalHunt", true)
	model:SetAttribute("Prop", true)
	model.Parent = folder
	return model, root, humanoid
end

local function register(
	kind: string,
	name: string,
	visuals: { BasePart },
	health: number,
	building: Model?,
	respawn: number?
)
	local main = visuals[1]
	local model, root, humanoid = hitbox(name, main.CFrame, main.Size + Vector3.new(0.6, 0.6, 0.6), health)
	model:SetAttribute("Destructible", kind)
	local saved = {}
	for _, part in visuals do
		saved[part] = { transparency = part.Transparency, collide = part.CanCollide, query = part.CanQuery }
	end
	local entry: Entry = {
		kind = kind,
		model = model,
		root = root,
		humanoid = humanoid,
		visuals = visuals,
		saved = saved,
		building = building,
		respawn = respawn,
		broken = false,
	}
	entries[humanoid] = entry
	setActive(entry, true)
	return entry
end

local function restore(entry: Entry)
	entry.broken = false
	if entry.kind ~= "Door" then -- BreakInService closes doors itself
		for part, s in entry.saved do
			part.Transparency, part.CanCollide, part.CanQuery = s.transparency, s.collide, s.query
		end
	end
	setActive(entry, true)
end

local function shatter(entry: Entry)
	entry.broken = true
	setActive(entry, false)
	if entry.kind ~= "Door" then
		for _, part in entry.visuals do
			part.Transparency, part.CanCollide, part.CanQuery = 1, false, false
		end
	end
end

-- At 0 health (called from the death preventer, so it must not yield).
local function onBroken(entry: Entry, source: Player?)
	if entry.broken then
		return
	end
	if entry.kind == "Prop" then
		shatter(entry)
		task.delay(entry.respawn or 120, function()
			if entry.model.Parent then
				restore(entry)
			end
		end)
		return
	end
	local building = entry.building
	if not source or not building then
		entry.humanoid.Health = entry.humanoid.MaxHealth
		return
	end
	local how = if entry.kind == "Door" then "smashed open" else "smashed a window into"
	task.defer(function()
		if BreakInService:OpenBy(source, building, how) then
			shatter(entry)
		else
			entry.humanoid.Health = entry.humanoid.MaxHealth
			Notify:FireClient(source, Text.get("Destructible.ItHoldsYouCant"), "info")
		end
	end)
end

local function addBuilding(building: Instance)
	if not building:IsA("Model") then
		return
	end
	local list: { Entry } = {}
	local door = building:FindFirstChild("Door")
	if door and door:IsA("BasePart") then
		table.insert(list, register("Door", "Door", { door }, Destructibles.Door.health, building))
	end
	for _, d in building:GetDescendants() do
		if d:IsA("BasePart") and d.Name == "Window" then
			table.insert(list, register("Window", "Window", { d }, Destructibles.Window.health, building))
		end
	end
	local function sync()
		local open = building:GetAttribute("Open") == true
		for _, entry in list do
			if open and not entry.broken then
				setActive(entry, false)
			elseif not open then
				restore(entry)
			end
		end
	end
	building:GetAttributeChangedSignal("Open"):Connect(sync)
	sync()
end

local function addProp(part: Instance)
	if not part:IsA("BasePart") then
		return
	end
	local kind = part:GetAttribute("Kind")
	local cfg = if typeof(kind) == "string" then Destructibles.Props[kind] else nil
	if cfg then
		register("Prop", kind :: string, { part }, cfg.health, nil, cfg.respawn)
	end
end

-- Crates beside every `every`-th townsfolk waypoint (outdoors, on the ground).
local function scatter()
	local spec = Destructibles.Scatter
	local cfg = Destructibles.Props[spec.kind]
	local waypoints = CollectionService:GetTagged(MapTags.Waypoint)
	table.sort(waypoints, function(a, b)
		return a:GetFullName() < b:GetFullName()
	end)
	for i, waypoint in waypoints do
		if waypoint:IsA("BasePart") and i % spec.every == 0 then
			local params = RaycastParams.new()
			params.FilterType = Enum.RaycastFilterType.Exclude
			params.FilterDescendantsInstances = { waypoint, folder }
			local at = waypoint.Position + Vector3.new(spec.offset, 0, 0)
			local hit = workspace:Raycast(at + Vector3.new(0, 4, 0), Vector3.new(0, -40, 0), params)
			local ground = if hit then hit.Position else at
			local crate = Build.part(
				folder,
				spec.kind,
				Vector3.new(3.5, 3.5, 3.5),
				CFrame.new(ground + Vector3.new(0, 1.75, 0)),
				Color3.fromRGB(150, 110, 65),
				Enum.Material.WoodPlanks
			)
			register("Prop", spec.kind, { crate }, cfg.health, nil, cfg.respawn)
		end
	end
end

function DestructibleService:IsDestructible(humanoid: Humanoid): boolean
	return entries[humanoid] ~= nil
end

function DestructibleService:Init(registry)
	CombatService = registry.CombatService
	BreakInService = registry.BreakInService
end

function DestructibleService:Start()
	if not FeatureFlags.isEnabled("CombatModel") then
		return
	end
	folder = Instance.new("Folder")
	folder.Name = "Destructibles"
	folder.Parent = workspace
	CombatService:AddDeathPreventer(function(humanoid: Humanoid, info: any): number?
		local entry = entries[humanoid]
		if not entry then
			return nil
		end
		onBroken(entry, info and info.source)
		return 1
	end)
	task.defer(function()
		CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(addBuilding)
		for _, building in CollectionService:GetTagged(MapTags.Building) do
			addBuilding(building)
		end
		CollectionService:GetInstanceAddedSignal(MapTags.Destructible):Connect(addProp)
		for _, part in CollectionService:GetTagged(MapTags.Destructible) do
			addProp(part)
		end
		scatter()
	end)
end

return DestructibleService
