--!strict
-- Townsfolk (UPDATE_0.2 §7.2): villagers who walk between Waypoint parts
-- (else between building doors). Not hostile, can't be hurt (a hit is a
-- cartoon bonk: they flee). A villager who sees a break-in or a kill near
-- them runs to the Constable Post and raises an alarm (ConstableService),
-- so constables come out even if nobody heard it.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)
local Net = require(Shared.Net)

local Notify = Net.get("Notify")

local TownsfolkService = {}

local BreakInService: any
local CombatService: any
local ConstableService: any
local StateService: any

local COUNT = 24
local WITNESS_RADIUS = 80
local REPORT_TIMEOUT = 12
local NAMES = { "Villager", "Farmer", "Baker", "Milkmaid", "Old Tom", "Washerwoman", "Tinker", "Shepherd" }
local COLORS = {
	Color3.fromRGB(170, 140, 100),
	Color3.fromRGB(120, 150, 110),
	Color3.fromRGB(180, 120, 120),
	Color3.fromRGB(130, 130, 170),
}

type Villager = { model: Model, humanoid: Humanoid, root: BasePart, busy: boolean }

-- Floating text over a villager ("!" while reporting, "Bonk!" when hit).
local function bubble(villager: Villager, text: string, color: Color3, seconds: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(120, 40)
	gui.StudsOffset = Vector3.new(0, 5, 0)
	gui.AlwaysOnTop = true
	gui.MaxDistance = 150
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.Font = Enum.Font.GothamBlack
	label.TextScaled = true
	label.Text = text
	label.TextColor3 = color
	label.TextStrokeTransparency = 0.3
	label.Parent = gui
	gui.Adornee = villager.root
	gui.Parent = villager.model
	Debris:AddItem(gui, seconds)
end

local villagers: { Villager } = {}
local points: { Vector3 } = {}
local rng = Random.new()

local function collectPoints()
	for _, part in CollectionService:GetTagged(MapTags.Waypoint) do
		if part:IsA("BasePart") then
			table.insert(points, part.Position)
		end
	end
	if #points == 0 then
		for _, building in CollectionService:GetTagged(MapTags.Building) do
			if building:IsA("Model") then
				local pivot = building:GetPivot()
				table.insert(points, pivot.Position + pivot.LookVector * 12)
			end
		end
	end
end

local function wander(villager: Villager)
	while villager.model.Parent do
		if not villager.busy and #points > 0 then
			villager.humanoid:MoveTo(points[rng:NextInteger(1, #points)])
			villager.humanoid.MoveToFinished:Wait()
			task.wait(rng:NextNumber(2, 6))
		else
			task.wait(1)
		end
	end
end

local function flee(villager: Villager, from: Vector3)
	local position = villager.root.Position
	local away = Vector3.new(position.X - from.X, 0, position.Z - from.Z)
	villager.humanoid:MoveTo(position + (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * 25)
end

local function spawnVillager(index: number)
	local position = points[rng:NextInteger(1, #points)]
	local model, humanoid, root = Body.build({
		name = NAMES[(index - 1) % #NAMES + 1],
		color = COLORS[(index - 1) % #COLORS + 1],
		health = 1e6,
		walkSpeed = 8,
		showHealth = false,
	}, position)
	model:SetAttribute("Townsfolk", true)
	CollectionService:AddTag(model, MapTags.Npc) -- spells hit them (bonk)
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	local villager: Villager = { model = model, humanoid = humanoid, root = root, busy = false }
	table.insert(villagers, villager)
	humanoid.HealthChanged:Connect(function(health)
		if health < humanoid.MaxHealth then
			humanoid.Health = humanoid.MaxHealth -- bonk: never hurt
			humanoid.Jump = true
			bubble(villager, "Bonk!", Color3.fromRGB(255, 230, 120), 1)
			flee(villager, root.Position + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)))
		end
	end)
	task.spawn(wander, villager)
end

-- The nearest free villager who saw `player` do something runs off to
-- report it. The thief is told, so they know constables are coming.
local function witness(position: Vector3, player: Player)
	if not ConstableService then
		return
	end
	local nearest: Villager? = nil
	for _, candidate in villagers do
		local distance = (candidate.root.Position - position).Magnitude
		if
			not candidate.busy
			and distance <= WITNESS_RADIUS
			and (not nearest or distance < (nearest.root.Position - position).Magnitude)
		then
			nearest = candidate
		end
	end
	do
		local villager = nearest
		if villager then
			villager.busy = true
			bubble(villager, "!", Color3.fromRGB(255, 80, 60), REPORT_TIMEOUT)
			Notify:FireClient(player, "A villager saw you! They're running to the Constable Post.", "bad")
			task.spawn(function()
				local post = ConstableService:GetPostNear(villager.root.Position)
				villager.humanoid.WalkSpeed = 16
				villager.humanoid:MoveTo(post)
				local started = os.clock()
				while (villager.root.Position - post).Magnitude > 6 and os.clock() - started < REPORT_TIMEOUT do
					task.wait(0.5)
				end
				if villager.model.Parent and player.Parent then
					ConstableService:Alarm(position, player, "a villager saw a crime")
				end
				villager.humanoid.WalkSpeed = 8
				villager.busy = false
			end)
		end
	end
end

function TownsfolkService:Init(registry)
	BreakInService = registry.BreakInService
	CombatService = registry.CombatService
	ConstableService = registry.ConstableService
	StateService = registry.StateService
end

function TownsfolkService:Start()
	task.defer(function()
		task.wait(2) -- let MapBuilderService place the buildings
		collectPoints()
		if #points == 0 then
			return
		end
		for i = 1, COUNT do
			spawnVillager(i)
		end
	end)
	BreakInService:OnOpened(function(player: Player, building: Model)
		witness(building:GetPivot().Position, player)
	end)
	CombatService:OnKilled(function(humanoid: Humanoid, killer: Player?)
		local root = humanoid.Parent and humanoid.Parent:FindFirstChild("HumanoidRootPart") :: BasePart?
		if killer and root and StateService:IsRed(killer) then
			witness(root.Position, killer)
		end
	end)
end

return TownsfolkService
