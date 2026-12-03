--!strict
-- Townsfolk (UPDATE_0.2 §7.2): villagers who walk between Waypoint parts
-- (else between building doors). Not hostile, can't be hurt (a hit is a
-- cartoon bonk: they flee). A villager who sees a break-in or a kill near
-- them runs to the Constable Post and raises an alarm (ConstableService),
-- so constables come out even if nobody heard it.
-- 0.46: each villager is an ambient identity of the region's roster
-- (Util/AmbientRoster: approved name pools, household, profession, trait),
-- has a short "Talk" exchange, greets wizards who walk up and shouts when a
-- crime happens in sight. Witnessing needs line of sight; the witness
-- watches for 3 s and only runs to report if no wanted wizard is standing
-- over them (GC B.16 "report after 3 s line of sight if safe").

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local Maps = require(Shared.Config.Maps)
local Util = script.Parent.Parent.Parent.Util
local AmbientRoster = require(Util.AmbientRoster)
local AuthoredCatalog = require(Util.AuthoredCatalog)
local Prompts = require(Util.Prompts)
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
local WITNESS_WATCH = 3 -- seconds of watching before running to report
local SAFE_DISTANCE = 8 -- a wanted wizard this close scares the witness off
local GREET_RANGE = 10
local GREET_COOLDOWN = 20
local COLORS = {
	Color3.fromRGB(170, 140, 100),
	Color3.fromRGB(120, 150, 110),
	Color3.fromRGB(180, 120, 120),
	Color3.fromRGB(130, 130, 170),
}

type Villager = {
	model: Model,
	humanoid: Humanoid,
	root: BasePart,
	busy: boolean,
	identity: AmbientRoster.Identity,
	talks: number,
	greetedAt: number,
}

local roster: { AmbientRoster.Identity } = {}

-- Floating text over a villager ("!" while reporting, "Bonk!" when hit).
local function bubble(villager: Villager, text: string, color: Color3, seconds: number)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromOffset(200, 44)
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
	local identity = AmbientRoster.identity(roster, index)
	local model, humanoid, root = Body.build({
		name = identity.name,
		color = COLORS[(index - 1) % #COLORS + 1],
		health = 1e6,
		walkSpeed = 8,
		showHealth = false,
	}, position)
	model:SetAttribute("Townsfolk", true)
	model:SetAttribute("AmbientName", identity.name)
	model:SetAttribute("Household", identity.household)
	model:SetAttribute("Profession", identity.profession)
	model:SetAttribute("Trait", identity.trait)
	CollectionService:AddTag(model, MapTags.Npc) -- spells hit them (bonk)
	model.Parent = workspace
	root:SetNetworkOwner(nil)
	local villager: Villager = {
		model = model,
		humanoid = humanoid,
		root = root,
		busy = false,
		identity = identity,
		talks = 0,
		greetedAt = 0,
	}
	table.insert(villagers, villager)
	local prompt =
		Prompts.create(root, { actionText = "Talk", objectText = identity.name, holdDuration = 0, maxDistance = 10 })
	Prompts.onTriggered(prompt, function(player: Player)
		villager.talks += 1
		local line = AmbientRoster.chat(identity, villager.talks)
		bubble(villager, "...", Color3.fromRGB(230, 230, 230), 2)
		Notify:FireClient(player, `{identity.name} ({identity.profession}): {line}`, "info")
	end)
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
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	for _, candidate in villagers do
		local distance = (candidate.root.Position - position).Magnitude
		if
			not candidate.busy
			and distance <= WITNESS_RADIUS
			and (not nearest or distance < (nearest.root.Position - position).Magnitude)
		then
			params.FilterDescendantsInstances = if player.Character
				then { candidate.model, player.Character }
				else { candidate.model }
			local eye = candidate.root.Position + Vector3.new(0, 1.5, 0)
			local hit = workspace:Raycast(eye, position + Vector3.new(0, 2, 0) - eye, params)
			if hit == nil or (hit.Position - position).Magnitude <= 6 then
				nearest = candidate -- saw it (the hit is the crime scene itself)
			end
		end
	end
	do
		local villager = nearest
		if villager then
			villager.busy = true
			bubble(villager, AmbientRoster.reaction(villager.identity), Color3.fromRGB(255, 80, 60), WITNESS_WATCH)
			task.spawn(function()
				task.wait(WITNESS_WATCH)
				local threat = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if
					threat
					and StateService:IsRed(player)
					and (threat.Position - villager.root.Position).Magnitude <= SAFE_DISTANCE
				then
					bubble(villager, "Eep!", Color3.fromRGB(255, 230, 120), 2)
					flee(villager, threat.Position) -- not safe: too scared to report
					villager.busy = false
					return
				end
				bubble(villager, "!", Color3.fromRGB(255, 80, 60), REPORT_TIMEOUT)
				Notify:FireClient(
					player,
					`{villager.identity.name} saw you! They're running to the Constable Post.`,
					"bad"
				)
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
		local authoredNames: { [string]: boolean } = {}
		for _, npc in AuthoredCatalog.Npcs do
			authoredNames[npc.name] = true
		end
		local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
		roster = AmbientRoster.roster(if region then region.id else "H", authoredNames)
		for i = 1, COUNT do
			spawnVillager(i)
		end
		while true do -- greet wizards who walk up (short exchange, per-villager cooldown)
			task.wait(1)
			local now = os.clock()
			for _, villager in villagers do
				if not villager.busy and now - villager.greetedAt >= GREET_COOLDOWN then
					for _, player in Players:GetPlayers() do
						local root = player.Character
							and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
						if root and (root.Position - villager.root.Position).Magnitude <= GREET_RANGE then
							villager.greetedAt = now
							local text = if StateService:IsRed(player)
								then AmbientRoster.reaction(villager.identity)
								else `Hello! I'm {villager.identity.given}.`
							bubble(villager, text, Color3.fromRGB(240, 240, 200), 2.5)
							break
						end
					end
				end
			end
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
