--!strict
-- 0.47 E seams (OB-E-05): the 32 bible wildlife creatures (Config/Wildlife047,
-- rules Shared/Util/Wildlife047). Flag Enemies047 (with AuthoredWorld, the
-- region flag and Exploration047: their homes are D03 sites).
--   * Each creature of this map's region stands beside its habitat site
--     (Config/Exploration047). A site that is not built = the creature is not
--     placed and the server warns (fails closed, no fallback position).
--   * Non-damaging: a plain anchored model (no Humanoid, not a Guard / Npc
--     target), so it can neither hurt nor be hurt. Behaviors: flee from a
--     fast approach, shy (hidden while crowded), a small ambient path, or
--     hidden while the region's anomaly weather shows.
--   * Rare variant (bible: ancient / corrupted / celestial / pristine): one
--     roll per server start, a distinct look and name.
--   * Observation: the bible observation anchor is a marked spot (tag Anchor,
--     Anchor = "<id>.observe") with an Observe prompt. In an expedition,
--     alive, the creature visible and within ObserveRange: Bestiary entry
--     "Enemy:<id>" observed and catalogued (GrimoireService; once per account,
--     Grimoire entries never repeat). Nothing else is granted.
-- Studio only: Workspace attribute Wildlife047Rare = true forces the rare variant.

local Players = game:GetService("Players")
local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Wildlife = require(Shared.Config.Wildlife047)
local Regions = require(Shared.Config.Regions)
local Rules = require(Shared.Util.Wildlife047)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local PlaceInfo = require(Shared.Util.PlaceInfo)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Build = require(Util.Build)
local Prompts = require(Util.Prompts)

local WildlifeService = {}

local RaidService: any
local GrimoireService: any
local Notify = Net.get("Notify")

type Live = {
	creature: Wildlife.Creature,
	model: Model,
	home: Vector3,
	goal: Vector3,
	rare: boolean,
	visible: boolean,
	fleeUntil: number,
	step: number,
	nextStep: number,
}

local live: { Live } = {}
local folder: Folder? = nil
local told: { [Player]: { [string]: boolean } } = {}
local rng = Random.new()

local MOVE_SPEED = 10 -- studs per second [DEFAULT] (0.47 autonomous design)

local function ground(at: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if folder then { folder } else {}
	local hit = workspace:Raycast(at + Vector3.new(0, 60, 0), Vector3.new(0, -160, 0), params)
	return if hit then hit.Position else at
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	return if root and root:IsA("BasePart") then root else nil
end

local function displayName(creature: Wildlife.Creature, rare: boolean): string
	if not rare then
		return creature.name
	end
	return Text.format(
		"Wildlife.RareName",
		{ variant = Text.get(`Wildlife.Variant.{creature.rare}`), name = creature.name }
	)
end

local function build(creature: Wildlife.Creature, home: Vector3, rare: boolean): Model
	local model = Instance.new("Model")
	model.Name = displayName(creature, rare)
	model:SetAttribute("WildlifeId", creature.id)
	model:SetAttribute("Behavior", creature.behavior)
	model:SetAttribute("RareVariant", if rare then creature.rare else nil)
	local look = if rare then (Wildlife.Variants :: any)[creature.rare] else nil
	local color = if look then look.color else Color3.fromRGB(140, 110, 80)
	local material = if look then (Enum.Material :: any)[look.material] else Enum.Material.SmoothPlastic
	local body = Build.part(model, "Body", Vector3.new(1.6, 1.2, 2.4), CFrame.new(0, 0.6, 0), color, material)
	local head = Build.part(model, "Head", Vector3.new(1, 1, 1), CFrame.new(0, 1.1, -1.4), color, material)
	head.Shape = Enum.PartType.Ball
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.CanCollide = false
			part.CanTouch = false
		end
	end
	model.PrimaryPart = body
	Build.sign(body, model.Name, Color3.fromRGB(220, 240, 200), { maxDistance = 60 })
	model:PivotTo(CFrame.new(home))
	model.Parent = folder
	return model
end

local function setVisible(entry: Live, visible: boolean)
	if entry.visible == visible then
		return
	end
	entry.visible = visible
	entry.model:SetAttribute("Hidden", not visible)
	for _, item in entry.model:GetDescendants() do
		if item:IsA("BasePart") then
			item.Transparency = if visible then 0 else 1
		elseif item:IsA("BillboardGui") then
			item.Enabled = visible
		end
	end
end

local function observe(player: Player, entry: Live)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = rootOf(player)
	if not humanoid or humanoid.Health <= 0 or not root or not RaidService:IsInRun(player) then
		return
	end
	local distance = (root.Position - entry.model:GetPivot().Position).Magnitude
	if not Rules.canObserve(entry.visible, distance) then
		Notify:FireClient(player, Text.get("Wildlife.NotInSight"), "info")
		return
	end
	GrimoireService:BestiaryObserved(player, entry.creature.id)
	GrimoireService:BestiaryVerified(player, entry.creature.id)
	local mine = told[player] or {}
	told[player] = mine
	if not mine[entry.creature.id] then
		mine[entry.creature.id] = true
		Notify:FireClient(
			player,
			Text.format("Wildlife.Observed", { name = displayName(entry.creature, entry.rare) }),
			"good"
		)
	end
end

local function spot(entry: Live, at: Vector3)
	local part = Build.part(
		folder :: Folder,
		"ObservationSpot",
		Vector3.new(3, 0.3, 3),
		CFrame.new(ground(at) + Vector3.new(0, 0.15, 0)),
		Color3.fromRGB(120, 150, 110),
		Enum.Material.Slate
	)
	part.CanCollide = false
	part:SetAttribute("Anchor", entry.creature.anchor)
	part:SetAttribute("WildlifeId", entry.creature.id)
	CollectionService:AddTag(part, MapTags.Anchor)
	local prompt = Prompts.create(part, {
		actionText = Text.get("Wildlife.PromptObserve"),
		objectText = entry.creature.name,
		maxDistance = 8,
		holdDuration = Wildlife.ObserveHold,
	})
	Prompts.onTriggered(prompt, function(player)
		observe(player, entry)
	end)
end

local function update(dt: number)
	local now = os.clock()
	local weather = workspace:GetAttribute("Weather")
	for _, entry in live do
		local at = entry.model:GetPivot().Position
		local nearest, nearestAt, nearestSpeed = math.huge, at, 0
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			if root then
				local d = (root.Position - at).Magnitude
				if d < nearest then
					local v = root.AssemblyLinearVelocity
					nearest, nearestAt, nearestSpeed = d, root.Position, Vector3.new(v.X, 0, v.Z).Magnitude
				end
			end
		end
		local creature = entry.creature
		if creature.behavior == "flee" then
			if now >= entry.fleeUntil and Rules.scares("flee", nearest, nearestSpeed) then
				entry.fleeUntil = now + Wildlife.FleeSeconds
				entry.goal = ground(Rules.fleeTo(entry.home, nearestAt))
				entry.model:SetAttribute("Fleeing", true)
			elseif now >= entry.fleeUntil and entry.model:GetAttribute("Fleeing") then
				entry.goal = entry.home
				entry.model:SetAttribute("Fleeing", nil)
			end
		elseif creature.behavior == "path" and now >= entry.nextStep then
			entry.step += 1
			entry.nextStep = now + Wildlife.PathStepSeconds
			entry.goal = ground(Rules.pathPoint(entry.home, entry.step))
		end
		setVisible(entry, not Rules.hidden(creature, nearest, if type(weather) == "string" then weather else nil))
		local offset = entry.goal - at
		if offset.Magnitude > 0.2 then
			local move = offset.Unit * math.min(offset.Magnitude, MOVE_SPEED * dt)
			local nextAt = at + move
			entry.model:PivotTo(CFrame.lookAt(nextAt, nextAt + Vector3.new(move.X, 0, move.Z + 1e-3)))
		end
	end
end

function WildlifeService:Init(registry)
	RaidService = registry.RaidService
	GrimoireService = registry.GrimoireService
end

function WildlifeService:Start()
	local region = Regions.ByMapId[PlaceInfo.mapId() or ""]
	if
		not region
		or not FeatureFlags.isEnabled("Enemies047")
		or not FeatureFlags.isEnabled("AuthoredWorld")
		or not FeatureFlags.isEnabled("Exploration047")
		or (region.flag ~= nil and not FeatureFlags.isEnabled(region.flag))
	then
		return
	end
	local f = Instance.new("Folder")
	f.Name = "Wildlife047"
	f.Parent = workspace
	folder = f
	local forced = RunService:IsStudio() and workspace:GetAttribute("Wildlife047Rare") == true
	local unplaced: { string } = {}
	local creatures: { Wildlife.Creature } = Wildlife.ByRegion[region.id] or {}
	for _, creature in creatures do
		local home = Rules.home(creature)
		local spotAt = Rules.observeSpot(creature)
		if not home or not spotAt then
			table.insert(unplaced, creature.id) -- its habitat site is not built: fail closed
		else
			local at = ground(home) + Vector3.new(0, 0.1, 0)
			local rare = Rules.rollRare(rng, forced)
			local entry: Live = {
				creature = creature,
				model = build(creature, at, rare),
				home = at,
				goal = at,
				rare = rare,
				visible = true,
				fleeUntil = 0,
				step = 0,
				nextStep = 0,
			}
			table.insert(live, entry)
			spot(entry, spotAt)
		end
	end
	f:SetAttribute("Placed", #live)
	f:SetAttribute("Unplaced", #unplaced)
	if #unplaced > 0 then
		warn(`[WildlifeService] habitat site not built, not placed: {table.concat(unplaced, ", ")}`)
	end
	Players.PlayerRemoving:Connect(function(player)
		told[player] = nil
	end)
	task.spawn(function()
		local last = os.clock()
		while true do
			task.wait(0.25)
			local now = os.clock()
			update(now - last)
			last = now
		end
	end)
end

return WildlifeService
