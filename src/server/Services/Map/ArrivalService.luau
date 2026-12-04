--!strict
-- Safe arrival (0.46 GC.A.9; Config/Arrival, Util/SafeSpawn). A character
-- that appears at a map spawn while its player is in a run is checked: if a
-- living hostile enemy is within MinHostileDistance (or the spot is in a
-- hostile zone or a building), the player is moved to the safest map spawn.
-- With none safe, entry is deferred: the player waits anchored under a force
-- field and the check repeats every RetrySeconds; after MaxWaitSeconds the
-- spawn farthest from any hostile is used. Rejoin placement (a character that
-- doesn't appear at a spawn) is left alone.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Arrival = require(Shared.Config.Arrival)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local SafeSpawn = require(Util.SafeSpawn)
local MovementGuard = require(Util.MovementGuard)

local ArrivalService = {}

local RaidService: any
local Notify = Net.get("Notify")

local function spawnPoints(): { Vector3 }
	local out: { Vector3 } = {}
	for _, inst in workspace:GetDescendants() do
		if inst:IsA("SpawnLocation") and inst.Enabled and string.sub(inst.Name, 1, 8) == "MapSpawn" then
			table.insert(out, inst.Position + Vector3.new(0, 3, 0))
		end
	end
	return out
end

local function flat(points: { Vector3 }): { SafeSpawn.Point }
	local out: { SafeSpawn.Point } = {}
	for _, p in points do
		table.insert(out, { x = p.X, z = p.Z })
	end
	return out
end

local function hostiles(): { SafeSpawn.Point }
	local out: { SafeSpawn.Point } = {}
	for _, model in CollectionService:GetTagged(MapTags.Guard) do
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		local root = model:IsA("Model") and model.PrimaryPart
		if humanoid and humanoid.Health > 0 and root then
			table.insert(out, { x = root.Position.X, z = root.Position.Z })
		end
	end
	return out
end

local function box(cf: CFrame, size: Vector3): SafeSpawn.Box
	local _, yaw = cf:ToOrientation()
	return { x = cf.Position.X, z = cf.Position.Z, hx = size.X / 2, hz = size.Z / 2, yaw = yaw }
end

local function blocked(): { SafeSpawn.Box }
	local out: { SafeSpawn.Box } = {}
	for _, part in CollectionService:GetTagged(MapTags.HostileZone) do
		if part:IsA("BasePart") then
			table.insert(out, box(part.CFrame, part.Size))
		end
	end
	for _, building in CollectionService:GetTagged(MapTags.Building) do
		if building:IsA("Model") then
			local cf, size = building:GetBoundingBox()
			table.insert(out, box(cf, size))
		end
	end
	return out
end

local function place(player: Player, root: BasePart, position: Vector3)
	MovementGuard.teleported(player, position)
	root.CFrame = CFrame.new(position)
end

-- 0.47 F crafted kit (CraftedKitService, Anchorforge Repair Paste "at safe
-- hub"): is this player at the run's safe arrival point now, i.e. within
-- ArrivalRadius of a map spawn and safe there (no hostile near, not in a
-- hostile zone or building)? [DEFAULT] (0.47 autonomous design)
function ArrivalService:IsAtSafeArrival(player: Player): boolean
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	for _, p in spawnPoints() do
		if (p - root.Position).Magnitude <= Arrival.ArrivalRadius then
			local here = { x = root.Position.X, z = root.Position.Z }
			return SafeSpawn.isSafe(here, hostiles(), blocked(), Arrival.MinHostileDistance)
		end
	end
	return false
end

local function onCharacter(player: Player, character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 10) :: BasePart?
	task.wait(0.3) -- let other placement (rejoin) run first
	if not root or not root.Parent or not RaidService:IsInRun(player) then
		return
	end
	local points = spawnPoints()
	local atSpawn = false
	for _, p in points do
		if (p - root.Position).Magnitude <= Arrival.ArrivalRadius then
			atSpawn = true
			break
		end
	end
	if not atSpawn or #points == 0 then
		return
	end
	local here = { x = root.Position.X, z = root.Position.Z }
	if SafeSpawn.isSafe(here, hostiles(), blocked(), Arrival.MinHostileDistance) then
		return
	end
	local started = os.clock()
	local shield: ForceField? = nil
	while root.Parent do
		local index = SafeSpawn.pick(flat(points), hostiles(), blocked(), Arrival.MinHostileDistance)
		if index then
			place(player, root, points[index])
			break
		end
		if os.clock() - started >= Arrival.MaxWaitSeconds then
			local fallback = SafeSpawn.farthest(flat(points), hostiles(), blocked())
			if fallback then
				place(player, root, points[fallback])
			end
			break
		end
		if not shield then
			local field = Instance.new("ForceField")
			field.Parent = character
			shield = field
			root.Anchored = true
			Notify:FireClient(player, Text.get("Arrival.WaitingForASafe"), "info")
		end
		task.wait(Arrival.RetrySeconds)
	end
	if shield then
		shield:Destroy()
		root.Anchored = false
	end
end

function ArrivalService:Init(registry)
	RaidService = registry.RaidService
end

function ArrivalService:Start()
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character)
			task.spawn(onCharacter, player, character)
		end)
		if player.Character then
			task.spawn(onCharacter, player, player.Character)
		end
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return ArrivalService
