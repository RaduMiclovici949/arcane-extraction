--!strict
-- Owns building doors: locked / broken open, break-in progress, and the reset
-- timer (DESIGN §4). Breaking in turns you Red.
--
-- Map setup (see Shared/Util/MapTags): a Model tagged "Building" with
-- attribute BuildingType (Config/MapBuildings) and a BasePart child "Door".
-- Optional BasePart "Lever" anywhere in the model: the prompt goes there
-- instead (secret rooms); opening still opens the Door part.
-- Replicates the Model attribute "Open" (bool) for clients.
-- [Later: entry methods (lockpick / blast / keys) per DESIGN §12 hook in here.]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local MapBuildings = require(Shared.Config.MapBuildings)
local Maps = require(Shared.Config.Maps)
local MapTags = require(Shared.Util.MapTags)
local Prompts = require(script.Parent.Parent.Parent.Util.Prompts)

type BuildingState = {
	model: Model,
	door: BasePart,
	def: MapBuildings.BuildingTypeDef,
	prompt: ProximityPrompt,
	open: boolean,
	resetToken: number,
	doorTransparency: number,
}

local BreakInService = {}

local StateService
local RaidService
local buildings: { [Model]: BuildingState } = {}
local resetCallbacks: { (Model) -> () } = {}

local function setOpen(state: BuildingState, open: boolean)
	state.open = open
	state.model:SetAttribute("Open", open)
	state.door.CanCollide = not open
	state.door.CanQuery = not open -- an open door mustn't block spells or guard line of sight
	state.door.Transparency = if open then 0.85 else state.doorTransparency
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

local function onBreakIn(state: BuildingState, player: Player)
	if state.open then
		return
	end
	if not RaidService:IsInRun(player) or StateService:IsPolice(player) then
		return -- police guard buildings, they don't break in
	end
	setOpen(state, true)
	StateService:MakeRed(player, `broke into a {state.def.displayName}`)
	scheduleReset(state)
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
		objectText = def.displayName,
		holdDuration = def.breakInSeconds,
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
	}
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

-- Fires when a building relocks after its reset timer (LootService refills).
function BreakInService:OnReset(callback: (Model) -> ())
	table.insert(resetCallbacks, callback)
end

function BreakInService:Init(registry)
	StateService = registry.StateService
	RaidService = registry.RaidService
end

function BreakInService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.Building) do
		register(instance)
	end
end

return BreakInService
