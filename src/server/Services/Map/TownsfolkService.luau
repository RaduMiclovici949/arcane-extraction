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
-- 0.46 WP16:
--   * WS.29: every villager runs one priority resolver each tick
--     (Util/DangerResponse): flee / shelter in the nearest house > observe /
--     report a crime > investigate a noise (NoiseService) > wander.
--     Attribute "Response" shows the current one.
--   * FD42.14: wandering walks a reusable waypoint network
--     (Util/RouteNetwork.fromPoints) with local pathfinding + recovery
--     (Enemies/Navigator).
--   * WS.28: only villagers near players simulate (Util/NpcSimulation);
--     dormant ones hop between network points out of every player's view
--     and never witness. Attribute "Simulated".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapTags = require(Shared.Util.MapTags)
local Text = require(Shared.Util.Text)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local Regions = require(Shared.Config.Regions)
local Maps = require(Shared.Config.Maps)
local Util = script.Parent.Parent.Parent.Util
local AmbientRoster = require(Util.AmbientRoster)
local AuthoredCatalog = require(Util.AuthoredCatalog)
local NpcRosterConfig = require(script.Parent.Parent.Parent.Config.NpcRoster047)
local Prompts = require(Util.Prompts)
local DangerResponse = require(Util.DangerResponse)
local NpcSimulation = require(Util.NpcSimulation)
local RouteNetwork = require(Util.RouteNetwork)
local Body = require(script.Parent.Parent.Parent.Enemies.Body)
local Navigator = require(script.Parent.Parent.Parent.Enemies.Navigator)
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
local TICK = 0.5
local HEARD_SECONDS = 6 -- [DEFAULT] (0.46 autonomous design): looks at a noise this long
local HEAR_COOLDOWN = 15 -- ignores further noises for this long after looking
local DORMANT_HOP = 20 -- seconds between logical moves while dormant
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
	busy: boolean, -- reporting a crime (no new witness duty)
	identity: AmbientRoster.Identity,
	talks: number,
	greetedAt: number,
	nav: Navigator.Nav,
	mode: NpcSimulation.Mode,
	response: string,
	witness: { player: Player, position: Vector3, at: number, reportStarted: number? }?,
	heard: { position: Vector3, at: number }?,
	lastHeard: number,
	path: { string }?, -- wander route over the network
	pathIndex: number,
	idleUntil: number,
	nextHop: number,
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
local shelters: { Vector3 } = {} -- building doors: the nearest house is a shelter
local network: RouteNetwork.Graph = RouteNetwork.new()
local rng = Random.new()

local function collectPoints()
	for _, part in CollectionService:GetTagged(MapTags.Waypoint) do
		if part:IsA("BasePart") then
			table.insert(points, part.Position)
		end
	end
	for _, building in CollectionService:GetTagged(MapTags.Building) do
		if building:IsA("Model") then
			local pivot = building:GetPivot()
			table.insert(shelters, pivot.Position + pivot.LookVector * 8)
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
	network = RouteNetwork.fromPoints(points)
end

local function awayFrom(villager: Villager, from: Vector3, distance: number): Vector3
	local position = villager.root.Position
	local away = Vector3.new(position.X - from.X, 0, position.Z - from.Z)
	return position + (if away.Magnitude > 0.01 then away.Unit else Vector3.xAxis) * distance
end

local function flee(villager: Villager, from: Vector3)
	Navigator.go(villager.nav, awayFrom(villager, from, 25))
end

local function nearestOf(list: { Vector3 }, position: Vector3): Vector3?
	local best: Vector3? = nil
	for _, at in list do
		if not best or (at - position).Magnitude < (best - position).Magnitude then
			best = at
		end
	end
	return best
end

-- FD42.14 routine: walk the waypoint network to a random point, node by node.
local function wander(villager: Villager, now: number)
	local path = villager.path
	if path and villager.pathIndex <= #path then
		local node = network.nodes[path[villager.pathIndex]]
		-- reached it, or blocked: recovery skips to the next node (another edge)
		if (villager.root.Position - node).Magnitude <= 5 or villager.nav.status == "blocked" then
			villager.pathIndex += 1
			if villager.pathIndex <= #path then
				Navigator.go(villager.nav, network.nodes[path[villager.pathIndex]])
			end
		else
			Navigator.go(villager.nav, node)
		end
		if villager.pathIndex > #path then
			villager.idleUntil = now + rng:NextNumber(2, 6)
		end
		return
	end
	if now < villager.idleUntil or #points == 0 then
		return
	end
	local start = RouteNetwork.nearest(network, villager.root.Position)
	local goal = `P{rng:NextInteger(1, #points)}`
	villager.path = if start then RouteNetwork.path(network, start, goal) else nil
	villager.pathIndex = 1
	if not villager.path then
		villager.path = { goal } -- not connected: walk straight there (pathfinding still applies)
	end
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
		nav = Navigator.new(humanoid, root),
		mode = "Active",
		response = "Routine",
		lastHeard = -math.huge,
		pathIndex = 1,
		idleUntil = 0,
		nextHop = 0,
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
			villager.path = nil
			villager.idleUntil = os.clock() + 3 -- runs off before wandering again
			flee(villager, root.Position + Vector3.new(rng:NextNumber(-1, 1), 0, rng:NextNumber(-1, 1)))
		end
	end)
end

-- The nearest simulated, free villager who saw `player` do something
-- watches, then (WS.29 resolver) runs off to report it if it is safe.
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
			candidate.mode == "Active"
			and not candidate.busy
			and candidate.witness == nil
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
	local villager = nearest
	if villager then
		villager.witness = { player = player, position = position, at = os.clock() }
		bubble(villager, AmbientRoster.reaction(villager.identity), Color3.fromRGB(255, 80, 60), WITNESS_WATCH)
	end
end

local function threatTo(villager: Villager): Vector3?
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
		if
			root
			and StateService:IsRed(player)
			and (root.Position - villager.root.Position).Magnitude <= SAFE_DISTANCE
		then
			return root.Position
		end
	end
	return nil
end

-- One villager tick: resolve the response (WS.29), then act on it.
local function act(villager: Villager, now: number)
	local threat = threatTo(villager)
	local witnessing = villager.witness
	if witnessing and (witnessing.player.Parent == nil or not villager.model.Parent) then
		villager.witness = nil
		witnessing = nil
	end
	local heard = villager.heard
	if heard and now - heard.at > HEARD_SECONDS then
		villager.heard = nil
		heard = nil
	end
	local response = DangerResponse.resolve({
		threat = threat ~= nil,
		shelter = threat ~= nil and #shelters > 0,
		witnessed = witnessing ~= nil,
		watchedFor = if witnessing then now - witnessing.at else nil,
		heard = heard ~= nil,
	})
	local changed = response.action ~= villager.response
	villager.response = response.action
	villager.model:SetAttribute("Response", response.action)
	if response.action ~= "Report" and villager.busy then
		villager.busy = false
		villager.humanoid.WalkSpeed = 8
	end
	if response.action == "Shelter" or response.action == "Flee" then
		if changed then
			bubble(villager, "Eep!", Color3.fromRGB(255, 230, 120), 2)
		end
		if witnessing then
			villager.witness = nil -- not safe: too scared to report
		end
		villager.path = nil
		villager.humanoid.WalkSpeed = 14
		local from = threat :: Vector3
		local shelter = nearestOf(shelters, villager.root.Position)
		if response.action == "Shelter" and shelter and (shelter - from).Magnitude > SAFE_DISTANCE then
			Navigator.go(villager.nav, shelter)
		else
			flee(villager, from)
		end
	elseif response.action == "Observe" then
		Navigator.stop(villager.nav) -- stands and watches
	elseif response.action == "Report" and witnessing then
		local post = ConstableService:GetPostNear(villager.root.Position)
		if not witnessing.reportStarted then
			witnessing.reportStarted = now
			villager.busy = true
			villager.humanoid.WalkSpeed = 16
			bubble(villager, "!", Color3.fromRGB(255, 80, 60), REPORT_TIMEOUT)
			Notify:FireClient(
				witnessing.player,
				Text.format("Townsfolk.SawYouTheyreRunning", { name = villager.identity.name }),
				"bad"
			)
		end
		Navigator.go(villager.nav, post)
		local started = witnessing.reportStarted :: number
		if (villager.root.Position - post).Magnitude <= 6 or now - started >= REPORT_TIMEOUT then
			ConstableService:Alarm(witnessing.position, witnessing.player, "a villager saw a crime")
			villager.witness = nil
			villager.busy = false
			villager.humanoid.WalkSpeed = 8
		end
	elseif response.action == "Investigate" and heard then
		if changed then
			bubble(villager, "?", Color3.fromRGB(240, 228, 66), 2)
		end
		villager.path = nil
		Navigator.go(villager.nav, heard.position)
		if (villager.root.Position - heard.position).Magnitude <= 6 then
			villager.heard = nil -- looked: nothing there
		end
	else
		villager.humanoid.WalkSpeed = 8
		wander(villager, now)
	end
end

-- WS.28: a dormant villager hops to another network point now and then,
-- only where no player can see either end.
local function dormantStep(villager: Villager, now: number, players: { Vector3 })
	if now < villager.nextHop or #points == 0 then
		return
	end
	villager.nextHop = now + DORMANT_HOP * rng:NextNumber(0.5, 1.5)
	local spot = NpcSimulation.logicalStep(villager.root.Position, points[rng:NextInteger(1, #points)], players)
	if spot then
		Navigator.snap(villager.nav, spot)
	end
end

-- WS.29: a noise (NoiseService) makes nearby simulated villagers look.
function TownsfolkService:Hear(position: Vector3, radius: number): number
	local now = os.clock()
	local turned = 0
	for _, villager in villagers do
		if
			villager.mode == "Active"
			and now - villager.lastHeard >= HEAR_COOLDOWN
			and (villager.root.Position - position).Magnitude <= radius * 0.75
		then
			villager.lastHeard = now
			villager.heard = { position = position, at = now }
			turned += 1
		end
	end
	return turned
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
		for _, npc in NpcRosterConfig.Npcs do -- 0.47 D01: roster names are taken too
			authoredNames[npc.name] = true
		end
		local region = Regions.ByMapId[PlaceInfo.mapId() or Maps.Order[1]]
		roster = AmbientRoster.roster(if region then region.id else "H", authoredNames)
		for i = 1, COUNT do
			spawnVillager(i)
		end
		local greetEvery = 0
		while true do
			task.wait(TICK)
			local now = os.clock()
			local players: { Vector3 } = {}
			for _, player in Players:GetPlayers() do
				local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart") :: BasePart?
				if root then
					table.insert(players, root.Position)
				end
			end
			greetEvery += TICK
			local greet = greetEvery >= 1
			if greet then
				greetEvery = 0
			end
			for _, villager in villagers do
				local previous: NpcSimulation.Mode = villager.mode :: any
				villager.mode = NpcSimulation.mode(villager.root.Position, players, previous)
				local mode = villager.mode
				if mode ~= previous then
					villager.model:SetAttribute("Simulated", mode == "Active")
					if mode == "Dormant" then
						Navigator.stop(villager.nav)
						villager.path = nil
						villager.witness = nil
						villager.heard = nil
						villager.busy = false
						villager.response = "Routine"
						villager.humanoid.WalkSpeed = 8
					end
				end
				if mode == "Dormant" then
					dormantStep(villager, now, players)
				else
					act(villager, now)
					-- greet wizards who walk up (short exchange, per-villager cooldown)
					if greet and villager.response == "Routine" and now - villager.greetedAt >= GREET_COOLDOWN then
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
