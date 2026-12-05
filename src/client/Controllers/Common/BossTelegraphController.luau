--!strict
-- 0.47 E closure OB-E-26 (founder FA-0.47-06: proper PvP counterplay): the
-- boss piece traits made readable to BOTH sides. Display only; it sends
-- nothing and decides nothing.
--   Cues  : every "BossTraitCue" fact (BossGearService) draws its trait's
--           distinct cue (Config/BossTelegraph047) in the marker style of
--           Util/ShapeFx (Shared/Util/SpellPatterns shapes): the Omen mark,
--           the Echo pending marker, the Lightning Lane arc, the Channel
--           Current zone, the False Star reflect, the Coil Pulse ring, the
--           Wyrmfire burst, the Spare Relay shimmer, ...
--   Gauge : your "BossCharge" / "BossWardCharge" (+ Max / Trait) as two
--           compact pills just above the hotbar (touch-safe, no input)
--   Glyph : a glyph over any other player whose gauge is primed (the same
--           public attributes), so an opponent sees the armed proc coming
-- Settings (OB-E-27, SettingsController, live without a rejoin): the pills
-- follow the "Spell hotbar" HUD toggle; "Reduced motion" reduces the cues
-- (Shared/Util/BossTelegraph.draws: yours draw nothing, an opponent's keep a
-- static glyph mark); the glyphs follow the nameplates (no setting hides
-- them: they are the opponent's counterplay information).

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local BossGear = require(Shared.Config.BossGear047)
local Telegraph = require(Shared.Config.BossTelegraph047)
local BossTelegraph = require(Shared.Util.BossTelegraph)
local SpellPatterns = require(Shared.Util.SpellPatterns)
local Util = script.Parent.Parent.Parent.Util
local Ui = require(Util.Ui)
local ShapeFx = require(Util.ShapeFx)
local FeedbackFx = require(Util.FeedbackFx)

local LocalPlayer = Players.LocalPlayer

local BossTelegraphController = {}

local GAUGES = { "BossCharge", "BossWardCharge" }
local GLYPH_NAME = "BossPrimeGlyph"
local CHEST = Vector3.new(0, 1.5, 0)
local PRIME_SECONDS = 1 -- [DEFAULT] (0.47 autonomous design) a prime fact without a duration
local MAX_SEGMENTS = 5

local folder: Folder
local SettingsController: any

local function fxPart(
	name: string,
	size: Vector3,
	cframe: CFrame,
	color: Color3,
	transparency: number,
	life: number
): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Size = size
	part.CFrame = cframe
	part.Color = color
	part.Transparency = transparency
	part.Parent = folder
	Debris:AddItem(part, life)
	return part
end

local function fadeOut(part: BasePart, life: number, grow: Vector3?)
	local goal: { [string]: any } = { Transparency = 1 }
	if grow then
		goal.Size = part.Size + grow
	end
	TweenService:Create(part, TweenInfo.new(life), goal):Play()
end

local function frameAt(at: Vector3, facing: Vector3?): CFrame
	return SpellPatterns.frame(at - Vector3.new(0, 2.8, 0), facing or Vector3.new(0, 0, -1))
end

local function segment(a: Vector3, b: Vector3, width: number, color: Color3, life: number)
	local length = (b - a).Magnitude
	if length < 0.05 then
		return
	end
	local part =
		fxPart("BossCueLine", Vector3.new(width, width, length), CFrame.lookAt((a + b) / 2, b), color, 0.2, life)
	fadeOut(part, life)
end

local function headOf(target: Instance?): BasePart?
	if not target or not target:IsA("Model") then
		return nil
	end
	local head = target:FindFirstChild("Head")
	if head and head:IsA("BasePart") then
		return head
	end
	return target.PrimaryPart
end

-- A glyph (+ the trait's name) floating over the target, or at `at`.
local function billboard(fact: BossTelegraph.Fact, glyph: string, color: Color3, life: number)
	local gui = Instance.new("BillboardGui")
	gui.Name = "BossCueMark"
	gui.Size = UDim2.fromOffset(150, 44)
	gui.AlwaysOnTop = true
	gui.MaxDistance = Telegraph.Range
	local head = headOf(fact.target)
	if head then
		gui.StudsOffset = Vector3.new(0, 4.2, 0)
		gui.Adornee = head
		gui.Parent = head
	else
		local anchor = fxPart("BossCueAnchor", Vector3.one * 0.2, CFrame.new(fact.at), color, 1, life)
		gui.StudsOffset = Vector3.new(0, 3, 0)
		gui.Adornee = anchor
		gui.Parent = anchor
	end
	local symbol = Ui.label(gui, glyph, UDim2.fromScale(1, 0.6), nil, 22, color)
	symbol.TextXAlignment = Enum.TextXAlignment.Center
	symbol.TextStrokeTransparency = 0.3
	local def = BossGear.Traits[fact.trait]
	local name =
		Ui.label(gui, if def then def.displayName else "", UDim2.fromScale(1, 0.4), UDim2.fromScale(0, 0.6), 12, color)
	name.TextXAlignment = Enum.TextXAlignment.Center
	name.TextStrokeTransparency = 0.3
	Debris:AddItem(gui, life)
end

export type Handler = (style: any, fact: BossTelegraph.Fact, life: number, radius: number) -> ()

-- One handler per draw kind (Config/BossTelegraph047.Draws).
local HANDLERS: { [string]: Handler } = {
	ring = function(style, fact, life, radius)
		local shape: SpellPatterns.Shape = { shape = "Ring", inner = math.max(0, radius - 0.6), radius = radius }
		ShapeFx.draw(folder, shape, frameAt(fact.at), style.color, 0.35, life)
	end,
	disc = function(style, fact, life, radius)
		ShapeFx.draw(folder, { shape = "Circle", radius = radius }, frameAt(fact.at), style.color, 0.6, life)
	end,
	lane = function(style, fact, life, _radius)
		local from = fact.from
		if not from then
			return
		end
		local flat = Vector3.new(fact.at.X - from.X, 0, fact.at.Z - from.Z)
		if flat.Magnitude < 0.5 then
			return
		end
		local shape: SpellPatterns.Shape = { shape = "Line", width = style.radius, length = flat.Magnitude }
		ShapeFx.draw(folder, shape, frameAt(from, flat), style.color, 0.4, life)
	end,
	beam = function(style, fact, life, _radius)
		local other = fact.to or fact.from
		if other then
			segment(fact.at + CHEST, other + CHEST, 0.35, style.color, life)
		end
	end,
	arc = function(style, fact, life, _radius)
		local to = fact.to
		if not to then
			return
		end
		-- a jagged bolt: 5 legs with seeded offsets, same on every client
		local from = fact.at + CHEST
		local goal = to + CHEST
		local rng = Random.new(math.floor(fact.at.X * 7 + to.Z * 13))
		local last = from
		for i = 1, 5 do
			local point = if i == 5
				then goal
				else from:Lerp(goal, i / 5) + Vector3.new(
					rng:NextNumber(-1, 1),
					rng:NextNumber(-0.8, 0.8),
					rng:NextNumber(-1, 1)
				)
			segment(last, point, 0.3, style.color, life)
			last = point
		end
	end,
	burst = function(style, fact, life, radius)
		local ball = fxPart("BossCueBurst", Vector3.one * radius * 2, CFrame.new(fact.at), style.color, 0.45, life)
		ball.Shape = Enum.PartType.Ball
		fadeOut(ball, life)
	end,
	flash = function(style, fact, life, _radius)
		-- 0.48 WP04 photosensitivity gate (Feedback048 only; flag off = 0.47)
		local look = if FeedbackFx.enabled() then FeedbackFx.flashStyle(os.clock()) else nil
		local coreColor = if look and not look.white then style.color else Color3.new(1, 1, 1)
		local core = fxPart(
			"BossCueFlash",
			Vector3.one * 3,
			CFrame.new(fact.at + CHEST),
			coreColor,
			if look then look.transparency else 0.15,
			life
		)
		core.Shape = Enum.PartType.Ball
		fadeOut(core, life, Vector3.one)
		local halo = fxPart("BossCueFlash", Vector3.one * 4.5, CFrame.new(fact.at + CHEST), style.color, 0.5, life)
		halo.Shape = Enum.PartType.Ball
		fadeOut(halo, life, Vector3.one * 2)
	end,
	pulse = function(style, fact, life, radius)
		local ring = fxPart(
			"BossCuePulse",
			Vector3.new(0.2, 1, 1),
			frameAt(fact.at) * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
			style.color,
			0.35,
			life
		)
		ring.Shape = Enum.PartType.Cylinder
		fadeOut(ring, life, Vector3.new(0, radius * 2, radius * 2))
	end,
	shimmer = function(style, fact, life, _radius)
		local target = fact.target
		if not target or not target:IsA("Model") then
			return
		end
		local glow = Instance.new("Highlight")
		glow.Name = "BossCueShimmer"
		glow.FillColor = style.color
		glow.OutlineColor = style.color
		glow.FillTransparency = 0.65
		glow.OutlineTransparency = 0.1
		glow.DepthMode = Enum.HighlightDepthMode.Occluded
		glow.Adornee = target
		glow.Parent = target
		Debris:AddItem(glow, life)
	end,
	mark = function(style, fact, life, _radius)
		billboard(fact, style.glyph, style.color, life)
	end,
	weights = function(style, fact, life, _radius)
		billboard(fact, string.rep(style.glyph, math.max(1, fact.count or 1)), style.color, life)
	end,
}
BossTelegraphController.Handlers = HANDLERS

local function onCue(data: any)
	local fact = BossTelegraph.read(data)
	local style = fact and BossTelegraph.style(fact.trait)
	if not fact or not style then
		return
	end
	local own = fact.source == LocalPlayer
	local draws = BossTelegraph.draws(style, fact.phase, own, SettingsController:All())
	local life = fact.duration or (if fact.phase == "prime" then PRIME_SECONDS else style.life)
	local radius = fact.radius or style.radius
	for _, kind in draws do
		local handler = HANDLERS[kind]
		if handler then
			handler(style, fact, life, radius)
		end
	end
end

---------------------------------------------------------------------------
-- Your gauges (next to the hotbar)
---------------------------------------------------------------------------

type Pill = { frame: Frame, stroke: UIStroke, bar: Frame, label: TextLabel }

local function makePill(parent: Instance, order: number): Pill
	local frame = Instance.new("Frame")
	frame.Name = `BossGauge{order}`
	frame.LayoutOrder = order
	frame.Size = UDim2.fromOffset(150, 26)
	frame.BackgroundColor3 = Color3.fromRGB(20, 20, 35)
	frame.BackgroundTransparency = 0.2
	frame.BorderSizePixel = 0
	frame.Visible = false
	frame.Parent = parent
	Instance.new("UICorner").Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 2
	stroke.Parent = frame
	local bar = Instance.new("Frame")
	bar.Name = "Segments"
	bar.BackgroundTransparency = 1
	bar.Position = UDim2.new(0, 4, 1, -7)
	bar.Size = UDim2.new(1, -8, 0, 4)
	bar.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.Padding = UDim.new(0, 2)
	layout.Parent = bar
	local label = Ui.label(frame, "", UDim2.new(1, -8, 1, -8), UDim2.fromOffset(4, 1), 11, Color3.new(1, 1, 1))
	label.TextXAlignment = Enum.TextXAlignment.Center
	label.TextScaled = true
	return { frame = frame, stroke = stroke, bar = bar, label = label }
end

local function refreshPill(pill: Pill, attribute: string)
	local value = LocalPlayer:GetAttribute(attribute)
	local max = LocalPlayer:GetAttribute(attribute .. "Max")
	local trait = LocalPlayer:GetAttribute(attribute .. "Trait")
	local style = typeof(trait) == "string" and BossTelegraph.style(trait) or nil
	if typeof(value) ~= "number" or typeof(max) ~= "number" or typeof(trait) ~= "string" or not style then
		pill.frame.Visible = false
		return
	end
	pill.frame.Visible = true
	local primed = BossTelegraph.primed(trait, value, max)
	pill.label.Text = BossTelegraph.gaugeText(trait, value, max)
	pill.stroke.Color = if primed then style.color else Color3.fromRGB(60, 60, 80)
	pill.stroke.Thickness = if primed then 3 else 2
	for _, child in pill.bar:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
	local count = math.clamp(math.floor(max), 1, MAX_SEGMENTS)
	local filled = math.clamp(math.floor(value / max * count + 0.5), 0, count)
	for i = 1, count do
		local seg = Instance.new("Frame")
		seg.Size = UDim2.new(1 / count, -2, 1, 0)
		seg.BorderSizePixel = 0
		seg.BackgroundColor3 = if i <= filled then style.color else Color3.fromRGB(55, 55, 70)
		seg.Parent = pill.bar
	end
end

local function makeGauges()
	local gui = Ui.screen("BossGauges", 1)
	local row = Instance.new("Frame")
	row.Name = "BossGauges"
	row.AnchorPoint = Vector2.new(0.5, 1)
	-- just above the hotbar (HudController: hotbar bottom at -76)
	row.Position = UDim2.new(0.5, 0, 1, -76 - Ui.Hotbar.slotSize - 6)
	row.Size = UDim2.fromOffset(310, 26)
	row.BackgroundTransparency = 1
	row.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 6)
	layout.Parent = row
	for i, attribute in GAUGES do
		local pill = makePill(row, i)
		local function refresh()
			refreshPill(pill, attribute)
		end
		for _, suffix in { "", "Max", "Trait" } do
			LocalPlayer:GetAttributeChangedSignal(attribute .. suffix):Connect(refresh)
		end
		refresh()
	end
	gui.Parent = LocalPlayer:WaitForChild("PlayerGui")
	-- OB-E-27: the HUD toggle, applied live
	SettingsController:Watch(function(prefs)
		row.Visible = BossTelegraph.gaugesShown(prefs)
	end)
end

---------------------------------------------------------------------------
-- Primed glyphs over other players
---------------------------------------------------------------------------

local function primedGlyph(player: Player): (string, Color3?)
	local glyphs: { string } = {}
	local color: Color3? = nil
	for _, attribute in GAUGES do
		local trait = player:GetAttribute(attribute .. "Trait")
		if typeof(trait) == "string" then
			local value = player:GetAttribute(attribute)
			local max = player:GetAttribute(attribute .. "Max")
			local style = BossTelegraph.style(trait)
			if
				style
				and typeof(value) == "number"
				and typeof(max) == "number"
				and BossTelegraph.primed(trait, value, max)
			then
				table.insert(glyphs, style.glyph)
				color = color or style.color
			end
		end
	end
	return table.concat(glyphs, " "), color
end

local function refreshGlyph(player: Player)
	local head = player.Character and player.Character:FindFirstChild("Head")
	if not head or not head:IsA("BasePart") then
		return
	end
	local text, color = primedGlyph(player)
	local gui = head:FindFirstChild(GLYPH_NAME) :: BillboardGui?
	if text == "" then
		if gui then
			gui:Destroy()
		end
		return
	end
	if not gui then
		local new = Instance.new("BillboardGui")
		new.Name = GLYPH_NAME
		new.Size = UDim2.fromOffset(80, 26)
		new.StudsOffset = Vector3.new(0, 5.2, 0) -- above the nameplate
		new.MaxDistance = 90
		new.AlwaysOnTop = true
		new.Adornee = head
		local label = Ui.label(new, "", UDim2.fromScale(1, 1), nil, 20, Color3.new(1, 1, 1))
		label.Name = "Glyph"
		label.TextXAlignment = Enum.TextXAlignment.Center
		label.TextStrokeTransparency = 0.3
		new.Parent = head
		gui = new
	end
	local label = (gui :: BillboardGui):FindFirstChild("Glyph") :: TextLabel?
	if label then
		label.Text = text
		label.TextColor3 = color or Color3.new(1, 1, 1)
	end
end

local function watchPlayer(player: Player)
	if player == LocalPlayer then
		return -- your own gauge is on the HUD
	end
	local function refresh()
		refreshGlyph(player)
	end
	for _, attribute in GAUGES do
		for _, suffix in { "", "Max", "Trait" } do
			player:GetAttributeChangedSignal(attribute .. suffix):Connect(refresh)
		end
	end
	player.CharacterAdded:Connect(function(character)
		character:WaitForChild("Head", 5)
		refresh()
	end)
	refresh()
end

function BossTelegraphController:Init(registry)
	SettingsController = registry.SettingsController
end

function BossTelegraphController:Start()
	folder = Instance.new("Folder")
	folder.Name = "BossTraitCues"
	folder.Parent = workspace
	Net.get("BossTraitCue").OnClientEvent:Connect(onCue)
	makeGauges()
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	Players.PlayerAdded:Connect(watchPlayer)
end

return BossTelegraphController
