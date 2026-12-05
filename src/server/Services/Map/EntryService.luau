--!strict
-- Owns the other ways into a building (UPDATE_0.2 §3.7). The normal hold
-- break-in and Knock live in BreakInService / the Knock spell; this adds:
--   Lockpick : "Pick lock" on a door, needs a Lockpick in your bag. A timing
--              bar: press while the cursor is in the sweet spot. Success
--              opens it quietly (uses the lockpick); 3 misses break the pick.
--   Breach   : "Breach" on a door, needs a Breach Charge: instant, LOUD
--              (nearby guards come running).
--   Key      : "Unlock" on a door, needs that building type's key: instant,
--              silent, uses the key.
--   Window   : parts named "Window" in a building: hold 4s to climb in, quiet.
--              0.49 CH01 F13: the climb puts you inside (just past the wall,
--              facing in) with the building open, so its containers work
--              under the same crime rules as a door break-in; a first-time
--              Ghost confirms burglary and "Do it" finishes the climb.
-- Every method counts as breaking in (BreakInService:OpenBy: turns you Red).
-- The client hides prompts you can't use (EntryController); the server
-- checks the bag every time.
--
-- Lockpick timing is decided here: the server picks the sweet spot and the
-- start time ("Lockpick*" Player attributes), the client only draws the bar
-- and sends RequestLockpickPress; the server reads the cursor at its own clock.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local MovementGuard = require(script.Parent.Parent.Parent.Util.MovementGuard)

local Shared = ReplicatedStorage.Shared
local Maps = require(Shared.Config.Maps)
local MapBuildings = require(Shared.Config.MapBuildings)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local Net = require(Shared.Net)
local Util = script.Parent.Parent.Parent.Util
local Prompts = require(Util.Prompts)
local RateLimit = require(Util.RateLimit)

local EntryService = {}

local BreakInService: any
local InventoryService: any
local AIService: any
local ConstableService: any
local RaidService: any
local CrimeConsentService: any

local Notify = Net.get("Notify")
local canPress = RateLimit.new(0.15)

-- Lockpick timing [DEFAULT]
local PERIOD = 1.4 -- seconds for the cursor to cross the bar
local SWEET_SPOT = 0.16 -- share of the bar
local LATENCY = 0.08 -- extra grace (bar share) for ping
local MAX_MISSES = 3
local WINDOW_SECONDS = 4
local WINDOW_INSIDE = 3.5 -- studs past the window into the room (clear of a 1-stud wall)
local WINDOW_DROP = 1.5 -- the root lands this far below the window centre (window at 5, root at ~3.5)
local LOUD_RADIUS = 60

type Picking = { building: Model, door: BasePart, startedAt: number, target: number, misses: number }
local picking: { [Player]: Picking } = {}

local function isLockpick(template: any): boolean
	return template.id == "Tool_Lockpick"
end
local function isBreachCharge(template: any): boolean
	return template.id == "Tool_BreachCharge"
end

local function clearPicking(player: Player)
	picking[player] = nil
	for _, name in { "LockpickStart", "LockpickTarget", "LockpickWidth", "LockpickPeriod", "LockpickMisses" } do
		player:SetAttribute(name, nil)
	end
end

local function canEnter(player: Player, building: Model): boolean
	return RaidService:IsInRun(player) and not BreakInService:IsOpen(building)
end

local function startPicking(player: Player, building: Model, door: BasePart)
	if not canEnter(player, building) then
		return
	end
	if not InventoryService:CarriesWhere(player, isLockpick) then
		Notify:FireClient(player, Text.get("Entry.YouNeedALockpick"), "bad")
		return
	end
	local target = Random.new():NextNumber(0.15, 0.85 - SWEET_SPOT)
	local entry: Picking =
		{ building = building, door = door, startedAt = workspace:GetServerTimeNow(), target = target, misses = 0 }
	picking[player] = entry
	player:SetAttribute("LockpickTarget", target)
	player:SetAttribute("LockpickWidth", SWEET_SPOT)
	player:SetAttribute("LockpickPeriod", PERIOD)
	player:SetAttribute("LockpickMisses", 0)
	player:SetAttribute("LockpickStart", entry.startedAt)
end

-- Cursor position (0..1, bouncing) at server time `now`.
local function cursorAt(entry: Picking, now: number): number
	local t = ((now - entry.startedAt) / PERIOD) % 2
	return if t <= 1 then t else 2 - t
end

local function onPress(player: Player)
	if not canPress(player) then
		return
	end
	local entry = picking[player]
	if not entry then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if
		not root
		or not MovementGuard.withinRange(player, entry.door.Position, Maps.InteractRange + 4)
		or not canEnter(player, entry.building)
	then
		clearPicking(player)
		return
	end
	local cursor = cursorAt(entry, workspace:GetServerTimeNow())
	if cursor >= entry.target - LATENCY and cursor <= entry.target + SWEET_SPOT + LATENCY then
		clearPicking(player)
		if InventoryService:TakeFromBagWhere(player, isLockpick) then
			BreakInService:OpenBy(player, entry.building, "picked the lock of")
		end
		return
	end
	entry.misses += 1
	player:SetAttribute("LockpickMisses", entry.misses)
	if entry.misses >= MAX_MISSES then
		clearPicking(player)
		InventoryService:TakeFromBagWhere(player, isLockpick)
		Notify:FireClient(player, Text.get("Entry.YourLockpickBroke"), "bad")
	end
end

local function onBreach(player: Player, building: Model, door: BasePart)
	if not canEnter(player, building) then
		return
	end
	if not InventoryService:TakeFromBagWhere(player, isBreachCharge) then
		Notify:FireClient(player, Text.get("Entry.YouNeedABreach"), "bad")
		return
	end
	if BreakInService:OpenBy(player, building, "blasted open") and AIService then
		AIService:Alert(door.Position, LOUD_RADIUS, player) -- loud
		if ConstableService then
			ConstableService:Alarm(door.Position, player, "a loud break-in")
		end
	end
end

local function onKey(player: Player, building: Model)
	if not canEnter(player, building) then
		return
	end
	local buildingType = building:GetAttribute("BuildingType")
	local key = InventoryService:TakeFromBagWhere(player, function(template)
		return template.kind == "Key" and template.opens == buildingType
	end)
	if not key then
		Notify:FireClient(player, Text.get("Entry.YouDontHaveThe"), "bad")
		return
	end
	BreakInService:OpenBy(player, building, "unlocked")
end

local function addDoorPrompts(building: Model, door: BasePart)
	local pick = Prompts.create(door, {
		actionText = "Pick lock",
		objectText = "Lockpick",
		maxDistance = Maps.InteractRange,
		keyCode = Enum.KeyCode.R,
	})
	pick:SetAttribute("Entry", "Lockpick")
	Prompts.onTriggered(pick, function(player)
		startPicking(player, building, door)
	end)
	local breach = Prompts.create(door, {
		actionText = "Breach",
		objectText = "Breach Charge",
		maxDistance = Maps.InteractRange,
		keyCode = Enum.KeyCode.T,
	})
	breach:SetAttribute("Entry", "Breach")
	Prompts.onTriggered(breach, function(player)
		onBreach(player, building, door)
	end)
	local key = Prompts.create(
		door,
		{ actionText = "Unlock", objectText = "Key", maxDistance = Maps.InteractRange, keyCode = Enum.KeyCode.F }
	)
	key:SetAttribute("Entry", "Key")
	key:SetAttribute("Opens", building:GetAttribute("BuildingType"))
	Prompts.onTriggered(key, function(player)
		onKey(player, building)
	end)
	-- Hide them all once the building is open
	local function sync()
		local open = building:GetAttribute("Open") == true
		pick.Enabled, breach.Enabled, key.Enabled = not open, not open, not open
	end
	building:GetAttributeChangedSignal("Open"):Connect(sync)
	sync()
end

-- 0.49 CH01 F13: where a climb through a window lands. The window's thinnest
-- axis is the wall normal; the landing is WINDOW_INSIDE studs along it on
-- the side of `center` (the building's floor), facing into the room. Pure.
function EntryService.windowLanding(windowCFrame: CFrame, windowSize: Vector3, center: Vector3): CFrame
	local axis = windowCFrame.RightVector
	local thinnest = windowSize.X
	if windowSize.Y < thinnest then
		axis, thinnest = windowCFrame.UpVector, windowSize.Y
	end
	if windowSize.Z < thinnest then
		axis = windowCFrame.LookVector
	end
	local flat = Vector3.new(axis.X, 0, axis.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(center.X - windowCFrame.Position.X, 0, center.Z - windowCFrame.Position.Z)
	end
	local inward = flat.Unit
	local toCenter = Vector3.new(center.X - windowCFrame.Position.X, 0, center.Z - windowCFrame.Position.Z)
	if inward:Dot(toCenter) < 0 then
		inward = -inward
	end
	local landing = windowCFrame.Position + inward * WINDOW_INSIDE - Vector3.new(0, WINDOW_DROP, 0)
	return CFrame.lookAt(landing, landing + inward)
end

-- The building's floor centre (its Floor part, else the model's box).
local function floorCenter(building: Model): Vector3
	local floor = building:FindFirstChild("Floor")
	if floor and floor:IsA("BasePart") then
		return floor.CFrame.Position
	end
	return building:GetBoundingBox().Position
end

-- The climb: consent (a Ghost's first burglary), open the building, land
-- inside. True when the player is in. `prompt` (when given) re-checks range
-- for a consent retry.
local function climbIn(player: Player, building: Model, window: BasePart, prompt: ProximityPrompt?): boolean
	if not canEnter(player, building) then
		return false
	end
	local typeName = building:GetAttribute("BuildingType")
	local def = if typeof(typeName) == "string" then (MapBuildings :: any)[typeName] else nil
	local name = if def and typeof(def.displayName) == "string" then def.displayName else building.Name
	if
		CrimeConsentService
		and not CrimeConsentService:Commit(player, "burglary", `climbed into a {name}`, function()
			if prompt and not Prompts.inRange(player, prompt) then
				return false
			end
			return climbIn(player, building, window, prompt)
		end)
	then
		return false
	end
	if not BreakInService:OpenBy(player, building, "climbed into") then
		return false
	end
	local character = player.Character
	if character and character:FindFirstChild("HumanoidRootPart") then
		local landing = EntryService.windowLanding(window.CFrame, window.Size, floorCenter(building))
		MovementGuard.teleported(player, landing.Position)
		character:PivotTo(landing)
	end
	return true
end
EntryService._climbIn = climbIn -- tests only

local function addWindow(building: Model, window: BasePart)
	local prompt = Prompts.create(window, {
		actionText = "Climb in",
		objectText = "Window",
		holdDuration = WINDOW_SECONDS,
		holdKind = "BreakIn",
		maxDistance = Maps.InteractRange,
	})
	Prompts.onTriggered(prompt, function(player)
		climbIn(player, building, window, prompt)
	end)
	local function sync()
		prompt.Enabled = building:GetAttribute("Open") ~= true
	end
	building:GetAttributeChangedSignal("Open"):Connect(sync)
	sync()
end

local function register(instance: Instance)
	if not instance:IsA("Model") then
		return
	end
	local door = instance:FindFirstChild("Door")
	if door and door:IsA("BasePart") then
		addDoorPrompts(instance, door)
	end
	for _, descendant in instance:GetDescendants() do
		if descendant:IsA("BasePart") and descendant.Name == "Window" then
			addWindow(instance, descendant)
		end
	end
end

function EntryService:Init(registry)
	BreakInService = registry.BreakInService
	InventoryService = registry.InventoryService
	AIService = registry.AIService
	ConstableService = registry.ConstableService
	RaidService = registry.RaidService
	CrimeConsentService = registry.CrimeConsentService
end

function EntryService:Start()
	Net.get("RequestLockpickPress").OnServerEvent:Connect(onPress)
	Net.get("RequestLockpickCancel").OnServerEvent:Connect(function(player)
		if canPress(player) then
			clearPicking(player)
		end
	end)
	-- After BreakInService registered the building (it sets up the Door)
	task.defer(function()
		CollectionService:GetInstanceAddedSignal(MapTags.Building):Connect(function(instance)
			task.defer(register, instance)
		end)
		for _, instance in CollectionService:GetTagged(MapTags.Building) do
			register(instance)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		picking[player] = nil
	end)
end

return EntryService
