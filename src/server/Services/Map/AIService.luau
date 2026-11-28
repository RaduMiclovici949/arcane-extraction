--!strict
-- Owns AI guards inside buildings (DESIGN §4). Guard types: Config/Guards;
-- which buildings get how many: Config/MapBuildings `guards`.
--
-- Behaviour (server-owned physics, checked 5x per second):
--   * Ignores Ghosts. Notices a Red player within aggroRange with line of sight.
--   * Chases, and hits in melee range. Damage goes through CombatService, so
--     armor plates, interrupts and broom knock-offs all apply.
--   * Gives up beyond leashRange from its post and walks back.
--   * Dies to spells like any humanoid; respawns when its building resets.
-- Spawn points: parts named "GuardPost" inside the building, else its center.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Guards = require(Shared.Config.Guards)
local MapBuildings = require(Shared.Config.MapBuildings)
local MapTags = require(Shared.Util.MapTags)

type Guard = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	def: Guards.GuardDef,
	post: Vector3,
	target: Player?,
	lastAttack: number,
	building: Model,
}

local AIService = {}

local StateService
local CombatService
local BreakInService
local guards: { Guard } = {}

local TICK = 0.2

local function part(parent: Instance, name: string, size: Vector3, color: Color3, transparency: number?): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.Color = color
	p.Material = Enum.Material.Fabric
	p.Transparency = transparency or 0
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

-- Visual parts ride on the root: no collision or mass of their own (spells
-- still hit them, since raycasts use CanQuery).
local function weld(a: BasePart, b: BasePart, offset: CFrame)
	b.CFrame = a.CFrame * offset
	b.CanCollide = false
	b.Massless = true
	local w = Instance.new("WeldConstraint")
	w.Part0 = a
	w.Part1 = b
	w.Parent = b
end

-- Placeholder guard: invisible root + welded block body. HipHeight lets the
-- Humanoid walk without animated legs.
local function buildGuard(def: Guards.GuardDef, position: Vector3): (Model, Humanoid, BasePart)
	local model = Instance.new("Model")
	model.Name = def.displayName
	local root = part(model, "HumanoidRootPart", Vector3.new(2, 2, 1), def.color, 1)
	root.CFrame = CFrame.new(position + Vector3.new(0, 3, 0))
	local torso = part(model, "Torso", Vector3.new(2.4, 2.6, 1.4), def.color)
	weld(root, torso, CFrame.new(0, 0.2, 0))
	local head = part(model, "Head", Vector3.new(1.6, 1.6, 1.6), Color3.fromRGB(225, 195, 165))
	weld(root, head, CFrame.new(0, 2.3, 0))
	local hood = part(model, "Hood", Vector3.new(1.9, 1.2, 1.9), def.color)
	weld(root, hood, CFrame.new(0, 3, 0))
	for _, x in { -0.6, 0.6 } do
		local leg = part(model, "Leg", Vector3.new(0.9, 2, 1), Color3.fromRGB(40, 35, 35))
		weld(root, leg, CFrame.new(x, -2, 0))
	end
	local humanoid = Instance.new("Humanoid")
	humanoid.RigType = Enum.HumanoidRigType.R15
	humanoid.HipHeight = 2
	humanoid.MaxHealth = def.health
	humanoid.Health = def.health
	humanoid.WalkSpeed = def.walkSpeed
	humanoid.DisplayName = def.displayName
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.Parent = model
	model.PrimaryPart = root
	return model, humanoid, root
end

local function postsFor(building: Model, count: number): { Vector3 }
	local posts: { Vector3 } = {}
	for _, descendant in building:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "GuardPost" then
			table.insert(posts, descendant.Position)
		end
	end
	if #posts == 0 then
		local center, size = building:GetBoundingBox()
		local floor = center.Position - Vector3.new(0, size.Y / 2, 0)
		for i = 1, count do
			table.insert(posts, floor + Vector3.new((i - (count + 1) / 2) * 4, 0, 0))
		end
	end
	return posts
end

local function despawnBuilding(building: Model)
	for i = #guards, 1, -1 do
		if guards[i].building == building then
			guards[i].model:Destroy()
			table.remove(guards, i)
		end
	end
end

local function spawnBuilding(building: Model)
	local typeName = building:GetAttribute("BuildingType")
	local buildingDef = if typeof(typeName) == "string" then MapBuildings[typeName] else nil
	local spec = buildingDef and buildingDef.guards
	local def = spec and Guards[spec.type]
	if not spec or not def then
		return
	end
	despawnBuilding(building)
	local posts = postsFor(building, spec.count)
	for i = 1, spec.count do
		local post = posts[((i - 1) % #posts) + 1]
		local model, humanoid, root = buildGuard(def, post)
		model.Parent = workspace
		root:SetNetworkOwner(nil) -- server simulates guards (no client can move them)
		local guard: Guard = {
			model = model,
			humanoid = humanoid,
			root = root,
			def = def,
			post = post,
			target = nil,
			lastAttack = 0,
			building = building,
		}
		table.insert(guards, guard)
		humanoid.Died:Connect(function()
			local index = table.find(guards, guard)
			if index then
				table.remove(guards, index)
			end
			task.delay(4, function()
				model:Destroy()
			end)
		end)
	end
end

local function targetRoot(player: Player): (BasePart?, Humanoid?)
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	if root and humanoid and humanoid.Health > 0 then
		return root, humanoid
	end
	return nil, nil
end

local function canSee(guard: Guard, player: Player, root: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { guard.model, player.Character :: Instance }
	local origin = guard.root.Position + Vector3.new(0, 2, 0)
	return workspace:Raycast(origin, root.Position - origin, params) == nil
end

local function think(guard: Guard, now: number)
	local def = guard.def
	local position = guard.root.Position

	-- Keep the current target only while it's still a valid, reachable Red player
	local target = guard.target
	if target then
		local root = targetRoot(target)
		if not root or target.Parent ~= Players or not StateService:IsRed(target)
			or (root.Position - guard.post).Magnitude > def.leashRange
			or (root.Position - position).Magnitude > def.aggroRange * 1.5 then
			guard.target = nil
		end
	end

	-- Look for the nearest visible Red player
	if not guard.target then
		local best: Player? = nil
		local bestDistance = def.aggroRange
		for _, player in Players:GetPlayers() do
			if StateService:IsRed(player) then -- guards chase thieves, never ghosts or police
				local root = targetRoot(player)
				if root then
					local distance = (root.Position - position).Magnitude
					if distance < bestDistance and (root.Position - guard.post).Magnitude <= def.leashRange and canSee(guard, player, root) then
						best = player
						bestDistance = distance
					end
				end
			end
		end
		guard.target = best
	end

	local player = guard.target
	if player then
		local root, humanoid = targetRoot(player)
		if root and humanoid then
			local distance = (root.Position - position).Magnitude
			if distance <= def.attackRange then
				guard.humanoid:MoveTo(position) -- stop and swing
				if now - guard.lastAttack >= def.attackCooldown then
					guard.lastAttack = now
					CombatService:ApplyDamage(humanoid, { amount = def.damage })
				end
			else
				guard.humanoid:MoveTo(root.Position)
			end
			return
		end
	end

	-- No target: return to post
	if (position - guard.post).Magnitude > 3 then
		guard.humanoid:MoveTo(guard.post)
	end
end

-- Number of living guards (for tests / UI).
function AIService:GetGuardCount(): number
	return #guards
end

function AIService:Init(registry)
	StateService = registry.StateService
	CombatService = registry.CombatService
	BreakInService = registry.BreakInService
end

function AIService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(function(instance)
		if instance:IsA("Model") then
			spawnBuilding(instance)
		end
	end)
	for _, instance in CollectionService:GetTagged(MapTags.Building) do
		if instance:IsA("Model") then
			spawnBuilding(instance)
		end
	end
	BreakInService:OnReset(spawnBuilding) -- fresh guards when the building relocks

	task.spawn(function()
		while true do
			task.wait(TICK)
			local now = os.clock()
			for _, guard in table.clone(guards) do
				if guard.humanoid.Health > 0 then
					think(guard, now)
				end
			end
		end
	end)
end

return AIService
