--!strict
-- Owner of the runtime state of marked world fixtures (0.47A GDE-G02
-- noncombat utility magic). A fixture is a BasePart tagged MagicFixture
-- (Shared/Util/MapTags) with attribute Fixture = a Config/Fixtures.Kinds key;
-- the six utility spells (Spells/Utility mode "Fixture") call Use. Rules are
-- pure in Shared/Util/FixtureRules, numbers in Config/Fixtures.
--
-- Use re-checks everything: tag + kind, range from the caster's root to the
-- nearest point of the part, line of sight from the eye, access (Access
-- "public" by default; "private" only when StateService says the caster may
-- already loot and BreakInService says the fixture's building is open). It
-- never commits a crime, never affects another player and never changes an
-- inventory. State lives in the fixture's attributes (replicated):
--   Illuminate  LitUntil (server time); a PointLight on the child "Lamp" (or the part)
--   Levitate    Sockets ("A,B,C": sibling parts of its Model, in order), Socket (index);
--               Model attributes Solution (socket name) and Solved. Solving reveals the
--               Model's parts with HiddenUntilSolved = true and adds their PendingTag
--               (e.g. "Container": LootService registers the hidden cache). Solved stays solved.
--   Detect      Clue (Config/Strings key) shown to the caster only (FixtureClue remote)
--   Restore     RepairSteps, Repaired, Broken; when whole, Model parts named "Broken" hide
--               and parts named "Mended" appear (e.g. a footbridge)
--   RuneRead    Rune (Config/Runes id): first read grants unlock "Rune_<id>" (once ever)
--   Ground      Charged, Steps, Grounded; while charged the Model's parts named "Barrier"
--               block the way and the conductor sparks. Charges on a timer (Config/Fixtures.Charge).
-- Parts hidden / shown keep their look in attribute ShownTransparency (default 0).
-- Hook for later chapters (quests, events): OnUsed(callback(player, kind, part)).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage.Shared
local Net = require(Shared.Net)
local Text = require(Shared.Util.Text)
local MapTags = require(Shared.Util.MapTags)
local FixtureRules = require(Shared.Util.FixtureRules)
local Fixtures = require(Shared.Config.Fixtures)
local Runes = require(Shared.Config.Runes)

local FixtureService = {}
-- Place-specific services this one uses when they exist (nil elsewhere). Loader enforces it.
FixtureService.OptionalDependencies = { "StateService", "BreakInService" }

local StateService: any -- Map only
local BreakInService: any -- Map only
local UnlockService: any

local Notify = Net.get("Notify")
local FixtureClue = Net.get("FixtureClue")

type Handler = (player: Player, part: BasePart) -> (boolean, string?)

local usedCallbacks: { (Player, string, BasePart) -> () } = {}
local moving: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local registered: { [BasePart]: boolean } = setmetatable({}, { __mode = "k" }) :: any
local rng = Random.new()

local function tell(player: Player, key: string, values: { [string]: any }?)
	Notify:FireClient(player, if values then Text.format(key, values) else Text.get(key), "info")
end

local function setShown(part: BasePart, shown: boolean)
	local look = part:GetAttribute("ShownTransparency")
	part.Transparency = if shown then (if type(look) == "number" then look else 0) else 1
	part.CanCollide = shown
	part.CanQuery = shown
	part.CanTouch = shown
end

local function modelParts(part: BasePart, name: string): { BasePart }
	local out: { BasePart } = {}
	local model = part.Parent
	if model and model:IsA("Model") then
		for _, child in model:GetDescendants() do
			if child:IsA("BasePart") and child.Name == name then
				table.insert(out, child)
			end
		end
	end
	return out
end

-- Every living character's root (players and NPCs): Lift Fixture never moves people.
local function occupied(cframe: CFrame, size: Vector3): boolean
	local roots: { BasePart } = {}
	for _, player in Players:GetPlayers() do
		local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(roots, root)
		end
	end
	for _, model in CollectionService:GetTagged(MapTags.Npc) do
		local root = model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(roots, root)
		end
	end
	for _, root in roots do
		if FixtureRules.distanceToBox(cframe:PointToObjectSpace(root.Position), size) <= Fixtures.OccupiedPadding then
			return true
		end
	end
	return false
end

local function hasSight(character: Model, eye: Vector3, part: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character }
	local result = workspace:Raycast(eye, part.Position - eye, params)
	return result == nil or result.Instance == part or result.Instance:IsDescendantOf(part)
end

local function access(player: Player, part: BasePart): (boolean, string?)
	local canLoot = StateService ~= nil and StateService:CanLoot(player) == true
	local building = BreakInService and BreakInService:GetBuildingOf(part)
	local open = building ~= nil and BreakInService:IsOpen(building) == true
	return FixtureRules.access(part:GetAttribute("Access"), canLoot, open)
end

---------------------------------------------------------------------------
-- Kinds
---------------------------------------------------------------------------

local function setLit(part: BasePart, lit: boolean)
	local lamp = part:FindFirstChild("Lamp")
	local glow: BasePart = if lamp and lamp:IsA("BasePart") then lamp else part
	local light = glow:FindFirstChild("FixtureLight") :: PointLight?
	if not light then
		local made = Instance.new("PointLight")
		made.Name = "FixtureLight"
		made.Brightness = Fixtures.Light.brightness
		made.Range = Fixtures.Light.range
		made.Color = Fixtures.Light.color
		made.Shadows = true
		made.Parent = glow
		light = made
	end
	(light :: PointLight).Enabled = lit
	if glow ~= part then
		glow.Material = if lit then Enum.Material.Neon else Enum.Material.Glass
	end
end

local function illuminate(player: Player, part: BasePart): (boolean, string?)
	local now = workspace:GetServerTimeNow()
	local untilTime = FixtureRules.litUntil(now, part:GetAttribute("LitUntil"))
	part:SetAttribute("LitUntil", untilTime)
	setLit(part, true)
	task.delay(untilTime - now, function()
		if part.Parent and part:GetAttribute("LitUntil") == untilTime then
			part:SetAttribute("LitUntil", nil)
			setLit(part, false)
		end
	end)
	tell(player, "Fixture.LanternLit", { seconds = Fixtures.LightSeconds })
	return true
end

local function reveal(model: Model)
	for _, child in model:GetDescendants() do
		if child:IsA("BasePart") and child:GetAttribute("HiddenUntilSolved") == true then
			child:SetAttribute("HiddenUntilSolved", false)
			setShown(child, true)
			local tag = child:GetAttribute("PendingTag")
			if type(tag) == "string" and tag ~= "" then
				CollectionService:AddTag(child, tag)
			end
		end
	end
end

local function levitate(player: Player, part: BasePart): (boolean, string?)
	if moving[part] then
		return false, "Fixture.Moving"
	end
	local model = part.Parent
	if not model or not model:IsA("Model") then
		return false, "Fixture.NoSockets"
	end
	if model:GetAttribute("Solved") == true then
		return false, "Fixture.AlreadySolved"
	end
	local index, name =
		FixtureRules.nextSocket(FixtureRules.parseSockets(part:GetAttribute("Sockets")), part:GetAttribute("Socket"))
	local socket = name and model:FindFirstChild(name)
	if not index or not socket or not socket:IsA("BasePart") then
		return false, "Fixture.NoSockets"
	end
	local target = CFrame.new(socket.Position + Vector3.new(0, socket.Size.Y / 2 + part.Size.Y / 2, 0))
		* part.CFrame.Rotation
	-- the whole glide (start, path, destination) must be clear of characters
	local from, to = part.Position, target.Position
	local sweep = Vector3.new(math.abs(to.X - from.X), math.abs(to.Y - from.Y), math.abs(to.Z - from.Z))
	if occupied(CFrame.new((from + to) / 2), sweep + part.Size) then
		return false, "Fixture.Occupied"
	end
	moving[part] = true
	part:SetAttribute("Socket", index)
	part.CanCollide = false -- never shoves anyone who steps in mid-glide
	local tween = TweenService:Create(
		part,
		TweenInfo.new(Fixtures.LiftSeconds, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = target }
	)
	local solved = name == model:GetAttribute("Solution")
	if solved then
		model:SetAttribute("Solved", true)
	end
	tween.Completed:Once(function()
		moving[part] = nil
		part.CanCollide = true
		if solved then
			reveal(model)
		end
	end)
	tween:Play()
	tell(player, if solved then "Fixture.Solved" else "Fixture.Lifted")
	return true
end

local function clueAbove(part: BasePart): Vector3
	return part.Position + Vector3.new(0, part.Size.Y / 2 + 2, 0)
end

local function detect(player: Player, part: BasePart): (boolean, string?)
	local clue = part:GetAttribute("Clue")
	if type(clue) ~= "string" or clue == "" then
		return false, "Fixture.NoClue"
	end
	FixtureClue:FireClient(player, clueAbove(part), clue, Fixtures.ClueSeconds, nil)
	return true
end

local function restore(player: Player, part: BasePart): (boolean, string?)
	local done, whole, needed = FixtureRules.repair(part:GetAttribute("Repaired"), part:GetAttribute("RepairSteps"))
	if not done then
		return false, "Fixture.AlreadyMended"
	end
	part:SetAttribute("Repaired", done)
	if whole then
		part:SetAttribute("Broken", false)
		for _, broken in modelParts(part, "Broken") do
			setShown(broken, false)
		end
		for _, mended in modelParts(part, "Mended") do
			setShown(mended, true)
		end
		tell(player, "Fixture.Mended")
	else
		tell(player, "Fixture.RepairStep", { done = done, needed = needed })
	end
	return true
end

local function runeRead(player: Player, part: BasePart): (boolean, string?)
	local id = part:GetAttribute("Rune")
	local rune = if type(id) == "string" then Runes.ById[id] else nil
	if not rune then
		return false, "Fixture.UnknownRune"
	end
	-- once ever: UnlockService:Grant is a no-op (no message) when it is already known
	UnlockService:Grant(
		player,
		Runes.UnlockPrefix .. rune.id,
		Text.format("Fixture.RuneLearned", { title = Text.get(rune.title) })
	)
	FixtureClue:FireClient(player, clueAbove(part), rune.text, Fixtures.RuneSeconds, rune.title)
	return true
end

local function sparks(part: BasePart): ParticleEmitter
	local existing = part:FindFirstChild("FixtureSparks")
	if existing and existing:IsA("ParticleEmitter") then
		return existing
	end
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "FixtureSparks"
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 220, 255))
	emitter.LightEmission = 1
	emitter.Rate = 25
	emitter.Lifetime = NumberRange.new(0.2, 0.5)
	emitter.Speed = NumberRange.new(6, 12)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Size = NumberSequence.new(0.25)
	emitter.Enabled = false
	emitter.Parent = part
	return emitter
end

local function setCharged(part: BasePart, charged: boolean)
	part:SetAttribute("Charged", charged)
	part:SetAttribute("Grounded", 0)
	sparks(part).Enabled = charged
	for _, barrier in modelParts(part, "Barrier") do
		setShown(barrier, charged)
	end
end

local function ground(player: Player, part: BasePart): (boolean, string?)
	local done, settled, steps =
		FixtureRules.ground(part:GetAttribute("Charged"), part:GetAttribute("Grounded"), part:GetAttribute("Steps"))
	if not done then
		return false, "Fixture.NotCharged"
	end
	if settled then
		setCharged(part, false)
		tell(player, "Fixture.Grounded")
	else
		part:SetAttribute("Grounded", done)
		tell(player, "Fixture.GroundStep", { done = done, steps = steps })
	end
	return true
end

-- A conductor's own cycle: charged for Charge.duration (or until grounded),
-- then quiet for 240-360 s, then charged again.
local function conductorCycle(part: BasePart)
	local charge = Fixtures.Charge
	local first = true
	while part:IsDescendantOf(workspace) do
		if not (first and charge.startCharged) then
			task.wait(FixtureRules.nextChargeIn(rng:NextNumber()))
			if not part:IsDescendantOf(workspace) then
				return
			end
		end
		first = false
		setCharged(part, true)
		local deadline = os.clock() + charge.duration
		while part:GetAttribute("Charged") == true and os.clock() < deadline and part:IsDescendantOf(workspace) do
			task.wait(1)
		end
		if part:GetAttribute("Charged") == true then
			setCharged(part, false)
		end
	end
end

local HANDLERS: { [string]: Handler } = {
	Illuminate = illuminate,
	Levitate = levitate,
	Detect = detect,
	Restore = restore,
	RuneRead = runeRead,
	Ground = ground,
}

local function register(instance: Instance)
	if not instance:IsA("BasePart") or registered[instance] then
		return
	end
	local kind = instance:GetAttribute("Fixture")
	if not FixtureRules.isKind(kind) then
		warn(`[FixtureService] {instance:GetFullName()} needs a Fixture attribute from Config/Fixtures.Kinds`)
		return
	end
	registered[instance] = true
	if kind == "Illuminate" then
		setLit(instance, false)
	elseif kind == "Ground" then
		task.spawn(conductorCycle, instance)
	end
end

---------------------------------------------------------------------------
-- Public API
---------------------------------------------------------------------------

-- The fixture `instance` belongs to (itself or the nearest tagged ancestor).
function FixtureService:Resolve(instance: Instance?): BasePart?
	local current = instance
	while current and current ~= workspace do
		if current:IsA("BasePart") and CollectionService:HasTag(current, MapTags.MagicFixture) then
			return current
		end
		current = current.Parent
	end
	return nil
end

-- A fixture spell lands on `part`. Returns ok, or false + a Config/Strings
-- reason key. Nothing changes unless every check passes.
function FixtureService:Use(player: Player, part: BasePart, kind: string, range: number?): (boolean, string?)
	if not part:IsDescendantOf(workspace) or not CollectionService:HasTag(part, MapTags.MagicFixture) then
		return false, "Fixture.NoTarget"
	end
	local handler = HANDLERS[kind]
	if not handler or part:GetAttribute("Fixture") ~= kind then
		return false, "Fixture.WrongKind"
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if not character or not root or not root:IsA("BasePart") then
		return false, "Fixture.NoTarget"
	end
	local distance = FixtureRules.distanceToBox(part.CFrame:PointToObjectSpace(root.Position), part.Size)
	if not FixtureRules.inReach(distance, range) then
		return false, "Fixture.TooFar"
	end
	if not hasSight(character, root.Position + Vector3.new(0, 1.5, 0), part) then
		return false, "Fixture.NoSight"
	end
	local allowed, why = access(player, part)
	if not allowed then
		return false, why
	end
	local ok, reason = handler(player, part)
	if ok then
		for _, callback in usedCallbacks do
			task.spawn(callback, player, kind, part)
		end
	end
	return ok, reason
end

-- Runs callback(player, kind, part) after every successful fixture spell.
function FixtureService:OnUsed(callback: (Player, string, BasePart) -> ())
	table.insert(usedCallbacks, callback)
end

function FixtureService:Init(registry)
	StateService = registry.StateService
	BreakInService = registry.BreakInService
	UnlockService = registry.UnlockService
end

function FixtureService:Start()
	CollectionService:GetInstanceAddedSignal(MapTags.MagicFixture):Connect(register)
	for _, instance in CollectionService:GetTagged(MapTags.MagicFixture) do
		register(instance)
	end
end

return FixtureService
