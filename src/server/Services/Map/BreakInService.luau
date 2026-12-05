--!strict
-- Owns building doors: locked / broken open, break-in progress, and the reset
-- timer (DESIGN §4). Breaking in turns you Red.
--
-- Map setup (see Shared/Util/MapTags): a Model tagged "Building" with
-- attribute BuildingType (Config/MapBuildings) and a BasePart child "Door".
-- Optional BasePart "Lever" anywhere in the model: the prompt goes there
-- instead (secret rooms); opening still opens the Door part.
-- Replicates the Model attribute "Open" (bool) for clients.
-- H02 art doors: a Door with number attribute SwingDegrees and Vector3
-- HingeOffset (door-local) swings open about that hinge, carrying its child
-- BaseParts (iron fittings), instead of turning see-through.
-- Other entry methods call OpenBy / BreachNear (Knock, Fire Bomb). [Later:
-- lockpick, keys, windows per UPDATE_0.2 §3.7.]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapBuildings = require(Shared.Config.MapBuildings)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Guards = require(Shared.Config.Guards)
local Text = require(Shared.Util.Text)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type BuildingState = {
	model: Model,
	door: BasePart,
	def: MapBuildings.BuildingTypeDef,
	prompt: ProximityPrompt,
	open: boolean,
	resetToken: number,
	doorTransparency: number,
	swing: { hinge: CFrame, angle: number, parts: { { part: BasePart, rel: CFrame } } }?,
}

local BreakInService = {}

local StateService
local CrimeConsentService: any

-- 0.49 CH01 D49-14: the door names its guard ("Witch's Hut · guarded by a
-- Swamp Witch"), so the access condition is readable before the 4 s hold.
function BreakInService.objectText(def: any): string
	local guard = if def.guards then (Guards :: any)[def.guards.type] else nil
	if guard and typeof(guard.displayName) == "string" then
		return Text.format("BreakIn.Guarded", { building = def.displayName, guard = guard.displayName })
	end
	return def.displayName
end
local RaidService
local AchievementService
local buildings: { [Model]: BuildingState } = {}
local resetCallbacks: { (Model) -> () } = {}
local openedCallbacks: { (Player, Model, string) -> () } = {}

local function setOpen(state: BuildingState, open: boolean)
	state.open = open
	state.model:SetAttribute("Open", open)
	state.door.CanCollide = not open
	state.door.CanQuery = not open -- an open door mustn't block spells or guard line of sight
	local swing = state.swing
	if swing then
		local pose = if open then swing.hinge * CFrame.Angles(0, swing.angle, 0) else swing.hinge
		for _, entry in swing.parts do
			entry.part.CFrame = pose * entry.rel
			entry.part.CanCollide = (not open) and entry.part == state.door
		end
	else
		state.door.Transparency = if open then 0.85 else state.doorTransparency
	end
	state.prompt.Enabled = not open
end

local function scheduleReset(state: BuildingState)
	state.resetToken += 1
	local token = state.resetToken
	task.delay(state.def.resetSeconds, function()
		if state.resetToken ~= token or not state.model.Parent then
			return
		end
		setOpen(state, false)
		for _, callback in resetCallbacks do
			task.spawn(callback, state.model)
		end
	end)
end

-- Opens the building for this player (any entry method). Returns false if
-- it's already open or the player may not break in.
local onBreakIn: (BuildingState, Player) -> ()

local function openBy(state: BuildingState, player: Player, how: string): boolean
	if state.open then
		return false
	end
	if not RaidService:IsInRun(player) or StateService:IsPolice(player) then
		return false -- police guard buildings, they don't break in
	end
	-- 0.46 (GC B.1): a Ghost confirms burglary once; Red before the door opens
	if
		CrimeConsentService
		and not CrimeConsentService:Commit(player, "burglary", `{how} a {state.def.displayName}`, function()
			-- 0.49 D49-13: "Do it" re-runs the break-in with every check
			if how == "broke into" and Prompts.inRange(player, state.prompt) then
				onBreakIn(state, player)
				return true
			end
			return false
		end)
	then
		return false
	end
	setOpen(state, true)
	StateService:MakeRed(player, `{how} a {state.def.displayName}`)
	for _, callback in openedCallbacks do
		task.spawn(callback, player, state.model, how)
	end
	scheduleReset(state)
	return true
end

function onBreakIn(state: BuildingState, player: Player)
	if not openBy(state, player, "broke into") then
		return
	end
	local secretId = state.model:GetAttribute("SwitchDiscovery")
	if typeof(secretId) == "string" and state.prompt.Parent ~= state.door then
		AchievementService:Discover(player, secretId)
	end
end

local function register(instance: Instance)
	if not instance:IsA("Model") or buildings[instance] then
		return
	end
	local typeName = instance:GetAttribute("BuildingType")
	local def = if typeof(typeName) == "string" then MapBuildings[typeName] else nil
	local door = instance:FindFirstChild("Door")
	if not def or not door or not door:IsA("BasePart") then
		warn(`[BreakInService] {instance:GetFullName()} needs a valid BuildingType attribute and a BasePart "Door"`)
		return
	end
	-- Secret rooms are opened from a lever somewhere else (crypt candle, mill plank)
	local lever = instance:FindFirstChild("Lever", true)
	local promptPart: BasePart = if lever and lever:IsA("BasePart") then lever else door
	local prompt = Prompts.create(promptPart, {
		actionText = def.actionText or "Break in",
		objectText = BreakInService.objectText(def),
		holdDuration = def.breakInSeconds,
		holdKind = "BreakIn", -- gear makes it faster (Thief's Ring, Shadow Cloak)
		maxDistance = Maps.InteractRange,
	})
	local state: BuildingState = {
		model = instance,
		door = door,
		def = def,
		prompt = prompt,
		open = false,
		resetToken = 0,
		doorTransparency = door.Transparency,
		swing = nil,
	}
	local degrees = door:GetAttribute("SwingDegrees")
	local hingeOffset = door:GetAttribute("HingeOffset")
	if typeof(degrees) == "number" and typeof(hingeOffset) == "Vector3" then
		local hinge = door.CFrame * CFrame.new(hingeOffset)
		local parts = { { part = door, rel = hinge:ToObjectSpace(door.CFrame) } }
		for _, d in door:GetDescendants() do
			if d:IsA("BasePart") then
				table.insert(parts, { part = d, rel = hinge:ToObjectSpace(d.CFrame) })
			end
		end
		state.swing = { hinge = hinge, angle = math.rad(degrees), parts = parts }
	end
	buildings[instance] = state
	setOpen(state, false)
	Prompts.onTriggered(prompt, function(player)
		onBreakIn(state, player)
	end)
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

function BreakInService:IsOpen(building: Model): boolean
	local state = buildings[building]
	return state ~= nil and state.open
end

-- The building a part belongs to (nil if it's outside any building).
function BreakInService:GetBuildingOf(instance: Instance): Model?
	local current = instance.Parent
	while current and current ~= workspace do
		if current:IsA("Model") and buildings[current] then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- Hold time of the normal break-in for this building (Knock is faster).
function BreakInService:GetBreakInSeconds(building: Model): number?
	local state = buildings[building]
	return state and state.def.breakInSeconds
end

-- Opens a building through another entry method (Knock spell). `how` reads
-- in the Red message: "knocked open", "blasted open". Same rules as a break-in.
function BreakInService:OpenBy(player: Player, building: Model, how: string): boolean
	local state = buildings[building]
	return state ~= nil and openBy(state, player, how)
end

-- Breach (Fire Bomb, later Breach Charges): opens every locked door within
-- `radius` of `position`. Loud. Returns how many opened.
function BreakInService:BreachNear(player: Player, position: Vector3, radius: number): number
	local opened = 0
	for _, state in buildings do
		if not state.open and (state.door.Position - position).Magnitude <= radius + state.door.Size.Magnitude / 2 then
			if openBy(state, player, "blasted open") then
				opened += 1
			end
		end
	end
	return opened
end

-- Fires when a player opens a building by any entry method (XP, quests,
-- noise). The third argument is how it opened ("broke into", "blasted open").
function BreakInService:OnOpened(callback: (Player, Model, string) -> ())
	table.insert(openedCallbacks, callback)
end

-- Fires when a building relocks after its reset timer (LootService refills).
function BreakInService:OnReset(callback: (Model) -> ())
	table.insert(resetCallbacks, callback)
end

function BreakInService:Init(registry)
	StateService = registry.StateService
	CrimeConsentService = registry.CrimeConsentService
	RaidService = registry.RaidService
	AchievementService = registry.AchievementService
end

function BreakInService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Building) do
		register(instance)
	end
end

return BreakInService
