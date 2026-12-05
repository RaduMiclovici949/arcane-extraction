--!strict
-- 0.48 Adaptive spell targeting, client side (FA-0.48-02, contract C-TGT;
-- flag Targeting048: off = this controller does nothing and InputController
-- keeps the 0.3 behaviour). Rules: Shared/Util/TargetSelect, data:
-- Config/Targeting. Design note: docs/audits/0.48/TARGETING.md.
--
-- What it does:
--   * follows the selected hotbar spell (InputController:OnSlotChanged,
--     the Loadout attribute) and resolves its targeting profile; selecting
--     never casts
--   * every Selection.update seconds, gathers candidates of the classes that
--     profile works on, ONLY from what this client can see: replicated,
--     on screen, not concealed (Invisible / Glamour / Hidden / transparent /
--     HiddenUntilSolved) and in line of sight (a raycast from the camera;
--     smoke clouds and walls block it). Undiscovered secrets are never
--     candidates: hidden glyph anchors are not a target class at all.
--   * keeps one soft or locked target (TargetSelect.step: hysteresis, dwell,
--     invalidation on death / range / sight / ineligibility / leaving)
--   * shows ONE Highlight (occluded, never through walls) in a soft colour
--     from the colour-blind palette, plus a shape glyph (colour-independent)
--   * Assist(aim): bends the aim point toward the target's CURRENT position
--     inside a cone (no lead prediction). RequestCast stays intent; the
--     server validates and resolves every hit.
--   * area spells: a ground preview that may centre on the target until the
--     cast is committed (press = place, release = commit, cancel = nothing)
--   * inputs: lock / release and switch keys (Settings), middle mouse lock,
--     right mouse cancels a placement, gamepad L2 / R3, touch: tap a target
--     to lock it, TouchActions Lock / Next / Cancel buttons
--   * camera and aim sensitivity (PX06-16): UserInputService
--     .MouseDeltaSensitivity = camera x (aim while holding / placing)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Spells = require(Shared.Config.Spells)
local Targeting = require(Shared.Config.Targeting)
local TargetSelect = require(Shared.Util.TargetSelect)
local SettingsRules = require(Shared.Util.SettingsRules)
local FeatureFlags = require(Shared.Util.FeatureFlags)
local Loadout = require(Shared.Util.Loadout)
local MapTags = require(Shared.Util.MapTags)
local Projectile = require(Shared.Util.Projectile)
local Text = require(Shared.Util.Text)
local AimAssist = require(script.Parent.Parent.Parent.Util.AimAssist)
local TouchActions = require(script.Parent.Parent.Parent.Util.TouchActions)

local LocalPlayer = Players.LocalPlayer

local TargetingController = {}

local InputController: any
local SettingsController: any

type Entry = {
	id: string,
	class: string,
	model: Instance, -- what the highlight outlines
	part: BasePart, -- the point aimed at
	candidate: TargetSelect.Candidate,
	screen: Vector2,
	onScreen: boolean,
}

local CONCEALING = { Invisible = true, Glamour = true }
local MAX_SIGHT_CHECKS = 12 -- raycasts per scan ([DEFAULT] 0.48 autonomous design)
local GROUND_PROBE = 60

local idByInstance: { [Instance]: string } = setmetatable({}, { __mode = "k" }) :: any
local idCounter = 0
local selection = TargetSelect.new()
local resolved: TargetSelect.Resolved? = nil
local resolvedSpell: Spells.SpellDef? = nil
local entries: { [string]: Entry } = {}
local list: { TargetSelect.Candidate } = {}
local lastScan = 0
local placement: TargetSelect.Placement? = nil
local placementTarget: string? = nil -- the target a placement started on (held until commit)
local prefs: { [string]: any } = {}
local lastSensitivity: number? = nil

local highlight: Highlight? = nil
local glyph: BillboardGui? = nil
local preview: BasePart? = nil

local function enabled(): boolean
	return FeatureFlags.isEnabled("Targeting048")
end

local function idOf(instance: Instance): string
	local id = idByInstance[instance]
	if not id then
		idCounter += 1
		id = `t{idCounter}`
		idByInstance[instance] = id
	end
	return id
end

local function device(): string
	if UserInputService.TouchEnabled and not UserInputService.MouseEnabled then
		return "Touch"
	end
	if string.sub(UserInputService:GetLastInputType().Name, 1, 7) == "Gamepad" then
		return "Gamepad"
	end
	return "Mouse"
end

local function mode(): string
	return TargetSelect.modeOf(prefs, device() == "Touch")
end

local function myRoot(): BasePart?
	local character = LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function selectedSpell(): Spells.SpellDef?
	local slot = InputController:GetSelectedSlot()
	local id = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)[slot]
	return if id and id ~= "" then Spells[id] else nil
end

local function spellInSlot(slot: number): Spells.SpellDef?
	local id = Loadout.decode(LocalPlayer:GetAttribute("Loadout") :: string?)[slot]
	return if id and id ~= "" then Spells[id] else nil
end

---------------------------------------------------------------------------
-- What this client can see
---------------------------------------------------------------------------

local function statusConceals(humanoid: Humanoid?): boolean
	local raw = humanoid and humanoid:GetAttribute("Status")
	if typeof(raw) ~= "string" then
		return false
	end
	for _, id in string.split(raw, ",") do
		if CONCEALING[id] then
			return true
		end
	end
	return false
end

local function concealed(model: Instance, part: BasePart, humanoid: Humanoid?): boolean
	if model:GetAttribute("Hidden") == true or part:GetAttribute("Hidden") == true then
		return true
	end
	if model:GetAttribute("HiddenUntilSolved") == true or part:GetAttribute("HiddenUntilSolved") == true then
		return true
	end
	if humanoid then
		if statusConceals(humanoid) then
			return true
		end
		local head = model:FindFirstChild("Head")
		if head and head:IsA("BasePart") and head.Transparency >= 0.9 then
			return true -- made invisible by the server
		end
		return false
	end
	return part.Transparency >= 0.95
end

local function squadIds(): { [number]: boolean }
	local out: { [number]: boolean } = {}
	local raw = LocalPlayer:GetAttribute("SquadMembers")
	if typeof(raw) == "string" then
		for _, entry in string.split(raw, ",") do
			local id = tonumber(string.match(entry, "^(%d+)"))
			if id then
				out[id] = true
			end
		end
	end
	return out
end

local function dueling(other: Player): boolean
	local match = LocalPlayer:GetAttribute("DuelMatch")
	return match ~= nil
		and other:GetAttribute("DuelMatch") == match
		and other:GetAttribute("DuelSide") ~= LocalPlayer:GetAttribute("DuelSide")
		and other:GetAttribute("DuelOut") ~= true
		and LocalPlayer:GetAttribute("DuelOut") ~= true
end

type Raw = { id: string, class: string, model: Instance, part: BasePart, info: TargetSelect.Info }

local function humanoidInfo(class: string, model: Model, humanoid: Humanoid, root: BasePart): TargetSelect.Info
	return {
		class = class,
		alive = humanoid.Health > 0,
		concealed = concealed(model, root, humanoid),
		protected = humanoid:GetAttribute("EncounterProtected") == true
			or model:GetAttribute("EncounterProtected") == true,
		healthShare = if humanoid.MaxHealth > 0 then humanoid.Health / humanoid.MaxHealth else 1,
	}
end

local function gather(r: TargetSelect.Resolved, root: BasePart): { Raw }
	local out: { Raw } = {}
	local reach = r.range * Targeting.Selection.rangeMargin + 5
	local function near(position: Vector3): boolean
		return (position - root.Position).Magnitude <= reach
	end
	local myState = LocalPlayer:GetAttribute("RunState") :: string?
	local squad = squadIds()

	local function addHumanoid(class: string, model: Instance, hostile: boolean?)
		if not model:IsA("Model") then
			return
		end
		local hrp = model:FindFirstChild("HumanoidRootPart")
		if not hrp or not hrp:IsA("BasePart") or not near(hrp.Position) then
			return -- cheap distance check first (many townsfolk)
		end
		local humanoid = model:FindFirstChildOfClass("Humanoid")
		if not humanoid then
			return
		end
		local id = idOf(model)
		if hostile == false and id ~= selection.current then
			return -- not offered (townsfolk, Ghosts...); kept only to invalidate
		end
		local info = humanoidInfo(class, model, humanoid, hrp)
		info.hostile = hostile
		table.insert(out, { id = id, class = class, model = model :: Instance, part = hrp, info = info })
	end

	if r.classes.Player then
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer and other.Character then
				local hostile = TargetSelect.hostilePlayer(
					myState,
					other:GetAttribute("RunState") :: string?,
					squad[other.UserId] == true,
					dueling(other)
				)
				addHumanoid("Player", other.Character, hostile)
			end
		end
	end
	if r.classes.Player or r.classes.Npc then
		for _, model in CollectionService:GetTagged(MapTags.Npc) do
			local decoyOf = model:GetAttribute("DecoyOf")
			if typeof(decoyOf) == "number" then
				-- an enemy's decoy is offered exactly like its caster
				local owner = Players:GetPlayerByUserId(decoyOf)
				if r.classes.Player and owner and owner ~= LocalPlayer then
					local hostile = TargetSelect.hostilePlayer(
						myState,
						owner:GetAttribute("RunState") :: string?,
						squad[owner.UserId] == true,
						dueling(owner)
					)
					addHumanoid("Player", model, hostile)
				end
			elseif r.classes.Npc and not Players:GetPlayerFromCharacter(model) then
				local hostile = TargetSelect.hostileNpc(
					myState,
					model:GetAttribute("LegalHunt") == true,
					CollectionService:HasTag(model, MapTags.Guard),
					model:GetAttribute("TrainingDummy") == true
				)
				addHumanoid("Npc", model, hostile)
			end
		end
	end
	if r.classes.Ally then
		for _, other in Players:GetPlayers() do
			if other ~= LocalPlayer and squad[other.UserId] and other.Character then
				addHumanoid("Ally", other.Character, nil)
			end
		end
	end
	local function addPart(class: string, part: Instance, model: Instance, info: TargetSelect.Info)
		if part:IsA("BasePart") and near(part.Position) then
			table.insert(out, { id = idOf(part), class = class, model = model, part = part, info = info })
		end
	end
	if r.classes.Fixture then
		for _, part in CollectionService:GetTagged(MapTags.MagicFixture) do
			if part:IsA("BasePart") then
				local parent = part.Parent
				local private = part:GetAttribute("Access") == "private"
				addPart("Fixture", part, part, {
					class = "Fixture",
					alive = true,
					concealed = concealed(parent or part, part, nil),
					fixtureKind = part:GetAttribute("Fixture") :: string?,
					-- a solved puzzle, or a private fixture you may not use yet
					-- (the server re-checks access: FixtureService)
					solved = (parent ~= nil and parent:GetAttribute("Solved") == true)
						or (private and myState ~= "Red"),
				})
			end
		end
	end
	if r.classes.Door then
		for _, building in CollectionService:GetTagged(MapTags.Building) do
			local door = building:FindFirstChild("Door")
			if door and door:IsA("BasePart") then
				addPart("Door", door, door, {
					class = "Door",
					alive = true,
					concealed = concealed(building, door, nil),
					locked = building:GetAttribute("Open") ~= true,
				})
			end
		end
	end
	if r.classes.Container then
		for _, part in CollectionService:GetTagged(MapTags.Container) do
			if part:IsA("BasePart") then
				addPart("Container", part, part, {
					class = "Container",
					alive = true,
					concealed = concealed(part.Parent or part, part, nil),
				})
			end
		end
	end
	if r.classes.Crossing then
		for _, part in CollectionService:GetTagged(MapTags.SpellCrossing) do
			if part:IsA("BasePart") then
				addPart("Crossing", part, part, {
					class = "Crossing",
					alive = true,
					concealed = concealed(part.Parent or part, part, nil),
					crossingKind = part:GetAttribute("Crossing") :: string?,
				})
			end
		end
	end
	return out
end

-- In line of sight from the camera (walls and smoke clouds block it).
local function inSight(camera: Camera, model: Instance, part: BasePart): boolean
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { LocalPlayer.Character :: Instance, camera }
	local from = camera.CFrame.Position
	local result = workspace:Raycast(from, part.Position - from, params)
	if not result then
		return true
	end
	local hit = result.Instance
	return hit == part or hit == model or hit:IsDescendantOf(model)
end

local function strengthFor(class: string?): (TargetSelect.Strength, string)
	local r = resolved :: TargetSelect.Resolved
	local context = TargetSelect.contextOf(r, class)
	return TargetSelect.strength(device(), context, mode(), prefs.TargetStrength), context
end

local function opts(): TargetSelect.Opts
	local r = resolved :: TargetSelect.Resolved
	local base = strengthFor(nil)
	return { range = r.range, acquire = base.acquire, auto = mode() == "Assisted" }
end

local function scan(now: number)
	local r = resolved
	local root = myRoot()
	local camera = workspace.CurrentCamera
	table.clear(entries)
	table.clear(list)
	if not r or not next(r.classes) or not root or not camera or mode() == "Manual" then
		return
	end
	local aimScreen = InputController:GetAimScreenPoint()
	local ray = camera:ViewportPointToRay(aimScreen.X, aimScreen.Y)
	local raws = gather(r, root)
	for _, raw in raws do
		local eligible = TargetSelect.eligible(r, raw.info)
		local point, onScreen = camera:WorldToViewportPoint(raw.part.Position)
		local acquire = strengthFor(raw.class).acquire
		local candidate: TargetSelect.Candidate = {
			id = raw.id,
			class = raw.class,
			angle = TargetSelect.angleBetween(ray.Direction, raw.part.Position - ray.Origin),
			distance = (raw.part.Position - root.Position).Magnitude,
			visible = false,
			eligible = eligible,
			acquire = acquire,
		}
		entries[raw.id] = {
			id = raw.id,
			class = raw.class,
			model = raw.model,
			part = raw.part,
			candidate = candidate,
			screen = Vector2.new(point.X, point.Y),
			onScreen = onScreen and point.Z > 0,
		}
		table.insert(list, candidate)
	end
	-- line of sight only for the few that matter (nearest to the aim first)
	table.sort(list, function(a, b)
		return a.angle < b.angle
	end)
	local checks = 0
	for _, candidate in list do
		local entry = entries[candidate.id]
		local worth = candidate.eligible
			and entry.onScreen
			and candidate.distance <= r.range * Targeting.Selection.rangeMargin
		if worth and (checks < MAX_SIGHT_CHECKS or candidate.id == selection.current) then
			checks += 1
			candidate.visible = inSight(camera, entry.model, entry.part)
		end
	end
	TargetSelect.step(selection, list, now, opts())
end

---------------------------------------------------------------------------
-- Look: one highlight, one glyph, one preview
---------------------------------------------------------------------------

local function stroke(parent: GuiObject, thickness: number): UIStroke
	local s = Instance.new("UIStroke")
	s.Thickness = thickness
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = parent
	return s
end

local function shape(parent: Instance, name: string, size: number, round: boolean, rotation: number?): (Frame, UIStroke)
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(size, size)
	frame.BackgroundTransparency = 1
	frame.Rotation = rotation or 0
	frame.Visible = false
	if round then
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(1, 0)
		corner.Parent = frame
	end
	local s = stroke(frame, 3)
	frame.Parent = parent
	return frame, s
end

local function ensureVisuals(): (Highlight, BillboardGui)
	local camera = workspace.CurrentCamera
	if not highlight or highlight.Parent == nil then
		local h = Instance.new("Highlight")
		h.Name = "TargetHighlight"
		h.DepthMode = Enum.HighlightDepthMode.Occluded -- never through walls
		h.FillTransparency = 0.88
		h.OutlineTransparency = 0.15
		h.Enabled = false
		h.Parent = camera
		highlight = h
	end
	if not glyph or glyph.Parent == nil then
		local g = Instance.new("BillboardGui")
		g.Name = "TargetGlyph"
		g.Size = UDim2.fromOffset(34, 34)
		g.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
		g.AlwaysOnTop = false -- occluded like the world
		g.LightInfluence = 0
		g.MaxDistance = 300
		g.Enabled = false
		shape(g, "Diamond", 16, false, 45)
		shape(g, "Square", 18, false)
		shape(g, "Ring", 18, true)
		local cross = Instance.new("Frame")
		cross.Name = "Cross"
		cross.AnchorPoint = Vector2.new(0.5, 0.5)
		cross.Position = UDim2.fromScale(0.5, 0.5)
		cross.Size = UDim2.fromOffset(20, 20)
		cross.BackgroundTransparency = 1
		cross.Visible = false
		for _, size in { UDim2.fromOffset(6, 20), UDim2.fromOffset(20, 6) } do
			local bar = Instance.new("Frame")
			bar.AnchorPoint = Vector2.new(0.5, 0.5)
			bar.Position = UDim2.fromScale(0.5, 0.5)
			bar.Size = size
			bar.BorderSizePixel = 0
			bar.Parent = cross
		end
		cross.Parent = g
		local _, lockStroke = shape(g, "Lock", 30, true)
		lockStroke.Thickness = 1.5
		g.Parent = camera
		glyph = g
	end
	return highlight :: Highlight, glyph :: BillboardGui
end

local function hideTarget()
	if highlight then
		highlight.Enabled = false
		highlight.Adornee = nil
	end
	if glyph then
		glyph.Enabled = false
		glyph.Adornee = nil :: any
	end
end

local function showTarget()
	local r = resolved
	local entry = if selection.current then entries[selection.current] else nil
	if not r or not r.highlight or not entry or not entry.candidate.visible then
		hideTarget()
		return
	end
	local h, g = ensureVisuals()
	local color = TargetSelect.colorFor(r.highlight, SettingsRules.palette(prefs.Colorblind))
	h.Adornee = entry.model
	h.OutlineColor = color
	h.FillColor = color
	h.Enabled = prefs.TargetHighlight ~= false
	g.Adornee = entry.part
	g.StudsOffsetWorldSpace = if entry.part.Name == "HumanoidRootPart"
		then Vector3.new(0, 3.4, 0)
		else Vector3.new(0, entry.part.Size.Y / 2 + 1.6, 0)
	local wanted = TargetSelect.glyphFor(r.highlight)
	for _, child in g:GetChildren() do
		if child:IsA("Frame") then
			child.Visible = child.Name == wanted or (child.Name == "Lock" and selection.locked)
			local s = child:FindFirstChildOfClass("UIStroke")
			if s then
				s.Color = color
			end
			for _, bar in child:GetChildren() do
				if bar:IsA("Frame") then
					bar.BackgroundColor3 = color
				end
			end
		end
	end
	g.Enabled = prefs.TargetGlyphs ~= false
end

local function hidePreview()
	if preview then
		preview:Destroy()
		preview = nil
	end
end

local function groundAt(point: Vector3): Vector3
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local ignore: { Instance } = { workspace.CurrentCamera }
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	params.FilterDescendantsInstances = ignore
	local result = workspace:Raycast(point + Vector3.new(0, 3, 0), Vector3.new(0, -GROUND_PROBE, 0), params)
	return if result then result.Position else point
end

-- Where the area spell would land now (and whether it is on the target).
local function placementPoint(): (Vector3?, boolean)
	local r, spell, root = resolved, resolvedSpell, myRoot()
	if not r or not spell or r.preview ~= "Ground" or not root then
		return nil, false
	end
	local aim = InputController:GetRawAimPoint()
	local followed = if placement then placementTarget else selection.current
	local entry = if followed then entries[followed] else nil
	local target = if r.follow
			and mode() ~= "Manual"
			and entry
			and entry.candidate.visible
		then entry.part.Position
		else nil
	local radius = spell.radius or 3
	local p = placement or TargetSelect.newPlacement(target ~= nil)
	local point = TargetSelect.place(p, root.Position, aim, target, r.range, radius)
	return point, p.mode == "Target" and target ~= nil
end

local function showPreview()
	local spell = resolvedSpell
	local point, onTarget = placementPoint()
	if not point or not spell then
		hidePreview()
		return
	end
	local root = myRoot() :: BasePart
	local ground = groundAt(point)
	if not preview then
		local part = Instance.new("Part")
		part.Name = "TargetPreview"
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.Neon
		part.Transparency = 0.7
		if spell.kind == "Wall" then
			part.Shape = Enum.PartType.Block
			part.Size = Vector3.new(spell.length or 10, 0.3, math.max(spell.thickness or 2, 1))
		else
			local diameter = (spell.radius or 3) * 2
			part.Shape = Enum.PartType.Cylinder
			part.Size = Vector3.new(0.3, diameter, diameter)
		end
		part.Parent = workspace.CurrentCamera
		preview = part
	end
	local p = preview :: BasePart
	p.Color = TargetSelect.colorFor(if onTarget then "Hostile" else "Neutral", SettingsRules.palette(prefs.Colorblind))
	if spell.kind == "Wall" then
		local facing = Vector3.new(ground.X - root.Position.X, 0, ground.Z - root.Position.Z)
		local look = if facing.Magnitude > 0.01 then facing.Unit else Vector3.new(0, 0, -1)
		-- the wall runs across your line of sight
		p.CFrame = CFrame.lookAt(ground + Vector3.new(0, 0.2, 0), ground + Vector3.new(0, 0.2, 0) + look)
	else
		p.CFrame = CFrame.new(ground + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	end
end

---------------------------------------------------------------------------
-- Spell changes, inputs, sensitivity
---------------------------------------------------------------------------

local function refreshSpell()
	local spell = selectedSpell()
	if spell == resolvedSpell then
		return
	end
	resolvedSpell = spell
	resolved = if spell then (TargetSelect.resolve(spell)) else nil
	if placement then
		TargetSelect.cancel(placement)
		placement = nil
	end
	hidePreview()
	-- re-evaluate at once: a target the new spell can't use is dropped
	scan(os.clock())
	showTarget()
end

local function touchButtonsVisible()
	if not TouchActions.enabled() then
		return
	end
	local on = enabled() and resolved ~= nil and next(resolved.classes) ~= nil and mode() ~= "Manual"
	TouchActions.setVisible("TargetLock", on)
	TouchActions.setVisible("TargetSwitch", on)
	TouchActions.setVisible("TargetCancel", enabled() and placement ~= nil)
	TouchActions.setTitle(
		"TargetLock",
		Text.get(if selection.locked then "Ui.Targeting.Release" else "Ui.Targeting.Lock")
	)
end

function TargetingController:CancelPlacement()
	if placement then
		TargetSelect.cancel(placement)
		placement = nil
	end
	placementTarget = nil
	hidePreview()
	touchButtonsVisible()
end

local function onLock()
	if not enabled() or not resolved or mode() == "Manual" then
		return
	end
	if placement then
		TargetingController:CancelPlacement()
		return
	end
	if selection.locked then
		TargetSelect.release(selection)
	else
		TargetSelect.lock(selection, list, os.clock(), opts())
	end
	showTarget()
	touchButtonsVisible()
end

local function onSwitch()
	if not enabled() or not resolved or mode() == "Manual" then
		return
	end
	TargetSelect.switch(selection, list, os.clock(), opts(), 1)
	showTarget()
	touchButtonsVisible()
end

local function keyCode(name: any): Enum.KeyCode?
	if typeof(name) ~= "string" or name == "None" then
		return nil
	end
	local ok, code = pcall(function()
		return (Enum.KeyCode :: any)[name]
	end)
	return if ok then code else nil
end

local function bindInputs()
	local function keys(...: Enum.KeyCode?): { Enum.KeyCode }
		local out = {}
		for i = 1, select("#", ...) do
			local code = select(i, ...)
			if code then
				table.insert(out, code)
			end
		end
		return out
	end
	local function onBegin(fn: () -> ())
		return function(_: string, state: Enum.UserInputState, _: InputObject): Enum.ContextActionResult?
			if state == Enum.UserInputState.Begin then
				fn()
			end
			return Enum.ContextActionResult.Pass
		end
	end
	TouchActions.bind(
		"TargetLock",
		Text.get("Ui.Targeting.Lock"),
		4,
		onBegin(onLock),
		table.unpack(keys(keyCode(prefs.Key_TargetLock), Enum.KeyCode.ButtonL2))
	)
	TouchActions.bind(
		"TargetSwitch",
		Text.get("Ui.Targeting.Switch"),
		5,
		onBegin(onSwitch),
		table.unpack(keys(keyCode(prefs.Key_TargetSwitch), Enum.KeyCode.ButtonR3))
	)
	TouchActions.bind(
		"TargetCancel",
		Text.get("Ui.Targeting.Cancel"),
		6,
		onBegin(function()
			TargetingController:CancelPlacement()
		end),
		Enum.KeyCode.ButtonSelect
	)
	touchButtonsVisible()
end

local function applySensitivity()
	local camera = prefs.CameraSensitivity or 1
	local aiming = placement ~= nil or LocalPlayer:GetAttribute("ChannelSpell") ~= nil
	local wanted = camera * (if aiming then prefs.AimSensitivity or 1 else 1)
	if wanted ~= lastSensitivity then
		lastSensitivity = wanted
		UserInputService.MouseDeltaSensitivity = wanted
	end
end

---------------------------------------------------------------------------
-- Public API (InputController)
---------------------------------------------------------------------------

-- The assisted aim point (FA-0.48-02 §1, §5): the player's own aim, bent
-- toward the selected target's current position when it is inside the
-- cone. Unchanged in Manual, for self / direction / ground spells, with no
-- visible target, or with the flag off.
function TargetingController:Assist(aim: Vector3): Vector3
	local r = resolved
	if not enabled() or not r or not r.assist or mode() == "Manual" then
		return aim
	end
	local entry = if selection.current then entries[selection.current] else nil
	local root = myRoot()
	if not entry or not entry.candidate.visible or not root or not entry.part.Parent then
		return aim
	end
	local strength, context = strengthFor(entry.class)
	local cone = TargetSelect.aimCone(strength, selection.locked, device(), context)
	local camera = workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else nil
	return TargetSelect.bend(Projectile.castOrigin(root), aim, entry.part.Position, cone, strength.bend, eye)
end

-- Press on an area spell: start placing (true), or false for any other spell.
function TargetingController:BeginPlacement(slot: number): boolean
	if not enabled() then
		return false
	end
	local spell = spellInSlot(slot)
	local r = if spell then TargetSelect.resolve(spell) else nil
	if not spell or not r or r.preview ~= "Ground" then
		return false
	end
	if spell ~= resolvedSpell then
		refreshSpell()
	end
	local entry = if selection.current then entries[selection.current] else nil
	local onTarget = r.follow and mode() ~= "Manual" and entry ~= nil and entry.candidate.visible
	placement = TargetSelect.newPlacement(onTarget)
	placementTarget = if onTarget then selection.current else nil
	showPreview()
	touchButtonsVisible()
	return true
end

-- Release: the committed point (the cast goes there and nothing tracks it
-- afterwards), or nil when the placement was cancelled.
function TargetingController:CommitPlacement(): Vector3?
	local p = placement
	if not p then
		return nil
	end
	placementPoint() -- last update with the current aim
	local point = TargetSelect.commit(p)
	placement = nil
	placementTarget = nil
	hidePreview()
	touchButtonsVisible()
	return point
end

function TargetingController:GetTarget(): (Instance?, boolean)
	local entry = if selection.current then entries[selection.current] else nil
	return if entry then entry.model else nil, selection.locked
end

function TargetingController:Init(registry)
	InputController = registry.InputController
	SettingsController = registry.SettingsController
end

function TargetingController:Start()
	if not enabled() then
		return -- flag off: the 0.47 game, untouched
	end
	SettingsController:Watch(function(current)
		prefs = current
		bindInputs()
		lastSensitivity = nil
		showTarget()
	end)
	InputController:OnSlotChanged(function()
		refreshSpell()
		touchButtonsVisible()
	end)
	LocalPlayer:GetAttributeChangedSignal("Loadout"):Connect(function()
		refreshSpell()
		touchButtonsVisible()
	end)
	LocalPlayer.CharacterAdded:Connect(function()
		TargetSelect.release(selection)
		TargetingController:CancelPlacement()
		hideTarget()
	end)

	-- the app lost focus (a call, the home button, a menu): never cast a
	-- half-made placement afterwards
	UserInputService.WindowFocusReleased:Connect(function()
		TargetingController:CancelPlacement()
	end)

	UserInputService.InputBegan:Connect(function(input, processed)
		if processed then
			return
		end
		if input.UserInputType == Enum.UserInputType.MouseButton3 then
			onLock()
		elseif input.UserInputType == Enum.UserInputType.MouseButton2 and placement then
			TargetingController:CancelPlacement() -- right click cancels a placement
		end
	end)

	-- touch: tap a visible target to lock it (a tap never casts)
	UserInputService.TouchTapInWorld:Connect(function(position: Vector2, processedByUI: boolean)
		if processedByUI or not resolved or mode() == "Manual" then
			return
		end
		local picks: { AimAssist.Candidate } = {}
		local ids: { string } = {}
		for id, entry in entries do
			if entry.candidate.eligible and entry.candidate.visible then
				table.insert(picks, { screen = entry.screen, world = entry.part.Position, onScreen = entry.onScreen })
				table.insert(ids, id)
			end
		end
		local index = AimAssist.pickIndex(picks, position, Targeting.Selection.tapRadius)
		if index then
			local entry = entries[ids[index]]
			TargetSelect.lockOn(selection, entry.candidate, os.clock(), opts())
			showTarget()
			touchButtonsVisible()
		end
	end)

	refreshSpell()
	RunService.RenderStepped:Connect(function()
		local now = os.clock()
		if now - lastScan >= Targeting.Selection.update then
			lastScan = now
			local wasLocked = selection.locked
			scan(now)
			showTarget()
			if wasLocked ~= selection.locked then
				touchButtonsVisible()
			end
		end
		if resolved and resolved.preview == "Ground" then
			showPreview()
		elseif preview then
			hidePreview()
		end
		applySensitivity()
	end)
end

return TargetingController
